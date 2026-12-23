import SwiftUI

/// The ways to choose the next game, each with how many games it can choose from right now.
struct DrawModePicker: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        let counts = store.drawModeCounts
        let selected = store.preferences.drawMode
        let isModeEmpty = counts[selected] == 0 && (counts[.surprise] ?? 0) > 0

        VStack(alignment: .leading, spacing: 2) {
            SectionLabel(store.text("Draw_ModeLabel"))
                .padding(.bottom, 6)

            ForEach(DrawMode.allCases) { mode in
                DrawModeRow(mode: mode, count: counts[mode] ?? 0, isSelected: mode == selected)
            }

            Text(isModeEmpty ? store.text("Draw_ModeEmpty") : store.drawModeHelp(selected))
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
                .accessibilityIdentifier("Draw_ModeDescription")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("Draw_Modes")
        .accessibilityLabel(store.text("Draw_ModeLabel"))
    }
}

private struct DrawModeRow: View {
    @EnvironmentObject private var store: AppStore
    let mode: DrawMode
    let count: Int
    let isSelected: Bool

    var body: some View {
        Button {
            store.preferences.drawMode = mode
        } label: {
            HStack(spacing: 8) {
                Image(systemName: mode.symbolName)
                    .frame(width: 18)
                    .foregroundStyle(isSelected ? Color.white : Color.accentColor)
                Text(store.drawModeName(mode))
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text(store.formatter.number(count))
                    .monospacedDigit()
                    .foregroundStyle(isSelected ? Color.white.opacity(0.85) : Color.secondary)
            }
            .font(.system(size: 13))
            .foregroundStyle(isSelected ? Color.white : Color.primary)
        }
        .buttonStyle(RowButtonStyle())
        .background(isSelected ? Color.accentColor : Color.clear, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        .help(store.drawModeHelp(mode))
        .accessibilityIdentifier("Draw_Mode_\(mode.rawValue)")
        .accessibilityLabel("\(store.drawModeName(mode)), \(store.gameCount(count))")
        .accessibilityHint(store.drawModeHelp(mode))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

extension DrawMode {
    var symbolName: String {
        switch self {
        case .surprise:
            return "dice"
        case .curated:
            return "sparkles"
        case .neverPlayed:
            return "shippingbox"
        case .secondChance:
            return "arrow.counterclockwise"
        case .keepGoing:
            return "gamecontroller"
        case .acclaimed:
            return "star"
        case .quickSession:
            return "timer"
        }
    }
}
