import SwiftUI

public struct TownPanel: View {
    public static let cellHeight: CGFloat = 140

    private let houses: [ToyHouse]
    private let selected: ToyHouse.ID?
    private let details: HouseBar?
    private let moments: [ToyHouse.ID: CGImage]
    private let pressed: BarAction?
    private let focusedAction: Int?
    private let showsFocus: Bool
    private let isLooking: Bool
    private let maxHeight: CGFloat
    private let smoke: Smoke
    private let studio: ToyStudio
    private let tabs: PanelTabs?
    private let select: (ToyHouse.ID) -> Void
    private let act: (BarAction) -> Void

    @Environment(\.colorScheme) private var scheme

    public init(
        houses: [ToyHouse], selected: ToyHouse.ID? = nil, bar: HouseBar? = nil,
        moments: [ToyHouse.ID: CGImage] = [:], pressed: BarAction? = nil,
        focusedAction: Int? = nil, showsFocus: Bool = false, isLooking: Bool = false, maxHeight: CGFloat = .infinity,
        smoke: Smoke = .none, studio: ToyStudio, tabs: PanelTabs? = nil,
        select: @escaping (ToyHouse.ID) -> Void = { _ in },
        act: @escaping (BarAction) -> Void = { _ in }
    ) {
        self.houses = houses
        self.selected = selected
        details = bar
        self.moments = moments
        self.pressed = pressed
        self.focusedAction = focusedAction
        self.showsFocus = showsFocus
        self.isLooking = isLooking
        self.maxHeight = maxHeight
        self.smoke = smoke
        self.studio = studio
        self.tabs = tabs
        self.select = select
        self.act = act
    }

    public static func perRow(_ count: Int) -> Int {
        count <= 5 || count.isMultiple(of: 5) || count > 12 ? 5 : 4
    }

    public var body: some View {
        VStack(spacing: 0) {
            if let tabs { TabRow(tabs: tabs) }
            if houses.isEmpty { empty } else { town }
            if let details, let house = houses.first(where: { $0.id == selected }) { bar(house, details) }
        }
        .modifier(PanelLook())
    }

    private var isDark: Bool { scheme == .dark }
    private var line: Color { PanelLook.line(scheme) }

    private var rows: [[ToyHouse]] {
        let perRow = Self.perRow(houses.count)
        return stride(from: 0, to: houses.count, by: perRow).map {
            Array(houses[$0..<min($0 + perRow, houses.count)])
        }
    }

    private var townHeight: CGFloat { CGFloat(rows.count) * (Self.cellHeight + 10) + 12 }
    private var roomForTown: CGFloat { maxHeight - (details == nil ? 0 : 46) - (tabs == nil ? 0 : TabRow.height) }

    @ViewBuilder private var town: some View {
        if townHeight <= roomForTown {
            VStack(alignment: .leading, spacing: 10) { street }.padding(townEdges)
        } else {
            ScrollViewReader { reader in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 10) { street }.padding(townEdges)
                }
                .frame(height: max(Self.cellHeight, roomForTown))
                .onChange(of: selected, initial: true) {
                    guard let row = rows.first(where: { $0.contains { $0.id == selected } }) else { return }
                    reader.scrollTo(row.first?.id)
                }
            }
        }
    }

    private var townEdges: EdgeInsets { EdgeInsets(top: 14, leading: 10, bottom: 8, trailing: 10) }

    private var street: some View {
        ForEach(rows, id: \.first?.id) { row in
            HStack(spacing: 0) {
                ForEach(row) { house in cell(house) }
            }
            .frame(maxWidth: .infinity, alignment: rows.count > 1 ? .leading : .center)
        }
    }

    private var cellWidth: CGFloat { 420 / CGFloat(rows.map(\.count).max().map { max($0, 4) } ?? 5) }

    private func cell(_ house: ToyHouse) -> some View {
        Button {
            select(house.id)
        } label: {
            VStack(spacing: 1) {
                photo(house).overlay { ChimneySmoke(house: house, smoke: smoke) }
                Text(house.name)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(house.isRunning ? .primary : .secondary)
                    .minimumScaleFactor(0.85)
                Text(verbatim: String(house.port))
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
            .lineLimit(1)
            .padding(.horizontal, 5)
            .padding(.top, 6)
            .padding(.bottom, 8)
            .frame(width: cellWidth, height: Self.cellHeight, alignment: .top)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.primary.opacity(house.id == selected ? 0.06 : 0))
            )
            .overlay {
                if showsFocus, house.id == selected, focusedAction == nil { FocusRing(radius: 10) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help([house.name, house.place].compactMap(\.self).joined(separator: "\n"))
        .accessibilityLabel(spoken(house))
        .accessibilityAddTraits(house.id == selected ? .isSelected : [])
    }

    private func spoken(_ house: ToyHouse) -> String {
        [
            house.name, house.place, house.isDatabase ? "database" : nil,
            house.isContainer ? "in Docker" : nil, "port \(house.port)",
            house.isRunning ? "running" : "stopped",
        ].compactMap(\.self).joined(separator: ", ")
    }

    private func photo(_ house: ToyHouse?) -> some View {
        Group {
            if let image = house.flatMap({ moments[$0.id] })
                ?? studio.photo(of: house, isLit: house?.isRunning ?? true, isDark: isDark)
            {
                Image(decorative: image, scale: 1).resizable().interpolation(.high)
            }
        }
        .frame(width: ToyStudio.size.width, height: ToyStudio.size.height)
    }

    private var empty: some View {
        VStack(spacing: 2) {
            photo(nil)
            Text(isLooking ? "Looking for projects…" : "Nothing is running").font(.system(size: 13, weight: .medium))
            Text("Start a project and its house appears.").font(.system(size: 12)).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 22)
        .padding(.bottom, 30)
    }

    private func bar(_ house: ToyHouse, _ details: HouseBar) -> some View {
        HStack(spacing: 8) {
            if let message = details.message {
                VStack(alignment: .leading, spacing: 1) {
                    Text(house.name).font(.system(size: 13, weight: .medium))
                    Text(message).font(.system(size: 11)).foregroundStyle(.secondary).minimumScaleFactor(0.9)
                }
            } else {
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 8) {
                        Text(house.name).font(.system(size: 13, weight: .medium))
                        Text(verbatim: "localhost:\(house.port)")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .fixedSize()
                    }
                    if let age = details.age {
                        Text(age).font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                }
            }
            Spacer(minLength: 0)
            if let status = details.status {
                Text(status).font(.system(size: 12)).foregroundStyle(.secondary).fixedSize()
            }
            ForEach(Array(details.actions.enumerated()), id: \.element) { index, action in
                Button(action.rawValue) { act(action) }
                    .buttonStyle(
                        QuietButton(isHeld: pressed == action, isFocused: showsFocus && focusedAction == index)
                    )
                    .fixedSize()
            }
        }
        .lineLimit(1)
        .padding(.horizontal, 14)
        .frame(height: 46)
        .overlay(alignment: .top) { Rectangle().fill(line).frame(height: 1) }
    }
}

struct PanelLook: ViewModifier {
    @Environment(\.colorScheme) private var scheme

    static func line(_ scheme: ColorScheme) -> Color { Color.primary.opacity(scheme == .dark ? 0.16 : 0.12) }

    func body(content: Content) -> some View {
        content
            .frame(width: 440)
            .background(Color(nsColor: NSColor(hex: scheme == .dark ? 0x1F1F21 : 0xFFFFFF)))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Self.line(scheme), lineWidth: 1))
    }
}

struct FocusRing: View {
    let radius: CGFloat

    var body: some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .strokeBorder(Color(nsColor: .keyboardFocusIndicatorColor), lineWidth: 2)
    }
}

struct QuietButton: ButtonStyle {
    let isHeld: Bool
    let isFocused: Bool

    func makeBody(configuration: Configuration) -> some View {
        let isDown = configuration.isPressed || isHeld
        configuration.label
            .font(.system(size: 12, weight: .medium))
            .padding(.horizontal, 11)
            .frame(height: 26)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.primary.opacity(isDown ? 0.14 : 0.03))
            )
            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Color.primary.opacity(0.16)))
            .overlay { if isFocused { FocusRing(radius: 7).padding(-2) } }
            .contentShape(Rectangle())
    }
}
