import AppKit
import CoreText

/// Renders the app icon with the current day-of-month number stamped into the
/// white cutout of the base artwork.
///
/// All layout values are expressed directly in `renderSize` coordinates
/// (top-left origin, matching the design tool).
enum DockIconRenderer {
    /// Output resolution of the generated Dock image.
    static let renderSize: CGFloat = 1024

    /// Day-number text box, top-left origin in render-space.
    static let boxOrigin = CGPoint(x: 100, y: 400)
    static let boxSize = CGSize(width: 824, height: 430)

    /// Font size in render-space.
    static let fontSize: CGFloat = 430

    /// Gradient fill for the day number, 45deg from #2992FF to #6158FF.
    static let numberGradientStart = NSColor(srgbRed: 0x29 / 255.0, green: 0x92 / 255.0, blue: 0xFF / 255.0, alpha: 1)
    static let numberGradientEnd = NSColor(srgbRed: 0x61 / 255.0, green: 0x58 / 255.0, blue: 0xFF / 255.0, alpha: 1)
    static let numberGradientAngle: CGFloat = 45

    /// Weekday text box, top-left origin in render-space.
    static let weekdayBoxOrigin = CGPoint(x: 100, y: 200)
    static let weekdayBoxSize = CGSize(width: 824, height: 194)

    /// Weekday font size in render-space.
    static let weekdayFontSize: CGFloat = 160

    /// Solid fill color for the weekday (#7747FF).
    static let weekdayColor = NSColor(srgbRed: 0x77 / 255.0, green: 0x47 / 255.0, blue: 0xFF / 255.0, alpha: 1)

    /// Loads Inter (variable font) and pins the weight axis to the given value
    /// (e.g. 500 == Medium, 600 == Semibold).
    static func makeFont(size: CGFloat, weight: Int) -> NSFont {
        let fallback = NSFont.boldSystemFont(ofSize: size)
        guard let url = Bundle.module.url(forResource: "inter", withExtension: "ttf") else {
            return fallback
        }

        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)

        guard let provider = CGDataProvider(url: url as CFURL),
              let cgFont = CGFont(provider) else {
            return fallback
        }

        let psName = (cgFont.postScriptName as String?) ?? "Inter"

        // 'wght' axis tag = 0x77676874.
        let variation: [Int: Int] = [0x77676874: weight]
        let descriptor = NSFontDescriptor(fontAttributes: [
            .name: psName,
            NSFontDescriptor.AttributeName(rawValue: kCTFontVariationAttribute as String): variation
        ])

        return NSFont(descriptor: descriptor, size: size) ?? fallback
    }

    /// Produces the composed icon for a given day (1...31) and weekday label (e.g. "Wed").
    static func image(
        for day: Int,
        weekday: String,
        baseImage: NSImage,
        dayFont: NSFont,
        weekdayFont: NSFont
    ) -> NSImage? {
        let size = NSSize(width: renderSize, height: renderSize)
        let image = NSImage(size: size)

        image.lockFocus()
        defer { image.unlockFocus() }

        guard let ctx = NSGraphicsContext.current?.cgContext else { return nil }

        baseImage.draw(
            in: NSRect(origin: .zero, size: size),
            from: .zero,
            operation: .copy,
            fraction: 1.0
        )

        drawCentered(weekday, font: weekdayFont, color: weekdayColor, boxOrigin: weekdayBoxOrigin, boxSize: weekdayBoxSize, in: ctx)
        drawGradientCentered(
            "\(day)",
            font: dayFont,
            startColor: numberGradientStart,
            endColor: numberGradientEnd,
            angleDegrees: numberGradientAngle,
            boxOrigin: boxOrigin,
            boxSize: boxSize,
            in: ctx
        )

        return image
    }

    /// Builds the glyph outlines for `string` and centers them within a top-left-origin
    /// box, converting to AppKit's bottom-left coordinate space.
    private static func centeredGlyphPath(
        for string: String,
        font: NSFont,
        boxOrigin: CGPoint,
        boxSize: CGSize
    ) -> CGPath? {
        let boxY = renderSize - boxOrigin.y - boxSize.height

        let path = glyphPath(for: string, font: font)
        let bounds = path.boundingBoxOfPath
        guard bounds.width.isFinite, bounds.height.isFinite, !bounds.isEmpty else { return nil }

        let dx = boxOrigin.x + (boxSize.width - bounds.width) / 2 - bounds.minX
        let dy = boxY + (boxSize.height - bounds.height) / 2 - bounds.minY
        var transform = CGAffineTransform(translationX: dx, y: dy)
        return path.copy(using: &transform)
    }

    /// Draws `string` centered within a top-left-origin box, filled with a solid color.
    private static func drawCentered(
        _ string: String,
        font: NSFont,
        color: NSColor,
        boxOrigin: CGPoint,
        boxSize: CGSize,
        in ctx: CGContext
    ) {
        guard let centered = centeredGlyphPath(for: string, font: font, boxOrigin: boxOrigin, boxSize: boxSize) else { return }

        ctx.saveGState()
        ctx.addPath(centered)
        ctx.setFillColor(color.cgColor)
        ctx.fillPath()
        ctx.restoreGState()
    }

    /// Draws `string` centered within a top-left-origin box, filled with a linear
    /// gradient. `angleDegrees` follows the CSS `linear-gradient()` convention:
    /// 0deg points up, increasing clockwise.
    private static func drawGradientCentered(
        _ string: String,
        font: NSFont,
        startColor: NSColor,
        endColor: NSColor,
        angleDegrees: CGFloat,
        boxOrigin: CGPoint,
        boxSize: CGSize,
        in ctx: CGContext
    ) {
        guard let centered = centeredGlyphPath(for: string, font: font, boxOrigin: boxOrigin, boxSize: boxSize) else { return }

        let bounds = centered.boundingBoxOfPath
        let radians = angleDegrees * .pi / 180
        let direction = CGVector(dx: sin(radians), dy: cos(radians))
        let length = abs(bounds.width * direction.dx) + abs(bounds.height * direction.dy)
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        let start = CGPoint(x: center.x - direction.dx * length / 2, y: center.y - direction.dy * length / 2)
        let end = CGPoint(x: center.x + direction.dx * length / 2, y: center.y + direction.dy * length / 2)

        guard let gradient = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(),
            colors: [startColor.cgColor, endColor.cgColor] as CFArray,
            locations: nil
        ) else { return }

        ctx.saveGState()
        ctx.addPath(centered)
        ctx.clip()
        ctx.drawLinearGradient(gradient, start: start, end: end, options: [])
        ctx.restoreGState()
    }

    /// Builds a single `CGPath` containing the outlines of every glyph in `string`.
    private static func glyphPath(for string: String, font: NSFont) -> CGPath {
        let attributed = NSAttributedString(string: string, attributes: [.font: font])
        let line = CTLineCreateWithAttributedString(attributed)
        let result = CGMutablePath()

        let runs = CTLineGetGlyphRuns(line) as NSArray
        for runObject in runs {
            let run = runObject as! CTRun
            let attributes = CTRunGetAttributes(run) as NSDictionary
            guard let runFont = attributes[kCTFontAttributeName as String] else { continue }
            let ctFont = runFont as! CTFont

            let count = CTRunGetGlyphCount(run)
            if count == 0 { continue }

            var glyphs = [CGGlyph](repeating: 0, count: count)
            var positions = [CGPoint](repeating: .zero, count: count)
            CTRunGetGlyphs(run, CFRange(location: 0, length: count), &glyphs)
            CTRunGetPositions(run, CFRange(location: 0, length: count), &positions)

            for index in 0..<count {
                guard let glyphPath = CTFontCreatePathForGlyph(ctFont, glyphs[index], nil) else { continue }
                let glyphTransform = CGAffineTransform(translationX: positions[index].x, y: positions[index].y)
                result.addPath(glyphPath, transform: glyphTransform)
            }
        }

        return result
    }
}
