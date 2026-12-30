import SwiftUI

public enum Smoke: Equatable, Sendable {
    case none
    case live
    /// One moment, for pictures.
    case at(Double)
}

struct ChimneySmoke: View {
    let house: ToyHouse
    let smoke: Smoke

    var body: some View {
        if smoke != .none, house.isRunning, let top = ToyDarkroom.chimneyTop(of: house) {
            let start = Double(house.pick("smoke", from: 100)) / 100
            Group {
                if case .at(let time) = smoke {
                    Canvas { canvas, _ in
                        for puff in Puff.all(from: top, at: time / Puff.period + start) {
                            canvas.fill(Path(ellipseIn: puff.frame), with: .color(Puff.color.opacity(puff.strength)))
                        }
                    }
                } else {
                    LiveSmoke(top: top, start: start)
                }
            }
            .frame(width: ToyStudio.size.width, height: ToyStudio.size.height + ToyStudio.smokeRoom)
            .offset(y: -ToyStudio.smokeRoom / 2)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

private struct Puff {
    static let period = 3.0
    static let color = Color(white: 0.62)

    let middle: CGPoint
    let size: Double
    let strength: Double

    var frame: CGRect { CGRect(x: middle.x - size / 2, y: middle.y - size / 2, width: size, height: size) }

    init(_ number: Int, from top: CGPoint, age: Double) {
        middle = CGPoint(
            x: top.x + 4 * age + 1.5 * sin(age * 7 + Double(number)), y: top.y + ToyStudio.smokeRoom - 1 - 20 * age)
        size = 3 + 6 * age
        strength = 0.5 * min(1, age * 6) * (1 - age)
    }

    static func all(from top: CGPoint, at turn: Double) -> [Puff] {
        (0..<3).map { Puff($0, from: top, age: (turn + Double($0) / 3).truncatingRemainder(dividingBy: 1)) }
    }
}

/// macOS moves these by itself. Drawing them in SwiftUI kept a fifth of a processor core busy.
private struct LiveSmoke: NSViewRepresentable {
    let top: CGPoint
    let start: Double

    func makeNSView(context: Context) -> SmokeView { SmokeView(top: top, start: start) }
    func updateNSView(_ view: SmokeView, context: Context) {}
}

private final class SmokeView: NSView {
    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    init(top: CGPoint, start: Double) {
        super.init(frame: .zero)
        wantsLayer = true
        for number in 0..<3 {
            let steps = (0...24).map { Puff(number, from: top, age: Double($0) / 24) }
            let puff = CALayer()
            puff.bounds = CGRect(x: 0, y: 0, width: 9, height: 9)
            puff.cornerRadius = 4.5
            puff.backgroundColor = NSColor(Puff.color).cgColor
            puff.opacity = 0
            let rise = CAAnimationGroup()
            rise.animations = [
                move("position", steps.map(\.middle)), move("transform.scale", steps.map { $0.size / 9 }),
                move("opacity", steps.map(\.strength)),
            ]
            rise.duration = Puff.period
            rise.repeatCount = .infinity
            rise.isRemovedOnCompletion = false
            rise.beginTime = CACurrentMediaTime() - (start + Double(number) / 3) * Puff.period
            puff.add(rise, forKey: nil)
            layer?.addSublayer(puff)
        }
    }

    required init?(coder: NSCoder) { nil }

    private func move(_ key: String, _ values: [Any]) -> CAAnimation {
        let animation = CAKeyframeAnimation(keyPath: key)
        animation.values = values
        animation.duration = Puff.period
        return animation
    }
}
