/// Pages in the order of the menu, which is also the order of their shortcuts.
/// The raw value completes the name of the matching text.
enum AppPage: String, CaseIterable, Identifiable {
    case discover
    case duel
    case insights

    var id: String { rawValue }
}
