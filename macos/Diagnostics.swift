import Foundation
import MetalKit

enum Diagnostics {
    static func validate(renderer:SceneRenderer,song:Song,out:URL,other:Song?=nil,baseline:SceneRenderer?=nil)throws->[String:Any]{
        try FileManager.default.createDirectory(at:out,withIntermediateDirectories:true)
        let f1=min(song.frames-1,Int64(48000*0.8)),f2=min(song.frames-1,Int64(48000*2.7))
        let pose1=VisualPose.at(song:song,frame:f1),pose2=VisualPose.at(song:song,frame:f2)
        var rows:[[String:Any]]=[]
        func difference(_ a:[UInt8],_ b:[UInt8])->Double {
            var total:Double=0
            for i in stride(from:0,to:a.count,by:4){total+=Double(abs(Int(a[i])-Int(b[i]))+abs(Int(a[i+1])-Int(b[i+1]))+abs(Int(a[i+2])-Int(b[i+2])))}
            return total/Double(a.count/4*3)
        }
        for (index,style) in VisualStyle.all.enumerated(){
            let a=try renderer.pixels(pose:pose1,style:index,width:640,height:360)
            let b=try renderer.pixels(pose:pose2,style:index,width:640,height:360)
            let unchanged=try renderer.pixels(pose:pose1,style:index,width:640,height:360)
            let temporal=difference(a,b),deterministic=a==unchanged
            var row:[String:Any]=["style":style.title,"time_difference":temporal,"pause_seek_deterministic":deterministic,"nonblank":a.enumerated().contains{$0.offset%4 != 3 && $0.element>25}]
            if let other=other {
                // Hold time, phase, and RMS constant to test frequency-driven changes.
                var contrasting=VisualPose.at(song:other,frame:min(other.frames-1,f1))
                contrasting.features.travel=pose1.features.travel;contrasting.features.energy=pose1.features.energy
                contrasting.seconds=pose1.seconds
                let c=try renderer.pixels(pose:contrasting,style:index,width:640,height:360)
                row["frequency_difference"]=difference(a,c)
            }
            let nextPose=VisualPose.at(song:song,frame:min(song.frames-1,f1+800))
            let nextPixels=try renderer.pixels(pose:nextPose,style:index,width:640,height:360)
            row["one_frame_difference"]=difference(a,nextPixels)
            row["gpu_ms"]=renderer.lastGPUTimeMS
            try renderer.savePNG(out.appendingPathComponent(String(format:"%02d-",index+1)+style.title.replacingOccurrences(of:" ",with:"-")+".png"),pose:pose2,style:index,width:1920,height:1080)
            row["hd_gpu_ms"]=renderer.lastGPUTimeMS
            rows.append(row)
        }
        // Confirm actual stereo-driven light routing at fixed positions and time.
        var leftPose=pose1,rightPose=pose1
        leftPose.features.left=Array(repeating:1,count:7);leftPose.features.right=Array(repeating:0,count:7)
        rightPose.features.left=Array(repeating:0,count:7);rightPose.features.right=Array(repeating:1,count:7)
        let leftImage=try renderer.pixels(pose:leftPose,style:7,width:640,height:360)
        let rightImage=try renderer.pixels(pose:rightPose,style:7,width:640,height:360)
        func mean(_ pixels:[UInt8],_ lo:Int,_ hi:Int)->Double {
            var sum:Double=0,count=0
            for y in 45..<300 {for x in lo..<hi {let i=(y*640+x)*4;sum+=Double(pixels[i])+Double(pixels[i+1])+Double(pixels[i+2]);count+=3}}
            return sum/Double(count)
        }
        let leftGain=mean(leftImage,40,250)-mean(rightImage,40,250)
        let rightGain=mean(rightImage,400,620)-mean(leftImage,400,620)
        let stereoPassed=leftGain>2 && rightGain>2
        let smoothPassed=rows.filter{["Prism","Magnetic Ink"].contains($0["style"] as? String ?? "")}.allSatisfy{($0["one_frame_difference"] as? Double ?? 100)<4}
        try renderer.savePNG(out.appendingPathComponent("Parol-hard-left.png"),pose:leftPose,style:7,width:1920,height:1080)
        try renderer.savePNG(out.appendingPathComponent("Parol-hard-right.png"),pose:rightPose,style:7,width:1920,height:1080)
        func regionDifference(_ a:[UInt8],_ b:[UInt8],x:Range<Int>,y:Range<Int>)->Double {
            var sum:Double=0,count=0
            for row in y {for col in x {let i=(row*640+col)*4;for ch in 0..<3{sum+=Double(abs(Int(a[i+ch])-Int(b[i+ch])));count+=1}}}
            return sum/Double(count)
        }
        var impulse=pose1;impulse.features.beat=1
        let headBase=try renderer.pixels(pose:pose1,style:3,width:640,height:360)
        let headImpulse=try renderer.pixels(pose:impulse,style:3,width:640,height:360)
        let headBeatDifference=regionDifference(headBase,headImpulse,x:70..<245,y:40..<160)
        var lightRows:[[String:Any]]=[]
        for style in [4,5] {
            var dim=pose1,bright=pose1
            dim.features.bands=Array(repeating:0,count:64);bright.features.bands=Array(repeating:1,count:64)
            let d=try renderer.pixels(pose:dim,style:style,width:640,height:360)
            let b=try renderer.pixels(pose:bright,style:style,width:640,height:360)
            lightRows.append(["style":VisualStyle.all[style].title,"frequency_light_difference":difference(d,b)])
        }
        let refinementsPassed=headBeatDifference<0.01 && lightRows.allSatisfy{($0["frequency_light_difference"] as? Double ?? 0)>0.05}
        var instrumentsOff=pose1,instrumentsOn=pose1
        for bin in 20...51 {instrumentsOff.features.bands[bin]=0;instrumentsOn.features.bands[bin]=1}
        let strandsOff=try renderer.pixels(pose:instrumentsOff,style:8,width:640,height:360)
        let strandsOn=try renderer.pixels(pose:instrumentsOn,style:8,width:640,height:360)
        let instrumentDifference=difference(strandsOff,strandsOn)
        var protected:[[String:Any]]=[]
        if let baseline=baseline {
            for style in [0,2,3,4,5] {
                var exact=true
                for pose in [pose1,pose2] {
                    let a=try renderer.pixels(pose:pose,style:style,width:640,height:360)
                    let b=try baseline.pixels(pose:pose,style:style,width:640,height:360)
                    exact = exact && a==b
                }
                protected.append(["style":VisualStyle.all[style].title,"pixel_identical_reference":exact])
            }
        }
        var accentRows:[[String:Any]]=[]
        for style in [1,5,6] {
            var rest=pose1,hit=pose1
            rest.features.kick=0;rest.features.thump=0;rest.features.lowAccent=0;rest.features.lastKickTime = -10000
            hit.features.kick=1;hit.features.thump=1;hit.features.lowAccent=1;hit.features.lastKickTime=hit.seconds-0.15;hit.features.lastKickStrength=1
            let a=try renderer.pixels(pose:rest,style:style,width:640,height:360)
            let b=try renderer.pixels(pose:hit,style:style,width:640,height:360)
            let delta=difference(a,b)
            accentRows.append(["style":VisualStyle.all[style].title,"low_hit_difference":delta,"passed":delta>0.10])
        }
        var parolRatio:Double=1
        if let baseline=baseline {
            let a=try baseline.pixels(pose:pose1,style:7,width:640,height:360)
            let b=try renderer.pixels(pose:pose1,style:7,width:640,height:360)
            parolRatio=mean(b,0,640)/max(0.001,mean(a,0,640))
        }
        let scopedPassed=instrumentDifference>0.02 && VisualStyle.all.count==9 && protected.allSatisfy{($0["pixel_identical_reference"] as? Bool)==true} && accentRows.allSatisfy{($0["passed"] as? Bool)==true} && (baseline==nil || (parolRatio<0.98 && parolRatio>0.70))
        let passed=scopedPassed && refinementsPassed && stereoPassed && smoothPassed && rows.allSatisfy{($0["pause_seek_deterministic"] as? Bool)==true && ($0["nonblank"] as? Bool)==true && ($0["time_difference"] as? Double ?? 0)>0.02 && (other==nil || ($0["frequency_difference"] as? Double ?? 0)>0.002)}
        return ["passed":passed,"scoped_changes_passed":scopedPassed,"protected_scenes":protected,"low_frequency_accents":accentRows,"parol_brightness_ratio_reference":parolRatio,"refinements_passed":refinementsPassed,"head_beat_impulse_difference":headBeatDifference,"frequency_lights":lightRows,"instrument_strand_difference":instrumentDifference,"stereo_lighting_passed":stereoPassed,"left_light_gain":leftGain,"right_light_gain":rightGain,"smooth_frame_passed":smoothPassed,"styles":rows,"frames":song.frames,"duration":song.duration,"feature_frames":song.features.values.count]
    }
    // An additional user-selected local file, never copied into the app or release.
    static func validateAdditional(renderer:SceneRenderer,song:Song,out:URL)throws->[String:Any]{
        try FileManager.default.createDirectory(at:out,withIntermediateDirectories:true)
        let values=song.features.values
        let strongest=values.indices.max{values[$0].thump<values[$1].thump} ?? 0
        let frame=min(song.frames-1,Int64(strongest*FeatureTimeline.hop))
        let pose=VisualPose.at(song:song,frame:frame)
        let second=VisualPose.at(song:song,frame:min(song.frames-1,frame+48000))
        var rows:[[String:Any]]=[]
        for style in [1,6,7,8] {
            let a=try renderer.pixels(pose:pose,style:style,width:640,height:360)
            let b=try renderer.pixels(pose:second,style:style,width:640,height:360)
            let again=try renderer.pixels(pose:pose,style:style,width:640,height:360)
            var delta:Double=0
            for i in stride(from:0,to:a.count,by:4){for ch in 0..<3{delta+=Double(abs(Int(a[i+ch])-Int(b[i+ch])))}}
            delta/=Double(a.count/4*3)
            try renderer.savePNG(out.appendingPathComponent(VisualStyle.all[style].title+".png"),pose:pose,style:style)
            rows.append(["style":VisualStyle.all[style].title,"passage_difference":delta,"deterministic":a==again,"passed":a==again && delta>0.01])
        }
        let finite=values.allSatisfy{$0.kick.isFinite && $0.thump.isFinite && $0.liquidTravel.isFinite}
        return ["passed":finite && !song.features.kickTimes.isEmpty && rows.allSatisfy{($0["passed"] as? Bool)==true},"duration":song.duration,"frames":song.frames,"low_hit_count":song.features.kickTimes.count,"maximum_thump":values.map{$0.thump}.max() ?? 0,"maximum_kick":values.map{$0.kick}.max() ?? 0,"finite_accents":finite,"preview_seconds":Double(frame)/48000,"styles":rows]
    }

    static func run()->Bool{
        let args=CommandLine.arguments
        guard args.count>1,args[1].hasPrefix("--")else{return false}
        defer{SessionCache.cleanup()}
        do{
            if args[1]=="--analyze",args.count==3 {
                let song=try SongLoader.load(URL(fileURLWithPath:args[2]))
                let times=[0.0,0.1,0.8,1.5,2.7,min(5,song.duration*0.8)]
                let features=times.map{time->[String:Any] in let f=song.features.at(frame:Int64(time*48000));return ["seconds":time,"energy":f.energy,"bass":f.bass,"mid":f.mid,"treble":f.treble,"onset":f.onset,"centroid":f.centroid,"travel":f.travel,"bands":f.bands,"left":f.left,"right":f.right,"pan":f.pan,"beat":f.beat,"fall":f.fall]}
                try printJSON(["frames":song.frames,"duration":song.duration,"source_rate":song.sourceRate,"source_channels":song.sourceChannels,"peak":song.peak,"dominant_hz":song.features.dominantHz,"reference_rms":song.features.referenceRMS,"features":features])
            }else if args[1]=="--validate-renders",args.count==5 {
                let song=try SongLoader.load(URL(fileURLWithPath:args[2])),other=try SongLoader.load(URL(fileURLWithPath:args[3]))
                let renderer=try SceneRenderer(resourceRoot:Bundle.main.resourceURL!)
                let report=try validate(renderer:renderer,song:song,out:URL(fileURLWithPath:args[4]),other:other)
                try printJSON(report);if !(report["passed"] as! Bool){exit(1)}
            }else if args[1]=="--render-audio",args.count==4 {
                let song=try SongLoader.load(URL(fileURLWithPath:args[2])),core=PlaybackCore();core.setSong(song);core.configure(volume:1);core.setRunning(true)
                let url=URL(fileURLWithPath:args[3]);FileManager.default.createFile(atPath:url.path,contents:nil);let file=try FileHandle(forWritingTo:url);defer{try? file.close()}
                var scratch=[Float](repeating:0,count:8192)
                while core.frame<song.frames {
                    let n=Int(min(4096,song.frames-core.frame));scratch.withUnsafeMutableBufferPointer{core.render($0.baseAddress!,frames:n)}
                    try scratch.withUnsafeBufferPointer{try file.write(contentsOf:Data(bytes:$0.baseAddress!,count:n*8))}
                }
                try printJSON(["frames":song.frames,"monitor_gain":song.monitorGain])
            }else{throw InspectionError("Diagnostic usage: --analyze file; --validate-renders fileA fileB outputFolder; --render-audio file output.f32")}
        }catch{
            let value=["error":error.localizedDescription];try? printJSON(value);exit(1)
        }
        return true
    }
    static func printJSON(_ object:Any)throws{let data=try JSONSerialization.data(withJSONObject:object,options:[.prettyPrinted,.sortedKeys]);print(String(decoding:data,as:UTF8.self))}
}
