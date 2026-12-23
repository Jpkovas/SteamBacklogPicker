import AppKit

@MainActor
enum ScreenReader {
    /// Tells VoiceOver about something that changed away from the focused control.
    static func announce(_ message: String) {
        guard let window = NSApplication.shared.mainWindow else { return }
        NSAccessibility.post(
            element: window,
            notification: .announcementRequested,
            userInfo: [.announcement: message, .priority: NSAccessibilityPriorityLevel.high.rawValue]
        )
    }
}
