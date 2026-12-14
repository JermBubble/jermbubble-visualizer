import Foundation
import Accelerate

struct AudioFeatures {
    var bands: [Float]
    var energy: Float, bass: Float, mid: Float, treble: Float, onset: Float
    var centroid: Float, width: Float, travel: Float
    var flowEnergy: Float = 0, flowBass: Float = 0, flowMid: Float = 0, flowTreble: Float = 0
    var kick: Float = 0, thump: Float = 0, lowAccent: Float = 0, liquidTravel: Float = 0
    var lastKickTime: Float = -10000, lastKickStrength: Float = 0
    var shapes = [Float](repeating: 0, count: 64)
    var left = [Float](repeating: 0, count: 7)
    var right = [Float](repeating: 0, count: 7)
    var bandTravel = [Float](repeating: 0, count: 64)
    var fall: Float = 0
    var wind: Float = 0
    var beat: Float = 0
    var pan: Float = 0
    static let zero = AudioFeatures(bands: .init(repeating: 0, count: 64), energy: 0, bass: 0, mid: 0, treble: 0, onset: 0, centroid: 0, width: 0, travel: 0)
    func mixed(with other: AudioFeatures, fraction: Float) -> AudioFeatures {
        func m(_ a: Float, _ b: Float) -> Float { a + (b - a) * fraction }
        var f = AudioFeatures(bands: zip(bands, other.bands).map { m($0, $1) }, energy: m(energy, other.energy), bass: m(bass, other.bass), mid: m(mid, other.mid), treble: m(treble, other.treble), onset: m(onset, other.onset), centroid: m(centroid, other.centroid), width: m(width, other.width), travel: m(travel, other.travel))
        f.flowEnergy=m(flowEnergy,other.flowEnergy);f.flowBass=m(flowBass,other.flowBass)
        f.flowMid=m(flowMid,other.flowMid);f.flowTreble=m(flowTreble,other.flowTreble)
        f.shapes=zip(shapes,other.shapes).map{m($0,$1)}
        f.left = zip(left, other.left).map { m($0, $1) }
        f.right = zip(right, other.right).map { m($0, $1) }
        f.bandTravel = zip(bandTravel, other.bandTravel).map { m($0, $1) }
        f.fall = m(fall, other.fall); f.wind = m(wind, other.wind)
        f.beat = m(beat, other.beat); f.pan = m(pan, other.pan)
        f.kick=m(kick,other.kick);f.thump=m(thump,other.thump)
        f.lowAccent=m(lowAccent,other.lowAccent);f.liquidTravel=m(liquidTravel,other.liquidTravel)
        // Event metadata stays at the current frame; interpolating it rewinds a burst.
        f.lastKickTime=lastKickTime;f.lastKickStrength=lastKickStrength
        return f
    }
}

final class Spectrum {
    static let size=4096
    private let setup:FFTSetup
    private var window=[Float](repeating:0,count:size), input=[Float](repeating:0,count:size)
    private var real=[Float](repeating:0,count:size/2), imag=[Float](repeating:0,count:size/2)
    init(){setup=vDSP_create_fftsetup(12,FFTRadix(kFFTRadix2))!;vDSP_hann_window(&window,vDSP_Length(Self.size),Int32(vDSP_HANN_NORM))}
    deinit{vDSP_destroy_fftsetup(setup)}
    func powers(_ samples:UnsafePointer<Float>,frames:Int64,center:Int64,channel:Int,scale:Float)->[Float]{
        let start=center-Int64(Self.size/2)
        for i in 0..<Self.size {let f=start+Int64(i);input[i]=(f>=0 && f<frames ? samples[Int(f)*2+channel]*scale : 0)*window[i]}
        var result=[Float](repeating:0,count:Self.size/2)
        real.withUnsafeMutableBufferPointer{rp in imag.withUnsafeMutableBufferPointer{ip in
            var split=DSPSplitComplex(realp:rp.baseAddress!,imagp:ip.baseAddress!)
            input.withUnsafeBufferPointer{ptr in ptr.baseAddress!.withMemoryRebound(to:DSPComplex.self,capacity:Self.size/2){vDSP_ctoz($0,2,&split,1,vDSP_Length(Self.size/2))}}
            vDSP_fft_zrip(setup,&split,1,12,FFTDirection(FFT_FORWARD))
            vDSP_zvmags(&split,1,&result,1,vDSP_Length(Self.size/2))
        }}
        result[0]=0
        let factor:Float=1/Float(Self.size*Self.size)
        vDSP_vsmul(result,1,[factor],&result,1,vDSP_Length(result.count))
        return result
    }
}
final class FeatureTimeline {
    static let hop = 1024
    var values: [AudioFeatures] = []
    let referenceRMS: Float
    let dominantHz: Float
    private(set) var kickTimes: [Float] = []
    private struct Raw {
        var bands: [Float], left: [Float], right: [Float]
        var rms: Float, bass: Float, mid: Float, treble: Float, flux: Float
        var centroid: Float, width: Float, dominant: Float, pan: Float
    }
    init(song: Song, job: PreparationJob, progress: (Double) -> Void) throws {
        let fft = Spectrum(), n = Spectrum.size / 2
        let count = Int((song.frames + Int64(Self.hop) - 1) / Int64(Self.hop)) + 1
        var raw: [Raw] = []; raw.reserveCapacity(count)
        var previous = [Float](repeating: 0, count: 64)
        let scale: Float = 1 / max(1, song.peak)
        var ranges: [Range<Int>] = []
        for b in 0..<64 {
            let low = 20 * pow(1000.0, Double(b) / 64)
            let high = 20 * pow(1000.0, Double(b + 1) / 64)
            let lo = max(1, min(n - 1, Int(low / 48000 * Double(Spectrum.size))))
            let hi = max(lo + 1, min(n, Int(ceil(high / 48000 * Double(Spectrum.size)))))
            ranges.append(lo..<hi)
        }
        let boundaries: [Double] = [20, 80, 250, 600, 1600, 4000, 9000, 20000]
        let stereoRanges = (0..<7).map { i -> Range<Int> in
            let lo = max(1, Int(boundaries[i] / 48000 * Double(Spectrum.size)))
            return lo..<min(n, max(lo + 1, Int(ceil(boundaries[i+1] / 48000 * Double(Spectrum.size)))))
        }
        for k in 0..<count {
            try job.check()
            let center = min(song.frames - 1, Int64(k * Self.hop))
            let lp = fft.powers(song.samples, frames: song.frames, center: center, channel: 0, scale: scale)
            let rp = fft.powers(song.samples, frames: song.frames, center: center, channel: 1, scale: scale)
            var power = [Float](repeating: 0, count: n)
            var sum: Float = 0, weighted: Float = 0, maxP: Float = 0, peakBin = 0
            var bass: Float = 0, mid: Float = 0, treble: Float = 0
            for i in 1..<n {
                let v = (lp[i] + rp[i]) * 0.5
                power[i] = v; sum += v; weighted += v * Float(i)
                if v > maxP { maxP = v; peakBin = i }
                let hz = Float(i) * 48000 / Float(Spectrum.size)
                if hz < 250 { bass += v } else if hz < 4000 { mid += v } else if hz <= 20000 { treble += v }
            }
            let bands = ranges.map { sqrt($0.reduce(Float(0)) { $0 + power[$1] } / Float($0.count)) }
            let left = stereoRanges.map { sqrt($0.reduce(Float(0)) { $0 + lp[$1] }) }
            let right = stereoRanges.map { sqrt($0.reduce(Float(0)) { $0 + rp[$1] }) }
            let flux = zip(bands, previous).reduce(Float(0)) { $0 + max(0, $1.0 - $1.1) } / 64
            previous = bands
            var squares: Double = 0, side: Double = 0, stereo: Double = 0
            var leftPower: Double = 0, rightPower: Double = 0
            let start = max(0, center - 512), end = min(song.frames, center + 512)
            if start < end {
                for f in start..<end {
                    let l = Double(song.samples[Int(f)*2] * scale), r = Double(song.samples[Int(f)*2+1] * scale)
                    leftPower += l*l; rightPower += r*r
                    squares += (l*l+r*r)*0.5; side += (l-r)*(l-r); stereo += l*l+r*r
                }
            }
            let centroid = sum > 1e-20 ? weighted / sum * 48000 / Float(Spectrum.size) / 20000 : 0
            raw.append(Raw(bands: bands, left: left, right: right, rms: Float(sqrt(squares / Double(max(1, end-start)))), bass: sqrt(bass), mid: sqrt(mid), treble: sqrt(treble), flux: flux, centroid: centroid, width: Float(sqrt(side / max(1e-20, 2*stereo))), dominant: Float(peakBin)*48000/Float(Spectrum.size), pan: Float((rightPower-leftPower) / max(1e-20, leftPower+rightPower))))
            if k % 128 == 0 { progress(Double(k)/Double(count)) }
        }
        func percentile(_ a: [Float], _ p: Double) -> Float {
            let s = a.sorted(); return s[min(s.count-1, Int(Double(s.count-1)*p))]
        }
        let reference = percentile(raw.map { $0.rms }, 0.95)
        referenceRMS = max(1e-7, reference / scale)
        var refs = (0..<64).map { b in percentile(raw.map { $0.bands[b] }, 0.95) }
        let highest = max(1e-8, refs.max() ?? 1e-8)
        refs = refs.map { max(highest * 0.025, $0, 1e-8) }
        let stereoRefs = (0..<7).map { b in
            max(highest*0.05, percentile(raw.map { max($0.left[b], $0.right[b]) }, 0.95), 1e-8)
        }
        let bRef = max(highest*0.05, percentile(raw.map { $0.bass }, 0.95), 1e-8)
        let mRef = max(highest*0.05, percentile(raw.map { $0.mid }, 0.95), 1e-8)
        let tRef = max(highest*0.05, percentile(raw.map { $0.treble }, 0.95), 1e-8)
        let fluxMedian = percentile(raw.map { $0.flux }, 0.5)
        let fluxRef = max(1e-9, percentile(raw.map { $0.flux }, 0.95))
        let dt = Float(Self.hop)/48000
        func norm(_ v: Float, _ ref: Float) -> Float { min(1.35, sqrt(max(0, v) / max(1e-8, ref))) }
        func smooth(_ current: Float, _ target: Float, attack: Float = 0.12, release: Float = 0.32) -> Float {
            let tau = target > current ? attack : release
            return current + (target-current) * (1-exp(-dt/tau))
        }
        var state = AudioFeatures.zero, beatEnvelope: Float = 0
        var lastBeat = -100, lastFlux: Float = 0
        values.reserveCapacity(raw.count)
        for (i,r) in raw.enumerated() {
            if i % 256 == 0 { try job.check() }
            let audible = r.rms > max(1e-10, reference*0.0001)
            let energy: Float = audible ? min(1.35, sqrt(r.rms / max(1e-7, reference))) : 0
            let transient: Float = audible ? min(1, max(0, (r.flux-fluxMedian*0.85)/fluxRef)) : 0
            // Refractory onset pulses drive the nod and snowfall impulse. No assumed tempo.
            if transient > 0.22 && transient > lastFlux + 0.04 && i-lastBeat > 10 {
                beatEnvelope = max(beatEnvelope, transient); lastBeat = i
            } else { beatEnvelope *= exp(-dt/0.19) }
            lastFlux = transient
            state.energy = smooth(state.energy, energy, attack: 0.075, release: 0.28)
            state.bass = smooth(state.bass, audible ? norm(r.bass,bRef) : 0)
            state.mid = smooth(state.mid, audible ? norm(r.mid,mRef) : 0)
            state.treble = smooth(state.treble, audible ? norm(r.treble,tRef) : 0)
            state.onset = smooth(state.onset, transient, attack: 0.045, release: 0.20)
            state.beat = smooth(state.beat, beatEnvelope, attack: 0.055, release: 0.17)
            state.flowEnergy = smooth(state.flowEnergy,state.energy,attack:0.30,release:0.50)
            state.flowBass = smooth(state.flowBass,state.bass,attack:0.30,release:0.50)
            state.flowMid = smooth(state.flowMid,state.mid,attack:0.30,release:0.50)
            state.flowTreble = smooth(state.flowTreble,state.treble,attack:0.30,release:0.50)
            state.pan = smooth(state.pan, r.pan, attack: 0.16, release: 0.16)
            state.centroid = smooth(state.centroid, min(1,r.centroid))
            state.width = smooth(state.width, min(1,r.width))
            for b in 0..<64 {
                state.bands[b] = smooth(state.bands[b], audible ? norm(r.bands[b],refs[b]) : 0)
                state.shapes[b] = smooth(state.shapes[b],state.bands[b],attack:0.28,release:0.45)
                state.bandTravel[b] += dt * (0.18*state.energy + 0.65*state.bands[b] + 0.15*state.onset)
            }
            for b in 0..<7 {
                // The SAME reference is used for L and R, preserving actual pan differences.
                state.left[b] = smooth(state.left[b], audible ? norm(r.left[b],stereoRefs[b]) : 0, attack: 0.08, release: 0.25)
                state.right[b] = smooth(state.right[b], audible ? norm(r.right[b],stereoRefs[b]) : 0, attack: 0.08, release: 0.25)
            }
            state.travel += dt * (state.energy*0.85 + state.onset*0.16)
            state.fall += dt * (state.energy*0.11 + state.beat*0.14 + state.treble*0.035)
            state.wind += dt * (state.pan*state.energy*0.022 + sin(Float(i)*dt*0.35)*state.mid*0.013)
            values.append(state)
        }
        // Additional v1.3 accents are computed AFTER the original feature timeline.
        // Existing envelopes/phase/bands remain bit-for-bit unchanged for locked styles.
        var lowDeltas=[Float](repeating:0,count:raw.count)
        if raw.count>1 {for i in 1..<raw.count {lowDeltas[i]=max(0,raw[i].bass-raw[i-1].bass)}}
        let kickReference=max(bRef*0.035,percentile(lowDeltas,0.95))
        let kickThreshold=max(bRef*0.025,kickReference*0.38)
        var pulse:Float=0,kickLight:Float=0,spring:Float=0,velocity:Float=0
        var lowAccent:Float=0,liquid:Float=0,lastTime:Float = -10000,lastStrength:Float=0
        var lastHit = -1000
        for i in 0..<raw.count {
            if i%256==0{try job.check()}
            let r=raw[i],power=r.bass*r.bass+r.mid*r.mid+r.treble*r.treble
            let share=r.bass*r.bass/max(1e-20,power)
            let level=min(1.35,r.bass/max(1e-8,bRef))
            let delta=i==0 ? r.bass:lowDeltas[i]
            let audible=r.rms>max(1e-10,reference*0.0001)
            pulse*=exp(-dt/0.12)
            if audible && share>0.04 && level>0.08 && delta>kickThreshold && i-lastHit>=7 {
                let strength=min(1,max(0.15,(delta-kickThreshold)/kickReference*0.85+level*0.18))
                pulse=max(pulse,strength);velocity+=28*strength
                lastHit=i;lastTime=Float(i)*dt;lastStrength=strength;kickTimes.append(lastTime)
            } else if audible && share>0.04 && i-lastHit<3 {
                let strength=min(1,max(0,(delta-kickThreshold)/kickReference*0.85+level*0.18))
                if strength>lastStrength {velocity+=28*(strength-lastStrength);pulse=max(pulse,strength);lastStrength=strength}
            }
            kickLight=smooth(kickLight,pulse,attack:0.022,release:0.06)
            velocity+=(-360*spring-22*velocity)*dt
            spring=max(-0.13,min(0.65,spring+velocity*dt))
            lowAccent=smooth(lowAccent,audible ? level:0,attack:0.03,release:0.14)
            liquid+=dt*(values[i].flowEnergy*0.65+values[i].flowMid*0.08+lowAccent*0.03)
            values[i].kick=kickLight;values[i].thump=max(-0.22,min(1.25,spring*2))
            values[i].lowAccent=lowAccent;values[i].liquidTravel=liquid
            values[i].lastKickTime=lastTime;values[i].lastKickStrength=lastStrength
        }
        dominantHz = raw.max(by: { $0.rms < $1.rms })?.dominant ?? 0
        progress(1)
    }
    func at(frame: Int64) -> AudioFeatures {
        guard !values.isEmpty else { return .zero }
        let x = max(0, Double(frame)/Double(Self.hop))
        let i = min(values.count-1,Int(x)), j = min(values.count-1,i+1)
        return values[i].mixed(with: values[j], fraction: Float(x-Double(Int(x))))
    }
}
