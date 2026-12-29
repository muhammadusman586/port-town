import CoreGraphics
import Foundation

public struct Porcelain: TownLook {
    public let name = "porcelain"

    private let width: CGFloat = 520
    private let across = CGPoint(x: 0.9, y: 0.4)
    private let cobalt = Ink.hex(0x1D3F94)
    private let deep = Ink.hex(0x142A66)
    private let gold = Ink.hex(0xD9A02B)

    public init() {}

    private struct Plan {
        let places: [CGPoint]
        let slot: CGFloat
        let unit: CGFloat
        let height: CGFloat
    }

    private func plan(_ town: Town) -> Plan {
        let count = town.houses.count
        guard count > 0 else { return Plan(places: [], slot: 120, unit: 1, height: 300) }
        let perRow = town.isSingleRow ? count : count < 4 ? count : count < 7 ? 3 : count < 13 ? 4 : 5
        let rows = (count + perRow - 1) / perRow
        let slot = min(150, (width - 34) / (CGFloat(perRow) + (rows > 1 ? 0.35 : 0)))
        let unit = min(1.25, slot / 98)
        let pitch = 176 * unit
        var places: [CGPoint] = []
        for row in 0..<rows {
            let amount = min(perRow, count - row * perRow)
            let stagger = rows > 1 ? (row.isMultiple(of: 2) ? -0.17 : 0.17) * slot : 0
            let left = width / 2 - slot * CGFloat(amount - 1) / 2 + stagger
            for column in 0..<amount {
                let dip = CGFloat(column % 2) * 9 * unit
                places.append(CGPoint(x: left + slot * CGFloat(column), y: 142 * unit + pitch * CGFloat(row) + dip))
            }
        }
        return Plan(
            places: places, slot: slot, unit: unit, height: 142 * unit + pitch * CGFloat(rows - 1) + 40 * unit + 34)
    }

    public func size(for town: Town) -> CGSize { CGSize(width: width, height: plan(town).height) }

    public func draw(_ town: Town, on easel: Easel, time: Double) {
        let plan = plan(town)
        drawTable(easel, CGSize(width: width, height: plan.height))
        guard !town.houses.isEmpty else { return drawEmpty(easel, plan.height) }
        for (index, house) in town.houses.enumerated() {
            let isSelected = town.selected == index
            let place = CGAffineTransform(translationX: plan.places[index].x, y: plan.places[index].y)
                .scaledBy(x: plan.unit, y: plan.unit)
            easel.placed(place) {
                switch house.kind {
                case .project: drawHouse(easel, house, isSelected: isSelected, time: time)
                case .database: drawMill(easel, house, isSelected: isSelected, time: time)
                }
            }
        }
        for (index, house) in town.houses.enumerated() {
            let isSelected = town.selected == index
            let foot = point(plan.places[index].x, plan.places[index].y + 18 * plan.unit + 7)
            drawPlaque(easel, house, at: foot, limit: plan.slot - 8, isSelected: isSelected)
        }
    }
}

extension Porcelain {
    private func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    private func spot(_ along: CGFloat, _ back: CGFloat, _ up: CGFloat) -> CGPoint {
        point((along + back) * across.x, (along - back) * across.y - up)
    }

    private func front(_ back: CGFloat = 0) -> CGAffineTransform {
        let origin = spot(0, back, 0)
        return CGAffineTransform(a: across.x, b: across.y, c: 0, d: 1, tx: origin.x, ty: origin.y)
    }

    private func side(_ along: CGFloat) -> CGAffineTransform {
        let origin = spot(along, 0, 0)
        return CGAffineTransform(a: across.x, b: -across.y, c: 0, d: 1, tx: origin.x, ty: origin.y)
    }

    private func drawTable(_ easel: Easel, _ size: CGSize) {
        var dice = Dice("table")
        let area = CGPath(rect: CGRect(origin: .zero, size: size), transform: nil)
        easel.gradient(
            area, [Ink.hex(0xC08A52), Ink.hex(0x9A6334)], from: .zero, to: point(size.width * 0.7, size.height))
        let slope = -across.y / across.x
        let drop = size.width * -slope
        var line: CGFloat = 0
        while line < size.height + drop {
            let plank = Marks.polygon([
                point(0, line), point(size.width, line - drop), point(size.width, line - drop + 58),
                point(0, line + 58),
            ])
            let tone =
                dice.chance(0.5) ? Ink.hex(0x5A3010, dice.roll(0.02...0.16)) : Ink.hex(0xFFD9A0, dice.roll(0.02...0.13))
            easel.fill(plank, tone)
            easel.saved {
                easel.context.addPath(plank)
                easel.context.clip()
                for _ in 0..<26 {
                    let y = line + dice.roll(0...58)
                    let start = dice.roll(-80...size.width)
                    let length = dice.roll(60...300)
                    let path = CGMutablePath()
                    path.move(to: point(start, y + start * slope))
                    let end = start + length
                    path.addCurve(
                        to: point(end, y + end * slope + dice.roll(-2...2)),
                        control1: point(start + length * 0.3, y + (start + length * 0.3) * slope + dice.roll(-4...4)),
                        control2: point(start + length * 0.7, y + (start + length * 0.7) * slope + dice.roll(-4...4)))
                    easel.stroke(path, Ink.hex(0x4A2608, dice.roll(0.05...0.2)), dice.roll(0.4...1.3))
                }
            }
            let seam = CGMutablePath()
            seam.addLines(between: [point(0, line), point(size.width, line - drop)])
            easel.stroke(seam, Ink.hex(0x3A1C06, 0.55), 1.2)
            let edge = CGMutablePath()
            edge.addLines(between: [point(0, line + 1.2), point(size.width, line - drop + 1.2)])
            easel.stroke(edge, Ink.hex(0xFFE2B0, 0.28), 0.8)
            line += 58
        }
        for column in 0..<2 {
            for row in 0..<3 {
                let x = 40 + CGFloat(column) * 128 + CGFloat(row) * 66
                let y = -40 + CGFloat(row) * 126 + CGFloat(column) * 20
                let pane = Marks.polygon([
                    point(x, y), point(x + 112, y + 17), point(x + 172, y + 132), point(x + 60, y + 115),
                ])
                easel.soft(pane, Ink.hex(0xFFE7B4, 0.34), blur: 9)
            }
        }
    }

    private func drawHouse(_ easel: Easel, _ house: House, isSelected: Bool, time: Double) {
        var dice = Dice(house.name)
        let wide = dice.roll(40...48)
        let deepness = dice.roll(34...42)
        let floors = 2 + dice.pick(3)
        let eave = 27 + CGFloat(floors) * 14
        let gable = dice.roll(20...26)
        let style = dice.pick(5)
        let ridge = eave + gable * 0.82
        let clay = !house.isRunning
        let profile = gableProfile(style, wide: wide, eave: eave, gable: gable)
        easel.placed(
            CGAffineTransform(translationX: -(wide + deepness) * across.x / 2, y: (deepness - wide) * across.y / 2 + 6)
        ) {
            let ground = Marks.polygon([
                spot(-2, -3, 0), spot(wide + 3, -3, 0), spot(wide + 66, deepness * 0.5, 0),
                spot(wide + 62, deepness + 22, 0),
                spot(4, deepness, 0),
            ])
            easel.soft(ground, Ink.hex(0x2C1200, 0.5), blur: 7)
            easel.soft(
                Marks.polygon([
                    spot(-1, -2, 0), spot(wide + 2, -2, 0), spot(wide + 2, deepness, 0), spot(0, deepness, 0),
                ]),
                Ink.hex(0x1E0C00, 0.75), blur: 3)
            if house.isRunning { drawSpill(easel, wide: wide) }

            easel.placed(side(wide)) {
                let wall = CGPath(rect: CGRect(x: 0, y: -eave, width: deepness, height: eave), transform: nil)
                let shades = clay ? [0xA9927C, 0x8E7763] : [0xC9D5E6, 0x9FB2CE]
                easel.gradient(wall, shades.map { Ink.hex($0) }, from: point(0, -eave), to: point(deepness, 0))
                guard !clay else { return }
                for floor in 0..<floors {
                    let y = -eave + 9 + CGFloat(floor) * 14
                    drawBrushWindow(easel, CGRect(x: deepness * 0.24, y: y, width: 6.5, height: 9), isLit: true, &dice)
                    drawBrushWindow(easel, CGRect(x: deepness * 0.62, y: y, width: 6.5, height: 9), isLit: true, &dice)
                }
                let skirt = Marks.gouge(point(0, -3), point(deepness, -3), 3, &dice)
                easel.fill(skirt, cobalt.copy(alpha: 0.5)!)
            }

            let roof = Marks.polygon([
                spot(wide + 2, 0, eave - 2), spot(wide + 2, deepness + 1, eave - 2),
                spot(wide / 2, deepness + 1, ridge),
                spot(wide / 2, 0, ridge),
            ])
            let tones = clay ? [0xB8A08A, 0x9A826D] : [0x3C63B8, 0x1B3A8A]
            easel.gradient(
                roof, tones.map { Ink.hex($0) }, from: spot(wide / 2, 0, ridge), to: spot(wide, deepness, eave))
            if !clay {
                easel.saved {
                    easel.context.addPath(roof)
                    easel.context.clip()
                    for course in 0..<7 {
                        let fall = CGFloat(course) / 6.5
                        for tile in 0..<9 {
                            let back = (CGFloat(tile) + (course.isMultiple(of: 2) ? 0 : 0.5)) * 5
                            let along = wide / 2 + (wide / 2 + 2) * fall
                            let up = ridge + (eave - ridge) * fall
                            let start = spot(along, back, up)
                            let scallop = CGMutablePath()
                            scallop.move(to: start)
                            scallop.addQuadCurve(
                                to: spot(along, back + 5, up), control: spot(along + 4.4, back + 2.5, up - 5))
                            easel.stroke(scallop, Ink.hex(0xDCE8FA, dice.roll(0.35...0.75)), 0.8)
                        }
                    }
                }
                let shine = CGMutablePath()
                shine.addLines(between: [
                    spot(wide / 2 + 5, 8, ridge - 5), spot(wide / 2 + 5, deepness * 0.72, ridge - 5),
                ])
                easel.stroke(shine, Ink.hex(0xFFFFFF, 0.55), 2)
            }
            drawChimney(easel, along: wide * 0.62, back: deepness * 0.68, base: ridge - 8, clay: clay)
            if house.isRunning {
                drawSteam(easel, from: spot(wide * 0.62, deepness * 0.68, ridge + 9), seed: house.name, time: time)
            }

            for layer in stride(from: CGFloat(4), through: 0.5, by: -0.5) {
                easel.placed(front(layer)) {
                    easel.fill(Marks.polygon(profile), Ink.hex(clay ? 0x927B67 : isSelected ? 0xC98F1F : 0xB4C4DA))
                }
            }
            easel.placed(front()) {
                drawFacade(
                    easel, profile, wide: wide, eave: eave, floors: floors, gable: gable, clay: clay, time: time, &dice)
                let rim = Marks.polygon(profile)
                easel.stroke(rim, isSelected ? gold : Ink.hex(0xFFFFFF, clay ? 0.25 : 0.95), isSelected ? 2.4 : 1.1)
                if isSelected { easel.stroke(rim, Ink.hex(0xFFE9A8), 0.8) }
            }
            let corner = CGMutablePath()
            corner.addLines(between: [spot(wide, 0, 1), spot(wide, 0, eave - 1)])
            easel.stroke(corner, isSelected ? gold : Ink.hex(0xFFFFFF, clay ? 0.2 : 0.9), isSelected ? 2 : 1.4)
        }
    }

    private func gableProfile(_ style: Int, wide: CGFloat, eave: CGFloat, gable: CGFloat) -> [CGPoint] {
        let half: [CGPoint]
        switch style {
        case 0:
            half = (0..<4).flatMap { step -> [CGPoint] in
                let inset = CGFloat(step) * wide * 0.115
                let base = eave + gable * CGFloat(step) / 4
                return [point(inset, -base), point(inset, -(base + gable / 4 + 1))]
            }
        case 1:
            half = curve([
                point(0, -eave), point(3, -eave - gable * 0.12), point(wide * 0.2, -eave - gable * 0.2),
                point(wide * 0.27, -eave - gable * 0.48), point(wide * 0.29, -eave - gable * 0.86),
                point(wide * 0.38, -eave - gable * 0.94), point(wide * 0.5, -eave - gable * 1.14),
            ])
        case 2:
            half = curve([
                point(0, -eave), point(wide * 0.06, -eave - gable * 0.28), point(wide * 0.2, -eave - gable * 0.42),
                point(wide * 0.26, -eave - gable * 0.74), point(wide * 0.36, -eave - gable * 1.0),
                point(wide * 0.5, -eave - gable * 1.08),
            ])
        case 3:
            half = [
                point(0, -eave), point(wide * 0.36, -eave - gable * 0.86), point(wide * 0.36, -eave - gable * 1.1),
            ]
        default:
            half = [
                point(0, -eave - 3), point(-2, -eave - 4), point(-2, -eave - 8), point(wide * 0.24, -eave - 8),
                point(wide * 0.24, -eave - gable * 0.92), point(wide * 0.5, -eave - gable * 1.15),
            ]
        }
        return [point(0, 0)] + half + half.reversed().map { point(wide - $0.x, $0.y) } + [point(wide, 0)]
    }

    private func curve(_ points: [CGPoint]) -> [CGPoint] {
        var smooth: [CGPoint] = []
        for index in 0..<(points.count - 1) {
            let before = points[max(0, index - 1)]
            let start = points[index]
            let end = points[index + 1]
            let after = points[min(points.count - 1, index + 2)]
            for step in 0..<6 {
                let t = CGFloat(step) / 6
                func blend(_ a: CGFloat, _ b: CGFloat, _ c: CGFloat, _ d: CGFloat) -> CGFloat {
                    let first = 2 * b + (c - a) * t
                    return (first + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t * t * t) / 2
                }
                smooth.append(point(blend(before.x, start.x, end.x, after.x), blend(before.y, start.y, end.y, after.y)))
            }
        }
        return smooth + points.suffix(1)
    }

    private func drawFacade(
        _ easel: Easel, _ profile: [CGPoint], wide: CGFloat, eave: CGFloat, floors: Int, gable: CGFloat, clay: Bool,
        time: Double, _ dice: inout Dice
    ) {
        let shape = Marks.polygon(profile)
        let shades = clay ? [0xD3BFA8, 0xB9A189] : [0xFFFFFF, 0xE6EDF5]
        easel.gradient(shape, shades.map { Ink.hex($0) }, from: point(0, -eave - gable), to: point(wide, 0))
        easel.saved {
            easel.context.addPath(shape)
            easel.context.clip()
            if clay {
                for _ in 0..<70 {
                    let speck = CGRect(
                        x: dice.roll(0...wide), y: -dice.roll(0...(eave + gable)), width: 0.9, height: 0.9)
                    easel.fill(CGPath(ellipseIn: speck, transform: nil), Ink.hex(0x5C4632, dice.roll(0.15...0.5)))
                }
            } else {
                for y in stride(from: CGFloat(3), to: eave, by: 5.2) {
                    let reach: CGFloat = Int(y / 5.2).isMultiple(of: 2) ? 3.6 : 2.4
                    let wash = Ink.hex(0x3E68BC, dice.roll(0.5...0.85))
                    easel.fill(Marks.gouge(point(-1, -y), point(reach, -y), 2.4, chip: 0.1, &dice), wash)
                    easel.fill(Marks.gouge(point(wide - reach, -y), point(wide + 1, -y), 2.4, chip: 0.1, &dice), wash)
                }
                drawGarland(easel, from: 4, to: wide - 4, y: -25.5, &dice)
                drawTulip(easel, foot: point(wide / 2, -eave - gable * 0.08), size: gable * 0.72, &dice)
                for level in 1..<floors {
                    let y = -eave + CGFloat(level) * 14 + 1.4
                    easel.fill(
                        Marks.gouge(point(1, y), point(wide - 1, y), 1.1, chip: 0.1, &dice), cobalt.copy(alpha: 0.5)!)
                }
            }
        }
        let columns = wide > 44 ? 3 : 2
        let step = wide / CGFloat(columns)
        let width: CGFloat = columns == 3 ? 7.6 : 9.6
        for floor in 0..<floors {
            for column in 0..<columns {
                let x = step * (CGFloat(column) + 0.5) - width / 2
                let area = CGRect(x: x, y: -eave + 4 + CGFloat(floor) * 14, width: width, height: 10.5)
                drawBrushWindow(easel, area, isLit: !clay, clay: clay, &dice)
            }
        }
        let isDoorLeft = dice.chance(0.5)
        let door = CGRect(x: isDoorLeft ? wide * 0.15 : wide * 0.85 - 10.5, y: -18, width: 10.5, height: 18)
        let shop = CGRect(x: isDoorLeft ? wide * 0.85 - 14 : wide * 0.15, y: -16.5, width: 14, height: 10)
        drawBrushWindow(easel, shop, isLit: !clay, clay: clay, &dice)
        let arch = CGPath(roundedRect: door, cornerWidth: 4.5, cornerHeight: 4.5, transform: nil)
        easel.fill(arch, clay ? Ink.hex(0x6B5543) : deep)
        easel.stroke(arch, clay ? Ink.hex(0x8A725D) : Ink.hex(0x7FA0DC), 0.9)
        if !clay {
            easel.fill(
                CGPath(ellipseIn: CGRect(x: door.maxX - 3.6, y: -8.5, width: 1.7, height: 1.7), transform: nil), gold)
        }
    }

    private func drawTulip(_ easel: Easel, foot: CGPoint, size: CGFloat, _ dice: inout Dice) {
        let head = foot.y - size * 0.62
        let stem = Marks.gouge(foot, point(foot.x, head), 1.3, chip: 0.05, &dice)
        easel.fill(stem, cobalt)
        for side in [-1.0, 1.0] {
            let leaf = Marks.gouge(
                point(foot.x, foot.y), point(foot.x + side * size * 0.36, foot.y - size * 0.44), 2.6,
                bend: side * 2.2, chip: 0.05, &dice)
            easel.fill(leaf, cobalt.copy(alpha: 0.72)!)
            let petal = Marks.gouge(
                point(foot.x, head + 1), point(foot.x + side * size * 0.17, head - size * 0.42), 3.6,
                bend: side * 1.4, chip: 0.05, &dice)
            easel.fill(petal, cobalt.copy(alpha: 0.85)!)
        }
        easel.fill(Marks.gouge(point(foot.x, head + 1), point(foot.x, head - size * 0.4), 3, chip: 0.05, &dice), deep)
    }

    private func drawGarland(_ easel: Easel, from left: CGFloat, to right: CGFloat, y: CGFloat, _ dice: inout Dice) {
        let swag = (right - left) / 3
        for loop in 0..<3 {
            let start = left + swag * CGFloat(loop)
            let path = CGMutablePath()
            path.move(to: point(start, y))
            path.addQuadCurve(to: point(start + swag, y), control: point(start + swag / 2, y + 8))
            easel.stroke(path, cobalt.copy(alpha: 0.75)!, 1.5)
            let drop = CGRect(x: start + swag / 2 - 1.3, y: y + 3.4, width: 2.6, height: 2.6)
            easel.fill(CGPath(ellipseIn: drop, transform: nil), deep)
        }
        for knot in 0...3 {
            let bow = CGRect(x: left + swag * CGFloat(knot) - 1.2, y: y - 1.4, width: 2.4, height: 2.4)
            easel.fill(CGPath(ellipseIn: bow, transform: nil), cobalt)
        }
    }

    private func drawBrushWindow(
        _ easel: Easel, _ area: CGRect, isLit: Bool, clay: Bool = false, _ dice: inout Dice
    ) {
        let frame = Marks.rough(Marks.box(area.minX, area.minY, area.width, area.height), 0.25, step: 4, &dice)
        guard isLit else {
            easel.fill(frame, Ink.hex(0x4E3B2D))
            return easel.stroke(frame, Ink.hex(0xE2D2BE, 0.7), 0.7)
        }
        easel.glow(at: point(area.midX, area.midY), radius: area.height * 1.15, Ink.hex(0xFFB02E, 0.55))
        easel.stroke(frame, deep, 1.9)
        easel.gradient(
            frame, [Ink.hex(0xFFE58A), Ink.hex(0xFF9F1C)], from: point(area.midX, area.minY),
            to: point(area.midX, area.maxY))
        let bars = CGMutablePath()
        bars.addLines(between: [point(area.midX, area.minY), point(area.midX, area.maxY)])
        bars.addLines(between: [
            point(area.minX, area.minY + area.height * 0.42), point(area.maxX, area.minY + area.height * 0.42),
        ])
        easel.stroke(bars, deep, 0.8)
    }

    private func drawSpill(_ easel: Easel, wide: CGFloat) {
        let patch = Marks.polygon([spot(4, -2, 0), spot(wide - 4, -2, 0), spot(wide + 2, -24, 0), spot(-6, -24, 0)])
        easel.soft(patch, Ink.hex(0xFFC04A, 0.5), blur: 6)
    }

    private func drawChimney(_ easel: Easel, along: CGFloat, back: CGFloat, base: CGFloat, clay: Bool) {
        let size: CGFloat = 7
        let top = base + 16
        let left = [
            spot(along, back, base), spot(along + size, back, base - 5), spot(along + size, back, top),
            spot(along, back, top),
        ]
        let right = [
            spot(along + size, back, base - 5), spot(along + size, back + size, base - 5),
            spot(along + size, back + size, top),
            spot(along + size, back, top),
        ]
        let lid = [
            spot(along, back, top), spot(along + size, back, top), spot(along + size, back + size, top),
            spot(along, back + size, top),
        ]
        easel.fill(Marks.polygon(left), Ink.hex(clay ? 0xC4AE97 : 0xF7FAFD))
        easel.fill(Marks.polygon(right), Ink.hex(clay ? 0x927B67 : 0xA9BBD6))
        easel.fill(Marks.polygon(lid), clay ? Ink.hex(0x6B5543) : cobalt)
    }

    private func drawSteam(_ easel: Easel, from start: CGPoint, seed: String, time: Double) {
        var dice = Dice(seed + "steam")
        let offset = dice.roll(0...1)
        for puff in 0..<4 {
            let age = (CGFloat(puff) / 4 + offset + CGFloat(time) / 4).truncatingRemainder(dividingBy: 1)
            let size = 2.5 + age * 6
            let center = point(start.x + sin(age * 5 + offset * 6) * 3 + age * 5, start.y - age * 26)
            easel.glow(at: center, radius: size * 1.5, Ink.hex(0xFFFFFF, 0.75 * sin(.pi * min(1, age + 0.12))))
        }
    }

    private func drawMill(_ easel: Easel, _ house: House, isSelected: Bool, time: Double) {
        var dice = Dice(house.name)
        let clay = !house.isRunning
        let bottom: CGFloat = 25
        let top: CGFloat = 15
        let tall = dice.roll(62...72)
        let squash: CGFloat = 0.42
        easel.placed(CGAffineTransform(translationX: 0, y: 2)) {
            let shadow = Marks.polygon([point(-20, 6), point(12, 12), point(84, -18), point(76, -36), point(6, -10)])
            easel.soft(shadow, Ink.hex(0x2C1200, 0.5), blur: 7)
            easel.soft(
                CGPath(ellipseIn: CGRect(x: -27, y: -11, width: 54, height: 25), transform: nil),
                Ink.hex(0x1E0C00, 0.75), blur: 3)
            let body = CGMutablePath()
            body.move(to: point(-top, -tall))
            body.addLine(to: point(-bottom, 0))
            for step in 0...20 {
                let angle = CGFloat.pi * (1 - CGFloat(step) / 20)
                body.addLine(to: point(cos(angle) * bottom, sin(angle) * bottom * squash))
            }
            body.addLine(to: point(top, -tall))
            body.closeSubpath()
            let shades = clay ? [0xB8A08A, 0xD3BFA8, 0xB49C85, 0x8E7763] : [0xDCE6F2, 0xFFFFFF, 0xD3DFEE, 0x93A9CA]
            easel.gradient(body, shades.map { Ink.hex($0) }, from: point(-bottom, 0), to: point(bottom, 0))
            if !clay {
                for band in [0.04, 0.12, 0.5, 0.9] {
                    let y = -tall * band
                    let radius = bottom + (top - bottom) * band
                    let ring = arc(radius: radius, y: y, squash: squash)
                    easel.stroke(
                        ring, cobalt.copy(alpha: band == 0.12 ? 0.55 : 0.9)!, band == 0.04 ? 4 : band == 0.5 ? 2 : 1.6)
                }
                for step in 0..<7 {
                    let angle = .pi * (0.12 + CGFloat(step) * 0.127)
                    let center = point(cos(angle) * 20.6, -tall * 0.36 + sin(angle) * 20.6 * squash)
                    let leaf = Marks.gouge(
                        point(center.x - 2.5, center.y + 4), point(center.x + 2.5, center.y - 4), 2.6, bend: 1.4, &dice)
                    easel.fill(leaf, cobalt.copy(alpha: 0.8)!)
                }
            }
            drawBrushWindow(easel, CGRect(x: -12, y: -47, width: 8, height: 10), isLit: !clay, &dice)
            drawBrushWindow(easel, CGRect(x: 4, y: -46, width: 7, height: 10), isLit: !clay, &dice)
            let door = CGPath(
                roundedRect: CGRect(x: -10, y: -10, width: 11, height: 18), cornerWidth: 5, cornerHeight: 5,
                transform: nil)
            easel.fill(door, clay ? Ink.hex(0x6B5543) : deep)
            let cap = CGMutablePath()
            cap.move(to: point(-top - 3, -tall + 1))
            cap.addCurve(
                to: point(top + 3, -tall + 1), control1: point(-top, -tall - 30), control2: point(top, -tall - 30))
            cap.addQuadCurve(to: point(-top - 3, -tall + 1), control: point(0, -tall + 13))
            cap.closeSubpath()
            let tones = clay ? [0xB8A08A, 0x927B67] : [0x4A72C6, 0x17357F]
            easel.gradient(cap, tones.map { Ink.hex($0) }, from: point(-top, -tall - 18), to: point(top, -tall))
            if !clay {
                let shine = CGMutablePath()
                shine.move(to: point(-9, -tall - 8))
                shine.addQuadCurve(to: point(1, -tall - 17), control: point(-7, -tall - 15))
                easel.stroke(shine, Ink.hex(0xFFFFFF, 0.8), 1.8)
            }
            if isSelected {
                easel.stroke(body, gold, 2.2)
                easel.stroke(cap, gold, 2.2)
            }
            drawSails(
                easel, hub: point(-10, -tall - 4), clay: clay, isSelected: isSelected,
                turn: dice.roll(0...1.5) + (clay ? 0 : CGFloat(time) / 8 * .pi))
        }
    }

    private func arc(radius: CGFloat, y: CGFloat, squash: CGFloat) -> CGPath {
        let path = CGMutablePath()
        path.addLines(
            between: (0...20).map { step in
                let angle = CGFloat.pi * CGFloat(step) / 20
                return point(cos(angle) * radius, y + sin(angle) * radius * squash)
            })
        return path
    }

    private func drawSails(_ easel: Easel, hub: CGPoint, clay: Bool, isSelected: Bool, turn: CGFloat) {
        let plane = CGAffineTransform(a: across.x, b: across.y, c: 0, d: 1, tx: hub.x, ty: hub.y)
        let line = clay ? Ink.hex(0x7A6350) : deep
        easel.placed(plane.rotated(by: turn)) {
            for arm in 0..<4 {
                easel.placed(CGAffineTransform(rotationAngle: CGFloat(arm) * .pi / 2)) {
                    let cloth = CGRect(x: 1, y: -34, width: 8.5, height: 25)
                    easel.fill(CGPath(rect: cloth, transform: nil), Ink.hex(clay ? 0xCDB8A1 : 0xFFFFFF, 0.93))
                    let lattice = CGMutablePath()
                    lattice.addRect(cloth)
                    for y in stride(from: cloth.minY + 5, to: cloth.maxY, by: 5) {
                        lattice.addLines(between: [point(cloth.minX, y), point(cloth.maxX, y)])
                    }
                    lattice.addLines(between: [point(cloth.midX, cloth.minY), point(cloth.midX, cloth.maxY)])
                    easel.stroke(lattice, clay ? line : cobalt, 0.7)
                    let spar = CGMutablePath()
                    spar.addLines(between: [.zero, point(0, -36)])
                    easel.stroke(spar, isSelected ? gold : line, 2)
                }
            }
        }
        let knob = CGRect(x: hub.x - 3, y: hub.y - 3, width: 6, height: 6)
        easel.fill(CGPath(ellipseIn: knob, transform: nil), clay ? line : gold)
    }

    private func drawPlaque(_ easel: Easel, _ house: House, at top: CGPoint, limit: CGFloat, isSelected: Bool) {
        let letters = Lettering("Baskerville-SemiBoldItalic", 13).shrunk(for: house.name, to: limit - 14)
        let digits = Lettering("Baskerville-SemiBold", 10.5)
        let title = letters.fitted(house.name, to: limit - 14)
        let port = String(house.port)
        let wide = max(letters.width(title), digits.width(port)) + 16
        let area = CGRect(x: top.x - wide / 2, y: top.y, width: wide, height: 30)
        let tile = CGPath(roundedRect: area, cornerWidth: 3.5, cornerHeight: 3.5, transform: nil)
        easel.soft(CGPath(rect: area.offsetBy(dx: 2, dy: 3), transform: nil), Ink.hex(0x2C1200, 0.55), blur: 3)
        let base = CGPath(
            roundedRect: area.offsetBy(dx: 0, dy: 1.8), cornerWidth: 3.5, cornerHeight: 3.5, transform: nil)
        easel.fill(base, Ink.hex(house.isRunning ? 0x9DB0CC : 0x84705D))
        let shades = house.isRunning ? [0xFFFFFF, 0xEAF0F7] : [0xD8C6B1, 0xC3AE97]
        easel.gradient(tile, shades.map { Ink.hex($0) }, from: point(0, area.minY), to: point(0, area.maxY))
        let border = CGPath(roundedRect: area.insetBy(dx: 2, dy: 2), cornerWidth: 2, cornerHeight: 2, transform: nil)
        easel.stroke(
            border, isSelected ? gold : house.isRunning ? Ink.hex(0x6E90D2) : Ink.hex(0x9A836D), isSelected ? 2 : 0.7)
        let color = house.isRunning ? deep : Ink.hex(0x4B3727)
        easel.fill(letters.path(title, centeredAt: point(top.x, top.y + 14)), color)
        easel.fill(digits.path(port, centeredAt: point(top.x, top.y + 25)), house.isRunning ? cobalt : color)
    }

    private func drawEmpty(_ easel: Easel, _ height: CGFloat) {
        var dice = Dice("brush")
        let dish = CGRect(x: 118, y: 92, width: 92, height: 50)
        easel.soft(CGPath(ellipseIn: dish.offsetBy(dx: 12, dy: 8), transform: nil), Ink.hex(0x2C1200, 0.6), blur: 6)
        easel.fill(CGPath(ellipseIn: dish.offsetBy(dx: 0, dy: 5), transform: nil), Ink.hex(0x9DB0CC))
        easel.gradient(
            CGPath(ellipseIn: dish, transform: nil), [Ink.hex(0xFFFFFF), Ink.hex(0xD9E4F1)], from: dish.origin,
            to: point(dish.maxX, dish.maxY))
        easel.stroke(CGPath(ellipseIn: dish.insetBy(dx: 6, dy: 4), transform: nil), cobalt, 1.2)
        let paint = CGPath(ellipseIn: dish.insetBy(dx: 17, dy: 10), transform: nil)
        easel.gradient(
            paint, [Ink.hex(0x4A72C6), Ink.hex(0x142A66)], from: point(dish.minX, dish.minY),
            to: point(dish.maxX, dish.maxY))
        easel.fill(Marks.gouge(point(142, 111), point(168, 107), 3, bend: -2, &dice), Ink.hex(0xFFFFFF, 0.7))
        let handle = Marks.gouge(point(238, 150), point(398, 82), 7, chip: 0.03, &dice)
        easel.soft(Marks.gouge(point(246, 160), point(406, 94), 8, &dice), Ink.hex(0x2C1200, 0.6), blur: 4)
        easel.fill(handle, deep)
        easel.stroke(Marks.gouge(point(264, 136), point(350, 100), 0.5, chip: 0, &dice), Ink.hex(0x9DB8EE, 0.8), 0.8)
        easel.fill(Marks.gouge(point(228, 154), point(256, 142), 9, chip: 0.03, &dice), gold)
        easel.fill(Marks.gouge(point(202, 168), point(238, 150), 11, bend: 1.5, &dice), Ink.hex(0x4B2E18))
        easel.fill(Marks.gouge(point(198, 170), point(218, 160), 7, bend: 1.5, &dice), cobalt)
        let letters = Lettering("Baskerville-SemiBoldItalic", 17)
        let area = CGRect(x: width / 2 - 92, y: height - 96, width: 184, height: 42)
        let tile = CGPath(roundedRect: area, cornerWidth: 4, cornerHeight: 4, transform: nil)
        easel.soft(CGPath(rect: area.offsetBy(dx: 3, dy: 4), transform: nil), Ink.hex(0x2C1200, 0.55), blur: 4)
        easel.fill(
            CGPath(roundedRect: area.offsetBy(dx: 0, dy: 2.4), cornerWidth: 4, cornerHeight: 4, transform: nil),
            Ink.hex(0x9DB0CC))
        easel.gradient(
            tile, [Ink.hex(0xFFFFFF), Ink.hex(0xEAF0F7)], from: area.origin, to: point(area.minX, area.maxY))
        easel.stroke(
            CGPath(roundedRect: area.insetBy(dx: 3, dy: 3), cornerWidth: 2, cornerHeight: 2, transform: nil),
            Ink.hex(0x6E90D2), 0.9)
        easel.fill(letters.path("Nothing is running", centeredAt: point(width / 2, area.midY + 5.5)), deep)
    }
}
