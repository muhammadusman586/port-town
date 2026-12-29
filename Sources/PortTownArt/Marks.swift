import CoreGraphics

enum Marks {
    static func polygon(_ points: [CGPoint]) -> CGPath {
        let path = CGMutablePath()
        path.addLines(between: points)
        path.closeSubpath()
        return path
    }

    static func box(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) -> [CGPoint] {
        [
            CGPoint(x: x, y: y), CGPoint(x: x + width, y: y),
            CGPoint(x: x + width, y: y + height), CGPoint(x: x, y: y + height),
        ]
    }

    static func rough(_ points: [CGPoint], _ wobble: CGFloat, step: CGFloat = 7, _ dice: inout Dice) -> CGPath {
        var cut: [CGPoint] = []
        for (start, end) in zip(points, points.dropFirst() + points.prefix(1)) {
            let pieces = max(1, Int(hypot(end.x - start.x, end.y - start.y) / step))
            for piece in 0..<pieces {
                let along = CGFloat(piece) / CGFloat(pieces)
                cut.append(
                    CGPoint(
                        x: start.x + (end.x - start.x) * along + dice.roll(-wobble...wobble),
                        y: start.y + (end.y - start.y) * along + dice.roll(-wobble...wobble)
                    ))
            }
        }
        return polygon(cut)
    }

    static func gouge(
        _ start: CGPoint, _ end: CGPoint, _ width: CGFloat, bend: CGFloat = 0, chip: CGFloat = 0.2,
        _ dice: inout Dice
    ) -> CGPath {
        let length = max(0.01, hypot(end.x - start.x, end.y - start.y))
        let normal = CGPoint(x: -(end.y - start.y) / length, y: (end.x - start.x) / length)
        var upper: [CGPoint] = []
        var lower: [CGPoint] = []
        let pieces = max(4, min(12, Int(length / 5)))
        for piece in 0...pieces {
            let along = CGFloat(piece) / CGFloat(pieces)
            let swell = pow(sin(.pi * min(1, along * 0.86 + 0.1)), 0.6) * width / 2
            let lean = sin(.pi * along) * bend
            let x = start.x + (end.x - start.x) * along + normal.x * lean
            let y = start.y + (end.y - start.y) * along + normal.y * lean
            let top = swell * dice.roll(1 - chip * 1.25...1 + chip * 0.75)
            let bottom = swell * dice.roll(1 - chip * 1.25...1 + chip * 0.75)
            upper.append(CGPoint(x: x + normal.x * top, y: y + normal.y * top))
            lower.append(CGPoint(x: x - normal.x * bottom, y: y - normal.y * bottom))
        }
        return polygon(upper + lower.reversed())
    }
}
