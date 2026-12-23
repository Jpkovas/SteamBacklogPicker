/// Pages in the order of the menu, which is also the order of their shortcuts.
/// The raw value completes the name of the matching text.
enum AppPage: String, CaseIterable, Identifiable {
    case discover
    case duel
    case library
    case insights
    case history
    case settings

    var id: String { rawValue }
}
