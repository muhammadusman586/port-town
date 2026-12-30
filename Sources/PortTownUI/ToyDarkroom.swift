import AppKit
import Metal
import SceneKit

actor ToyDarkroom {
    static let size = CGSize(width: 84, height: 96)

    private static let turn: CGFloat = -0.5
    private static let eye = (y: CGFloat(3.1), z: CGFloat(9.4), aim: CGFloat(0.83), view: CGFloat(14))

    private let scale: CGFloat
    private lazy var renderer = SCNRenderer(device: MTLCreateSystemDefaultDevice(), options: nil)

    init(scale: CGFloat) { self.scale = scale }

    func take(_ house: ToyHouse?, pose: ToyPose, isDark: Bool) -> CGImage? {
        autoreleasepool { take(Shot(house: house, pose: pose, isDark: isDark)) }
    }

    private struct Shot {
        let house: ToyHouse?
        let pose: ToyPose
        let isDark: Bool
    }

    private func take(_ shot: Shot) -> CGImage? {
        let model = ToyModel(paint: ToyPaint(light: shot.pose.light, isDark: shot.isDark))
        let toy = shot.house.map(model.node) ?? model.mailbox()
        let squash = shot.pose.squash
        toy.scale = SCNVector3(1 + squash * 0.5, 1 - squash, 1 + squash * 0.5)
        toy.eulerAngles.y = Self.turn
        let scene = SCNScene()
        scene.background.contents = NSColor.clear
        scene.lightingEnvironment.contents = Self.room
        scene.lightingEnvironment.intensity = shot.isDark ? 0.62 : 1.05
        scene.rootNode.addChildNode(toy)
        scene.rootNode.addChildNode(sun(isDark: shot.isDark))
        let camera = camera()
        scene.rootNode.addChildNode(camera)
        renderer.scene = scene
        renderer.pointOfView = camera
        let large = CGSize(width: Self.size.width * scale * 2, height: Self.size.height * scale * 2)
        let image = renderer.snapshot(atTime: 0, with: large, antialiasingMode: .multisampling4X)
        return onGround(image.cgImage(forProposedRect: nil, context: nil, hints: nil), shot)
    }

    /// Where the chimney ends up in the photo, measured from its top left corner.
    static func chimneyTop(of house: ToyHouse) -> CGPoint? {
        guard let top = ToyModel.chimneyTop(of: house) else { return nil }
        let x = top.x * cos(turn) + top.z * sin(turn)
        let z = top.z * cos(turn) - top.x * sin(turn) - eye.z
        let y = top.y - eye.y
        let tilt = atan2(eye.y - eye.aim, eye.z)
        let up = y * cos(tilt) - z * sin(tilt)
        let away = -(y * sin(tilt) + z * cos(tilt))
        let zoom = size.height / 2 / tan(eye.view / 2 * .pi / 180) / away
        return CGPoint(x: size.width / 2 + x * zoom, y: size.height / 2 - up * zoom)
    }

    private func camera() -> SCNNode {
        let node = SCNNode()
        let camera = SCNCamera()
        camera.fieldOfView = Self.eye.view
        node.camera = camera
        node.position = SCNVector3(0, Self.eye.y, Self.eye.z)
        node.look(at: SCNVector3(0, Self.eye.aim, 0))
        return node
    }

    private func sun(isDark: Bool) -> SCNNode {
        let node = SCNNode()
        let light = SCNLight()
        light.type = .directional
        light.intensity = isDark ? 420 : 780
        light.color = NSColor(hex: isDark ? 0xE4ECFF : 0xFFF6EA)
        light.castsShadow = true
        light.shadowMapSize = CGSize(width: 2048, height: 2048)
        light.shadowSampleCount = 48
        light.shadowRadius = 14
        light.shadowColor = NSColor(white: 0, alpha: isDark ? 0.5 : 0.26)
        light.orthographicScale = 3
        node.light = light
        node.position = SCNVector3(-2.6, 4.6, 3.4)
        node.look(at: SCNVector3(0, 0.4, 0))
        return node
    }

    private func onGround(_ toy: CGImage?, _ shot: Shot) -> CGImage? {
        let canvas = Self.sheet(Int(Self.size.width * scale), Int(Self.size.height * scale))
        canvas.interpolationQuality = .high
        canvas.scaleBy(x: scale, y: scale)
        let black = NSColor.black
        let base = CGPoint(x: Self.size.width / 2, y: 15.5)
        let spread: CGFloat = shot.house == nil ? 0.62 : 1
        let strength = shot.isDark ? 0.6 : 0.24
        pool(
            canvas, at: CGPoint(x: base.x + 11, y: base.y + 3), width: 33 * spread, height: 8 * spread,
            black.withAlphaComponent(strength * 0.7))
        pool(canvas, at: base, width: 35 * spread, height: 9.5 * spread, black.withAlphaComponent(strength * 1.5))
        if shot.house != nil {
            let warm = NSColor(hex: 0xFFA51F).withAlphaComponent(shot.pose.light * (shot.isDark ? 0.42 : 0.34))
            pool(canvas, at: CGPoint(x: base.x - 9, y: base.y - 7), width: 29, height: 7.5, warm)
        }
        if let toy { canvas.draw(toy, in: CGRect(origin: .zero, size: Self.size)) }
        return canvas.makeImage()
    }

    private func pool(_ canvas: CGContext, at middle: CGPoint, width: CGFloat, height: CGFloat, _ color: NSColor) {
        let strength: [CGFloat] = [1, 0.85, 0.5, 0.2, 0.05, 0]
        let colors = strength.map { color.withAlphaComponent(color.alphaComponent * $0).cgColor }
        let stops: [CGFloat] = [0, 0.3, 0.52, 0.72, 0.87, 1]
        let blend = CGGradient(colorsSpace: canvas.colorSpace, colors: colors as CFArray, locations: stops)!
        canvas.saveGState()
        canvas.translateBy(x: middle.x, y: middle.y)
        canvas.scaleBy(x: 1, y: height / width)
        canvas.drawRadialGradient(
            blend, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: width, options: [])
        canvas.restoreGState()
    }

    private static func sheet(_ width: Int, _ height: Int) -> CGContext {
        CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    }

    private static let room: CGImage = {
        let canvas = sheet(1024, 512)
        let colors = [
            NSColor(white: 0.42, alpha: 1).cgColor, NSColor(white: 0.62, alpha: 1).cgColor, NSColor.white.cgColor,
        ]
        let blend = CGGradient(colorsSpace: canvas.colorSpace, colors: colors as CFArray, locations: [0, 0.45, 1])!
        canvas.drawLinearGradient(blend, start: .zero, end: CGPoint(x: 0, y: 512), options: [])
        canvas.setFillColor(.white)
        for lamp in [CGRect(x: 90, y: 270, width: 190, height: 150), CGRect(x: 610, y: 290, width: 110, height: 170)] {
            canvas.addPath(CGPath(roundedRect: lamp, cornerWidth: 30, cornerHeight: 30, transform: nil))
            canvas.fillPath()
        }
        return canvas.makeImage()!
    }()
}
