import AppKit
import CoreGraphics
import Foundation

struct IconSpec {
    let filename: String
    let pixels: Int
}

let specs: [IconSpec] = [
    IconSpec(filename: "icon_16x16.png", pixels: 16),
    IconSpec(filename: "icon_16x16@2x.png", pixels: 32),
    IconSpec(filename: "icon_32x32.png", pixels: 32),
    IconSpec(filename: "icon_32x32@2x.png", pixels: 64),
    IconSpec(filename: "icon_128x128.png", pixels: 128),
    IconSpec(filename: "icon_128x128@2x.png", pixels: 256),
    IconSpec(filename: "icon_256x256.png", pixels: 256),
    IconSpec(filename: "icon_256x256@2x.png", pixels: 512),
    IconSpec(filename: "icon_512x512.png", pixels: 512),
    IconSpec(filename: "icon_512x512@2x.png", pixels: 1024)
]

func cgColor(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat, _ alpha: CGFloat = 1.0) -> CGColor {
    CGColor(srgbRed: red, green: green, blue: blue, alpha: alpha)
}

func roundedPath(_ rect: CGRect, radius: CGFloat) -> CGPath {
    CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

func drawIconMaster(in ctx: CGContext) {
    let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!

    // Outer macOS squircle (824x824 centered inside 1024x1024 per Apple HIG)
    let tileRect = CGRect(x: 100, y: 100, width: 824, height: 824)
    let tileRadius: CGFloat = 185
    let tilePath = roundedPath(tileRect, radius: tileRadius)

    // Subtle exterior drop shadow
    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -14),
        blur: 28,
        color: cgColor(0.0, 0.0, 0.0, 0.34)
    )
    ctx.addPath(tilePath)
    ctx.setFillColor(cgColor(0.06, 0.09, 0.17, 1.0))
    ctx.fillPath()
    ctx.restoreGState()

    // Clip interior to squircle
    ctx.saveGState()
    ctx.addPath(tilePath)
    ctx.clip()

    // Deep slate-to-indigo diagonal background gradient
    let bgGradient = CGGradient(
        colorsSpace: colorSpace,
        colors: [
            cgColor(0.06, 0.10, 0.20, 1.0),
            cgColor(0.09, 0.21, 0.42, 1.0),
            cgColor(0.05, 0.36, 0.58, 1.0)
        ] as CFArray,
        locations: [0.0, 0.55, 1.0]
    )!
    ctx.drawLinearGradient(
        bgGradient,
        start: CGPoint(x: 100, y: 924),
        end: CGPoint(x: 924, y: 100),
        options: []
    )

    // Subtle ambient cyan glow in bottom-right of squircle
    let glowGradient = CGGradient(
        colorsSpace: colorSpace,
        colors: [
            cgColor(0.22, 0.74, 0.97, 0.30),
            cgColor(0.22, 0.74, 0.97, 0.0)
        ] as CFArray,
        locations: [0.0, 1.0]
    )!
    ctx.drawRadialGradient(
        glowGradient,
        startCenter: CGPoint(x: 740, y: 260),
        startRadius: 0,
        endCenter: CGPoint(x: 740, y: 260),
        endRadius: 460,
        options: [.drawsBeforeStartLocation]
    )

    // Left Stage Manager thumbnail strip (3 stacked workspace pills)
    let stripX: CGFloat = 166
    let stripWidth: CGFloat = 94
    let pillHeights: [(y: CGFloat, h: CGFloat, alpha: CGFloat)] = [
        (y: 626, h: 136, alpha: 0.34),
        (y: 444, h: 136, alpha: 0.23),
        (y: 262, h: 136, alpha: 0.16)
    ]
    for pill in pillHeights {
        let rect = CGRect(x: stripX, y: pill.y, width: stripWidth, height: pill.h)
        let path = roundedPath(rect, radius: 24)
        ctx.addPath(path)
        ctx.setFillColor(cgColor(0.75, 0.91, 1.0, pill.alpha))
        ctx.fillPath()

        ctx.addPath(path)
        ctx.setStrokeColor(cgColor(0.85, 0.95, 1.0, pill.alpha + 0.14))
        ctx.setLineWidth(3)
        ctx.strokePath()
    }

    // Primary snapped 2/3 window on Stage
    let mainWinRect = CGRect(x: 296, y: 212, width: 344, height: 600)
    let mainWinPath = roundedPath(mainWinRect, radius: 38)

    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -10),
        blur: 22,
        color: cgColor(0.01, 0.04, 0.10, 0.40)
    )
    ctx.addPath(mainWinPath)
    ctx.setFillColor(cgColor(0.95, 0.98, 1.0, 0.96))
    ctx.fillPath()
    ctx.restoreGState()

    // Title bar accent inside primary window
    ctx.saveGState()
    ctx.addPath(mainWinPath)
    ctx.clip()
    let headerRect = CGRect(x: mainWinRect.minX, y: mainWinRect.maxY - 82, width: mainWinRect.width, height: 82)
    ctx.setFillColor(cgColor(0.84, 0.92, 0.99, 1.0))
    ctx.fill(headerRect)

    // Minimalist window control dots
    let dotY = mainWinRect.maxY - 41
    let dotColors: [CGColor] = [
        cgColor(0.14, 0.62, 0.92, 0.95),
        cgColor(0.32, 0.74, 0.96, 0.85),
        cgColor(0.56, 0.84, 0.98, 0.75)
    ]
    for (idx, color) in dotColors.enumerated() {
        let dotX = mainWinRect.minX + 40 + CGFloat(idx) * 28
        let dotRect = CGRect(x: dotX - 8, y: dotY - 8, width: 16, height: 16)
        ctx.setFillColor(color)
        ctx.fillEllipse(in: dotRect)
    }
    ctx.restoreGState()

    // Snap-preview cyan highlight border around primary window
    ctx.addPath(mainWinPath)
    ctx.setStrokeColor(cgColor(0.22, 0.74, 0.97, 0.95))
    ctx.setLineWidth(6)
    ctx.strokePath()

    // Right-hand stacked 1/3 tiled windows (top & bottom quarters)
    let rightTopRect = CGRect(x: 668, y: 526, width: 190, height: 286)
    let rightBottomRect = CGRect(x: 668, y: 212, width: 190, height: 286)

    for (index, rect) in [rightTopRect, rightBottomRect].enumerated() {
        let path = roundedPath(rect, radius: 34)
        let fillAlpha: CGFloat = index == 0 ? 0.34 : 0.22
        ctx.addPath(path)
        ctx.setFillColor(cgColor(0.38, 0.82, 0.99, fillAlpha))
        ctx.fillPath()

        ctx.addPath(path)
        ctx.setStrokeColor(cgColor(0.56, 0.90, 1.0, 0.65))
        ctx.setLineWidth(5)
        ctx.strokePath()
    }

    // Inner squircle specular border highlight
    ctx.addPath(tilePath)
    ctx.setStrokeColor(cgColor(1.0, 1.0, 1.0, 0.22))
    ctx.setLineWidth(6)
    ctx.strokePath()

    ctx.restoreGState()
}

func renderPNG(pixels: Int, to url: URL) throws {
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixels,
        pixelsHigh: pixels,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else {
        throw NSError(domain: "GenerateAppIcon", code: 1, userInfo: [NSLocalizedDescriptionKey: "Failed to allocate bitmap"])
    }
    rep.size = NSSize(width: pixels, height: pixels)

    guard let graphicsContext = NSGraphicsContext(bitmapImageRep: rep) else {
        throw NSError(domain: "GenerateAppIcon", code: 2, userInfo: [NSLocalizedDescriptionKey: "Failed to create graphics context"])
    }

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = graphicsContext
    let ctx = graphicsContext.cgContext
    ctx.interpolationQuality = .high
    ctx.setShouldAntialias(true)

    let scale = CGFloat(pixels) / 1024.0
    ctx.scaleBy(x: scale, y: scale)
    drawIconMaster(in: ctx)

    NSGraphicsContext.restoreGraphicsState()

    guard let pngData = rep.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "GenerateAppIcon", code: 3, userInfo: [NSLocalizedDescriptionKey: "Failed to encode PNG"])
    }
    try pngData.write(to: url, options: .atomic)
}

let outputPath = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "build/AppIcon.iconset"
let outputURL = URL(fileURLWithPath: outputPath)

try FileManager.default.createDirectory(at: outputURL, withIntermediateDirectories: true)
for spec in specs {
    let fileURL = outputURL.appendingPathComponent(spec.filename)
    try renderPNG(pixels: spec.pixels, to: fileURL)
}
print("Generated iconset at \(outputURL.path)")
