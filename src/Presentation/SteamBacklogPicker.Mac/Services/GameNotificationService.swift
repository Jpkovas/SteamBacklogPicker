import Foundation
import UserNotifications

protocol GameNotificationSending {
    func showGameSelected(_ game: GameEntry, title: String)
}

struct NullGameNotificationService: GameNotificationSending {
    func showGameSelected(_ game: GameEntry, title: String) {}
}

final class MacGameNotificationService: NSObject, GameNotificationSending, UNUserNotificationCenterDelegate {
    func showGameSelected(_ game: GameEntry, title: String) {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        // The system asks the player only the first time, and answers with that choice from then on.
        center.requestAuthorization(options: [.alert]) { isAllowed, _ in
            guard isAllowed else { return }

            let content = UNMutableNotificationContent()
            content.title = title
            content.body = game.title
            if let cover = game.artworkURLs.first(where: \.isFileURL), let attachment = Self.attach(cover) {
                content.attachments = [attachment]
            }

            center.add(UNNotificationRequest(
                identifier: "steam-backlog-picker-\(UUID().uuidString)",
                content: content,
                trigger: nil
            ))
        }
    }

    /// Without this answer, the system hides the notifications of the app in front.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler(.banner)
    }

    private static func attach(_ cover: URL) -> UNNotificationAttachment? {
        guard let copy = copyCover(cover) else { return nil }
        guard let attachment = try? UNNotificationAttachment(identifier: "cover", url: copy) else {
            try? FileManager.default.removeItem(at: copy)
            return nil
        }
        return attachment
    }

    /// The system moves an attached file away. The cover belongs to Steam, so only a copy may go.
    static func copyCover(_ cover: URL, to directory: URL = FileManager.default.temporaryDirectory) -> URL? {
        let copy = directory
            .appendingPathComponent("steam-backlog-picker-\(UUID().uuidString)")
            .appendingPathExtension(cover.pathExtension)
        do {
            try FileManager.default.copyItem(at: cover, to: copy)
            return copy
        } catch {
            return nil
        }
    }
}
