import AppKit
import SceneKit

struct ToyPaint {
    let light: Double
    let isDark: Bool

    static let schemes: [(body: Int, roof: Int)] = [
        (0xF4ECDD, 0xD63A22), (0x2456C8, 0xF4F1EA), (0xF0A814, 0x24272C), (0x17694A, 0xF4ECDD),
        (0xD63A22, 0x24272C), (0xF7F5F0, 0x24272C), (0xF7F5F0, 0x2456C8), (0xEC6420, 0xF4ECDD),
    ]
    static let domes = [0xD63A22, 0x2456C8, 0x17694A, 0xF0A814]

    func plastic(_ hex: Int) -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = .physicallyBased
        material.diffuse.contents = faded(hex)
        material.roughness.contents = 0.38
        material.metalness.contents = 0.0
        material.clearCoat.contents = 0.25 + 0.35 * light
        material.clearCoatRoughness.contents = 0.18
        return material
    }

    func glass() -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = .physicallyBased
        material.diffuse.contents = NSColor(white: (isDark ? 0.1 : 0.27) * (1 - light), alpha: 1)
        material.roughness.contents = 0.25
        material.emission.contents = NSColor(hex: isDark ? 0xFFB637 : 0xFFA81E)
        material.emission.intensity = light
        return material
    }

    private func faded(_ hex: Int) -> NSColor {
        let color = NSColor(hex: hex)
        let bright = 0.3 * color.redComponent + 0.59 * color.greenComponent + 0.11 * color.blueComponent
        let gray = isDark ? 0.2 + bright * 0.22 : 0.42 + bright * 0.36
        return NSColor(srgbRed: gray, green: gray, blue: gray * 1.01, alpha: 1).blended(withFraction: light, of: color)!
    }
}

extension NSColor {
    convenience init(hex: Int) {
        let parts = [16, 8, 0].map { CGFloat((hex >> $0) & 0xff) / 255 }
        self.init(srgbRed: parts[0], green: parts[1], blue: parts[2], alpha: 1)
    }
}
