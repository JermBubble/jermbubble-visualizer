import AppKit
import MetalKit
import CoreText

struct VisualStyle {
    let title:String,subtitle:String,art:String?
    static let all:[VisualStyle]=[
        .init(title:"Signal",subtitle:"Frequency bars and floating peaks",art:nil),
        .init(title:"Ocean",subtitle:"3D rolling swells, crest foam and reflected sky",art:nil),
        .init(title:"Retro",subtitle:"HD neon towers, luminous mountains and rolling grid",art:nil),
        .init(title:"90s PC",subtitle:"Gentle head sway, reactive speakers and Matrix CRT",art:"pc-room-v2"),
        .init(title:"Solar",subtitle:"Detailed plasma sphere and frequency-driven flares",art:nil),
        .init(title:"Araw",subtitle:"Eight gold rays and an audio-filled core of light",art:nil),
        .init(title:"Prism",subtitle:"Broad translucent glass ribbons and flowing reflections",art:nil),
        .init(title:"Parol",subtitle:"Slight pendulum sway and stereo-driven light",art:"parol-sprites-v3"),
        .init(title:"Magnetic Ink",subtitle:"Chrome ribbons, tapered spires and flowing droplets",art:nil)]

}
struct VisualPose {
    var features=AudioFeatures.zero,wave=[Float](repeating:0,count:128),peaks=[Float](repeating:0,count:64)
    var seconds:Float=0,hasAudio:Float=0
    static func at(song:Song?,frame:Int64)->VisualPose {
        guard let song=song else{return VisualPose()}
        var pose=VisualPose();pose.features=song.features.at(frame:frame);pose.wave=song.waveform(at:frame);pose.seconds=Float(Double(frame)/48000);pose.hasAudio=1
        let i=min(song.features.values.count-1,max(0,Int(frame)/FeatureTimeline.hop))
        for age in 0..<16 where i-age>=0 {
            let f=song.features.values[i-age]
            for b in 0..<64 {pose.peaks[b]=max(pose.peaks[b],f.bands[b]-Float(age)*0.035)}
        }
        return pose
    }
    func uniforms(width:Float,height:Float,style:Int,intensity:Float,speed:Float)->[Float]{
        let f=features
        let header:[Float]=[width,height,f.travel*speed,seconds,f.energy,f.bass,f.mid,f.treble,f.onset,intensity,speed,Float(style),f.centroid,f.width,hasAudio,0,f.fall*speed,f.wind*speed,f.beat,f.pan,f.flowEnergy,f.flowBass,f.flowMid,f.flowTreble]
        return header+f.bands+wave+peaks+f.left+[0]+f.right+[0]+f.bandTravel.map{$0*speed}+f.shapes+[f.kick,f.thump,f.lowAccent,f.liquidTravel*speed,max(0,seconds-f.lastKickTime),f.lastKickStrength,0,0]
    }
}
final class VisualizerView:MTKView {
    var onDrop:(([URL])->Void)?
    var renderLimit=CGSize(width:1920,height:1080) {didSet{needsLayout=true}}
    override init(frame:NSRect,device:MTLDevice?){super.init(frame:frame,device:device);autoResizeDrawable=false;registerForDraggedTypes([.fileURL])}
    required init(coder:NSCoder){fatalError()}
    override func layout() {
        super.layout()
        let backing=window?.backingScaleFactor ?? 2
        let w=max(1,bounds.width*backing),h=max(1,bounds.height*backing)
        let scale=min(1,renderLimit.width/w,renderLimit.height/h)
        let size=CGSize(width:(w*scale).rounded(),height:(h*scale).rounded())
        if drawableSize != size {drawableSize=size}
    }
    override func draggingEntered(_ sender:NSDraggingInfo)->NSDragOperation{sender.draggingPasteboard.canReadObject(forClasses:[NSURL.self],options:[.urlReadingFileURLsOnly:true]) ? .copy : []}
    override func performDragOperation(_ sender:NSDraggingInfo)->Bool{
        let urls=sender.draggingPasteboard.readObjects(forClasses:[NSURL.self],options:[.urlReadingFileURLsOnly:true]) as? [URL] ?? []
        guard !urls.isEmpty else{return false};onDrop?(urls);return true
    }
}
final class SceneRenderer:NSObject,MTKViewDelegate {
    let device:MTLDevice,queue:MTLCommandQueue,pipeline:MTLRenderPipelineState
    private var textures:[String:MTLTexture]=[:],fallback:MTLTexture!,glyphs:MTLTexture!
    var lastGPUTimeMS:Double=0
    var pose:()->VisualPose = {VisualPose()},style=0,intensity:Float=1,speed:Float=1
    init(resourceRoot:URL,shaderSource:String?=nil)throws{
        guard let d=MTLCreateSystemDefaultDevice(),let q=d.makeCommandQueue() else{throw InspectionError("This app requires a Metal-capable Mac graphics device.")}
        device=d;queue=q
        let src=try shaderSource ?? String(contentsOf:resourceRoot.appendingPathComponent("Visualizer.metal"),encoding:.utf8)
        let library=try d.makeLibrary(source:src,options:nil)
        let desc=MTLRenderPipelineDescriptor();desc.vertexFunction=library.makeFunction(name:"fullScreen");desc.fragmentFunction=library.makeFunction(name:"visualize");desc.colorAttachments[0].pixelFormat = .bgra8Unorm
        pipeline=try d.makeRenderPipelineState(descriptor:desc)
        super.init()
        let loader=MTKTextureLoader(device:d)
        for key in ["pc-room-v2","pc-head-v2","pc-body-v2","parol-sprites-v3","solar-plasma-v3","prism-glass-v3"] {
            let u=resourceRoot.appendingPathComponent(key+".png")
            textures[key]=try loader.newTexture(URL:u,options:[.SRGB:false,.origin:MTKTextureLoader.Origin.topLeft])
        }
        let w=320,h=168
        let context=CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.setFillColor(CGColor(gray:1,alpha:1))
        let font=CTFontCreateWithName("Menlo-Regular" as CFString,21,nil)
        for i in 0..<96 {var ch=UniChar(i+32),g=CGGlyph();CTFontGetGlyphsForCharacters(font,&ch,&g,1);var point=CGPoint(x:(i%16)*20+3,y:h-(i/16+1)*28+5);CTFontDrawGlyphs(font,&g,&point,1,context)}
        glyphs=try loader.newTexture(cgImage:context.makeImage()!,options:[.SRGB:false,.origin:MTKTextureLoader.Origin.topLeft])
        let td=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rgba8Unorm,width:1,height:1,mipmapped:false);td.usage = .shaderRead
        fallback=d.makeTexture(descriptor:td)!;var pixel:[UInt8]=[0,0,0,255]
        pixel.withUnsafeMutableBytes{fallback.replace(region:MTLRegionMake2D(0,0,1,1),mipmapLevel:0,withBytes:$0.baseAddress!,bytesPerRow:4)}
    }
    func mtkView(_ view:MTKView,drawableSizeWillChange size:CGSize){}
    private func encode(texture:MTLTexture,pass:MTLRenderPassDescriptor,command:MTLCommandBuffer,pose:VisualPose,style:Int)throws {
        guard let enc=command.makeRenderCommandEncoder(descriptor:pass) else{throw InspectionError("Could not start the visual render pass.")}
        enc.setRenderPipelineState(pipeline)
        let values=pose.uniforms(width:Float(texture.width),height:Float(texture.height),style:style,intensity:intensity,speed:speed)
        values.withUnsafeBytes {enc.setFragmentBytes($0.baseAddress!,length:$0.count,index:0)}
        enc.setFragmentTexture(VisualStyle.all[style].art.flatMap{textures[$0]} ?? fallback,index:0)
        enc.setFragmentTexture(glyphs,index:1)
        enc.setFragmentTexture(textures["pc-head-v2"],index:2)
        enc.setFragmentTexture(textures["pc-body-v2"],index:3)
        enc.setFragmentTexture(textures["solar-plasma-v3"],index:4)
        enc.setFragmentTexture(textures["prism-glass-v3"],index:5)
        enc.drawPrimitives(type:.triangle,vertexStart:0,vertexCount:3);enc.endEncoding()
    }
    func draw(in view:MTKView){
        guard let drawable=view.currentDrawable,let pass=view.currentRenderPassDescriptor,let command=queue.makeCommandBuffer() else{return}
        do {try encode(texture:drawable.texture,pass:pass,command:command,pose:pose(),style:style);command.present(drawable);command.commit()}catch{}
    }
    func pixels(pose:VisualPose,style:Int,width:Int=960,height:Int=540)throws->[UInt8]{
        let td=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.bgra8Unorm,width:width,height:height,mipmapped:false);td.usage=[.renderTarget,.shaderRead];td.storageMode = .private
        guard let texture=device.makeTexture(descriptor:td),let command=queue.makeCommandBuffer() else{throw InspectionError("Could not allocate an offscreen render target.")}
        let pass=MTLRenderPassDescriptor();pass.colorAttachments[0].texture=texture;pass.colorAttachments[0].loadAction = .clear;pass.colorAttachments[0].storeAction = .store
        try encode(texture:texture,pass:pass,command:command,pose:pose,style:style)
        let row=((width*4+255)/256)*256
        guard let buffer=device.makeBuffer(length:row*height,options:.storageModeShared),let blit=command.makeBlitCommandEncoder() else{throw InspectionError("Could not read back a rendered frame.")}
        blit.copy(from:texture,sourceSlice:0,sourceLevel:0,sourceOrigin:MTLOrigin(x:0,y:0,z:0),sourceSize:MTLSize(width:width,height:height,depth:1),to:buffer,destinationOffset:0,destinationBytesPerRow:row,destinationBytesPerImage:row*height)
        blit.endEncoding();command.commit();command.waitUntilCompleted()
        if let error=command.error{throw error}
        lastGPUTimeMS=max(0,(command.gpuEndTime-command.gpuStartTime)*1000)
        var data=[UInt8](repeating:0,count:width*height*4)
        data.withUnsafeMutableBytes{dest in for y in 0..<height {dest.baseAddress!.advanced(by:y*width*4).copyMemory(from:buffer.contents().advanced(by:y*row),byteCount:width*4)}}
        return data
    }
    func savePNG(_ url:URL,pose:VisualPose,style:Int,width:Int=1920,height:Int=1080)throws {
        let pixels=try self.pixels(pose:pose,style:style,width:width,height:height)
        // Metal target is BGRA; convert to RGBA for a portable PNG.
        var rgba=pixels;for i in stride(from:0,to:rgba.count,by:4){rgba[i]=pixels[i+2];rgba[i+2]=pixels[i]}
        let data=Data(rgba) as CFData;let provider=CGDataProvider(data:data)!
        let image=CGImage(width:width,height:height,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:width*4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGBitmapInfo(rawValue:CGImageAlphaInfo.last.rawValue),provider:provider,decode:nil,shouldInterpolate:false,intent:.defaultIntent)!
        let rep=NSBitmapImageRep(cgImage:image);guard let png=rep.representation(using:.png,properties:[:])else{throw InspectionError("Could not export this frame.")};try png.write(to:url)
    }
}
