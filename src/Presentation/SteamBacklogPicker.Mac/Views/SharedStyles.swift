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
