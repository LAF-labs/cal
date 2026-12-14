// swiftc -O montage.swift -o .montage ; .montage out.png <height> <cols> img1 img2 …
// Grid of screenshots scaled to <height> px, file name under each. For reviewing many shots at once.
import AppKit
let a = CommandLine.arguments
let out = a[1], h = CGFloat(Double(a[2])!), cols = Int(a[3])!
let files = Array(a.dropFirst(4))
let imgs = files.map { NSImage(contentsOfFile: $0) }
let wMax = imgs.compactMap { $0 }.map { $0.size.width / $0.size.height * h }.max() ?? h / 2
let cellW = wMax + 12, cellH = h + 26
let rows = (files.count + cols - 1) / cols
let W = Int(cellW * CGFloat(cols)), H = Int(cellH * CGFloat(rows))
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: W, pixelsHigh: H, bitsPerSample: 8, samplesPerPixel: 4,
                           hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
NSColor(white: 0.5, alpha: 1).setFill(); NSRect(x: 0, y: 0, width: W, height: H).fill()
for (i, f) in files.enumerated() {
    let c = i % cols, r = i / cols
    let x = CGFloat(c) * cellW + 6, y = CGFloat(H) - CGFloat(r + 1) * cellH
    if let im = imgs[i] {
        let w = im.size.width / im.size.height * h
        im.draw(in: NSRect(x: x, y: y + 24, width: w, height: h))
    }
    let name = (f as NSString).lastPathComponent.replacingOccurrences(of: ".png", with: "")
    let label = ((f as NSString).deletingLastPathComponent as NSString).lastPathComponent + "/" + name
    (label as NSString).draw(at: NSPoint(x: x, y: y + 4), withAttributes: [.font: NSFont.boldSystemFont(ofSize: 14), .foregroundColor: NSColor.black])
}
NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
