import AppKit
import PortTownCore
import ServiceManagement
import SwiftUI

@MainActor
public final class PortTownApp: NSObject, NSApplicationDelegate, NSWindowDelegate {
    public let model: TownModel
    public let panel = TownWindow()

    private let studio = ToyStudio(scale: 2)
    public private(set) var item: NSStatusItem?
    private var closedAt = Date.distantPast
    private var top = CGPoint.zero

    public init(world: TownWorld, memory: TownMemory, now: @escaping () -> Date = { Date() }) {
        model = TownModel(world: world, memory: memory, now: now)
        super.init()
        panel.delegate = self
        panel.press = { [model] key in model.press(key, perRow: TownPanel.perRow(model.houses.count)) }
        model.close = { [weak self] in self?.close() }
        model.announce = { [panel] text in
            guard panel.isVisible else { return }
            NSAccessibility.post(
                element: panel, notification: .announcementRequested,
                userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue])
        }
        model.housesChanged = { [weak self] in self?.takePhotos() }
    }

    public static func run(world: TownWorld, memory: TownMemory) {
        let app = NSApplication.shared
        let town = PortTownApp(world: world, memory: memory)
        app.setActivationPolicy(.accessory)
        app.delegate = town
        withExtendedLifetime(town) { app.run() }
    }

    public func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let image = NSImage(systemSymbolName: "house", accessibilityDescription: "Port Town")
        image?.isTemplate = true
        item.button?.image = image
        item.button?.target = self
        item.button?.action = #selector(clickedItem)
        item.button?.sendAction(on: [.leftMouseDown, .rightMouseDown])
        self.item = item
        model.startWatching()
    }

    public func open() {
        guard let button = item?.button, let spot = button.window else { return }
        let screen = spot.screen ?? NSScreen.main ?? NSScreen.screens[0]
        let room = screen.visibleFrame.insetBy(dx: 8, dy: 8)
        let anchor = spot.convertToScreen(button.convert(button.bounds, to: nil))
        show(top: CGPoint(x: anchor.midX, y: min(anchor.minY - 5, room.maxY + 3)), in: room)
        panel.makeKeyAndOrderFront(nil)
        DispatchQueue.main.async { [item] in item?.button?.highlight(true) }
    }

    public func close() {
        guard panel.isVisible else { return }
        closedAt = Date()
        panel.orderOut(nil)
        panel.contentView = nil  // no smoke to draw while nobody looks
        item?.button?.highlight(false)
        model.panelClosed()
    }

    public func windowDidResignKey(_ notification: Notification) { close() }

    public func show(top: CGPoint, in room: CGRect) {
        self.top = CGPoint(x: min(max(top.x, room.minX + 220), room.maxX - 220), y: top.y)
        let view = TownView(model: model, studio: studio, maxHeight: min(540, top.y - room.minY)) { [weak self] size in
            self?.fit(size)
        }
        let host = NSHostingView(rootView: view)
        host.sizingOptions = []
        panel.contentView = host
        fit(host.fittingSize)
        model.panelOpened()
    }

    private func fit(_ size: CGSize) {
        guard size.width > 0, size.height > 0 else { return }
        let frame = CGRect(
            x: (top.x - size.width / 2).rounded(), y: top.y - size.height, width: size.width, height: size.height)
        panel.setFrame(frame, display: true)
        panel.invalidateShadow()
    }

    private func takePhotos() {
        let isDark = NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        let houses = model.houses.map { ToyHouse($0) }
        Task { await studio.prepare(houses, isDark: isDark) }
    }

    @objc private func clickedItem() {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseDown || event?.modifierFlags.contains(.control) == true { return showMenu() }
        if panel.isVisible { return close() }
        if Date().timeIntervalSince(closedAt) > 0.2 { open() }
    }

    private func showMenu() {
        close()
        let menu = NSMenu()
        if Bundle.main.bundlePath.hasSuffix(".app") {
            let login = menu.addItem(withTitle: "Start at Login", action: #selector(toggleLogin), keyEquivalent: "")
            login.target = self
            login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        }
        menu.addItem(withTitle: "Quit Port Town", action: #selector(NSApplication.terminate), keyEquivalent: "q")
        item?.menu = menu
        item?.button?.performClick(nil)
        item?.menu = nil
    }

    @objc private func toggleLogin() {
        let login = SMAppService.mainApp
        do {
            try login.status == .enabled ? login.unregister() : login.register()
        } catch {
            NSApp.activate(ignoringOtherApps: true)
            NSAlert(error: error).runModal()
        }
        if login.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
    }
}

public final class TownWindow: NSPanel {
    var press: (TownKey) -> Void = { _ in }

    init() {
        super.init(
            contentRect: CGRect(x: 0, y: 0, width: 440, height: 162), styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: true)
        title = "Port Town"
        level = .popUpMenu
        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        isReleasedWhenClosed = false
        animationBehavior = .utilityWindow
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .transient]
    }

    public override var canBecomeKey: Bool { true }

    public override func sendEvent(_ event: NSEvent) {
        guard event.type == .keyDown else { return super.sendEvent(event) }
        let modifiers = event.modifierFlags.intersection([.command, .control, .option])
        if modifiers == .command, event.charactersIgnoringModifiers == "q" { return NSApp.terminate(nil) }
        guard modifiers.isEmpty, let key = Self.key(event) else { return super.sendEvent(event) }
        press(key)
    }

    private static func key(_ event: NSEvent) -> TownKey? {
        switch event.keyCode {
        case 123: .left
        case 124: .right
        case 125: .down
        case 126: .up
        case 36, 76: .enter
        case 49: .space
        case 48: event.modifierFlags.contains(.shift) ? .backTab : .tab
        case 53: .escape
        default: nil
        }
    }
}
