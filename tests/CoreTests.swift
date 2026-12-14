import Foundation
var checks=0
func check(_ value:@autoclosure()->Bool,_ text:String){checks+=1;if !value(){fputs("FAIL: \(text)\n",stderr);exit(1)}}
@main struct Tests{
 static func main()throws{
  defer{SessionCache.cleanup()}
  let root=URL(fileURLWithPath:CommandLine.arguments[1])
  let bass=try SongLoader.load(root.appendingPathComponent("bass.wav")),treble=try SongLoader.load(root.appendingPathComponent("treble.wav"))
  check(bass.frames==240000,"48 kHz frames preserved")
  check(abs(bass.features.dominantHz-93.75)<12,"bass peak frequency")
  check(abs(treble.features.dominantHz-8000)<15,"treble peak frequency")
  let b=bass.features.at(frame:48000),t=treble.features.at(frame:48000)
  check(b.bass>t.bass*4,"bass/treble separation: bass")
  check(t.treble>b.treble*4,"bass/treble separation: treble")
  check(b.bands != t.bands,"different files produce different spectra")
  check(bass.features.at(frame:40000).travel < bass.features.at(frame:180000).travel,"phase follows audio position")
  let quiet=try SongLoader.load(root.appendingPathComponent("quiet.wav"))
  check(quiet.features.at(frame:48000).energy>0.5,"quiet songs get visible motion")
  check(quiet.features.referenceRMS<bass.features.referenceRMS*0.01,"normalization is per file")
  let anti=try SongLoader.load(root.appendingPathComponent("anti.wav")),mono=try SongLoader.load(root.appendingPathComponent("mono.wav"))
  check(anti.features.at(frame:48000).mid>0.5,"anti-phase stereo retains energy")
  check(abs(anti.features.dominantHz-mono.features.dominantHz)<1,"anti-phase spectrum preserved")
  check(anti.waveform(at:48000).map{abs($0)}.max()!>0.1,"anti-phase waveform remains visible")
  let silent=try SongLoader.load(root.appendingPathComponent("silence.wav"))
  check(silent.features.values.allSatisfy{$0.energy==0 && $0.travel==0 && $0.bands.allSatisfy{$0==0}},"silence has no invented beat")
  let transition=try SongLoader.load(root.appendingPathComponent("transition.wav"))
  check(transition.features.at(frame:24000).energy==0,"silent section quiet")
  check(transition.features.at(frame:72000).bass>0.5,"bass section responds")
  check(transition.features.at(frame:156000).treble>0.5,"treble section responds")
  let drums=try SongLoader.load(root.appendingPathComponent("drums.wav"))
  check(drums.features.values.contains{$0.onset>0.5},"drum transients detected")
  check(drums.features.values.map{$0.onset}.max()! - drums.features.values.map{$0.onset}.min()! > 0.2,"onset is dynamic")
  for rate in [44100,96000,192000]{let s=try SongLoader.load(root.appendingPathComponent("rate-\(rate).wav"));check(abs(s.frames-48000)<=2,"\(rate) resampling duration");check(abs(s.features.dominantHz-1000)<20,"\(rate) frequency preserved")}
  let split=try SongLoader.load(root.appendingPathComponent("stereo-split.wav"))
  let stereo=split.features.at(frame:48000)
  check(stereo.left[1]>stereo.right[1]*4,"left bass stays left in frequency lighting")
  check(stereo.right[5]>stereo.left[5]*4,"right treble stays right in frequency lighting")
  let center=mono.features.at(frame:48000)
  check(zip(center.left,center.right).allSatisfy{abs($0-$1)<0.0001},"mono lights are balanced")
  let sweep=try SongLoader.load(root.appendingPathComponent("pan-sweep.wav"))
  check(sweep.features.at(frame:24000).pan < -0.8,"left-panned section is measured")
  check(sweep.features.at(frame:216000).pan > 0.8,"right-panned section is measured")
  let steps=zip(transition.features.values,transition.features.values.dropFirst())
  check(steps.allSatisfy{abs($0.energy-$1.energy)<0.35},"attack and release avoid abrupt energy jumps")
  check(steps.allSatisfy{$1.fall >= $0.fall},"snowfall position advances continuously")
  let middle=transition.features.at(frame:72500),before=transition.features.at(frame:72499),after=transition.features.at(frame:72501)
  check(abs((middle.fall-before.fall)-(after.fall-middle.fall))<0.00001,"subframe motion interpolates smoothly")
  check(drums.features.values.contains{$0.beat>0.1},"drum onsets drive nod and snowfall")
  check(silent.features.values.allSatisfy{$0.beat==0 && $0.fall==0},"silence has no fabricated beat or falling clock")
  check(transition.features.values.allSatisfy{$0.flowEnergy.isFinite && $0.shapes.allSatisfy{$0.isFinite}},"slow geometry envelopes remain finite")
  check(steps.allSatisfy{abs($1.flowEnergy-$0.flowEnergy)<0.09},"shape response has additional inertia")
  check(steps.allSatisfy{zip($0.shapes,$1.shapes).allSatisfy{abs($1-$0)<0.10}},"frequency-driven geometry avoids abrupt jumps")
  check(silent.features.values.allSatisfy{$0.flowEnergy==0 && $0.shapes.allSatisfy{$0==0}},"silent files leave geometry envelopes at rest")
  let kicks=try SongLoader.load(root.appendingPathComponent("low-kicks.wav"))
  check(kicks.features.kickTimes.count>=8 && kicks.features.kickTimes.count<=12,"low-frequency hits produce one pulse per kick")
  for beat in 1...9{check(kicks.features.kickTimes.contains{abs($0-Float(beat)*0.5)<0.09},"kick pulse stays close to audio onset")}
  check(kicks.features.values.map{$0.thump}.max()!>0.5,"kick motion has a clear physical thump")
  check(kicks.features.values.allSatisfy{$0.kick.isFinite && $0.thump.isFinite && $0.liquidTravel.isFinite},"new accent controls remain finite")
  let steady=try SongLoader.load(root.appendingPathComponent("sustained-bass.wav"))
  check(steady.features.kickTimes.filter{$0>0.3}.isEmpty,"sustained bass does not invent repeated kicks")
  let hats=try SongLoader.load(root.appendingPathComponent("high-hats.wav"))
  check(hats.features.kickTimes.isEmpty,"high-frequency hats do not trigger low-end thumps")
  check(silent.features.kickTimes.isEmpty && silent.features.values.allSatisfy{$0.kick==0 && $0.thump==0 && $0.liquidTravel==0},"silence leaves new accents at rest")
  check(zip(kicks.features.values,kicks.features.values.dropFirst()).allSatisfy{$1.liquidTravel >= $0.liquidTravel},"liquid motion has a continuous advancing clock")
  let short=try SongLoader.load(root.appendingPathComponent("short.wav"));check(short.features.values.allSatisfy{$0.energy.isFinite},"short file finite features")
  let core=PlaybackCore();core.setSong(bass);core.configure(volume:1);core.seek(5000);core.setRunning(true)
  var out=[Float](repeating:0,count:2048)
  out.withUnsafeMutableBufferPointer{core.render($0.baseAddress!,frames:1024)}
  check(core.frame==6024,"render advances frame clock")
  check(abs(out[1800]-bass.samples[(5000+900)*2])<0.00001,"playback reads exact song samples")
  check(out[0]==0,"start gain ramp")
  core.setRunning(false);let paused=core.frame
  out.withUnsafeMutableBufferPointer{core.render($0.baseAddress!,frames:1024)}
  check(core.frame==paused && out.allSatisfy{$0==0},"pause preserves clock and outputs silence")
  core.seek(bass.frames+100);check(core.frame==bass.frames,"seek clamps end")
  core.configure(repeatSong:true);core.seek(bass.frames-100);core.setRunning(true)
  out.withUnsafeMutableBufferPointer{core.render($0.baseAddress!,frames:1024)}
  check(core.frame==924,"repeat wraps exact frame")
  check(core.audibleFrame(300,anchor:bass.frames-100)==200,"audible repeat clock")
  let overs=try SongLoader.load(root.appendingPathComponent("overs.wav"));core.configure(repeatSong:false);core.setSong(overs);core.setRunning(true)
  out.withUnsafeMutableBufferPointer{core.render($0.baseAddress!,frames:1024)}
  check(out.map{abs($0)}.max()! <= 0.891,"float overs get safe monitor headroom")
  let job=PreparationJob();job.cancel();do{_ = try SongLoader.load(root.appendingPathComponent("bass.wav"),job:job);check(false,"cancel must throw")}catch{check(error is PreparationCancelled,"cancellation is explicit")}
  for name in ["empty.wav","nan.wav","surround.wav","invalid.mp3"]{do{_ = try SongLoader.load(root.appendingPathComponent(name));check(false,"\(name) must fail")}catch{check(true,"bad input rejected")}}
  print("\(checks) core assertions passed.")
 }
}
