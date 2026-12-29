import PortTownCore
import SwiftUI

struct TownView: View {
    let model: TownModel
    let studio: ToyStudio
    let maxHeight: CGFloat
    let resized: (CGSize) -> Void

    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var isStill
    @State private var moments: [ToyHouse.ID: CGImage] = [:]
    @State private var stillLit: Set<ToyHouse.ID> = []

    var body: some View {
        TownPanel(
            houses: shown, selected: model.selected?.uuidString, bar: model.bar, moments: moments,
            focusedAction: model.focusedAction, showsFocus: model.isUsingKeys, isLooking: !model.hasLooked,
            maxHeight: maxHeight, studio: studio,
            select: { id in UUID(uuidString: id).map(model.click) },
            act: { model.click($0) }
        )
        .fixedSize()
        .onGeometryChange(for: CGSize.self, of: \.size, action: resized)
        .onChange(of: model.houses) { old, new in
            guard !isStill else { return }
            let lit = Set(old.filter(\.isRunning).map(\.id))
            for house in new where !house.isRunning && lit.contains(house.id) { dim(ToyHouse(house)) }
        }
        .contextMenu { Button("Quit Port Town") { NSApplication.shared.terminate(nil) } }
    }

    private var shown: [ToyHouse] {
        model.houses.map { house in
            var toy = ToyHouse(house)
            if stillLit.contains(toy.id) { toy.isRunning = true }
            return toy
        }
    }

    private func dim(_ house: ToyHouse) {
        guard stillLit.insert(house.id).inserted else { return }
        Task {
            let clock = ContinuousClock()
            let start = clock.now
            var time = 0.0
            while time < 0.9, model.houses.contains(where: { $0.id.uuidString == house.id && !$0.isRunning }) {
                moments[house.id] = await studio.moment(
                    of: house, pose: .switchingOff(at: time + 0.001), isDark: scheme == .dark)
                if time > 0.3 { stillLit.remove(house.id) }
                try? await Task.sleep(for: .milliseconds(16))
                time = (clock.now - start) / .seconds(1)
            }
            stillLit.remove(house.id)
            moments[house.id] = nil
        }
    }
}

extension ToyHouse {
    init(_ house: TownHouse) {
        self.init(
            house.name, house.port, isDatabase: house.kind == .database, isRunning: house.isRunning,
            place: house.place, id: house.id.uuidString)
    }
}
