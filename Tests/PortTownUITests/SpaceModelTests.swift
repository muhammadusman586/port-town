import Foundation
import Testing

@testable import PortTownCore
@testable import PortTownUI

private func item(_ kind: LeftoverKind, _ name: String, _ size: Int64) -> Leftover {
    Leftover(kind: kind, name: name, place: nil, path: "/code/" + name, folders: [], size: size)
}

@MainActor
@Suite struct SpaceModelTests {
    private let model = SpaceModel(
        world: SpaceWorld(
            find: [
                { [item(.packages, "shop", 1000), item(.packages, "busy", 500)] },
                { [item(.cache, "npm", 200), item(.temporary, "sketches", 9000)] },
            ],
            clear: { $0.name == "busy" ? .nowInUse : .cleared }))

    @Test func nothingIsChosenAtFirst() async {
        await model.look()
        #expect(model.items.count == 4)
        #expect(model.chosen.isEmpty)
        #expect(!model.isLooking)
    }

    @Test func temporaryFoldersCannotBeChosen() async {
        await model.look()
        model.choose(model.items, true)
        #expect(model.chosenItems.count == 3)
        #expect(model.chosenSize == 1700)
    }

    @Test func onlyChosenItemsGoAndTheRestIsReported() async {
        await model.look()
        model.choose(model.items(.packages), true)
        await model.clearChosen()
        #expect(Set(model.items.map(\.name)) == ["busy", "npm", "sketches"])
        #expect(model.message == "Freed \(SpaceModel.text(1000)). 1 in use again.")
        #expect(model.chosen.isEmpty)
    }

    @Test func returnNeverDeletesUnlessTabReachedTheButton() async {
        await model.look()
        model.press(.down)
        #expect(model.focused == .all(.packages))
        model.press(.enter)
        #expect(model.chosen.count == 2)
        model.press(.enter)
        #expect(model.chosen.isEmpty)
        #expect(model.items.count == 4)
    }

    @Test func deletingAsksFirstAndCancelIsReady() async {
        await model.look()
        model.click(.item("cache:/code/npm"))
        model.press(.tab)
        model.press(.tab)
        model.press(.enter)
        #expect(model.bar.isQuestion)
        #expect(model.bar.actions[model.focusedAction ?? 9] == .cancel)
        model.press(.escape)
        #expect(!model.bar.isQuestion)
        #expect(model.items.count == 4)
        model.click(.delete)
        model.click(.confirm)
        await model.job?.value
        #expect(!model.items.contains { $0.name == "npm" })
    }

    @Test func temporaryFolderOnlyOffersFinder() async {
        await model.look()
        model.click(.item("temporary:/code/sketches"))
        #expect(model.bar.actions == [.showInFinder])
    }
}
