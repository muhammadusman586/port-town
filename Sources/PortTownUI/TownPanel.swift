import SwiftUI

public struct TownPanel: View {
    private let houses: [ToyHouse]
    private let selected: ToyHouse.ID?
    private let poses: [ToyHouse.ID: ToyPose]
    private let isPressing: Bool
    private let studio: ToyStudio
    private let select: (ToyHouse.ID) -> Void
    private let open: (ToyHouse) -> Void
    private let switchOff: (ToyHouse) -> Void

    @Environment(\.colorScheme) private var scheme

    public init(
        houses: [ToyHouse], selected: ToyHouse.ID? = nil, poses: [ToyHouse.ID: ToyPose] = [:],
        isPressing: Bool = false, studio: ToyStudio, select: @escaping (ToyHouse.ID) -> Void = { _ in },
        open: @escaping (ToyHouse) -> Void = { _ in }, switchOff: @escaping (ToyHouse) -> Void = { _ in }
    ) {
        self.houses = houses
        self.selected = selected
        self.poses = poses
        self.isPressing = isPressing
        self.studio = studio
        self.select = select
        self.open = open
        self.switchOff = switchOff
    }

    public var body: some View {
        VStack(spacing: 0) {
            if houses.isEmpty { empty } else { town }
            if let house = houses.first(where: { $0.id == selected }) { bar(house) }
        }
        .frame(width: 440)
        .background(Color(nsColor: NSColor(hex: isDark ? 0x1F1F21 : 0xFFFFFF)))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(line, lineWidth: 1))
    }

    private var isDark: Bool { scheme == .dark }
    private var line: Color { Color.primary.opacity(isDark ? 0.16 : 0.12) }

    private var rows: [[ToyHouse]] {
        let perRow = houses.count <= 5 ? 5 : houses.count.isMultiple(of: 5) || houses.count > 12 ? 5 : 4
        return stride(from: 0, to: houses.count, by: perRow).map {
            Array(houses[$0..<min($0 + perRow, houses.count)])
        }
    }

    private var town: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(rows, id: \.first?.id) { row in
                HStack(spacing: 0) {
                    ForEach(row) { house in cell(house) }
                }
                .frame(maxWidth: .infinity, alignment: rows.count > 1 ? .leading : .center)
            }
        }
        .padding(.horizontal, 10)
        .padding(.top, 14)
        .padding(.bottom, 8)
    }

    private var cellWidth: CGFloat { 420 / CGFloat(rows.map(\.count).max().map { max($0, 4) } ?? 5) }

    private func cell(_ house: ToyHouse) -> some View {
        Button {
            select(house.id)
        } label: {
            VStack(spacing: 1) {
                photo(house, pose: poses[house.id] ?? (house.isRunning ? .running : .stopped))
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
            .frame(width: cellWidth)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.primary.opacity(house.id == selected ? 0.06 : 0)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(house.name), port \(String(house.port)), \(house.isRunning ? "running" : "stopped")")
        .accessibilityAddTraits(house.id == selected ? .isSelected : [])
    }

    private func photo(_ house: ToyHouse?, pose: ToyPose) -> some View {
        Group {
            if let image = studio.photo(of: house, pose: pose, isDark: isDark) {
                Image(decorative: image, scale: 1).resizable().interpolation(.high)
            }
        }
        .frame(width: ToyStudio.size.width, height: ToyStudio.size.height)
    }

    private var empty: some View {
        VStack(spacing: 2) {
            photo(nil, pose: .running)
            Text("Nothing is running").font(.system(size: 13, weight: .medium))
            Text("Start a project and its house appears.").font(.system(size: 12)).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 22)
        .padding(.bottom, 30)
    }

    private func bar(_ house: ToyHouse) -> some View {
        HStack(spacing: 8) {
            Text(house.name).font(.system(size: 13, weight: .medium))
            Text(verbatim: "localhost:\(house.port)")
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(.secondary)
            Spacer()
            if house.isRunning {
                if !house.isDatabase { Button("Open") { open(house) }.buttonStyle(QuietButton()) }
                Button("Switch off") { switchOff(house) }.buttonStyle(QuietButton(isHeld: isPressing))
            } else {
                Text("Switched off").font(.system(size: 12)).foregroundStyle(.secondary)
            }
        }
        .lineLimit(1)
        .padding(.horizontal, 14)
        .frame(height: 46)
        .overlay(alignment: .top) { Rectangle().fill(line).frame(height: 1) }
    }
}

private struct QuietButton: ButtonStyle {
    var isHeld = false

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
    }
}
