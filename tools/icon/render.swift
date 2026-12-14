// Renders the Cal app-icon candidates and a contact sheet. No dependencies (CoreGraphics + CoreText).
//
//   swift tools/icon/render.swift                      # writes docs/appstore/icon-candidates/
//   swift tools/icon/render.swift --wire 1             # ...and copies candidate 1 into AppIcon.appiconset
//
// Every candidate is drawn full-bleed on a 1024 x 1024 square (iOS applies the rounded mask) in three
// appearances: any (light / App Store, opaque, no alpha), dark, and tinted (greyscale on black; the system
// tints it). Design DNA: warm minimal ground, sun-yellow accent, "beads" (small dots) in the category hues.

import Foundation
import CoreGraphics
import CoreText
import ImageIO
import UniformTypeIdentifiers

// MARK: - Colour

struct RGB { var r, g, b: CGFloat; var a: CGFloat = 1 }
func hex(_ v: UInt32, _ a: CGFloat = 1) -> RGB {
    RGB(r: CGFloat((v >> 16) & 0xFF) / 255, g: CGFloat((v >> 8) & 0xFF) / 255, b: CGFloat(v & 0xFF) / 255, a: a)
}
func grey(_ w: CGFloat, _ a: CGFloat = 1) -> RGB { RGB(r: w, g: w, b: w, a: a) }
let srgb = CGColorSpace(name: CGColorSpace.sRGB)!
extension RGB { var cg: CGColor { CGColor(colorSpace: srgb, components: [r, g, b, a])! } }

enum Appearance: String, CaseIterable { case any, dark, tinted }

/// One appearance's colours.
struct Palette {
    var groundTop: RGB, groundBottom: RGB
    var sun: RGB, glow: RGB
    var ink: RGB, muted: RGB
    var blue: RGB, coral: RGB, lilac: RGB, green: RGB
    var categories: [RGB] { [blue, coral, lilac, green] }

    static let dark = Palette(
        groundTop: hex(0x26262A), groundBottom: hex(0x121214),
        sun: hex(0xF5D36C), glow: hex(0xF5D36C, 0.16),
        ink: hex(0x19191B), muted: hex(0x3B3B40),
        blue: hex(0x80ABF7), coral: hex(0xF3937F), lilac: hex(0xB79DF3), green: hex(0x7FD19E))
    static let light = Palette(
        groundTop: hex(0xFBFAF6), groundBottom: hex(0xEDEAE3),
        sun: hex(0xF5C844), glow: hex(0xF5C844, 0.22),
        ink: hex(0x19191B), muted: hex(0xDDD9D0),
        blue: hex(0x3B73DB), coral: hex(0xCF4E37), lilac: hex(0x8660DA), green: hex(0x1D8551))
    /// Tinted: greyscale on black. White = full tint, greys = partial.
    static let tinted = Palette(
        groundTop: grey(0), groundBottom: grey(0),
        sun: grey(1), glow: grey(1, 0.10),
        ink: grey(0), muted: grey(0.26),
        blue: grey(0.62), coral: grey(0.62), lilac: grey(0.62), green: grey(0.62))
    /// Sun-yellow ground (candidate 3's light face).
    static let sunGround = Palette(
        groundTop: hex(0xF8DC80), groundBottom: hex(0xF2C850),
        sun: hex(0x19191B), glow: hex(0xFFFFFF, 0.0),
        ink: hex(0x19191B), muted: hex(0x19191B, 0.18),
        blue: hex(0x19191B), coral: hex(0x19191B), lilac: hex(0x19191B), green: hex(0x19191B))
}

// MARK: - Drawing helpers

func fillGround(_ c: CGContext, _ p: Palette, _ s: CGFloat) {
    let g = CGGradient(colorsSpace: srgb, colors: [p.groundTop.cg, p.groundBottom.cg] as CFArray, locations: [0, 1])!
    // CG's origin is bottom-left; top colour at the top.
    c.drawLinearGradient(g, start: CGPoint(x: 0, y: s), end: CGPoint(x: 0, y: 0), options: [])
}

/// Bead centred at (x, y) in top-left coordinates of a 1024 canvas.
func bead(_ c: CGContext, _ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ col: RGB) {
    c.setFillColor(col.cg)
    c.fillEllipse(in: CGRect(x: x - r, y: 1024 - y - r, width: 2 * r, height: 2 * r))
}

func ring(_ c: CGContext, _ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ w: CGFloat, _ col: RGB) {
    c.setStrokeColor(col.cg)
    c.setLineWidth(w)
    c.strokeEllipse(in: CGRect(x: x - r, y: 1024 - y - r, width: 2 * r, height: 2 * r))
}

func glow(_ c: CGContext, _ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ col: RGB) {
    guard col.a > 0 else { return }
    let clear = RGB(r: col.r, g: col.g, b: col.b, a: 0)
    let g = CGGradient(colorsSpace: srgb, colors: [col.cg, clear.cg] as CFArray, locations: [0, 1])!
    let p = CGPoint(x: x, y: 1024 - y)
    c.drawRadialGradient(g, startCenter: p, startRadius: 0, endCenter: p, endRadius: r, options: [])
}

// MARK: - Candidates

struct Candidate {
    var number: Int
    var name: String
    var idea: String
    var palette: (Appearance) -> Palette
    var draw: (CGContext, Palette, Appearance) -> Void
}

/// 1 — Sun & beads: today's sun over a row of four category beads (a day's plans).
let sunAndBeads = Candidate(
    number: 1, name: "Sun & beads",
    idea: "A large sun bead (today) over a row of four category beads (the day's plans). Dark warm ground.",
    palette: { a in a == .tinted ? .tinted : .dark },
    draw: { c, p, a in
        glow(c, 512, 430, 400, p.glow)
        bead(c, 512, 430, 206, p.sun)
        let xs: [CGFloat] = [320, 448, 576, 704]
        for (x, col) in zip(xs, p.categories) { bead(c, x, 790, 46, col) }
    })

/// 2 — Month of beads: a 4 x 4 grid of quiet dots, a few in category colours, today ringed in sun.
let monthOfBeads = Candidate(
    number: 2, name: "Month of beads",
    idea: "A 4 x 4 month of quiet dots; three carry category colours, today is a sun bead with a ring. Light cream ground; dark face on charcoal.",
    palette: { a in switch a { case .any: .light; case .dark: .dark; case .tinted: .tinted } },
    draw: { c, p, a in
        let xs: [CGFloat] = [272, 432, 592, 752]
        let today = (1, 2)              // column, row
        let coloured: [(Int, Int, RGB)] = [(2, 0, p.blue), (0, 1, p.coral), (3, 2, p.green), (2, 3, p.lilac)]
        for (ci, x) in xs.enumerated() {
            for (ri, y) in xs.enumerated() {
                if (ci, ri) == today {
                    glow(c, x, y, 170, p.glow)
                    bead(c, x, y, 50, p.sun)
                    ring(c, x, y, 80, 13, p.sun)
                } else if let hit = coloured.first(where: { $0.0 == ci && $0.1 == ri }) {
                    bead(c, x, y, 40, hit.2)
                } else {
                    bead(c, x, y, 40, p.muted)
                }
            }
        }
    })

/// 3 — C and bead: a thick open "C" (for Cal; a day's ring) with a single bead resting in its opening.
let cAndBead = Candidate(
    number: 3, name: "C and bead",
    idea: "A thick open C (Cal, and the ring of a day) with one bead resting in its opening. Ink on sun-yellow; sun on charcoal in dark.",
    palette: { a in switch a { case .any: .sunGround; case .dark: .dark; case .tinted: .tinted } },
    draw: { c, p, a in
        let cx: CGFloat = 482, cy: CGFloat = 512, R: CGFloat = 248
        c.setStrokeColor(p.sun.cg)
        c.setLineWidth(118)
        c.setLineCap(.round)
        // CG angles are counter-clockwise from +x with y up; the opening faces right.
        c.addArc(center: CGPoint(x: cx, y: 1024 - cy), radius: R, startAngle: 0.26 * .pi, endAngle: 1.74 * .pi, clockwise: false)
        c.strokePath()
        bead(c, cx + R + 6, cy, 62, p.sun)
    })

let candidates = [sunAndBeads, monthOfBeads, cAndBead]

// MARK: - Rendering

func makeContext(_ w: Int, _ h: Int, opaque: Bool) -> CGContext {
    let info = opaque ? CGImageAlphaInfo.noneSkipLast.rawValue : CGImageAlphaInfo.premultipliedLast.rawValue
    let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: srgb, bitmapInfo: info)!
    c.setShouldAntialias(true)
    c.interpolationQuality = .high
    return c
}

func writePNG(_ img: CGImage, _ url: URL) {
    try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, img, nil)
    CGImageDestinationFinalize(dest)
}

func renderIcon(_ cand: Candidate, _ a: Appearance) -> CGImage {
    let c = makeContext(1024, 1024, opaque: true)
    let p = cand.palette(a)
    fillGround(c, p, 1024)
    cand.draw(c, p, a)
    return c.makeImage()!
}

// MARK: - Contact sheet

/// Apple-like continuous-corner mask (superellipse, n = 5).
func squircle(_ rect: CGRect) -> CGPath {
    let path = CGMutablePath()
    let n = 5.0, steps = 240
    let a = Double(rect.width / 2), b = Double(rect.height / 2)
    let cx = Double(rect.midX), cy = Double(rect.midY)
    for i in 0...steps {
        let t = Double(i) / Double(steps) * 2 * .pi
        let ct = cos(t), st = sin(t)
        let x = cx + a * (ct >= 0 ? 1 : -1) * pow(abs(ct), 2 / n)
        let y = cy + b * (st >= 0 ? 1 : -1) * pow(abs(st), 2 / n)
        i == 0 ? path.move(to: CGPoint(x: x, y: y)) : path.addLine(to: CGPoint(x: x, y: y))
    }
    path.closeSubpath()
    return path
}

/// Approximates iOS tinted mode: luminance of the tinted art -> tint colour over a dark tint-washed ground.
func tintedPreview(_ img: CGImage, tint: RGB) -> CGImage {
    let w = img.width, h = img.height
    let c = makeContext(w, h, opaque: false)
    c.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
    let data = c.data!.bindMemory(to: UInt8.self, capacity: w * h * 4)
    let base = (r: tint.r * 0.16 + 0.03, g: tint.g * 0.16 + 0.03, b: tint.b * 0.16 + 0.03)
    for i in 0..<(w * h) {
        let o = i * 4
        let l = (0.2126 * CGFloat(data[o]) + 0.7152 * CGFloat(data[o + 1]) + 0.0722 * CGFloat(data[o + 2])) / 255
        data[o] = UInt8(min(255, (base.r + (tint.r - base.r) * l) * 255))
        data[o + 1] = UInt8(min(255, (base.g + (tint.g - base.g) * l) * 255))
        data[o + 2] = UInt8(min(255, (base.b + (tint.b - base.b) * l) * 255))
    }
    return c.makeImage()!
}

func text(_ c: CGContext, _ s: String, x: CGFloat, y: CGFloat, size: CGFloat, weight: CGFloat = 0, color: RGB, H: CGFloat, center: Bool = false) {
    let font = CTFontCreateWithName((weight > 0 ? "HelveticaNeue-Medium" : "HelveticaNeue") as CFString, size, nil)
    let attr = NSAttributedString(string: s, attributes: [
        NSAttributedString.Key(kCTFontAttributeName as String): font,
        NSAttributedString.Key(kCTForegroundColorAttributeName as String): color.cg,
    ])
    let line = CTLineCreateWithAttributedString(attr)
    let wdt = CTLineGetTypographicBounds(line, nil, nil, nil)
    c.textPosition = CGPoint(x: center ? x - CGFloat(wdt) / 2 : x, y: H - y)
    CTLineDraw(line, c)
}

/// Draws an icon at `size` px with the home-screen mask, a soft shadow and the "Cal" label underneath.
func homeIcon(_ c: CGContext, _ img: CGImage, x: CGFloat, y: CGFloat, size: CGFloat, H: CGFloat, label: RGB?) {
    let rect = CGRect(x: x, y: H - y - size, width: size, height: size)
    c.saveGState()
    c.setShadow(offset: CGSize(width: 0, height: -size * 0.02), blur: size * 0.08, color: grey(0, 0.28).cg)
    c.addPath(squircle(rect)); c.setFillColor(grey(0).cg); c.fillPath()
    c.restoreGState()
    c.saveGState()
    c.addPath(squircle(rect)); c.clip()
    c.draw(img, in: rect)
    c.restoreGState()
    if let label { text(c, "Cal", x: x + size / 2, y: y + size + size * 0.2, size: max(11, size * 0.17), color: label, H: H, center: true) }
}

func contactSheet(_ icons: [[Appearance: CGImage]]) -> CGImage {
    // Per candidate row: big "any" preview | light wallpaper | dark wallpaper | tinted wallpaper.
    // Each wallpaper panel shows the icon at 60 pt @3x (180 px) and at 60 pt @1x (60 px).
    let W: CGFloat = 2400, rowH: CGFloat = 520, top: CGFloat = 120
    let H = top + rowH * CGFloat(icons.count) + 40
    let c = makeContext(Int(W), Int(H), opaque: true)
    c.setFillColor(hex(0xF7F6F2).cg); c.fill(CGRect(x: 0, y: 0, width: W, height: H))
    text(c, "Cal — app icon candidates", x: 60, y: 70, size: 40, weight: 1, color: hex(0x19191B), H: H)
    text(c, "60 pt home-screen size (180 px @3x) and 60 px, on light, dark and tinted (amber) wallpapers", x: 640, y: 66, size: 24, color: hex(0x66666D), H: H)

    let wallpapers: [(Appearance, RGB, RGB, RGB, String)] = [
        (.any, hex(0xEDE6D8), hex(0xC9D3E0), hex(0x19191B), "Light"),
        (.dark, hex(0x23232B), hex(0x0B0B0E), hex(0xF4F3EF), "Dark"),
        (.tinted, hex(0x2A241A), hex(0x0C0B09), hex(0xF4F3EF), "Tinted"),
    ]
    for (i, set) in icons.enumerated() {
        let cand = candidates[i]
        let y0 = top + rowH * CGFloat(i) + 20
        // Big preview with mask.
        homeIcon(c, set[.any]!, x: 60, y: y0 + 30, size: 360, H: H, label: nil)
        text(c, "\(cand.number). \(cand.name)", x: 60, y: y0 + 445, size: 28, weight: 1, color: hex(0x19191B), H: H)
        // Wallpapers.
        for (j, wp) in wallpapers.enumerated() {
            let px = 480 + CGFloat(j) * 640, pw: CGFloat = 610, ph: CGFloat = 460
            let r = CGRect(x: px, y: H - y0 - ph, width: pw, height: ph)
            c.saveGState()
            c.addPath(CGPath(roundedRect: r, cornerWidth: 28, cornerHeight: 28, transform: nil)); c.clip()
            let g = CGGradient(colorsSpace: srgb, colors: [wp.1.cg, wp.2.cg] as CFArray, locations: [0, 1])!
            c.drawLinearGradient(g, start: CGPoint(x: r.minX, y: r.maxY), end: CGPoint(x: r.maxX, y: r.minY), options: [])
            c.restoreGState()
            var img = set[wp.0]!
            if wp.0 == .tinted { img = tintedPreview(img, tint: hex(0xF2BC6B)) }
            homeIcon(c, img, x: px + 70, y: y0 + 90, size: 180, H: H, label: wp.3)
            homeIcon(c, img, x: px + 340, y: y0 + 150, size: 60, H: H, label: wp.3)
            // Neighbour placeholders so the icon is judged in context.
            for k in 0..<2 {
                let nx = px + 440 + CGFloat(k) * 80
                let nr = CGRect(x: nx, y: H - y0 - 150 - 60, width: 60, height: 60)
                c.addPath(squircle(nr)); c.setFillColor((wp.0 == .any ? grey(1, 0.75) : grey(0.3, 0.75)).cg); c.fillPath()
            }
            text(c, wp.4, x: px + 24, y: y0 + 440, size: 22, color: wp.3, H: H)
        }
    }
    return c.makeImage()!
}

// MARK: - Main

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let out = root.appendingPathComponent("docs/appstore/icon-candidates")
var all: [[Appearance: CGImage]] = []
for cand in candidates {
    var set: [Appearance: CGImage] = [:]
    for a in Appearance.allCases {
        let img = renderIcon(cand, a)
        set[a] = img
        writePNG(img, out.appendingPathComponent("candidate-\(cand.number)-\(a.rawValue).png"))
    }
    all.append(set)
}
writePNG(contactSheet(all), out.appendingPathComponent("contact-sheet.png"))
print("Wrote \(candidates.count * 3) icons + contact-sheet.png to \(out.path)")

let args = CommandLine.arguments
if let i = args.firstIndex(of: "--wire"), i + 1 < args.count, let n = Int(args[i + 1]), (1...candidates.count).contains(n) {
    let set = root.appendingPathComponent("App/Assets.xcassets/AppIcon.appiconset")
    for a in Appearance.allCases {
        writePNG(all[n - 1][a]!, set.appendingPathComponent("AppIcon-\(a.rawValue).png"))
    }
    let json = """
    {
      "images" : [
        { "filename" : "AppIcon-any.png", "idiom" : "universal", "platform" : "ios", "size" : "1024x1024" },
        { "appearances" : [ { "appearance" : "luminosity", "value" : "dark" } ], "filename" : "AppIcon-dark.png", "idiom" : "universal", "platform" : "ios", "size" : "1024x1024" },
        { "appearances" : [ { "appearance" : "luminosity", "value" : "tinted" } ], "filename" : "AppIcon-tinted.png", "idiom" : "universal", "platform" : "ios", "size" : "1024x1024" }
      ],
      "info" : { "author" : "xcode", "version" : 1 }
    }

    """
    try! json.write(to: set.appendingPathComponent("Contents.json"), atomically: true, encoding: .utf8)
    print("Wired candidate \(n) into \(set.path)")
}
