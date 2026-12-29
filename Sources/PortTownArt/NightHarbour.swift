import CoreGraphics
import Foundation

public struct NightHarbour: TownLook {
    public let name = "night-harbour"

    private let width: CGFloat = 520
    private let margin: CGFloat = 12
    private let wall: CGFloat = 33
    private let sea: CGFloat = 68
    private let sky: CGFloat = 74

    private let ink = Ink.hex(0x12161D)
    private let night = Ink.hex(0x23465A)
    private let dusk = Ink.hex(0x3D6B7C)
    private let paper = Ink.hex(0xEFE4CB)
    private let lamp = Ink.hex(0xF5B52E)

    public init() {}

    public func size(for town: Town) -> CGSize {
        let plan = Plan(town, width: width - margin * 2)
        let hill = plan.rows.isEmpty ? 120 : CGFloat(plan.rows.count) * (plan.tallest + wall)
        return CGSize(width: width, height: margin * 2 + sky + hill + sea)
    }

    public func draw(_ town: Town, on easel: Easel, time: Double) {
        let size = size(for: town)
        let plan = Plan(town, width: width - margin * 2)
        let shore = size.height - margin - sea
        var dice = Dice("harbour")
        let moon = CGPoint(x: width * 0.8, y: margin + 46)
        easel.fill(CGPath(rect: CGRect(origin: .zero, size: size), transform: nil), paper)
        let block = Marks.rough(
            Marks.box(margin, margin, width - margin * 2, size.height - margin * 2), 0.9, step: 9, &dice)
        easel.fill(block, ink)
        easel.saved {
            easel.context.addPath(block)
            easel.context.clip()
            drawSky(easel, moon: moon, to: shore)
            drawHill(easel, plan, shore: shore)
            drawSea(easel, plan, moon: moon, from: shore, to: size.height, time: time)
            for (level, row) in plan.rows.enumerated().reversed() {
                let ground = shore - wall - CGFloat(level) * (plan.tallest + wall)
                for slot in row where town.houses[slot.index].kind == .database && town.houses[slot.index].isRunning {
                    drawBeam(easel, plan, at: CGPoint(x: slot.x, y: ground), seed: slot.index, time: time)
                }
            }
            for (level, row) in plan.rows.enumerated().reversed() {
                let ground = shore - wall - CGFloat(level) * (plan.tallest + wall)
                drawWall(easel, plan, level: level, ground: ground)
                for slot in row {
                    let house = town.houses[slot.index]
                    let place = CGPoint(x: slot.x, y: ground)
                    let isSelected = town.selected == slot.index
                    switch house.kind {
                    case .project: drawHouse(easel, plan, house, at: place, isSelected: isSelected, time: time)
                    case .database: drawLighthouse(easel, plan, house, at: place, isSelected: isSelected)
                    }
                }
            }
            for (level, row) in plan.rows.enumerated() {
                let ground = shore - wall - CGFloat(level) * (plan.tallest + wall)
                for slot in row {
                    let place = CGPoint(x: slot.x, y: ground)
                    drawLabel(easel, plan, town.houses[slot.index], at: place, isSelected: town.selected == slot.index)
                }
            }
            if town.houses.isEmpty { drawEmptySign(easel, shore: shore) }
            drawBoat(easel, at: CGPoint(x: boatPlace(plan), y: shore + 47), time: time)
        }
    }
}

extension NightHarbour {
    struct Slot {
        let index: Int
        let x: CGFloat
    }

    struct Plan {
        let rows: [[Slot]]
        let slotWidth: CGFloat
        let houseWidth: CGFloat
        let tallest: CGFloat
        let lit: Set<Int>

        init(_ town: Town, width: CGFloat) {
            let count = town.houses.count
            let levels = count == 0 ? 0 : town.isSingleRow || count < 3 ? 1 : count < 7 ? 2 : count < 19 ? 3 : 4
            let bottom = levels == 0 ? 1 : (count + levels * (levels - 1) / 2 + levels - 1) / levels
            let slot = min(124, (width - 26) / CGFloat(bottom))
            var rows: [[Slot]] = []
            var next = 0
            for level in 0..<levels {
                let amount = min(count - next, max(1, bottom - level))
                let lean: CGFloat = levels > 1 ? (level.isMultiple(of: 2) ? -5 : 7) : 0
                let left = 12 + width / 2 - slot * CGFloat(amount - 1) / 2 + lean
                rows.append((0..<amount).map { Slot(index: next + $0, x: left + slot * CGFloat($0)) })
                next += amount
            }
            self.rows = rows
            slotWidth = slot
            houseWidth = min(76, slot * 0.68)
            tallest = houseWidth * 1.72
            lit = Set(town.houses.indices.filter { town.houses[$0].isRunning })
        }
    }

    private func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    private func boatPlace(_ plan: Plan) -> CGFloat {
        guard let row = plan.rows.first, row.count > 1 else { return width * 0.2 }
        return (row[0].x + row[1].x) / 2
    }

    private func drawSky(_ easel: Easel, moon: CGPoint, to shore: CGFloat) {
        var dice = Dice("sky")
        easel.fill(CGPath(rect: CGRect(x: 0, y: 0, width: width, height: shore), transform: nil), night)
        var radius: CGFloat = 27
        while radius < 560 {
            var angle = dice.roll(0...0.4)
            while angle < .pi * 2 {
                let sweep = dice.roll(13...34) / radius
                let start = point(moon.x + cos(angle) * radius, moon.y + sin(angle) * radius)
                let end = point(moon.x + cos(angle + sweep) * radius, moon.y + sin(angle + sweep) * radius)
                let near = max(0, 1 - radius / 210)
                let color = dice.chance(near * 0.95) ? paper : dice.chance(0.3) ? dusk : ink
                let bend = -radius * (1 - cos(sweep / 2))
                let mark = Marks.gouge(start, end, dice.roll(1.2...2.6) + near, bend: bend, &dice)
                if start.y < shore { easel.fill(mark, color) }
                angle += sweep + dice.roll(3...8) / radius
            }
            radius += dice.roll(5.2...6.6)
        }
        let disc = (0..<26).map { step in
            let angle = CGFloat(step) / 26 * .pi * 2
            return point(moon.x + cos(angle) * 19, moon.y + sin(angle) * 19)
        }
        easel.fill(Marks.rough(disc, 0.5, &dice), paper)
        for crater in [point(-6, -4), point(5, 5), point(3, -9)] {
            let start = point(moon.x + crater.x - 3, moon.y + crater.y)
            easel.fill(Marks.gouge(start, point(start.x + 7, start.y + 1), 1.5, bend: 1.5, &dice), dusk)
        }
    }

    private func outline(_ plan: Plan, shore: CGFloat) -> [CGPoint] {
        guard !plan.rows.isEmpty else {
            return [
                point(0, shore - 18), point(70, shore - 46), point(150, shore - 92), point(235, shore - 104),
                point(330, shore - 70), point(420, shore - 40), point(width, shore - 16), point(width, shore + 2),
                point(0, shore + 2),
            ]
        }
        var left: [CGPoint] = []
        var right: [CGPoint] = []
        for (level, row) in plan.rows.enumerated() {
            let ground = shore - wall - CGFloat(level) * (plan.tallest + wall)
            let reach = plan.slotWidth * 0.62
            let start = max(-4, row[0].x - reach - 6)
            let end = min(width + 4, row[row.count - 1].x + reach + 6)
            left += [point(start - 20, ground + wall), point(start, ground)]
            right += [point(end + 20, ground + wall), point(end, ground)]
        }
        let top = left[left.count - 1].y
        left.append(point(left[left.count - 1].x + 34, top - plan.tallest * 0.42))
        right.append(point(right[right.count - 1].x - 34, top - plan.tallest * 0.36))
        return left + right.reversed()
    }

    private func drawHill(_ easel: Easel, _ plan: Plan, shore: CGFloat) {
        var dice = Dice("hill")
        let shape = Marks.rough(outline(plan, shore: shore), 1.6, step: 10, &dice)
        easel.stroke(shape, paper, 2.4)
        easel.fill(shape, ink)
        easel.saved {
            easel.context.addPath(shape)
            easel.context.clip()
            let bounds = shape.boundingBox
            var y = bounds.minY + 8
            while y < shore {
                var x = bounds.minX + dice.roll(0...16)
                while x < bounds.maxX {
                    let length = dice.roll(6...15)
                    let mark = Marks.gouge(point(x, y), point(x + length, y - length * 0.45), 1.5, bend: 1.6, &dice)
                    easel.fill(mark, dice.chance(0.22) ? dusk : night)
                    x += length + dice.roll(5...20)
                }
                y += 8
            }
        }
        for tree in trees(plan, shore: shore) {
            drawTree(easel, at: tree.0, height: tree.1)
        }
    }

    private func trees(_ plan: Plan, shore: CGFloat) -> [(CGPoint, CGFloat)] {
        guard !plan.rows.isEmpty else {
            return [
                (point(142, shore - 84), 38), (point(158, shore - 90), 50), (point(322, shore - 68), 34),
                (point(410, shore - 38), 28),
            ]
        }
        return plan.rows.enumerated().flatMap { level, row -> [(CGPoint, CGFloat)] in
            let ground = shore - wall - CGFloat(level) * (plan.tallest + wall) + 3
            let left = row[0].x - plan.slotWidth * 0.62
            let right = row[row.count - 1].x + plan.slotWidth * 0.62
            return [
                (point(left + 2, ground), plan.tallest * 0.52), (point(left - 9, ground + 6), plan.tallest * 0.36),
                (point(right, ground), plan.tallest * 0.42),
            ].filter { $0.0.x > 22 && $0.0.x < width - 22 }
        }
    }

    private func drawTree(_ easel: Easel, at root: CGPoint, height: CGFloat) {
        var dice = Dice("tree\(Int(root.x))\(Int(root.y))")
        let half = height * 0.17
        let shape = [
            point(root.x, root.y - height), point(root.x + half * 0.7, root.y - height * 0.6),
            point(root.x + half, root.y - height * 0.25), point(root.x + half * 0.4, root.y),
            point(root.x - half * 0.4, root.y), point(root.x - half, root.y - height * 0.25),
            point(root.x - half * 0.7, root.y - height * 0.6),
        ]
        let path = Marks.rough(shape, 0.9, step: 5, &dice)
        easel.stroke(path, paper, 1.6)
        easel.fill(path, ink)
        for step in 1..<Int(height / 6) {
            let y = root.y - CGFloat(step) * 6
            let reach = half * 0.75 * min(1, (root.y - y) < height * 0.25 ? 1 : (y - root.y + height) / height * 1.3)
            easel.fill(Marks.gouge(point(root.x, y), point(root.x + reach, y - 5), 1.3, &dice), paper)
        }
    }

    private func drawWall(_ easel: Easel, _ plan: Plan, level: Int, ground: CGFloat) {
        var dice = Dice("wall\(level)")
        let row = plan.rows[level]
        let left = max(margin - 2, row[0].x - plan.slotWidth * 0.62)
        let right = min(width - margin + 2, row[row.count - 1].x + plan.slotWidth * 0.62)
        let shape = [
            point(left, ground), point(right, ground), point(right + 12, ground + wall),
            point(left - 12, ground + wall),
        ]
        easel.fill(Marks.rough(shape, 0.8, step: 11, &dice), ink)
        var x = left - 2
        while x < right {
            let length = dice.roll(18...42)
            let end = min(right + 2, x + length)
            easel.fill(Marks.gouge(point(x, ground), point(end, ground + dice.roll(-0.6...0.6)), 2.8, &dice), paper)
            x += length + 1.5
        }
    }

    private func drawLabel(_ easel: Easel, _ plan: Plan, _ house: House, at place: CGPoint, isSelected: Bool) {
        var dice = Dice(house.name + "label")
        let letters = Lettering("Rockwell-Bold", 11).shrunk(for: house.name, to: plan.slotWidth - 7)
        let digits = Lettering("Rockwell-Bold", 9.5)
        let title = letters.fitted(house.name, to: plan.slotWidth - 7)
        let color = isSelected ? ink : house.isRunning ? paper : Ink.hex(0x9DB0B4)
        if isSelected {
            let half = letters.width(title) / 2 + 7
            let plate = Marks.box(place.x - half, place.y + 4, half * 2, 27)
            easel.fill(Marks.rough(plate, 0.8, &dice), lamp)
        }
        easel.fill(letters.path(title, centeredAt: point(place.x, place.y + 15.5)), color)
        let port = digits.path(String(house.port), centeredAt: point(place.x, place.y + 27))
        easel.fill(port, isSelected ? ink : house.isRunning ? lamp : Ink.hex(0x8299A0))
    }

    private func drawHouse(
        _ easel: Easel, _ plan: Plan, _ house: House, at place: CGPoint, isSelected: Bool, time: Double
    ) {
        var dice = Dice(house.name)
        let wide = plan.houseWidth * dice.roll(0.74...1)
        let tall = plan.houseWidth * dice.roll(0.62...1.1)
        let roof = plan.houseWidth * dice.roll(0.4...0.54)
        let left = place.x - wide / 2
        let top = place.y - tall
        let style = dice.pick(5)
        let line = isSelected ? ink : house.isRunning ? paper : Ink.hex(0x7F98A0)
        let face = isSelected ? paper : house.isRunning ? night : ink
        let chimney = place.x + wide * (dice.chance(0.5) ? 0.24 : -0.3)
        let crown = roofShape(style, left: left, top: top, wide: wide, roof: roof)

        let stack = Marks.rough(Marks.box(chimney - 4, top - roof * 0.98, 8, roof * 0.8), 0.5, &dice)
        easel.fill(stack, ink)
        easel.stroke(stack, isSelected ? paper : line, 1.5)
        if house.isRunning {
            let rise = min(30, plan.houseWidth * 0.36)
            drawSmoke(easel, from: point(chimney, top - roof), rise: rise, seed: house.name, time: time)
        }

        let front = Marks.rough(Marks.box(left, top, wide, tall), 0.6, &dice)
        easel.fill(front, face)
        easel.saved {
            easel.context.addPath(front)
            easel.context.clip()
            let grain = isSelected ? Ink.hex(0x23465A) : house.isRunning ? dusk : Ink.hex(0x23343E)
            drawCladding(easel, dice.pick(3), CGRect(x: left, y: top, width: wide, height: tall), grain, &dice)
        }
        easel.stroke(front, isSelected ? paper : line, house.isRunning ? 1.9 : 1.4)

        let cap = Marks.rough(crown, 0.7, &dice)
        easel.fill(cap, ink)
        easel.saved {
            easel.context.addPath(cap)
            easel.context.clip()
            drawTiles(easel, cap.boundingBox, house.isRunning ? paper : Ink.hex(0x4B626B), &dice)
        }
        easel.stroke(cap, isSelected ? paper : line, house.isRunning ? 2 : 1.4)

        drawOpenings(
            easel, CGRect(x: left, y: top, width: wide, height: tall), isRunning: house.isRunning, line: line, &dice)
        if style == 0 || style == 3 {
            let eye = Marks.box(place.x - 4, top - roof * 0.42, 8, 8)
            drawWindow(easel, eye, isLit: house.isRunning, line: house.isRunning ? paper : line, &dice)
        }
    }

    private func roofShape(_ style: Int, left: CGFloat, top: CGFloat, wide: CGFloat, roof: CGFloat) -> [CGPoint] {
        let right = left + wide
        let middle = left + wide / 2
        switch style {
        case 0: return [point(left - 5, top + 2), point(middle, top - roof), point(right + 5, top + 2)]
        case 1:
            return [
                point(left - 5, top + 2), point(left + wide * 0.16, top - roof * 0.82),
                point(right - wide * 0.16, top - roof * 0.82), point(right + 5, top + 2),
            ]
        case 2:
            return [
                point(left - 5, top + 2), point(left + wide * 0.3, top - roof * 1.02), point(right + 6, top + 2),
            ]
        case 4:
            return [
                point(left - 2, top + 2), point(left - 2, top - roof * 0.34),
                point(left + wide * 0.27, top - roof * 0.34),
                point(left + wide * 0.27, top - roof * 0.7), point(right - wide * 0.27, top - roof * 0.7),
                point(right - wide * 0.27, top - roof * 0.34), point(right + 2, top - roof * 0.34),
                point(right + 2, top + 2),
            ]
        default:
            return [
                point(left - 5, top + 2), point(left + wide * 0.13, top - roof * 0.62), point(middle, top - roof),
                point(right - wide * 0.13, top - roof * 0.62), point(right + 5, top + 2),
            ]
        }
    }

    private func drawTiles(_ easel: Easel, _ area: CGRect, _ color: CGColor, _ dice: inout Dice) {
        var y = area.minY + 5
        var isOdd = false
        while y < area.maxY {
            var x = area.minX + (isOdd ? 0 : 4)
            while x < area.maxX {
                easel.fill(Marks.gouge(point(x, y - 2.4), point(x + 1, y + 2.6), 2.1, &dice), color)
                x += dice.roll(6.4...7.8)
            }
            isOdd.toggle()
            y += 6.2
        }
    }

    private func drawCladding(
        _ easel: Easel, _ style: Int, _ area: CGRect, _ color: CGColor, _ dice: inout Dice
    ) {
        switch style {
        case 0:
            for y in stride(from: area.minY + 5, to: area.maxY, by: 5) {
                let start = point(area.minX - 2, y)
                easel.fill(Marks.gouge(start, point(area.maxX + 2, y + dice.roll(-0.8...0.8)), 1.7, &dice), color)
            }
        case 1:
            for x in stride(from: area.minX + 5, to: area.maxX, by: 5.4) {
                let end = point(x + dice.roll(-0.8...0.8), area.maxY + 2)
                easel.fill(Marks.gouge(point(x, area.minY - 2), end, 1.7, &dice), color)
            }
        default:
            var shift: CGFloat = 0
            for y in stride(from: area.minY + 5, to: area.maxY, by: 5.5) {
                for x in stride(from: area.minX + shift, to: area.maxX, by: 11) {
                    easel.fill(Marks.gouge(point(x + 1, y), point(x + 8.5, y), 2, &dice), color)
                }
                shift = shift == 0 ? -5 : 0
            }
        }
    }

    private func drawOpenings(
        _ easel: Easel, _ area: CGRect, isRunning: Bool, line: CGColor, _ dice: inout Dice
    ) {
        let columns = area.width > 56 ? 3 : 2
        let floors = area.height > 60 ? 3 : 2
        let step = area.width / CGFloat(columns)
        let rise = area.height / CGFloat(floors)
        let door = dice.pick(columns)
        let glass = CGSize(width: min(13, step * 0.52), height: min(15, rise * 0.56))
        for floor in 0..<floors {
            for column in 0..<columns {
                let x = area.minX + step * (CGFloat(column) + 0.5)
                if floor == floors - 1, column == door {
                    let height = min(23, rise * 0.86)
                    let frame = Marks.box(x - 5, area.maxY - height, 10, height)
                    easel.fill(Marks.rough(frame, 0.4, &dice), ink)
                    easel.stroke(Marks.rough(frame, 0.4, &dice), line, 1.3)
                    if isRunning {
                        easel.fill(Marks.polygon(Marks.box(x - 2.5, area.maxY - height + 3, 5, 5)), lamp)
                    }
                    continue
                }
                let y = area.minY + rise * CGFloat(floor) + rise * 0.24
                let frame = Marks.box(x - glass.width / 2, y, glass.width, glass.height)
                drawWindow(easel, frame, isLit: isRunning, line: line, &dice)
            }
        }
    }

    private func drawWindow(
        _ easel: Easel, _ frame: [CGPoint], isLit: Bool, line: CGColor, _ dice: inout Dice
    ) {
        let shape = Marks.rough(frame, 0.45, &dice)
        let area = shape.boundingBox
        easel.fill(shape, ink)
        easel.stroke(shape, isLit ? ink : line, isLit ? 2.6 : 1)
        if isLit {
            let print = Marks.rough(frame.map { point($0.x + 0.6, $0.y - 0.4) }, 0.5, &dice)
            easel.fill(print, lamp)
            let middle = area.midX
            easel.fill(Marks.gouge(point(middle, area.minY), point(middle, area.maxY), 1.3, &dice), ink)
            easel.fill(Marks.gouge(point(area.minX, area.midY), point(area.maxX, area.midY), 1.3, &dice), ink)
        } else {
            easel.fill(Marks.gouge(point(area.minX, area.minY), point(area.maxX, area.maxY), 1.3, &dice), line)
            easel.fill(Marks.gouge(point(area.maxX, area.minY), point(area.minX, area.maxY), 1.3, &dice), line)
        }
    }

    private func drawSmoke(_ easel: Easel, from start: CGPoint, rise: CGFloat, seed: String, time: Double) {
        var dice = Dice(seed + "smoke")
        let offset = dice.roll(0...1)
        for puff in 0..<4 {
            let age = (CGFloat(puff) / 4 + offset + CGFloat(time) / 4).truncatingRemainder(dividingBy: 1)
            let y = start.y - 3 - age * rise
            let x = start.x + sin(age * 5 + offset * 6) * 4 + age * 9
            let size = 4 + sin(age * .pi) * 8
            let mark = Marks.gouge(
                point(x - size / 2, y + 1), point(x + size / 2, y - 2), 3.4 * (1.15 - age), bend: -2.4, &dice)
            easel.fill(mark, paper)
        }
    }

    private func towerSize(_ plan: Plan) -> CGSize {
        CGSize(width: plan.houseWidth * 0.46, height: plan.houseWidth * 1.16)
    }

    private func drawBeam(_ easel: Easel, _ plan: Plan, at place: CGPoint, seed: Int, time: Double) {
        var dice = Dice("beam\(seed)")
        let tower = towerSize(plan)
        let light = point(place.x, place.y - tower.height - 8)
        let turn = cos(time / 4 * .pi * 2 + Double(seed))
        for side in [-1.0, 1.0] {
            let reach = plan.houseWidth * (1.15 + 0.85 * CGFloat(side * turn))
            for ray in -3...3 {
                let spread = CGFloat(ray) * 0.085
                let start = point(light.x + side * 9, light.y + spread * 9)
                let length = reach * dice.roll(0.78...1)
                let end = point(light.x + side * (9 + length), light.y + spread * (9 + length))
                easel.fill(Marks.gouge(start, end, 2.6, &dice), lamp)
            }
        }
    }

    private func drawLighthouse(
        _ easel: Easel, _ plan: Plan, _ house: House, at place: CGPoint, isSelected: Bool
    ) {
        var dice = Dice(house.name)
        let size = towerSize(plan)
        let line = house.isRunning ? paper : Ink.hex(0x7F98A0)
        let bottom = size.width / 2
        let top = bottom * 0.64
        let body = [
            point(place.x - top, place.y - size.height), point(place.x + top, place.y - size.height),
            point(place.x + bottom, place.y), point(place.x - bottom, place.y),
        ]
        let shape = Marks.rough(body, 0.5, &dice)
        easel.fill(shape, isSelected ? paper : ink)
        easel.saved {
            easel.context.addPath(shape)
            easel.context.clip()
            let band = size.height / 7
            for step in stride(from: 0, to: 7, by: 2) {
                let y = place.y - size.height + band * CGFloat(step)
                let stripe = Marks.rough(Marks.box(place.x - bottom - 3, y, size.width + 6, band), 0.7, &dice)
                easel.fill(stripe, isSelected ? night : house.isRunning ? paper : Ink.hex(0x33474F))
            }
            for y in stride(from: place.y - size.height + 3, to: place.y, by: 4) {
                let start = point(place.x + bottom * 0.35, y)
                easel.fill(Marks.gouge(start, point(place.x + bottom, y), 1.5, &dice), ink)
            }
        }
        easel.stroke(shape, line, 1.8)
        let deck = place.y - size.height
        let room = Marks.rough(Marks.box(place.x - top * 0.72, deck - 14, top * 1.44, 13), 0.4, &dice)
        easel.fill(room, house.isRunning ? lamp : ink)
        easel.stroke(room, line, 1.4)
        easel.fill(Marks.gouge(point(place.x, deck - 14), point(place.x, deck - 1), 1.4, &dice), ink)
        easel.stroke(Marks.rough(Marks.box(place.x - top - 4, deck - 2, top * 2 + 8, 3), 0.3, &dice), line, 1.6)
        let dome = [
            point(place.x - top - 1, deck - 14), point(place.x, deck - 25), point(place.x + top + 1, deck - 14),
        ]
        easel.fill(Marks.rough(dome, 0.4, &dice), line)
        let door = Marks.box(place.x - 4, place.y - 13, 8, 13)
        easel.fill(Marks.rough(door, 0.4, &dice), ink)
        easel.stroke(Marks.rough(door, 0.4, &dice), line, 1.2)
    }

    private func drawSea(
        _ easel: Easel, _ plan: Plan, moon: CGPoint, from shore: CGFloat, to bottom: CGFloat, time: Double
    ) {
        var dice = Dice("sea")
        easel.fill(CGPath(rect: CGRect(x: 0, y: shore, width: width, height: bottom - shore), transform: nil), ink)
        var y = shore + 5
        while y < bottom {
            let depth = (y - shore) / (bottom - shore)
            var x = dice.roll(-20...0)
            while x < width {
                let length = dice.roll(14...38) * (0.6 + depth * 0.7)
                let drift = sin(time / 4 * .pi * 2 + Double(y)) * 2
                let color = dice.chance(0.24) ? dusk : night
                easel.fill(
                    Marks.gouge(point(x + drift, y), point(x + length + drift, y), 1.8 + depth, bend: 0.9, &dice), color
                )
                x += length + dice.roll(4...13)
            }
            y += 5.6 + depth * 1.6
        }
        reflect(easel, x: moon.x, from: shore, to: bottom, spread: 15, paper, time, &dice)
        for slot in plan.rows.first ?? [] where plan.lit.contains(slot.index) {
            reflect(easel, x: slot.x, from: shore, to: shore + 36, spread: plan.houseWidth * 0.26, lamp, time, &dice)
        }
    }

    private func reflect(
        _ easel: Easel, x: CGFloat, from shore: CGFloat, to bottom: CGFloat, spread: CGFloat, _ color: CGColor,
        _ time: Double, _ dice: inout Dice
    ) {
        for y in stride(from: shore + 6, to: bottom - 6, by: 5.4) {
            let fade = 1 - (y - shore) / (bottom - shore) * 0.6
            let half = spread * dice.roll(0.55...1.1) * fade
            let sway = sin(time / 4 * .pi * 4 + Double(y)) * 2.4 + dice.roll(-3...3)
            easel.fill(Marks.gouge(point(x - half + sway, y), point(x + half + sway, y), 2.8, bend: 0.7, &dice), color)
        }
    }

    private func drawBoat(_ easel: Easel, at place: CGPoint, time: Double) {
        var dice = Dice("boat")
        let sway = CGFloat(sin(time / 4 * .pi * 2)) * 0.05
        easel.placed(CGAffineTransform(translationX: place.x, y: place.y).rotated(by: sway).scaledBy(x: 0.84, y: 0.84))
        {
            let hull = [point(-24, -7), point(25, -9), point(17, 5), point(-17, 5)]
            let shape = Marks.rough(hull, 0.5, &dice)
            easel.stroke(shape, ink, 5)
            easel.fill(shape, paper)
            easel.fill(Marks.gouge(point(-19, -2), point(20, -3), 1.8, &dice), ink)
            easel.fill(Marks.gouge(point(2, -6), point(3, -42), 2.6, &dice), paper)
            let sail = Marks.rough([point(6, -39), point(22, -13), point(6, -11)], 0.5, &dice)
            easel.fill(sail, ink)
            easel.stroke(sail, paper, 1.6)
            easel.fill(Marks.gouge(point(9, -28), point(15, -14), 1.5, &dice), paper)
            easel.fill(Marks.rough(Marks.box(-12, -16, 6, 7), 0.4, &dice), lamp)
        }
    }

    private func drawEmptySign(_ easel: Easel, shore: CGFloat) {
        var dice = Dice("sign")
        let center = point(width / 2, shore - 32)
        for x in [-52.0, 52.0] {
            let post = Marks.gouge(point(center.x + x, center.y - 14), point(center.x + x, shore + 4), 5, &dice)
            easel.fill(post, paper)
        }
        let board = Marks.rough(Marks.box(center.x - 82, center.y - 15, 164, 26), 0.9, &dice)
        easel.stroke(board, ink, 4)
        easel.fill(board, paper)
        let letters = Lettering("Rockwell-Bold", 12)
        easel.fill(letters.path("Nothing is running", centeredAt: point(center.x, center.y + 2.5)), ink)
    }
}
