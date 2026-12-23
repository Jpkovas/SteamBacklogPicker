import SwiftUI

/// The heading of a group of controls or facts.
struct SectionLabel: View {
    let title: String

    init(_ title: String) {
        self.title = title
    }

    var body: some View {
        Text(title)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.secondary)
            .accessibilityAddTraits(.isHeader)
    }
}

private struct CardSurfaceModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(.separator.opacity(0.65))
            }
    }
}

extension View {
    func cardSurface() -> some View {
        modifier(CardSurfaceModifier())
    }

    /// For a menu inside the row of a list.
    @ViewBuilder
    func menuInRow() -> some View {
        if #available(macOS 14, *) {
            menuStyle(.button).menuIndicator(.hidden).buttonStyle(RowMenuButtonStyle())
        } else {
            self
        }
    }
}

/// A card with a heading, a line of help and what belongs to them.
struct TitledCard<Content: View>: View {
    @EnvironmentObject private var store: AppStore
    /// The key of the text, which also identifies the card.
    let title: String
    let help: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(store.text(title))
                .font(.system(size: 17, weight: .semibold))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if !help.isEmpty {
                Text(help)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            content()
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .cardSurface()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(title)
    }
}

/// A card that is one large button.
struct CardButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Card(configuration: configuration)
    }

    private struct Card: View {
        let configuration: Configuration
        @State private var isHovering = false

        var body: some View {
            configuration.label
                .background(.regularMaterial)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(isHovering ? Color.accentColor : Color(nsColor: .separatorColor), lineWidth: isHovering ? 2 : 1)
                }
                .opacity(configuration.isPressed ? 0.85 : 1)
                .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .onHover { isHovering = $0 }
        }
    }
}

/// A row that answers to the pointer, for lists where every line opens something.
struct RowButtonStyle: ButtonStyle {
    static let horizontalPadding: CGFloat = 8
    static let verticalPadding: CGFloat = 5

    func makeBody(configuration: Configuration) -> some View {
        Row(configuration: configuration)
    }

    private struct Row: View {
        let configuration: Configuration
        @Environment(\.isEnabled) private var isEnabled
        @State private var isHovering = false

        var body: some View {
            configuration.label
                .padding(.horizontal, horizontalPadding)
                .padding(.vertical, verticalPadding)
                .background(Color.primary.opacity(highlight), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .contentShape(Rectangle())
                .onHover { isHovering = $0 }
        }

        private var highlight: Double {
            guard isEnabled else { return 0 }
            return configuration.isPressed ? 0.14 : isHovering ? 0.07 : 0
        }
    }
}

/// The button of a menu inside a row. The system draws its own too pale to read on the blue of a chosen row.
@available(macOS 14, *)
private struct RowMenuButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Look(configuration: configuration)
    }

    private struct Look: View {
        let configuration: Configuration
        @Environment(\.backgroundProminence) private var prominence

        var body: some View {
            let isOnChosenRow = prominence == .increased

            HStack(spacing: 6) {
                configuration.label
                    .font(.system(size: 13))
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.down")
                    .font(.system(size: 10, weight: .semibold))
            }
            .padding(.horizontal, 10)
            .frame(height: 24)
            .foregroundStyle(isOnChosenRow ? Color.white : Color.primary)
            // White letters only gain contrast when what is behind them gets darker.
            .background(isOnChosenRow ? Color.black.opacity(0.2) : Color.primary.opacity(0.08), in: Capsule())
            .contentShape(Capsule())
            .opacity(configuration.isPressed ? 0.7 : 1)
        }
    }
}
