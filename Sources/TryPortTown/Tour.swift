import AppKit
import PortTownUI

@MainActor
struct Tour {
    private let town: PortTownApp
    private let folder: URL
    private let isMany: Bool

    init(_ town: PortTownApp, folder: URL, isMany: Bool) {
        self.town = town
        self.folder = folder
        self.isMany = isMany
    }

    func walk() async {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for _ in 0..<40 where town.model.houses.count < (isMany ? 27 : 5) {
            await pause(0.1)
            await town.model.refresh()
        }
        for (look, name) in [(NSAppearance.Name.aqua, "light"), (.darkAqua, "dark")] {
            NSApp.appearance = NSAppearance(named: look)
            let room = CGRect(x: -9000, y: -9000, width: 1400, height: 860)
            town.show(top: CGPoint(x: -8300, y: -8150), in: room)
            town.panel.orderFrontRegardless()
            await pause(1.2)
            if isMany { await visitMany(name) } else { await visitFew(name) }
            press(53)
            await pause(0.3)
            check("escape closes", !town.panel.isVisible)
        }
        if !isMany { await switchOffTeaShop() }
    }

    func rest() async {
        await visitMenuBar()
        await pause(3)
        let before = processorTime
        await pause(60)
        print("processor time in 60 s with the panel closed:", processorTime - before, "s")
    }

    func visitSpace() async {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        await town.model.refresh()
        for (look, name) in [(NSAppearance.Name.aqua, "light"), (.darkAqua, "dark")] {
            NSApp.appearance = NSAppearance(named: look)
            town.show(top: CGPoint(x: -8300, y: -8150), in: CGRect(x: -9000, y: -9000, width: 1400, height: 860))
            town.panel.orderFrontRegardless()
            await pause(1)
            check("the town comes first", town.tabs.current == .town)
            picture("tab-town-\(name)")
            let top = town.panel.frame.maxY
            press(19, "2", [.command])
            await pause(1.5)
            check("command 2 shows the space tab", town.tabs.current == .space)
            check("the panel stays in its place", town.panel.frame.maxY == top)
            for key: UInt16 in [125, 125, 49, 125, 49] { press(key) }
            await pause(0.3)
            picture("free-up-space-\(name)")
            for key: UInt16 in [48, 48, 36] { press(key) }
            await pause(0.3)
            picture("free-up-space-asks-\(name)")
            press(53)
            check("escape cancels the question first", town.panel.isVisible)
            check("the panel stays on the screen", town.panel.frame.height <= 540)
            for key: UInt16 in [49, 126, 49] { press(key) }
            press(18, "1", [.command])
            await pause(0.5)
            check("command 1 goes back to the town", town.tabs.current == .town)
            press(53)
            check("escape then closes", !town.panel.isVisible)
        }
    }

    private var processorTime: Double {
        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        return [usage.ru_utime, usage.ru_stime].reduce(0) { $0 + Double($1.tv_sec) + Double($1.tv_usec) / 1_000_000 }
    }

    func visitMenuBar() async {
        await pause(1.5)
        await town.model.refresh()
        await pause(0.8)
        let start = ContinuousClock.now
        click(.leftMouseDown)
        while !town.panel.isVisible, ContinuousClock.now - start < .seconds(2) { await pause(0.002) }
        print("open after", ContinuousClock.now - start)
        check("a click opens the panel", town.panel.isVisible)
        check("the panel gets the keys", town.panel.isKeyWindow)
        await pause(0.3)
        let screen = town.panel.screen?.visibleFrame ?? .zero
        check("the panel is inside the screen", screen.insetBy(dx: 0, dy: -4).contains(town.panel.frame))
        picture("menu-bar")
        await pause(1.6)
        click(.leftMouseDown)
        await pause(0.2)
        check("a second click closes it", !town.panel.isVisible)
        click(.leftMouseDown)
        await pause(0.3)
        check("a third click opens it again", town.panel.isVisible)
        town.panel.resignKey()
        check("leaving the panel closes it", !town.panel.isVisible)
        var titles: [String] = []
        let watch = NotificationCenter.default.addObserver(
            forName: NSMenu.didBeginTrackingNotification, object: nil, queue: nil
        ) { note in
            nonisolated(unsafe) let menu = note.object as? NSMenu
            MainActor.assumeIsolated {
                titles = menu?.items.map(\.title) ?? []
                menu?.perform(#selector(NSMenu.cancelTracking), with: nil, afterDelay: 0.1, inModes: [.eventTracking])
            }
        }
        click(.rightMouseDown)
        await pause(0.8)
        NotificationCenter.default.removeObserver(watch)
        check("a right click offers Quit", titles == ["Quit Port Town"])
    }

    private func click(_ type: NSEvent.EventType) {
        guard let button = town.item?.button, let window = button.window else { return }
        let place = button.convert(NSPoint(x: button.bounds.midX, y: button.bounds.midY), to: nil)
        for type in [type, type == .leftMouseDown ? .leftMouseUp : .rightMouseUp] {
            let event = NSEvent.mouseEvent(
                with: type, location: place, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)
            event.map { NSApp.postEvent($0, atStart: false) }
        }
    }

    private func visitFew(_ look: String) async {
        press(124)
        press(124)
        await pause(0.3)
        check("arrows select the second house", town.model.selectedHouse?.name == "recipe-box")
        picture("running-\(look)")
        check("a new server has no age", town.model.bar?.age == nil)
        daysLater = 3
        await waitUntil { town.model.bar?.age == "Running for 3 days" }
        await pause(0.3)
        picture("long-running-\(look)")
        daysLater = 0
        await waitUntil { town.model.bar?.age == nil }
        press(123)
        await choose("Postgres")
        press(48)
        press(36)
        await pause(0.3)
        check("a database asks first", town.model.bar?.isQuestion == true)
        picture("database-asks-\(look)")
        press(53)
        check("escape cancels a question", town.model.bar?.isQuestion == false && town.panel.isVisible)
        await switchOff("bird-radio", tabs: 2)
        await waitUntil { town.model.bar?.actions.contains(.force) == true }
        await pause(0.3)
        picture("still-running-\(look)")
        press(53)
        await switchOff("old-blog", tabs: 2)
        await waitUntil { town.model.bar?.message?.contains("started it again") == true }
        await pause(0.3)
        picture("started-again-\(look)")
        check("a watcher is reported", town.model.selectedHouse?.isRunning == true)
    }

    private func visitMany(_ look: String) async {
        picture("many-\(look)")
        await choose("a-very-long-project-name-that-never-ends")
        await pause(0.3)
        picture("long-name-\(look)")
        check("many houses stay on the screen", town.panel.frame.height <= 540)
        for _ in 0..<6 { press(125) }
        await pause(0.8)
        picture("many-end-\(look)")
        check("down reaches the last row", town.model.selected == town.model.houses.last?.id)
    }

    private func switchOffTeaShop() async {
        NSApp.appearance = NSAppearance(named: .aqua)
        town.show(top: CGPoint(x: -8300, y: -8150), in: CGRect(x: -9000, y: -9000, width: 1400, height: 860))
        town.panel.orderFrontRegardless()
        await switchOff("tea-shop", tabs: 2)
        var frames = 0
        while town.model.selectedHouse?.isRunning == true, frames < 200 {
            await pause(0.01)
            frames += 1
        }
        await pause(0.12)
        picture("lights-going-out")
        await waitUntil { town.model.bar?.actions == [.forget] }
        await pause(0.6)
        picture("switched-off")
        press(48)
        press(36)
        await waitUntil { !town.model.houses.contains { $0.name == "tea-shop" } }
        check("a grey house can be forgotten", town.model.houses.count == 4)
        await switchOff("bird-radio", tabs: 2)
        await waitUntil { town.model.bar?.actions.contains(.force) == true }
        press(48)
        press(36)
        await waitUntil { town.model.bar?.actions == [.forget] }
        check("force stop works", town.model.selectedHouse?.isRunning == false)
    }

    private func switchOff(_ name: String, tabs: Int) async {
        await choose(name)
        for _ in 0..<tabs { press(48) }
        press(36)
    }

    private func choose(_ name: String) async {
        for _ in 0..<town.model.houses.count { press(123) }
        for _ in 0..<town.model.houses.count where town.model.selectedHouse?.name != name { press(124) }
        await pause(0.05)
    }

    private func press(_ code: UInt16, _ letter: String = "", _ modifiers: NSEvent.ModifierFlags = []) {
        let event = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0,
            windowNumber: town.panel.windowNumber,
            context: nil, characters: letter, charactersIgnoringModifiers: letter, isARepeat: false, keyCode: code)
        event.map(town.panel.sendEvent)
    }

    private func waitUntil(_ isTrue: () -> Bool) async {
        for _ in 0..<120 where !isTrue() { await pause(0.05) }
        if !isTrue() { print("FAILED: waited too long") }
    }

    private func pause(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }

    private func check(_ name: String, _ isTrue: Bool) { print(isTrue ? "ok:" : "FAILED:", name) }

    private func sheet(_ size: NSSize) -> NSBitmapImageRep? {
        let sheet = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(size.width * 2), pixelsHigh: Int(size.height * 2), bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0,
            bitsPerPixel: 0)
        sheet?.size = size
        return sheet
    }

    private func picture(_ name: String) {
        guard let view = town.panel.contentView, let shot = sheet(view.bounds.size) else { return }
        view.cacheDisplay(in: view.bounds, to: shot)
        let isDark = NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        let size = NSSize(width: view.bounds.width + 56, height: view.bounds.height + 56)
        let image = NSImage(size: size, flipped: false) { area in
            NSColor(white: isDark ? 0.09 : 0.94, alpha: 1).setFill()
            area.fill()
            let shadow = NSShadow()
            shadow.shadowColor = NSColor(white: 0, alpha: isDark ? 0.5 : 0.16)
            shadow.shadowBlurRadius = 16
            shadow.shadowOffset = NSSize(width: 0, height: -5)
            let edge = NSBezierPath(roundedRect: area.insetBy(dx: 28, dy: 28), xRadius: 14, yRadius: 14)
            NSGraphicsContext.saveGraphicsState()
            shadow.set()
            edge.fill()
            NSGraphicsContext.restoreGraphicsState()
            edge.addClip()
            shot.draw(in: area.insetBy(dx: 28, dy: 28))
            return true
        }
        guard let png = sheet(size) else { return }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: png)
        image.draw(in: NSRect(origin: .zero, size: size))
        NSGraphicsContext.restoreGraphicsState()
        try? png.representation(using: .png, properties: [:])?.write(to: folder.appending(path: name + ".png"))
    }
}
