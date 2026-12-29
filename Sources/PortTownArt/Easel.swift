import CoreGraphics
import CoreText
import Foundation

public struct Easel {
    public let context: CGContext
    public let scale: CGFloat

    public init(context: CGContext, scale: CGFloat) {
        self.context = context
        self.scale = scale
    }

    func fill(_ path: CGPath, _ color: CGColor) {
        context.addPath(path)
        context.setFillColor(color)
        context.fillPath()
    }

    func stroke(_ path: CGPath, _ color: CGColor, _ width: CGFloat) {
        context.addPath(path)
        context.setStrokeColor(color)
        context.setLineWidth(width)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        context.strokePath()
    }

    func gradient(_ path: CGPath, _ colors: [CGColor], from start: CGPoint, to end: CGPoint) {
        saved {
            context.addPath(path)
            context.clip()
            let blend = CGGradient(colorsSpace: Ink.space, colors: colors as CFArray, locations: nil)!
            let options: CGGradientDrawingOptions = [.drawsBeforeStartLocation, .drawsAfterEndLocation]
            context.drawLinearGradient(blend, start: start, end: end, options: options)
        }
    }

    func glow(at center: CGPoint, radius: CGFloat, _ color: CGColor) {
        let colors = [color, color.copy(alpha: color.alpha * 0.35)!, color.copy(alpha: 0)!]
        let blend = CGGradient(colorsSpace: Ink.space, colors: colors as CFArray, locations: [0, 0.4, 1])!
        context.drawRadialGradient(
            blend, startCenter: center, startRadius: 0, endCenter: center, endRadius: radius, options: [])
    }

    func soft(_ path: CGPath, _ color: CGColor, blur: CGFloat) {
        let away: CGFloat = 4000
        saved {
            let direction = CGPoint(x: away, y: 0).applying(context.ctm.withoutTranslation)
            context.setShadow(
                offset: CGSize(width: -direction.x, height: -direction.y), blur: blur * scale, color: color)
            var shift = CGAffineTransform(translationX: away, y: 0)
            context.addPath(path.copy(using: &shift)!)
            context.setFillColor(color.copy(alpha: 1)!)
            context.fillPath()
        }
    }

    func saved(_ work: () -> Void) {
        context.saveGState()
        work()
        context.restoreGState()
    }

    func placed(_ transform: CGAffineTransform, _ work: () -> Void) {
        saved {
            context.concatenate(transform)
            work()
        }
    }
}

extension CGAffineTransform {
    fileprivate var withoutTranslation: CGAffineTransform {
        CGAffineTransform(a: a, b: b, c: c, d: d, tx: 0, ty: 0)
    }
}

enum Ink {
    static let space = CGColorSpace(name: CGColorSpace.sRGB)!

    static func hex(_ value: Int, _ alpha: CGFloat = 1) -> CGColor {
        let parts = [16, 8, 0].map { CGFloat((value >> $0) & 0xff) / 255 }
        return CGColor(colorSpace: space, components: parts + [alpha])!
    }
}

struct Lettering {
    let font: CTFont

    init(_ name: String, _ size: CGFloat) {
        font = CTFontCreateWithName(name as CFString, size, nil)
    }

    func shrunk(for text: String, to limit: CGFloat) -> Lettering {
        let size = CTFontGetSize(font)
        let shrink = max(0.8, min(1, limit / max(1, width(text))))
        return Lettering(CTFontCopyPostScriptName(font) as String, size * shrink)
    }

    func width(_ text: String) -> CGFloat {
        CTLineGetTypographicBounds(line(text), nil, nil, nil)
    }

    func fitted(_ text: String, to limit: CGFloat) -> String {
        guard width(text) > limit else { return text }
        var kept = text
        while kept.count > 1, width(kept + "…") > limit { kept.removeLast() }
        return kept + "…"
    }

    func path(_ text: String, centeredAt point: CGPoint) -> CGPath {
        let line = line(text)
        let result = CGMutablePath()
        let left = point.x - width(text) / 2
        for run in CTLineGetGlyphRuns(line) as! [CTRun] {
            let count = CTRunGetGlyphCount(run)
            var glyphs = [CGGlyph](repeating: 0, count: count)
            var positions = [CGPoint](repeating: .zero, count: count)
            CTRunGetGlyphs(run, CFRange(), &glyphs)
            CTRunGetPositions(run, CFRange(), &positions)
            let attributes = CTRunGetAttributes(run) as! [CFString: Any]
            let runFont = attributes[kCTFontAttributeName] as! CTFont
            for (glyph, position) in zip(glyphs, positions) {
                guard let outline = CTFontCreatePathForGlyph(runFont, glyph, nil) else { continue }
                let place = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: left + position.x, ty: point.y)
                result.addPath(outline, transform: place)
            }
        }
        return result
    }

    private func line(_ text: String) -> CTLine {
        let attributes = [kCTFontAttributeName: font] as CFDictionary
        return CTLineCreateWithAttributedString(CFAttributedStringCreate(nil, text as CFString, attributes))
    }
}
