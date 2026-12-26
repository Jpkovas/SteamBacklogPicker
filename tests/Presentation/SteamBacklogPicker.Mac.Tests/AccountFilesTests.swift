import XCTest
@testable import SteamBacklogPickerMac

final class AccountFilesTests: XCTestCase {
    private var directory: URL!

    override func setUp() {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("AccountFilesTests-\(UUID().uuidString)")
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: directory)
    }

    func testEachAccountHasItsOwnFile() throws {
        let files = AccountFiles<[String]>(directory: directory)
        files.write(["Mine"], for: FakeSteam.me, at: testNow)
        files.write(["Theirs"], for: FakeSteam.relative, at: testNow)

        let reopened = AccountFiles<[String]>(directory: directory)
        XCTAssertEqual(reopened.read(FakeSteam.me)?.content, ["Mine"])
        XCTAssertEqual(reopened.read(FakeSteam.me)?.savedAt, testNow)
        XCTAssertEqual(reopened.read(FakeSteam.relative)?.content, ["Theirs"])

        try reopened.delete(FakeSteam.me)
        try reopened.delete(FakeSteam.me)
        XCTAssertNil(reopened.read(FakeSteam.me))
        XCTAssertNotNil(reopened.read(FakeSteam.relative))
    }

    func testFileThatCannotBeUsedCountsAsNoFile() throws {
        let files = AccountFiles<[String]>(directory: directory)
        files.write(["Mine"], for: FakeSteam.me, at: testNow)
        let mine = directory.appendingPathComponent("\(FakeSteam.me).json")
        let good = try String(contentsOf: mine, encoding: .utf8)

        for bad in ["", "{", "[]", good.replacingOccurrences(of: #""version":1"#, with: #""version":2"#),
                    good.replacingOccurrences(of: FakeSteam.me, with: FakeSteam.relative)] {
            XCTAssertNotEqual(bad, good)
            try bad.write(to: mine, atomically: true, encoding: .utf8)
            XCTAssertNil(files.read(FakeSteam.me), bad)
        }
        try good.write(to: mine, atomically: true, encoding: .utf8)
        XCTAssertNotNil(files.read(FakeSteam.me))
    }

    func testAccountNeverBecomesAnotherPath() {
        let files = AccountFiles<[String]>(directory: directory.appendingPathComponent("family"))

        files.write(["Mine"], for: "../outside", at: testNow)

        XCTAssertFalse(FileManager.default.fileExists(atPath: directory.path))
        XCTAssertEqual(files.read("../outside")?.content, ["Mine"], "It lives as long as the app.")
    }

    func testContentThatCouldNotBeSavedStillWinsOverTheOldFile() {
        AccountFiles<[String]>(directory: directory).write(["Old"], for: FakeSteam.me, at: testNow)
        let files = AccountFiles<[String]>(directory: directory, limit: 200)

        files.write([String(repeating: "long", count: 100)], for: FakeSteam.me, at: testNow)
        XCTAssertEqual(files.read(FakeSteam.me)?.content.first?.count, 400)

        files.write(["New"], for: FakeSteam.me, at: testNow)
        XCTAssertEqual(AccountFiles<[String]>(directory: directory).read(FakeSteam.me)?.content, ["New"])
    }
}
