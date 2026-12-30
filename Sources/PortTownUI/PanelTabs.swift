import Observation
import SwiftUI

public enum PanelTab: String, CaseIterable, Sendable {
    case town = "Town"
    case space = "Free up space"
}

@MainActor
@Observable
public final class PanelTabs {
    public private(set) var current = PanelTab.town

    @ObservationIgnored var changed: (PanelTab) -> Void = { _ in }

    public func show(_ tab: PanelTab) {
        guard tab != current else { return }
        current = tab
        changed(tab)
    }
}

struct TabRow: View {
    static let height: CGFloat = 42

    let tabs: PanelTabs

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 4) {
            ForEach(PanelTab.allCases, id: \.self) { tab in button(tab) }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .frame(height: Self.height)
        .overlay(alignment: .bottom) { Rectangle().fill(PanelLook.line(scheme)).frame(height: 1) }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isTabBar)
    }

    private func button(_ tab: PanelTab) -> some View {
        let isCurrent = tab == tabs.current
        return Button {
            tabs.show(tab)
        } label: {
            Text(tab.rawValue)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(isCurrent ? .primary : .secondary)
                .padding(.horizontal, 11)
                .frame(height: 26)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(Color.primary.opacity(isCurrent ? 0.08 : 0))
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("⌘\(tab == .town ? 1 : 2)")
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
    }
}
