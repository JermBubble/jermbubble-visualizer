import AppKit
import Foundation

let destination = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = size * scale
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                                      bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                      isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        NSGraphicsContext.current!.cgContext.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)
        let tile = NSBezierPath(roundedRect: NSRect(x: 66, y: 66, width: 892, height: 892), xRadius: 200, yRadius: 200)
        let gradient = NSGradient(starting: NSColor(calibratedRed: 0.17, green: 0.20, blue: 0.30, alpha: 1),
                                  ending: NSColor(calibratedRed: 0.07, green: 0.09, blue: 0.15, alpha: 1))!
        gradient.draw(in: tile, angle: -65)
        for i in 0..<48 {
            let angle = CGFloat(i) * .pi * 2 / 48
            let length = CGFloat(35 + 70 * (0.5 + 0.5 * sin(Double(i) * 1.4)))
            let inner: CGFloat = 225
            let path = NSBezierPath()
            path.move(to: NSPoint(x: 512 + cos(angle) * inner, y: 512 + sin(angle) * inner))
            path.line(to: NSPoint(x: 512 + cos(angle) * (inner + length), y: 512 + sin(angle) * (inner + length)))
            path.lineWidth = 18; path.lineCapStyle = .round
            NSColor(calibratedRed: 0.48 + 0.3 * CGFloat(i) / 48, green: 0.8 - 0.2 * CGFloat(i) / 48, blue: 1, alpha: 1).setStroke()
            path.stroke()
        }
        let wave = NSBezierPath()
        for i in 0...100 {
            let x = CGFloat(i) * 3.2 + 352
            let y = 512 + sin(CGFloat(i) * 0.24) * 65 * sin(CGFloat(i) * .pi / 100)
            if i == 0 { wave.move(to: NSPoint(x: x, y: y)) } else { wave.line(to: NSPoint(x: x, y: y)) }
        }
        wave.lineWidth = 15; wave.lineCapStyle = .round
        NSColor.white.setStroke(); wave.stroke()
        NSGraphicsContext.restoreGraphicsState()
        let name = "icon_\(size)x\(size)\(scale == 2 ? "@2x" : "").png"
        try bitmap.representation(using: .png, properties: [:])!.write(to: destination.appendingPathComponent(name))
    }
}

// ICNS can store PNG representations directly; package every required size.
var representations = Data()
let types: [(Int, String)] = [(16, "icp4"), (32, "icp5"), (64, "icp6"), (128, "ic07"), (256, "ic08"), (512, "ic09"), (1024, "ic10")]
func lengthBytes(_ value: Int) -> Data {
    let length = UInt32(value)
    return Data([UInt8((length >> 24) & 255), UInt8((length >> 16) & 255), UInt8((length >> 8) & 255), UInt8(length & 255)])
}
for (pixels, type) in types {
    let name: String
    if pixels == 64 { name = "icon_32x32@2x.png" }
    else if pixels == 1024 { name = "icon_512x512@2x.png" }
    else { name = "icon_\(pixels)x\(pixels).png" }
    let png = try Data(contentsOf: destination.appendingPathComponent(name))
    representations.append(Data(type.utf8))
    representations.append(lengthBytes(png.count + 8))
    representations.append(png)
}
var icon = Data("icns".utf8)
icon.append(lengthBytes(representations.count + 8))
icon.append(representations)
try icon.write(to: destination.deletingLastPathComponent().appendingPathComponent("AppIcon.icns"))
