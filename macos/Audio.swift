import Foundation
import AudioToolbox

struct InspectionError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}
final class PreparationJob {
    private let lock = NSLock(); private var cancelled = false
    func cancel() { lock.lock(); cancelled = true; lock.unlock() }
    var isCancelled: Bool { lock.lock(); defer { lock.unlock() }; return cancelled }
    func check() throws { if isCancelled { throw PreparationCancelled() } }
}
struct PreparationCancelled: Error {}
enum SessionCache {
    static let root: URL = {
        let u = FileManager.default.temporaryDirectory.appendingPathComponent("JermBubbleVisualizer-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        return u
    }()
    static func cleanup() { try? FileManager.default.removeItem(at: root) }
}
final class Song {
    static let rate = 48000.0
    let url: URL, cache: URL, data: NSData, samples: UnsafePointer<Float>
    let sourceRate: Double, sourceChannels: Int, peak: Float
    let frames: Int64
    var features: FeatureTimeline!
    var duration: Double { Double(frames) / Self.rate }
    var monitorGain: Float { min(1, 0.89 / max(0.001, peak)) }
    init(url: URL, cache: URL, sourceRate: Double, channels: Int, peak: Float) throws {
        data = try NSData(contentsOf: cache, options: .alwaysMapped)
        guard data.length > 0, data.length % 8 == 0 else { throw InspectionError("This file has no playable audio.") }
        self.url = url; self.cache = cache; self.sourceRate = sourceRate; sourceChannels = channels; self.peak = peak
        samples = data.bytes.assumingMemoryBound(to: Float.self); frames = Int64(data.length / 8)
    }
    deinit { try? FileManager.default.removeItem(at: cache) }
    func waveform(at frame: Int64) -> [Float] {
        // Select the stronger channel instead of cancelling anti-phase stereo.
        let start = frame - 1024
        var l: Float = 0, r: Float = 0
        for i in stride(from: 0, to: 2048, by: 16) {
            let f = start + Int64(i); if f >= 0 && f < frames { l += abs(samples[Int(f)*2]); r += abs(samples[Int(f)*2+1]) }
        }
        let ch = r > l ? 1 : 0
        let scale = 1 / max(0.000001, features.referenceRMS * 4)
        return (0..<128).map { i in
            let f = start + Int64(i * 16)
            return f >= 0 && f < frames ? max(-1, min(1, samples[Int(f)*2+ch] * scale)) : 0
        }
    }
}
private final class DecodeContext {
    let decoder: AudioDecoder, job: PreparationJob, channels: Int
    var scratch: [Float]; let pointer: UnsafeMutablePointer<Float>; var error: Error?
    init(_ decoder: AudioDecoder, _ job: PreparationJob) {
        self.decoder=decoder; self.job=job; channels=Int(decoder.channelCount)
        scratch = .init(repeating: 0, count: 16384 * channels); pointer = .allocate(capacity: 16384 * channels)
    }
    deinit { pointer.deallocate() }
}
private let inputProc: AudioConverterComplexInputDataProc = { _, packets, buffers, desc, user in
    guard let user = user else { return -1 }
    let c = Unmanaged<DecodeContext>.fromOpaque(user).takeUnretainedValue()
    do {
        try c.job.check()
        let frames = try c.decoder.read(into: &c.scratch, maximumFrames: min(packets.pointee, 16384))
        c.scratch.withUnsafeBufferPointer { c.pointer.update(from: $0.baseAddress!, count: frames * c.channels) }
        packets.pointee=UInt32(frames); buffers.pointee.mNumberBuffers=1
        buffers.pointee.mBuffers = AudioBuffer(mNumberChannels: UInt32(c.channels), mDataByteSize: UInt32(frames*c.channels*4), mData: c.pointer)
        desc?.pointee=nil; return noErr
    } catch { c.error=error; packets.pointee=0; return -1 }
}
enum SongLoader {
    static func load(_ url: URL, job: PreparationJob = PreparationJob(), progress: @escaping (Double)->Void = {_ in}) throws -> Song {
        let decoder = try AudioDecoder(url)
        let channels=Int(decoder.channelCount), rate=decoder.sampleRate
        guard channels == 1 || channels == 2 else { throw InspectionError("Choose a mono or stereo song. Export a stereo version of multichannel audio.") }
        guard rate >= 8000, rate <= 384000 else { throw InspectionError("Use audio with a sample rate between 8 and 384 kHz.") }
        let seconds=Double(decoder.estimatedFrames)/rate
        guard seconds <= 7200 else { throw InspectionError("This version supports files up to two hours long.") }
        let free = (try? FileManager.default.attributesOfFileSystem(forPath: SessionCache.root.path)[.systemFreeSize] as? NSNumber)?.int64Value ?? Int64.max
        guard free > Int64(max(1, seconds)*Song.rate*8) + 100_000_000 else { throw InspectionError("There isn’t enough free disk space to prepare this song. Allow about 23 MB per minute of audio.") }
        func format(_ sr: Double) -> AudioStreamBasicDescription {
            AudioStreamBasicDescription(mSampleRate: sr,mFormatID:kAudioFormatLinearPCM,mFormatFlags:kAudioFormatFlagIsFloat|kAudioFormatFlagIsPacked|kAudioFormatFlagsNativeEndian,mBytesPerPacket:UInt32(channels*4),mFramesPerPacket:1,mBytesPerFrame:UInt32(channels*4),mChannelsPerFrame:UInt32(channels),mBitsPerChannel:32,mReserved:0)
        }
        var input=format(rate), output=format(Song.rate), converter: AudioConverterRef?
        let code=AudioConverterNew(&input,&output,&converter)
        guard code == noErr, let converter=converter else { throw InspectionError("Sample-rate conversion could not start (\(code)).") }
        defer { AudioConverterDispose(converter) }
        var quality=UInt32(kAudioConverterQuality_Max)
        let qualityCode=AudioConverterSetProperty(converter,kAudioConverterSampleRateConverterQuality,4,&quality)
        guard rate == Song.rate || qualityCode == noErr else { throw InspectionError("High-quality conversion could not be configured.") }
        let cache=SessionCache.root.appendingPathComponent(UUID().uuidString+".f32")
        guard FileManager.default.createFile(atPath:cache.path,contents:nil,attributes:[.posixPermissions:0o600]) else { throw InspectionError("Could not create a private playback cache.") }
        var success=false; defer { if !success { try? FileManager.default.removeItem(at:cache) } }
        let file=try FileHandle(forWritingTo:cache); defer { try? file.close() }
        let context=DecodeContext(decoder,job)
        var converted=[Float](repeating:0,count:16384*channels), stereo=[Float](repeating:0,count:32768)
        var total:Int64=0, peak:Float=0
        while true {
            try job.check(); var count:UInt32=16384
            let status=converted.withUnsafeMutableBytes { ptr -> OSStatus in
                var list=AudioBufferList(mNumberBuffers:1,mBuffers:AudioBuffer(mNumberChannels:UInt32(channels),mDataByteSize:UInt32(ptr.count),mData:ptr.baseAddress))
                return AudioConverterFillComplexBuffer(converter,inputProc,Unmanaged.passUnretained(context).toOpaque(),&count,&list,nil)
            }
            if let error=context.error { throw error }
            guard status == noErr else { throw InspectionError("Decoding or sample-rate conversion failed (\(status)). Try a fresh export.") }
            if count == 0 { break }
            for f in 0..<Int(count) {
                let l=converted[f*channels], r=channels == 1 ? l : converted[f*channels+1]
                guard l.isFinite,r.isFinite else { throw InspectionError("The audio contains invalid non-finite samples.") }
                stereo[f*2]=l; stereo[f*2+1]=r; peak=max(peak,max(abs(l),abs(r)))
            }
            try stereo.withUnsafeBufferPointer { try file.write(contentsOf:Data(bytes:$0.baseAddress!,count:Int(count)*8)) }
            total += Int64(count)
            guard total <= 345_600_000 else { throw InspectionError("The decoded audio exceeds the two-hour limit.") }
            progress(0.55 * min(0.999,Double(total)/max(1,seconds*Song.rate)))
        }
        try file.synchronize(); try job.check()
        let song=try Song(url:url,cache:cache,sourceRate:rate,channels:channels,peak:peak)
        song.features=try FeatureTimeline(song: song,job:job) { progress(0.55+$0*0.45) }
        try job.check(); success=true; progress(1); return song
    }
}

final class PlaybackCore {
    private let lock=NSLock()
    private var song: Song?, position:Int64=0, running=false, ramp=0
    private var volume:Float=0.5, repeatSong=false
    func setSong(_ s:Song?) { lock.lock(); defer{lock.unlock()}; song=s; position=0; ramp=0 }
    func configure(volume:Float?=nil, repeatSong:Bool?=nil) { lock.lock(); defer{lock.unlock()}; if let v=volume {self.volume=max(0,min(1,v))}; if let r=repeatSong {self.repeatSong=r} }
    var frames:Int64 {lock.lock();defer{lock.unlock()};return song?.frames ?? 0}
    var frame:Int64 {lock.lock();defer{lock.unlock()};return position}
    var repeats:Bool {lock.lock();defer{lock.unlock()};return repeatSong}
    func seek(_ f:Int64) {lock.lock();defer{lock.unlock()};position=max(0,min(f,song?.frames ?? 0));ramp=0}
    func setRunning(_ value:Bool) {lock.lock();defer{lock.unlock()};running=value;if value {ramp=0}}
    func audibleFrame(_ elapsed:Int64,anchor:Int64)->Int64 {lock.lock();defer{lock.unlock()};let n=song?.frames ?? 0;guard n>0 else{return 0};let f=anchor+max(0,elapsed);return repeatSong ? f % n : min(n,f)}
    func render(_ pointer:UnsafeMutablePointer<Float>,frames count:Int) {
        lock.lock();defer{lock.unlock()}
        guard running,let s=song else {pointer.initialize(repeating:0,count:count*2);return}
        let gain=volume*s.monitorGain
        for i in 0..<count {
            if position>=s.frames && repeatSong {position=0;ramp=0}
            if position>=s.frames {pointer[i*2]=0;pointer[i*2+1]=0;continue}
            let fade=min(1,Float(ramp)/256) * min(1,Float(s.frames-position)/256)
            pointer[i*2]=s.samples[Int(position)*2]*gain*fade
            pointer[i*2+1]=s.samples[Int(position)*2+1]*gain*fade
            position+=1;ramp=min(256,ramp+1)
        }
    }
}
private let audioCallback:AudioQueueOutputCallback={user,q,b in
    guard let user=user else{return};let p=Unmanaged<SongPlayer>.fromOpaque(user).takeUnretainedValue()
    p.core.render(b.pointee.mAudioData.assumingMemoryBound(to:Float.self),frames:512);b.pointee.mAudioDataByteSize=4096
    AudioQueueEnqueueBuffer(q,b,0,nil)
}
final class SongPlayer {
    let core=PlaybackCore();private var queue:AudioQueueRef?;private var anchor:Int64=0
    var isPlaying:Bool {queue != nil}
    var currentFrame:Int64 {
        guard let q=queue else{return core.frame}
        var stamp=AudioTimeStamp()
        if AudioQueueGetCurrentTime(q,nil,&stamp,nil)==noErr,stamp.mSampleTime.isFinite,stamp.mFlags.contains(.sampleTimeValid) {return core.audibleFrame(Int64(max(0,stamp.mSampleTime)),anchor:anchor)}
        return core.frame
    }
    func play() throws {
        guard queue==nil,core.frames>0 else{return}
        if core.frame>=core.frames {core.seek(0)};anchor=core.frame
        var format=AudioStreamBasicDescription(mSampleRate:48000,mFormatID:kAudioFormatLinearPCM,mFormatFlags:kAudioFormatFlagIsFloat|kAudioFormatFlagIsPacked|kAudioFormatFlagsNativeEndian,mBytesPerPacket:8,mFramesPerPacket:1,mBytesPerFrame:8,mChannelsPerFrame:2,mBitsPerChannel:32,mReserved:0)
        var q:AudioQueueRef?;let result=AudioQueueNewOutput(&format,audioCallback,Unmanaged.passUnretained(self).toOpaque(),nil,nil,0,&q)
        guard result==noErr,let q=q else{throw InspectionError("Audio output could not start (\(result)). Check your selected output device.")}
        queue=q;core.setRunning(true)
        do {
            for _ in 0..<3 {
                var b:AudioQueueBufferRef?;guard AudioQueueAllocateBuffer(q,4096,&b)==noErr,let b=b else{throw InspectionError("Could not allocate a playback buffer.")}
                core.render(b.pointee.mAudioData.assumingMemoryBound(to:Float.self),frames:512);b.pointee.mAudioDataByteSize=4096
                guard AudioQueueEnqueueBuffer(q,b,0,nil)==noErr else{throw InspectionError("Could not queue audio.")}
            }
            let code=AudioQueueStart(q,nil);guard code==noErr else{throw InspectionError("Audio playback failed (\(code)).")}
        } catch {pause();throw error}
    }
    func pause(){let f=currentFrame;if let q=queue{AudioQueueStop(q,true);AudioQueueDispose(q,true)};queue=nil;core.setRunning(false);core.seek(f)}
    func stop(){pause();core.seek(0)}
    func seek(_ frame:Int64)throws{let resume=isPlaying;pause();core.seek(frame);if resume{try play()}}
    func setSong(_ song:Song?){stop();core.setSong(song)}
    deinit{pause()}
}
