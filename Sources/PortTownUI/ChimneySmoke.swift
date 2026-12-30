import SwiftUI

public enum Smoke: Equatable, Sendable {
    case none
    case live
    /// One moment, for pictures.
    case at(Double)
}

struct ChimneySmoke: View {
    static let period = 3.0

    let house: ToyHouse
    let smoke: Smoke

    var body: some View {
        if house.isRunning, let top = ToyDarkroom.chimneyTop(of: house) {
            switch smoke {
            case .none: EmptyView()
            case .live:
                TimelineView(.animation(minimumInterval: 1 / 20)) {
                    puffs(from: top, at: $0.date.timeIntervalSinceReferenceDate)
                }
            case .at(let time): puffs(from: top, at: time)
            }
        }
    }

    private func puffs(from top: CGPoint, at time: Double) -> some View {
        let start = Double(house.pick("smoke", from: 100)) / 100
        return Canvas { canvas, _ in
            for puff in 0..<3 {
                let age = (time / Self.period + start + Double(puff) / 3).truncatingRemainder(dividingBy: 1)
                let size = 3 + 6 * age
                let x = top.x + 4 * age + 1.5 * sin(age * 7 + Double(puff))
                let y = top.y + ToyStudio.smokeRoom - 1 - 20 * age
                let strength = 0.5 * min(1, age * 6) * (1 - age)
                canvas.fill(
                    Path(ellipseIn: CGRect(x: x - size / 2, y: y - size / 2, width: size, height: size)),
                    with: .color(Color(white: 0.62).opacity(strength)))
            }
        }
        .frame(width: ToyStudio.size.width, height: ToyStudio.size.height + ToyStudio.smokeRoom)
        .offset(y: -ToyStudio.smokeRoom / 2)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
