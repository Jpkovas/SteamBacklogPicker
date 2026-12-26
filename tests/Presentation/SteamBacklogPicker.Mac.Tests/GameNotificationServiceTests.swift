import XCTest
@testable import SteamBacklogPickerMac

final class GameNotificationServiceTests: XCTestCase {
    func testNotificationTakesACopyOfTheCover() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("GameNotificationServiceTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let cover = directory.appendingPathComponent("10_header.jpg")
        try Data("picture".utf8).write(to: cover)

        let copy = try XCTUnwrap(MacGameNotificationService.copyCover(cover, to: directory))

        XCTAssertNotEqual(copy, cover)
        XCTAssertEqual(copy.pathExtension, "jpg", "The system tells the kind of an attachment by its name.")
        try FileManager.default.removeItem(at: copy)
        XCTAssertEqual(try Data(contentsOf: cover), Data("picture".utf8))
        XCTAssertNil(MacGameNotificationService.copyCover(directory.appendingPathComponent("missing.jpg"), to: directory))
    }
}
