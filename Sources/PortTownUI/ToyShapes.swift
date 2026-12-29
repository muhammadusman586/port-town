import AppKit
import SceneKit

enum ToyShapes {
    static func solid(
        _ points: [CGPoint], corner: CGFloat, depth: CGFloat, edge: CGFloat, _ material: SCNMaterial
    ) -> SCNNode {
        let outline = CGMutablePath()
        let last = points[points.count - 1]
        outline.move(to: CGPoint(x: (last.x + points[0].x) / 2, y: (last.y + points[0].y) / 2))
        for (index, point) in points.enumerated() {
            outline.addArc(tangent1End: point, tangent2End: points[(index + 1) % points.count], radius: corner)
        }
        outline.closeSubpath()
        return solid(outline, depth: depth, edge: edge, material)
    }

    static func solid(_ outline: CGPath, depth: CGFloat, edge: CGFloat, _ material: SCNMaterial) -> SCNNode {
        let path = NSBezierPath(cgPath: outline)
        path.flatness = 0.002
        let shape = SCNShape(path: path, extrusionDepth: depth)
        shape.chamferRadius = edge
        shape.chamferProfile = roundEdge
        shape.materials = [material]
        return SCNNode(geometry: shape)
    }

    static func box(
        _ width: CGFloat, _ height: CGFloat, _ depth: CGFloat, edge: CGFloat, _ material: SCNMaterial
    ) -> SCNNode {
        let box = SCNBox(width: width, height: height, length: depth, chamferRadius: edge)
        box.chamferSegmentCount = 10
        box.materials = [material]
        return SCNNode(geometry: box)
    }

    static func arch(_ width: CGFloat, _ height: CGFloat) -> CGPath {
        let path = CGMutablePath()
        let half = width / 2
        path.move(to: CGPoint(x: -half, y: 0))
        path.addLine(to: CGPoint(x: half, y: 0))
        path.addLine(to: CGPoint(x: half, y: height - half))
        path.addArc(
            center: CGPoint(x: 0, y: height - half), radius: half, startAngle: 0, endAngle: .pi, clockwise: false)
        path.closeSubpath()
        return path
    }

    static func pane(_ width: CGFloat, _ height: CGFloat, round: CGFloat) -> CGPath {
        CGPath(
            roundedRect: CGRect(x: -width / 2, y: -height / 2, width: width, height: height), cornerWidth: round,
            cornerHeight: round, transform: nil)
    }

    private static var roundEdge: NSBezierPath {
        let path = NSBezierPath()
        path.move(to: NSPoint(x: 0, y: 1))
        path.curve(
            to: NSPoint(x: 1, y: 0), controlPoint1: NSPoint(x: 0.55, y: 1), controlPoint2: NSPoint(x: 1, y: 0.55))
        path.flatness = 0.02
        return path
    }
}
