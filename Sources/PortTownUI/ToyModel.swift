import AppKit
import SceneKit

struct ToyModel {
    let paint: ToyPaint

    func node(for house: ToyHouse) -> SCNNode {
        let toy = house.isDatabase ? silo(house) : home(house)
        return house.isContainer ? onContainer(toy) : toy
    }

    private static let raised = (scale: CGFloat(0.8), height: CGFloat(0.42))

    /// Docker houses stand on a blue shipping container.
    private func onContainer(_ toy: SCNNode) -> SCNNode {
        let whole = SCNNode()
        let blue = paint.plastic(0x2496ED)
        let box = ToyShapes.box(1.3, Self.raised.height, 1.06, edge: 0.04, blue)
        box.position.y = Self.raised.height / 2
        whole.addChildNode(box)
        for step in 0..<7 {
            let rib = ToyShapes.box(0.07, Self.raised.height - 0.12, 1.12, edge: 0.02, blue)
            rib.position = SCNVector3(-0.54 + Double(step) * 0.18, Self.raised.height / 2, 0)
            whole.addChildNode(rib)
        }
        toy.scale = SCNVector3(Self.raised.scale, Self.raised.scale, Self.raised.scale)
        toy.position.y = Self.raised.height
        whole.addChildNode(toy)
        return whole
    }

    /// Middle of the chimney's top, or nil for toys without one.
    static func chimneyTop(of house: ToyHouse) -> SCNVector3? {
        guard let top = homeChimneyTop(of: house) else { return nil }
        guard house.isContainer else { return top }
        return SCNVector3(top.x * raised.scale, top.y * raised.scale + raised.height, top.z * raised.scale)
    }

    private static func homeChimneyTop(of house: ToyHouse) -> SCNVector3? {
        guard !house.isDatabase else { return nil }
        return switch house.pick("shape", from: 5) {
        case 0: SCNVector3(0.26, 1.64, -0.18)
        case 1: SCNVector3(0.195, 1.96, -0.18)
        case 2: SCNVector3(0.26, 1.56, -0.18)
        case 3: nil
        default: SCNVector3(0.3, 1.62, -0.18)
        }
    }

    func mailbox() -> SCNNode {
        let toy = SCNNode()
        let post = ToyShapes.box(0.13, 0.62, 0.13, edge: 0.04, paint.plastic(0xF4ECDD))
        post.position.y = 0.31
        let box = ToyShapes.solid(ToyShapes.arch(0.46, 0.46), depth: 0.78, edge: 0.05, paint.plastic(0x2456C8))
        box.position.y = 0.56
        let door = ToyShapes.solid(ToyShapes.arch(0.34, 0.34), depth: 0.06, edge: 0.02, paint.plastic(0xF4F1EA))
        door.position = SCNVector3(0, 0.62, 0.39)
        let arm = ToyShapes.box(0.05, 0.4, 0.07, edge: 0.02, paint.plastic(0xD63A22))
        arm.position = SCNVector3(0.27, 0.86, 0.02)
        let flag = ToyShapes.box(0.05, 0.17, 0.24, edge: 0.02, paint.plastic(0xD63A22))
        flag.position = SCNVector3(0.27, 1.0, -0.08)
        for part in [post, box, door, arm, flag] {
            part.scale = SCNVector3(1.35, 1.35, 1.35)
            part.position = SCNVector3(part.position.x * 1.35, part.position.y * 1.35, part.position.z * 1.35)
            toy.addChildNode(part)
        }
        return toy
    }

    private func home(_ house: ToyHouse) -> SCNNode {
        let scheme = ToyPaint.schemes[house.pick("paint", from: ToyPaint.schemes.count)]
        let body = paint.plastic(scheme.body)
        let roof = paint.plastic(scheme.roof)
        switch house.pick("shape", from: 5) {
        case 0: return gable(width: 1.04, wall: 0.78, rise: 0.56, depth: 0.96, body, roof, house)
        case 1: return gable(width: 0.78, wall: 1.2, rise: 0.46, depth: 0.8, body, roof, house)
        case 2: return loaf(body, roof, house)
        case 3: return slant(body, roof, house)
        default: return gable(width: 1.2, wall: 0.5, rise: 0.82, depth: 0.92, body, roof, house)
        }
    }

    private func gable(
        width: CGFloat, wall: CGFloat, rise: CGFloat, depth: CGFloat, _ body: SCNMaterial, _ roof: SCNMaterial,
        _ house: ToyHouse
    ) -> SCNNode {
        let toy = SCNNode()
        let half = width / 2
        toy.addChildNode(
            ToyShapes.solid(
                [
                    CGPoint(x: -half, y: 0), CGPoint(x: half, y: 0), CGPoint(x: half, y: wall),
                    CGPoint(x: 0, y: wall + rise), CGPoint(x: -half, y: wall),
                ], corner: 0.07, depth: depth, edge: 0.06, body))
        let out: CGFloat = 0.13
        let slope = rise / half
        let thick = 0.17 * sqrt(1 + slope * slope)
        let low = wall - out * slope
        toy.addChildNode(
            ToyShapes.solid(
                [
                    CGPoint(x: -half - out, y: low), CGPoint(x: 0, y: wall + rise), CGPoint(x: half + out, y: low),
                    CGPoint(x: half + out, y: low + thick), CGPoint(x: 0, y: wall + rise + thick),
                    CGPoint(x: -half - out, y: low + thick),
                ], corner: 0.05, depth: depth + 0.2, edge: 0.055, roof))
        addChimney(to: toy, x: half * 0.5, top: wall + rise + 0.3, roof)
        addFace(to: toy, width: width, wall: wall, depth: depth, body: body, trim: roof, house)
        return toy
    }

    private func loaf(_ body: SCNMaterial, _ roof: SCNMaterial, _ house: ToyHouse) -> SCNNode {
        let toy = SCNNode()
        let core = ToyShapes.solid(ToyShapes.arch(0.98, 1.24), depth: 0.94, edge: 0.06, body)
        let shell = CGMutablePath()
        let center = CGPoint(x: 0, y: 0.75)
        shell.addArc(center: center, radius: 0.64, startAngle: -0.16, endAngle: .pi + 0.16, clockwise: false)
        shell.addArc(center: center, radius: 0.47, startAngle: .pi + 0.16, endAngle: -0.16, clockwise: true)
        shell.closeSubpath()
        toy.addChildNode(core)
        toy.addChildNode(ToyShapes.solid(shell, depth: 1.1, edge: 0.07, roof))
        addChimney(to: toy, x: 0.26, top: 1.56, roof)
        addFace(to: toy, width: 0.98, wall: 0.8, depth: 0.94, body: body, trim: roof, house)
        return toy
    }

    private func slant(_ body: SCNMaterial, _ roof: SCNMaterial, _ house: ToyHouse) -> SCNNode {
        let toy = SCNNode()
        toy.addChildNode(
            ToyShapes.solid(
                [
                    CGPoint(x: -0.5, y: 0), CGPoint(x: 0.5, y: 0), CGPoint(x: 0.5, y: 0.84), CGPoint(x: -0.5, y: 1.3),
                ], corner: 0.07, depth: 0.94, edge: 0.06, body))
        let lid = ToyShapes.box(1.36, 0.2, 1.14, edge: 0.08, roof)
        lid.position = SCNVector3(0, 1.14, 0)
        lid.eulerAngles.z = -atan(0.46)
        toy.addChildNode(lid)
        addFace(to: toy, width: 1, wall: 0.88, depth: 0.94, body: body, trim: roof, house)
        return toy
    }

    private func silo(_ house: ToyHouse) -> SCNNode {
        let toy = SCNNode()
        let wall = paint.plastic(0xF7F5F0)
        let dome = paint.plastic(ToyPaint.domes[house.pick("dome", from: ToyPaint.domes.count)])
        let radius: CGFloat = 0.44
        let tall: CGFloat = 1.22
        let body = SCNCylinder(radius: radius, height: tall)
        body.radialSegmentCount = 96
        body.materials = [wall]
        let core = SCNNode(geometry: body)
        core.position.y = tall / 2
        toy.addChildNode(core)
        let ball = SCNSphere(radius: radius)
        ball.segmentCount = 96
        ball.materials = [dome]
        let cap = SCNNode(geometry: ball)
        cap.position.y = tall
        cap.scale.y = 0.82
        toy.addChildNode(cap)
        for y in [0.07, 0.3, 0.53, 0.76, 0.99, tall] {
            let ring = SCNTorus(ringRadius: radius, pipeRadius: y == tall || y == 0.07 ? 0.055 : 0.022)
            ring.ringSegmentCount = 96
            ring.pipeSegmentCount = 24
            ring.materials = [y == tall || y == 0.07 ? dome : wall]
            let hoop = SCNNode(geometry: ring)
            hoop.position.y = y
            toy.addChildNode(hoop)
        }
        let knob = SCNSphere(radius: 0.085)
        knob.segmentCount = 48
        knob.materials = [dome]
        let tip = SCNNode(geometry: knob)
        tip.position.y = tall + radius * 0.82 + 0.03
        toy.addChildNode(tip)
        for (height, size) in [(0.88, 0.2), (0.42, 0.2)] {
            let window = opening(
                ToyShapes.pane(size, size, round: size / 2),
                ToyShapes.pane(size + 0.1, size + 0.1, round: size / 2 + 0.05),
                trim: dome)
            window.position = SCNVector3(0, height, radius)
            toy.addChildNode(window)
        }
        return toy
    }

    private func addChimney(to toy: SCNNode, x: CGFloat, top: CGFloat, _ material: SCNMaterial) {
        let chimney = ToyShapes.box(0.2, 0.52, 0.2, edge: 0.05, material)
        chimney.position = SCNVector3(x, top - 0.26, -0.18)
        toy.addChildNode(chimney)
    }

    private func addFace(
        to toy: SCNNode, width: CGFloat, wall: CGFloat, depth: CGFloat, body: SCNMaterial, trim: SCNMaterial,
        _ house: ToyHouse
    ) {
        let front = depth / 2
        let isTall = wall > 1
        let isLow = wall < 0.6
        let side: CGFloat = house.pick("door", from: 2) == 0 ? -1 : 1
        let door = ToyShapes.solid(ToyShapes.arch(0.22, isLow ? 0.38 : 0.44), depth: 0.07, edge: 0.02, trim)
        door.position = SCNVector3(isTall ? 0 : side * width * 0.23, 0.03, front)
        toy.addChildNode(door)
        let size: CGFloat = isLow ? 0.24 : 0.28
        let window = pane(size, size, trim: trim)
        window.position = SCNVector3(isTall ? 0 : -side * width * 0.2, isTall ? 0.86 : isLow ? 0.27 : 0.42, front)
        toy.addChildNode(window)
        if isLow {
            let eye = opening(ToyShapes.pane(0.2, 0.2, round: 0.1), ToyShapes.pane(0.3, 0.3, round: 0.15), trim: trim)
            eye.position = SCNVector3(0, 0.74, front)
            toy.addChildNode(eye)
        }
        let flank = pane(size, size, trim: trim)
        flank.position = SCNVector3(width / 2, isTall ? 0.62 : isLow ? 0.25 : 0.42, 0.02)
        flank.eulerAngles.y = .pi / 2
        toy.addChildNode(flank)
    }

    private func pane(_ width: CGFloat, _ height: CGFloat, trim: SCNMaterial) -> SCNNode {
        let window = opening(
            ToyShapes.pane(width, height, round: 0.05), ToyShapes.pane(width + 0.1, height + 0.1, round: 0.08),
            trim: trim)
        for size in [CGSize(width: width, height: 0.035), CGSize(width: 0.035, height: height)] {
            let bar = ToyShapes.box(size.width, size.height, 0.03, edge: 0.01, trim)
            bar.position.z = 0.05
            window.addChildNode(bar)
        }
        return window
    }

    private func opening(_ glass: CGPath, _ frame: CGPath, trim: SCNMaterial) -> SCNNode {
        let window = SCNNode()
        window.addChildNode(ToyShapes.solid(frame, depth: 0.07, edge: 0.02, trim))
        let light = ToyShapes.solid(glass, depth: 0.03, edge: 0.005, paint.glass())
        light.position.z = 0.032
        window.addChildNode(light)
        return window
    }
}
