import AppKit
import MetalKit
import UniformTypeIdentifiers

private let canvasColor=NSColor(calibratedRed:0.055,green:0.065,blue:0.09,alpha:1)
private let accent=NSColor(calibratedRed:0.76,green:0.65,blue:1,alpha:1)
private let muted=NSColor(calibratedRed:0.66,green:0.70,blue:0.78,alpha:1)
private func label(_ title:String,size:CGFloat=14,weight:NSFont.Weight = .regular,color:NSColor = .labelColor)->NSTextField{
    let v=NSTextField(labelWithString:title);v.font = .systemFont(ofSize:size,weight:weight);v.textColor=color
    v.setContentCompressionResistancePriority(.defaultLow,for:.horizontal);return v
}
private func stack(_ views:[NSView],vertical:Bool=false,space:CGFloat=12)->NSStackView{
    let s=NSStackView(views:views);s.orientation=vertical ? .vertical : .horizontal;s.alignment=vertical ? .leading : .centerY;s.spacing=space;return s
}
private func button(_ title:String,_ target:AnyObject,_ action:Selector)->NSButton{
    let b=NSButton(title:title,target:target,action:action);b.bezelStyle = .rounded;b.controlSize = .large;return b
}
private func clock(_ seconds:Double)->String{let n=Int(max(0,seconds));return String(format:"%d:%02d",n/60,n%60)}
final class AppDelegate:NSObject,NSApplicationDelegate {
    var window:NSWindow!,visual:VisualizerView!,renderer:SceneRenderer!
    let player=SongPlayer(),worker=DispatchQueue(label:"local.jermbubblevisualizer.prepare",qos:.userInitiated)
    var song:Song?,job:PreparationJob?,generation=0,styleButtons:[NSButton]=[],timer:Timer?,keyboard:Any?
    var playButton:NSButton!,pauseButton:NSButton!,stopButton:NSButton!,snapshot:NSButton!,cancel:NSButton!,modeCaption:NSTextField!
    let status=label("Drop a local audio file into the canvas, or try the demo.",size:13,color:muted)
    let title=label("No song loaded",size:15,weight:.semibold),details=label("WAV · MP3 · M4A · AIFF · FLAC · AAC · CAF",size:12,color:muted)
    let position=label("0:00 / 0:00",size:13,color:muted)
    let seek=NSSlider(value:0,minValue:0,maxValue:1,target:nil,action:nil)
    let volume=NSSlider(value:0.5,minValue:0,maxValue:1,target:nil,action:nil)
    let intensity=NSSlider(value:1,minValue:0.25,maxValue:2,target:nil,action:nil)
    let speed=NSSlider(value:1,minValue:0.25,maxValue:2,target:nil,action:nil)
    let repeatButton=NSButton(checkboxWithTitle:"Repeat",target:nil,action:nil)
    let progress=NSProgressIndicator()
    var testing=false
    func applicationDidFinishLaunching(_ notification:Notification){
        NSApp.setActivationPolicy(.regular);NSApp.appearance=NSAppearance(named:.darkAqua)
        let menu=NSMenu(),item=NSMenuItem(),sub=NSMenu();sub.addItem(withTitle:"About JermBubble Visualizer",action:#selector(NSApplication.orderFrontStandardAboutPanel(_:)),keyEquivalent:"");sub.addItem(.separator());sub.addItem(withTitle:"Quit JermBubble Visualizer",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q");item.submenu=sub;menu.addItem(item);NSApp.mainMenu=menu
        do{renderer=try SceneRenderer(resourceRoot:Bundle.main.resourceURL!)}catch{
            let alert=NSAlert();alert.messageText="Couldn’t start the visualizer";alert.informativeText=error.localizedDescription;alert.runModal();NSApp.terminate(nil);return
        }
        window=NSWindow(contentRect:NSRect(x:0,y:0,width:1240,height:780),styleMask:[.titled,.closable,.miniaturizable,.resizable],backing:.buffered,defer:false)
        window.title="JermBubble Visualizer";window.minSize=NSSize(width:980,height:720);window.backgroundColor=canvasColor;window.isReleasedWhenClosed=false
        let root=NSView();window.contentView=root
        let heading=stack([label("JermBubble Visualizer",size:27,weight:.bold),label("Built by JermBubble",size:13,weight:.medium,color:accent)],vertical:true,space:3)
        let spacer=NSView();spacer.setContentHuggingPriority(.defaultLow,for:.horizontal)
        let header=stack([heading,spacer,button("Open audio…",self,#selector(choose)),button("Try demo",self,#selector(demo)),button("Full screen",self,#selector(fullScreen))])
        var nav:[NSView]=[label("VISUAL STYLES",size:11,weight:.bold,color:muted)]
        for (index,style) in VisualStyle.all.enumerated(){
            let b=NSButton(title:String(format:"%02d  %@",index+1,style.title),target:self,action:#selector(changeStyle(_:)))
            b.tag=index;b.isBordered=false;b.alignment = .left;b.font = .systemFont(ofSize:14,weight:.medium);b.wantsLayer=true;b.layer?.cornerRadius=9
            b.heightAnchor.constraint(equalToConstant:38).isActive=true;b.widthAnchor.constraint(equalToConstant:165).isActive=true
            b.setAccessibilityLabel("Style \(index+1): \(style.title)");styleButtons.append(b);nav.append(b)
        }
        let navSpacer=NSView();navSpacer.heightAnchor.constraint(greaterThanOrEqualToConstant:0).isActive=true;nav.append(navSpacer)
        let sidebar=stack(nav,vertical:true,space:6);sidebar.widthAnchor.constraint(equalToConstant:165).isActive=true
        visual=VisualizerView(frame:.zero,device:renderer.device);visual.colorPixelFormat = .bgra8Unorm;visual.framebufferOnly=false;visual.clearColor=MTLClearColor(red:0.015,green:0.02,blue:0.04,alpha:1)
        visual.delegate=renderer;visual.isPaused=true;visual.enableSetNeedsDisplay=true;visual.preferredFramesPerSecond=60
        visual.wantsLayer=true;visual.layer?.cornerRadius=14;visual.layer?.masksToBounds=true
        visual.onDrop={ [weak self] urls in if urls.count==1{self?.load(urls[0])}else{self?.message("Drop one song at a time.",error:true)} }
        renderer.pose={ [weak self] in guard let self=self else{return VisualPose()};return VisualPose.at(song:self.song,frame:self.player.currentFrame) }
        modeCaption=label("",size:13,color:muted)
        let scene=stack([visual,modeCaption],vertical:true,space:8)
        visual.widthAnchor.constraint(equalTo:scene.widthAnchor).isActive=true;modeCaption.widthAnchor.constraint(equalTo:scene.widthAnchor).isActive=true
        let body=stack([sidebar,scene],space:18);body.alignment = .top
        scene.widthAnchor.constraint(equalTo:body.widthAnchor,constant:-183).isActive=true
        sidebar.heightAnchor.constraint(equalTo:body.heightAnchor).isActive=true;scene.heightAnchor.constraint(equalTo:body.heightAnchor).isActive=true
        playButton=button("▶ Play",self,#selector(play));pauseButton=button("Ⅱ Pause",self,#selector(pause));stopButton=button("■ Stop",self,#selector(stop))
        repeatButton.target=self;repeatButton.action=#selector(changeRepeat)
        let fileHeading=stack([title,details],vertical:true,space:3)
        let transport=stack([playButton,pauseButton,stopButton,repeatButton,fileHeading,position],space:14)
        seek.target=self;seek.action=#selector(changeSeek);seek.isContinuous=false
        volume.widthAnchor.constraint(equalToConstant:130).isActive=true;volume.target=self;volume.action=#selector(changeVolume)
        intensity.widthAnchor.constraint(equalToConstant:130).isActive=true;intensity.target=self;intensity.action=#selector(changeIntensity)
        speed.widthAnchor.constraint(equalToConstant:130).isActive=true;speed.target=self;speed.action=#selector(changeSpeed)
        snapshot=button("Save frame…",self,#selector(saveFrame));cancel=button("Cancel",self,#selector(cancelLoad))
        let settings=stack([label("Volume",size:12,color:muted),volume,label("Intensity",size:12,color:muted),intensity,label("Motion",size:12,color:muted),speed,snapshot],space:12)
        progress.isIndeterminate=false;progress.minValue=0;progress.maxValue=1;progress.style = .bar
        progress.heightAnchor.constraint(equalToConstant:5).isActive=true
        let footer=stack([status,cancel],space:12)
        let content=stack([header,body,transport,seek,settings,progress,footer],vertical:true,space:12)
        content.translatesAutoresizingMaskIntoConstraints=false;root.addSubview(content)
        NSLayoutConstraint.activate([content.leadingAnchor.constraint(equalTo:root.leadingAnchor,constant:20),content.trailingAnchor.constraint(equalTo:root.trailingAnchor,constant:-20),content.topAnchor.constraint(equalTo:root.topAnchor,constant:18),content.bottomAnchor.constraint(equalTo:root.bottomAnchor,constant:-16)])
        for v in [header,body,transport,seek,settings,progress,footer]{v.widthAnchor.constraint(equalTo:content.widthAnchor).isActive=true}
        body.heightAnchor.constraint(greaterThanOrEqualToConstant:300).isActive=true
        keyboard=NSEvent.addLocalMonitorForEvents(matching:.keyDown){ [weak self] event in
            guard let self=self,NSApp.keyWindow===self.window,!(self.window.firstResponder is NSTextView),event.modifierFlags.intersection([.command,.control,.option]).isEmpty else{return event}
            if event.charactersIgnoringModifiers==" "{self.player.isPlaying ? self.pause():self.play();return nil}
            if event.keyCode==123 || event.keyCode==124 {let delta=event.keyCode==123 ? -1:1;self.selectStyle((self.renderer.style+VisualStyle.all.count+delta)%VisualStyle.all.count);return nil}
            return event
        }
        selectStyle(0);updateControls();timer=Timer.scheduledTimer(withTimeInterval:0.1,repeats:true){[weak self]_ in self?.tick()}
        window.center();window.makeKeyAndOrderFront(nil);NSApp.activate(ignoringOtherApps:true)
        if Bundle.main.url(forResource:"UI-Validation",withExtension:"flag") != nil{testing=true;demo()}
    }
    func message(_ text:String,error:Bool=false){status.stringValue=text;status.textColor=error ? .systemOrange:muted}
    func updateControls(){let ready=song != nil;playButton.isEnabled=ready && !player.isPlaying;pauseButton.isEnabled=player.isPlaying;stopButton.isEnabled=ready;seek.isEnabled=ready;repeatButton.isEnabled=ready;cancel.isHidden=job==nil;snapshot.isEnabled=true}
    func load(_ url:URL){
        generation+=1;let ticket=generation;job?.cancel();let task=PreparationJob();job=task;player.setSong(nil);song=nil;visual.isPaused=true;visual.needsDisplay=true
        title.stringValue=url.lastPathComponent;details.stringValue="Preparing audio and analyzing this song’s frequencies…";progress.doubleValue=0;updateControls();message("Preparing locally. Your audio stays on this Mac.")
        worker.async{[weak self] in
            let result=Result{try SongLoader.load(url,job:task){fraction in DispatchQueue.main.async{[weak self]in if self?.generation==ticket{self?.progress.doubleValue=fraction}}}}
            DispatchQueue.main.async{[weak self]in
                guard let self=self,self.generation==ticket else{return};self.job=nil
                switch result{
                case .success(let s):
                    self.song=s;self.player.setSong(s);self.seek.maxValue=s.duration;self.seek.doubleValue=0
                    self.details.stringValue=String(format:"%@ · %g kHz · %@",clock(s.duration),s.sourceRate/1000,s.sourceChannels==1 ? "Mono":"Stereo")
                    self.message("Ready. All 9 styles respond to this song. Space: play/pause · ←/→: switch styles.")
                    self.progress.doubleValue=1;self.visual.needsDisplay=true
                    if self.testing{self.runUIValidation()}
                case .failure(let error):
                    self.title.stringValue="No song loaded";self.details.stringValue="Choose a local audio file."
                    self.message(error is PreparationCancelled ? "Preparation cancelled.":error.localizedDescription,error:!(error is PreparationCancelled))
                }
                self.updateControls();self.tick()
            }
        }
    }
    func tick(){
        if player.isPlaying && !player.core.repeats && player.currentFrame>=player.core.frames{pause()}
        let seconds=Double(player.currentFrame)/48000
        if NSEvent.pressedMouseButtons==0{seek.doubleValue=seconds}
        position.stringValue="\(clock(seconds)) / \(clock(song?.duration ?? 0))";updateControls()
    }
    func selectStyle(_ index:Int){
        renderer.style=index
        visual.renderLimit=index==1 ? CGSize(width:1440,height:810):([6,8].contains(index) ? CGSize(width:1600,height:900):CGSize(width:1920,height:1080))
        for (i,b) in styleButtons.enumerated(){b.layer?.backgroundColor=(i==index ? accent:NSColor.clear).cgColor;b.contentTintColor=i==index ? NSColor(calibratedWhite:0.10,alpha:1):NSColor.labelColor}
        let s=VisualStyle.all[index];modeCaption.stringValue="\(s.title) · \(s.subtitle)";visual.needsDisplay=true
    }
    @objc func changeStyle(_ sender:NSButton){selectStyle(sender.tag)}
    @objc func choose(){let panel=NSOpenPanel();panel.allowedContentTypes=[.audio];panel.allowsMultipleSelection=false;panel.canChooseDirectories=false;panel.beginSheetModal(for:window){[weak self]result in if result == .OK,let u=panel.url{self?.load(u)}}}
    @objc func demo(){guard let u=Bundle.main.url(forResource:"demo",withExtension:"wav")else{return};load(u)}
    @objc func play(){do{try player.play();visual.isPaused = !player.isPlaying;updateControls()}catch{message(error.localizedDescription,error:true)}}
    @objc func pause(){player.pause();visual.isPaused=true;visual.needsDisplay=true;tick()}
    @objc func stop(){player.stop();visual.isPaused=true;visual.needsDisplay=true;tick()}
    @objc func changeSeek(){do{try player.seek(Int64(seek.doubleValue*48000));visual.isPaused = !player.isPlaying;visual.needsDisplay=true;tick()}catch{message(error.localizedDescription,error:true)}}
    @objc func changeVolume(){player.core.configure(volume:Float(volume.doubleValue))}
    @objc func changeRepeat(){player.core.configure(repeatSong:repeatButton.state == .on)}
    @objc func changeIntensity(){renderer.intensity=Float(intensity.doubleValue);visual.needsDisplay=true}
    @objc func changeSpeed(){renderer.speed=Float(speed.doubleValue);visual.needsDisplay=true}
    @objc func cancelLoad(){job?.cancel()}
    @objc func fullScreen(){window.toggleFullScreen(nil)}
    @objc func saveFrame(){
        let pose=renderer.pose(),style=renderer.style;let panel=NSSavePanel();panel.allowedContentTypes=[.png];panel.nameFieldStringValue="JermBubble-\(VisualStyle.all[style].title.replacingOccurrences(of:" ",with:"-")).png"
        panel.beginSheetModal(for:window){[weak self]result in guard let self=self,result == .OK,let u=panel.url else{return};do{try self.renderer.savePNG(u,pose:pose,style:style);self.message("Frame saved.")}catch{self.message(error.localizedDescription,error:true)}}
    }
    func runUIValidation(){
        guard let song=song else{return};testing=false
        worker.async{[weak self]in guard let self=self else{return};do{
            let flag=Bundle.main.url(forResource:"UI-Validation",withExtension:"flag")!
            let config=(try? JSONSerialization.jsonObject(with:Data(contentsOf:flag))) as? [String:String] ?? [:]
            let testSong=try config["inputA"].map{try SongLoader.load(URL(fileURLWithPath:$0))} ?? song
            let other=try config["inputB"].map{try SongLoader.load(URL(fileURLWithPath:$0))}
            let out=config["outputDirectory"].map{URL(fileURLWithPath:$0)} ?? SessionCache.root.appendingPathComponent("validation")
            let baseline=try config["baselineShader"].map{try SceneRenderer(resourceRoot:Bundle.main.resourceURL!,shaderSource:String(contentsOfFile:$0,encoding:.utf8))}
            var result=try Diagnostics.validate(renderer:self.renderer,song:testSong,out:out,other:other,baseline:baseline)
            if let directory=config["formatDirectory"] {
                var formats:[[String:Any]]=[]
                for ext in ["wav","mp3","m4a","aiff","flac","aac","caf"] {
                    let path=URL(fileURLWithPath:directory).appendingPathComponent(ext == "wav" ? "bass.wav":"converted."+ext)
                    do {let decoded=try SongLoader.load(path);formats.append(["format":ext,"passed":abs(decoded.duration-5)<0.12 && abs(decoded.features.dominantHz-93.75)<15,"duration":decoded.duration,"dominant_hz":decoded.features.dominantHz])}
                    catch {formats.append(["format":ext,"passed":false,"error":error.localizedDescription])}
                }
                result["formats"]=formats
                result["passed"]=(result["passed"] as? Bool ?? false) && formats.allSatisfy{($0["passed"] as? Bool)==true}
            }
            var extra:Song?,previewTime:Double=0
            if let path=config["additionalAudio"] {
                let additional=try SongLoader.load(URL(fileURLWithPath:path));extra=additional
                let privateOut=config["privateOutputDirectory"].map{URL(fileURLWithPath:$0)} ?? out.appendingPathComponent("additional-local")
                let report=try Diagnostics.validateAdditional(renderer:self.renderer,song:additional,out:privateOut)
                previewTime=report["preview_seconds"] as? Double ?? 0
                try JSONSerialization.data(withJSONObject:report,options:[.prettyPrinted,.sortedKeys]).write(to:privateOut.appendingPathComponent("additional-validation.json"))
                result["additional_audio_passed"]=report["passed"]
                result["passed"]=(result["passed"] as? Bool ?? false) && (report["passed"] as? Bool ?? false)
            }
            let previewSong=extra,previewSeconds=previewTime
            let data=try JSONSerialization.data(withJSONObject:result,options:[.prettyPrinted,.sortedKeys]);try data.write(to:out.appendingPathComponent("UI-Validation.json"))
            DispatchQueue.main.async{
                if let previewSong=previewSong {
                    self.song=previewSong;self.player.setSong(previewSong);self.seek.maxValue=previewSong.duration
                    self.title.stringValue=previewSong.url.lastPathComponent
                    self.details.stringValue=String(format:"%@ · %g kHz · %@",clock(previewSong.duration),previewSong.sourceRate/1000,previewSong.sourceChannels==1 ? "Mono":"Stereo")
                    try? self.player.seek(Int64(previewSeconds*48000));self.selectStyle(5);self.tick()
                }
                self.message("Local validation completed. Press Play to preview the updated scenes.");self.visual.needsDisplay=true
            }
        }catch{DispatchQueue.main.async{self.message(error.localizedDescription,error:true)}}}
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool{true}
    func applicationWillTerminate(_ notification:Notification){job?.cancel();timer?.invalidate();player.stop();player.setSong(nil);song=nil;if let keyboard=keyboard{NSEvent.removeMonitor(keyboard)};SessionCache.cleanup()}
}
@main struct VisualizerApp {
    static func main(){if Diagnostics.run(){return};let app=NSApplication.shared,delegate=AppDelegate();app.delegate=delegate;withExtendedLifetime(delegate){app.run()}}
}
