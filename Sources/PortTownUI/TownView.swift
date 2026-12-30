import PortTownCore
import SwiftUI

struct TownView: View {
    let model: TownModel
    let studio: ToyStudio
    var tabs: PanelTabs?
    let maxHeight: CGFloat
    let resized: (CGSize) -> Void

    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var isStill
    @State private var moments: [ToyHouse.ID: CGImage] = [:]
    /// What a house looks like until its own little show is over.
    @State private var held: [ToyHouse.ID: Bool] = [:]

    var body: some View {
        TownPanel(
            houses: shown, selected: model.selected?.uuidString, bar: model.bar, moments: moments,
            focusedAction: model.focusedAction, showsFocus: model.isUsingKeys, isLooking: !model.hasLooked,
            maxHeight: maxHeight, smoke: isStill ? .none : .live, studio: studio, tabs: tabs,
            select: { id in UUID(uuidString: id).map(model.click) },
            act: { model.click($0) }
        )
        .fixedSize()
        .onGeometryChange(for: CGSize.self, of: \.size, action: resized)
        .onChange(of: model.houses) { old, new in
            guard !isStill else { return }
            let lit = Set(old.filter(\.isRunning).map(\.id))
            for house in new where house.isRunning != lit.contains(house.id) { play(ToyHouse(house)) }
        }
        .contextMenu { Button("Quit Port Town") { NSApplication.shared.terminate(nil) } }
    }

    private var shown: [ToyHouse] {
        model.houses.map { house in
            var toy = ToyHouse(house)
            toy.isRunning = held[toy.id] ?? toy.isRunning
            return toy
        }
    }

    private func play(_ house: ToyHouse) {
        guard held[house.id] == nil else { return }
        let isWaking = house.isRunning
        held[house.id] = !isWaking
        Task {
            let clock = ContinuousClock()
            let start = clock.now
            var time = 0.0
            while time < 0.9, model.houses.contains(where: { $0.id.uuidString == house.id && $0.isRunning == isWaking })
            {
                let pose = isWaking ? ToyPose.switchingOn(at: time + 0.001) : .switchingOff(at: time + 0.001)
                moments[house.id] = await studio.moment(of: house, pose: pose, isDark: scheme == .dark)
                if time > 0.3 { held[house.id] = isWaking }
                try? await Task.sleep(for: .milliseconds(16))
                time = (clock.now - start) / .seconds(1)
            }
            held[house.id] = nil
            moments[house.id] = nil
        }
    }
}

extension ToyHouse {
    init(_ house: TownHouse) {
        self.init(
            house.name, house.port, isDatabase: house.kind == .database, isRunning: house.isRunning,
            isContainer: house.container != nil, place: house.place, id: house.id.uuidString)
    }
}
