import SwiftUI

/// The pages of the app. Each button is as wide as its own text, unlike the segments of the system, which all follow the widest.
struct PageSelector: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        HStack(spacing: 2) {
            ForEach(AppPage.allCases) { page in
                let isSelected = page == store.page
                Button {
                    store.page = page
                } label: {
                    Text(store.text("Workspace_" + page.rawValue))
                        .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                        .lineLimit(1)
                        .foregroundStyle(isSelected ? Color.white : Color.primary)
                }
                .buttonStyle(RowButtonStyle())
                .background(isSelected ? Color.accentColor : Color.clear, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .accessibilityIdentifier("Page_\(page.rawValue)")
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .fixedSize()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("PageSelector")
        .accessibilityLabel(store.text("Menu_View"))
    }
}
