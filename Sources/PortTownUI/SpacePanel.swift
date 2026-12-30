import PortTownCore
import SwiftUI

struct SpacePanel: View {
    private static let rowHeight: CGFloat = 46
    private static let headerHeight: CGFloat = 40

    let model: SpaceModel
    let studio: ToyStudio
    let tabs: PanelTabs
    let maxHeight: CGFloat
    let resized: (CGSize) -> Void

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(spacing: 0) {
            TabRow(tabs: tabs)
            if !model.items.isEmpty { list }
            bar(model.bar)
        }
        .modifier(PanelLook())
        .focusEffectDisabled()
        .fixedSize()
        .onGeometryChange(for: CGSize.self, of: \.size, action: resized)
        .contextMenu { Button("Quit Port Town") { NSApplication.shared.terminate(nil) } }
    }

    private var kinds: [LeftoverKind] { LeftoverKind.allCases.filter { !model.items($0).isEmpty } }

    private var listHeight: CGFloat {
        CGFloat(kinds.count) * Self.headerHeight + CGFloat(model.items.count) * Self.rowHeight + 16
    }

    private var room: CGFloat { maxHeight - 46 - TabRow.height }

    @ViewBuilder private var list: some View {
        if listHeight <= room {
            VStack(spacing: 0) { sections }.padding(edges)
        } else {
            ScrollViewReader { reader in
                ScrollView {
                    LazyVStack(spacing: 0) { sections }.padding(edges)
                }
                .frame(height: max(Self.rowHeight, room))
                .onChange(of: model.focused) { if model.isUsingKeys { reader.scrollTo(model.focused) } }
            }
        }
    }

    private var edges: EdgeInsets { EdgeInsets(top: 8, leading: 10, bottom: 8, trailing: 10) }

    private var sections: some View {
        ForEach(kinds, id: \.self) { kind in
            header(kind).id(SpaceRow.all(kind))
            ForEach(model.items(kind)) { item in row(item).id(SpaceRow.item(item.id)) }
        }
    }

    @ViewBuilder private func header(_ kind: LeftoverKind) -> some View {
        let isAll = model.items(kind).allSatisfy(model.isChosen)
        let label = HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(kind.title).font(.system(size: 12, weight: .medium))
                Text(kind.about).font(.system(size: 11)).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            if kind.canBeCleared { tick(isAll) }
        }
        .lineLimit(1)
        .padding(.horizontal, 8)
        .frame(height: Self.headerHeight)
        .contentShape(Rectangle())
        if kind.canBeCleared {
            Button {
                model.click(.all(kind))
            } label: {
                label.overlay { ring(.all(kind)) }
            }
            .buttonStyle(.plain)
            .help(isAll ? "Choose none" : "Choose all")
            .accessibilityLabel("All \(kind.title.lowercased()), \(kind.about)")
            .accessibilityAddTraits(isAll ? .isSelected : [])
        } else {
            label.accessibilityElement(children: .combine)
        }
    }

    private func row(_ item: Leftover) -> some View {
        let isLit = model.isChosen(item) || model.focused == .item(item.id)
        return Button {
            model.click(.item(item.id))
        } label: {
            HStack(spacing: 8) {
                picture(item).frame(width: 35, height: 40)
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.name).font(.system(size: 12, weight: .medium))
                    if let place = item.place {
                        Text(place).font(.system(size: 11)).foregroundStyle(.secondary).truncationMode(.middle)
                    }
                }
                Spacer(minLength: 8)
                Text(SpaceModel.text(item.size))
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .fixedSize()
                if item.kind.canBeCleared { tick(model.isChosen(item)) }
            }
            .lineLimit(1)
            .padding(.horizontal, 8)
            .frame(height: Self.rowHeight - 2)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(isLit ? 0.06 : 0))
            )
            .overlay { ring(.item(item.id)) }
            .padding(.vertical, 1)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(item.path)
        .accessibilityLabel(
            [item.name, item.place, SpaceModel.text(item.size)].compactMap(\.self).joined(separator: ", ")
        )
        .accessibilityAddTraits(model.isChosen(item) ? .isSelected : [])
    }

    /// A project keeps the house it has in the town, with the lights off.
    @ViewBuilder private func picture(_ item: Leftover) -> some View {
        switch item.kind {
        case .packages, .worktree:
            if let photo = studio.photo(of: ToyHouse(item.name, 0), isLit: false, isDark: scheme == .dark) {
                Image(decorative: photo, scale: 1).resizable().interpolation(.high)
            }
        case .cache: Image(systemName: "shippingbox").foregroundStyle(.secondary)
        case .temporary: Image(systemName: "folder").foregroundStyle(.secondary)
        }
    }

    private func tick(_ isOn: Bool) -> some View {
        Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
            .font(.system(size: 14))
            .foregroundStyle(isOn ? .primary : .tertiary)
            .accessibilityHidden(true)
    }

    @ViewBuilder private func ring(_ row: SpaceRow) -> some View {
        if model.isUsingKeys, model.focused == row, model.focusedAction == nil { FocusRing(radius: 10) }
    }

    private func bar(_ bar: SpaceBar) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(bar.title).font(.system(size: 13, weight: .medium))
                if let detail = bar.detail { Text(detail).font(.system(size: 11)).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 0)
            ForEach(Array(bar.actions.enumerated()), id: \.element) { index, action in
                Button(action.rawValue) { model.click(action) }
                    .buttonStyle(
                        QuietButton(isHeld: false, isFocused: model.isUsingKeys && model.focusedAction == index)
                    )
                    .fixedSize()
            }
        }
        .lineLimit(1)
        .padding(.horizontal, 14)
        .frame(height: 46)
        .overlay(alignment: .top) {
            if !model.items.isEmpty { Rectangle().fill(PanelLook.line(scheme)).frame(height: 1) }
        }
    }
}

extension LeftoverKind {
    fileprivate var title: String {
        switch self {
        case .packages: "Packages"
        case .worktree: "Old worktrees"
        case .cache: "Package caches"
        case .temporary: "Temporary folders"
        }
    }

    fileprivate var about: String {
        switch self {
        case .packages: "node_modules in projects nobody touched for a day"
        case .worktree: "Untouched for a week, everything committed and pushed"
        case .cache: "Downloads kept by npm, Yarn and pnpm"
        case .temporary: "Only shown, because they can hold unsaved work"
        }
    }
}
