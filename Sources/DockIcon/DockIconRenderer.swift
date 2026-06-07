import AppKit
import CoreText

/// Renders the app icon with the current day-of-month number stamped into the
/// white cutout of the base artwork.
///
/// All layout values are expressed in a 256x256 *reference* coordinate space
/// (top-left origin, matching the design tool), then scaled up to `renderSize`.
enum DockIconRenderer {
    /// The coordinate space the layout values below are defined in.
    static let referenceCanvas: CGFloat = 1024

    /// Day-number text box, top-left origin in reference space.
    static let boxOrigin = CGPoint(x: 508, y: 452)
    static let boxSize = CGSize(width: 264, height: 273)

    /// Font size in reference space.
    static let fontSize: CGFloat = 192

    /// Output resolution of the generated Dock image.
    static let renderSize: CGFloat = 1024

    /// Solid fill color for the day number (#372580).
    static let numberColor = NSColor(srgbRed: 0x37 / 255.0, green: 0x25 / 255.0, blue: 0x80 / 255.0, alpha: 1)

    static var scale: CGFloat { renderSize / referenceCanvas }

    /// Loads Inter (variable font) and pins the weight axis to Bold (700).
    static func makeFont(size: CGFloat) -> NSFont {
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

        // 'wght' axis tag = 0x77676874; 700 == Bold.
        let variation: [Int: Int] = [0x77676874: 700]
        let descriptor = NSFontDescriptor(fontAttributes: [
            .name: psName,
            NSFontDescriptor.AttributeName(rawValue: kCTFontVariationAttribute as String): variation
        ])

        return NSFont(descriptor: descriptor, size: size) ?? fallback
    }

    /// Produces the composed icon for a given day (1...31).
    static func image(for day: Int, baseImage: NSImage, font: NSFont) -> NSImage? {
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

        // Text box in rendered coordinates. AppKit uses a bottom-left origin,
        // so convert the top-down y from the design space.
        let boxX = boxOrigin.x * scale
        let boxW = boxSize.width * scale
        let boxH = boxSize.height * scale
        let boxY = renderSize - (boxOrigin.y * scale) - boxH

        let path = glyphPath(for: "\(day)", font: font)
        let bounds = path.boundingBoxOfPath
        guard bounds.width.isFinite, bounds.height.isFinite, !bounds.isEmpty else {
            return image
        }

        // Center the glyphs within the box.
        let dx = boxX + (boxW - bounds.width) / 2 - bounds.minX
        let dy = boxY + (boxH - bounds.height) / 2 - bounds.minY
        var transform = CGAffineTransform(translationX: dx, y: dy)
        guard let centered = path.copy(using: &transform) else { return image }

        ctx.saveGState()
        ctx.addPath(centered)
        ctx.setFillColor(numberColor.cgColor)
        ctx.fillPath()
        ctx.restoreGState()

        return image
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
