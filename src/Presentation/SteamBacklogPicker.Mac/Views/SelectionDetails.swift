import SwiftUI

/// Why the selected game makes sense right now, and what Steam knows about it.
struct SelectionDetails: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        let reasons = store.selectionReasons
        let facts = store.selectionFacts

        VStack(alignment: .leading, spacing: 18) {
            if !reasons.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    SectionLabel(store.text("Draw_WhyTitle"))
                    FlowLayout(spacing: 8) {
                        ForEach(reasons, id: \.self) { reason in
                            Text(reason)
                                .font(.system(size: 12, weight: .medium))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Color.accentColor.opacity(0.18), in: Capsule())
                        }
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("GameDetails_Reasons")
            }

            if !facts.isEmpty {
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 132), spacing: 16, alignment: .topLeading)],
                    alignment: .leading,
                    spacing: 12
                ) {
                    ForEach(facts) { fact in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(fact.label)
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                            Text(fact.value)
                                .font(.system(size: 13, weight: .medium))
                                .lineLimit(2)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("GameDetails_Facts")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
