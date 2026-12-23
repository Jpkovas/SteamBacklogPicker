import AppKit
import CoreImage
import SwiftUI
import XCTest
@testable import SteamBacklogPickerMac

/// Opens every page in a window, with invented games. Set SCREENSHOT_DIR to keep the pictures.
@MainActor
final class PageTests: XCTestCase {
    private enum Scene: String, CaseIterable {
        case empty
        case drawing
        case suspense
        case drawn
        case advancedFilters
        case noMatches
        case duelIntro
        case duel
        case duelResult
        case library
        case search
        case insights
        case noActivity
        case history
        case noHistory
        case settings
        case login
        case familyOutdated
    }

    /// Acts like the window of the active application, on a screen that is always large enough.
    private final class StageWindow: NSWindow {
        override var isKeyWindow: Bool { true }
        override var isMainWindow: Bool { true }

        override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
            frameRect
        }
    }

    /// Sees the requests of the shared session and answers none.
    private final class RequestWitness: URLProtocol {
        static let addresses = Collected<URL>()

        override class func canInit(with request: URLRequest) -> Bool {
            request.url.map(addresses.append)
            return false
        }
    }

    /// What the smallest window leaves for the page, below the title bar.
    private static let smallestContent = NSSize(width: 900, height: 622)

    func testEveryPageShowsUp() async throws {
        let covers = try makeCoverFolder()
        defer { try? FileManager.default.removeItem(at: covers) }
        let library = try DemoLibrary.games(coversIn: covers)
        let looks: [(name: String, size: NSSize, language: AppLanguage, appearance: NSAppearance.Name)] = [
            ("smallest", Self.smallestContent, .portuguese, .darkAqua),
            ("initial", NSSize(width: 1_100, height: 700), .portuguese, .darkAqua),
            ("largest", NSSize(width: 1_168, height: 802), .english, .aqua),
            // No window is this tall. It shows what the others only show after scrolling.
            ("whole", NSSize(width: 1_100, height: 1_360), .portuguese, .darkAqua)
        ]

        for scene in Scene.allCases {
            for look in looks {
                let store = await makeStore(scene, library: library, language: look.language)
                let window = open(store, size: look.size, appearance: look.appearance)
                try await Task.sleep(nanoseconds: 150_000_000)

                let picture = try photograph(window, as: "\(scene.rawValue)-\(look.name)")

                XCTAssertEqual(picture.size, look.size, "\(scene) changed the size of the \(look.name) window.")
                XCTAssertGreaterThan(colorCount(in: picture), 12, "\(scene) in the \(look.name) window looks empty.")
                window.close()
            }
        }
    }

    func testEveryPageFitsInTheSmallestWindow() async throws {
        let covers = try makeCoverFolder()
        defer { try? FileManager.default.removeItem(at: covers) }
        let library = try DemoLibrary.games(coversIn: covers)

        for scene in Scene.allCases {
            for language in AppLanguage.allCases {
                let store = await makeStore(scene, library: library, language: language)
                let page = NSHostingController(rootView: ContentView().environmentObject(store))

                let size = page.sizeThatFits(in: Self.smallestContent)

                XCTAssertLessThanOrEqual(size.width, Self.smallestContent.width, "\(scene) in \(language) is too wide.")
                XCTAssertLessThanOrEqual(size.height, Self.smallestContent.height, "\(scene) in \(language) is too tall.")
            }
        }
    }

    func testDuelAnswersToTheKeyboard() async throws {
        let store = await makeStore(.duelIntro, library: (1...8).map { testGame(UInt32($0), "Game \($0)", minutes: 0) }, language: .english)
        store.startDuel()
        let window = open(store, size: Self.smallestContent, appearance: .darkAqua)
        defer { window.close() }
        try await Task.sleep(nanoseconds: 150_000_000)
        let opening = try XCTUnwrap(store.duel)

        try await press("\u{F702}", keyCode: 123, in: window)
        XCTAssertEqual(store.duel, opening.choosing(.left))
        try await press("\u{F702}", keyCode: 123, isHeld: true, in: window)
        XCTAssertEqual(store.duel, opening.choosing(.left), "Holding the key chose again.")
        try await press("\u{F703}", keyCode: 124, in: window)
        XCTAssertEqual(store.duel, opening.choosing(.left).choosing(.right))
        try await press("\u{7F}", keyCode: 51, in: window)
        XCTAssertEqual(store.duel, opening.choosing(.left))
    }

    func testLibraryOpensTheRowThatTheArrowsChose() async throws {
        let store = await makeStore(.library, library: (1...8).map { testGame(UInt32($0), "Game \($0)", minutes: 0) }, language: .english)
        let window = open(store, size: Self.smallestContent, appearance: .darkAqua)
        defer { window.close() }
        try await Task.sleep(nanoseconds: 300_000_000)

        try await press("\u{F701}", keyCode: 125, in: window)
        try await press("\u{F701}", keyCode: 125, in: window)
        XCTAssertEqual(store.gameToClassify?.title, "Game 2", "The keys went to \(String(describing: window.firstResponder)).")
        try await press("\r", keyCode: 36, in: window)

        XCTAssertEqual(store.page, .discover)
        XCTAssertEqual(store.selectedGame?.title, "Game 2")
    }

    func testClassifiedRowGivesItsPlaceToTheNext() async throws {
        let store = await makeStore(.empty, library: (1...8).map { testGame(UInt32($0), "Game \($0)", minutes: 0) }, language: .english)
        store.page = .library
        let window = open(store, size: Self.smallestContent, appearance: .darkAqua)
        defer { window.close() }
        try await Task.sleep(nanoseconds: 300_000_000)
        try await press("\u{F701}", keyCode: 125, in: window)
        try await press("\u{F701}", keyCode: 125, in: window)

        for title in ["Game 2", "Game 3", "Game 4"] {
            let game = try XCTUnwrap(store.gameToClassify)
            XCTAssertEqual(game.title, title)
            store.classify(game, as: .completed)
            try await Task.sleep(nanoseconds: 300_000_000)
        }
        XCTAssertEqual(store.gameToClassify?.title, "Game 5")
        try await press("\u{F700}", keyCode: 126, in: window)
        XCTAssertEqual(store.gameToClassify?.title, "Game 1", "The arrows should go on from the row that took the place.")
    }

    func testSearchIsReadyToTypeAndEscapeClearsIt() async throws {
        let store = await makeStore(.empty, library: (1...8).map { testGame(UInt32($0), "Game \($0)", minutes: 0) }, language: .english)
        let window = open(store, size: Self.smallestContent, appearance: .darkAqua)
        defer { window.close() }
        try await Task.sleep(nanoseconds: 150_000_000)

        store.search()
        try await Task.sleep(nanoseconds: 300_000_000)
        try await press("7", keyCode: 26, in: window)
        XCTAssertEqual(store.page, .library)
        XCTAssertEqual(store.query.search, "7")
        XCTAssertEqual(store.visibleGames.map(\.title), ["Game 7"])

        try await press("\u{1B}", keyCode: 53, in: window)
        XCTAssertEqual(store.query.search, "")
    }

    /// The phone reads the code from the screen, so the test does the same.
    func testLoginCodeOnTheScreenSaysTheAddress() async throws {
        let store = await makeStore(.login, library: (1...8).map { testGame(UInt32($0), "Game \($0)") }, language: .english)
        let window = open(store, size: Self.smallestContent, appearance: .darkAqua)
        defer { window.close() }
        try await Task.sleep(nanoseconds: 150_000_000)

        let screen = try XCTUnwrap(CIImage(bitmapImageRep: try photograph(window)))
        let reader = try XCTUnwrap(CIDetector(
            ofType: CIDetectorTypeQRCode, context: nil, options: [CIDetectorAccuracy: CIDetectorAccuracyHigh]
        ))
        let addresses = reader.features(in: screen).compactMap { ($0 as? CIQRCodeFeature)?.messageString }

        XCTAssertEqual(addresses, [try XCTUnwrap(store.sync.challenge).absoluteString])
    }

    func testArtworkGivesUpAfterEveryPictureFails() async throws {
        let folder = try makeCoverFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let unreadable = try (1...3).map { index in
            let file = folder.appendingPathComponent("\(index).jpg")
            try Data("not a picture".utf8).write(to: file)
            return file
        }
        // Nothing answers on these ports.
        let unreachable = try (1...3).map { try XCTUnwrap(URL(string: "https://127.0.0.1:\($0)/cover.jpg")) }
        let gaveUp = expectation(description: "The placeholder shows up")
        gaveUp.assertForOverFulfill = false
        let artwork = GameArtwork(pictures: GamePictures(urls: unreadable + unreachable)) {
            Color.gray.onAppear { gaveUp.fulfill() }
        }

        let window = open(artwork, size: NSSize(width: 460, height: 215), appearance: .darkAqua)
        defer { window.close() }

        await fulfillment(of: [gaveUp], timeout: 5)
    }

    func testCoverThatCameOnceShowsUpWithoutTheNetwork() async throws {
        let folder = try makeCoverFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let cover = try Data(contentsOf: XCTUnwrap(DemoLibrary.games(coversIn: folder)[0].coverURL))
        // Nothing answers on this port, so only the earlier answer can help.
        let known = try XCTUnwrap(URL(string: "https://127.0.0.1:1/\(UUID().uuidString).jpg"))
        let answer = try XCTUnwrap(HTTPURLResponse(url: known, statusCode: 200, httpVersion: nil, headerFields: nil))
        URLCache.shared.storeCachedResponse(CachedURLResponse(response: answer, data: cover), for: URLRequest(url: known))
        defer { URLCache.shared.removeCachedResponse(for: URLRequest(url: known)) }
        let unknown = try XCTUnwrap(URL(string: "https://127.0.0.1:1/\(UUID().uuidString).jpg"))
        URLProtocol.registerClass(RequestWitness.self)
        defer { URLProtocol.unregisterClass(RequestWitness.self) }

        let offline = await ArtworkLoader.shared.load(GamePictures(urls: [unknown, known], isNetworkAllowed: false))

        XCTAssertNotNil(offline)
        XCTAssertFalse(RequestWitness.addresses.all.contains(unknown), "Without the network nobody may be asked.")
        _ = await ArtworkLoader.shared.load(GamePictures(urls: [unknown, known]))
        XCTAssertTrue(RequestWitness.addresses.all.contains(unknown))
    }

    func testSymbolsExist() {
        let controls = [
            "arrow.clockwise", "checkmark", "chevron.down", "chevron.up", "chevron.up.chevron.down", "magnifyingglass", "play.fill",
            "shuffle", "xmark.circle.fill"
        ]
        for symbol in DrawMode.allCases.map(\.symbolName) + controls + ["flag.2.crossed.fill", "gamecontroller"] {
            XCTAssertNotNil(NSImage(systemSymbolName: symbol, accessibilityDescription: nil), "macOS has no symbol named \(symbol).")
        }
    }

    // MARK: Helpers

    private func makeCoverFolder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("SteamBacklogPickerMacTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    private func makeStore(_ scene: Scene, library: [GameEntry], language: AppLanguage) async -> AppStore {
        let store = AppStore(
            loadLibrary: { library },
            openURL: { _ in true },
            notificationSender: NullGameNotificationService(),
            diagnosticLogger: NullDiagnosticLogger(),
            randomDouble: { 0 },
            drawDelayNanoseconds: 0,
            initialHistory: [
                SelectionHistoryEntry(gameId: library[0].id, title: library[0].title, selectedAt: testNow.addingTimeInterval(-86_400 * 20)),
                SelectionHistoryEntry(gameId: library[2].id, title: library[2].title, selectedAt: testNow.addingTimeInterval(-86_400 * 5))
            ],
            initialLanguage: language,
            persistState: false,
            now: { testNow }
        )
        store.library = library
        store.showEligibleCount()

        switch scene {
        case .empty:
            break
        case .drawing:
            store.isDrawing = true
        case .suspense:
            store.isDrawing = true
            store.suspenseTitle = library[library.count / 2].title
        case .drawn:
            store.preferences.drawMode = .curated
            await store.drawGame()
        case .advancedFilters:
            store.showsAdvancedFilters = true
            store.preferences.filters.playtime = .neverPlayed
            store.preferences.filters.requireControllerSupport = true
            store.previewSuggestion()
        case .noMatches:
            store.query.search = "zzz"
        case .duelIntro:
            store.page = .duel
        case .duel:
            store.page = .duel
            store.startDuel()
            store.chooseContender(.left)
        case .duelResult:
            store.page = .duel
            store.startDuel()
            while store.isDuelRunning {
                store.chooseContender(.left)
            }
        case .library:
            sortByTitle(store)
            for (game, status) in zip(store.library, [BacklogStatus.wantToPlay, .none, .playing, .completed]) {
                store.classify(game, as: status)
            }
            store.page = .library
        case .search:
            sortByTitle(store)
            store.query.search = "verdigris"
            store.page = .library
        case .insights:
            store.page = .insights
        case .noActivity:
            store.library = library.map { game in
                var unknown = game
                unknown.playtimeMinutes = nil
                unknown.lastPlayed = nil
                return unknown
            }
            store.page = .insights
        case .history:
            await store.drawGame()
            store.page = .history
        case .noHistory:
            store.clearHistory()
            store.page = .history
        case .settings:
            store.page = .settings
        case .login:
            store.sync.isConnecting = true
            store.sync.message = .waitingForApproval
            store.sync.challenge = URL(string: "https://s.team/q/1/1234567890123456789")
            store.page = .settings
        case .familyOutdated:
            store.sync.message = .partial
            store.sync.problem = .familyOutdated
            store.page = .settings
        }
        return store
    }

    /// Like the games that come from Steam. The other scenes want the most telling game first.
    private func sortByTitle(_ store: AppStore) {
        store.library.sort { $0.title < $1.title }
    }

    private func open(_ store: AppStore, size: NSSize, appearance: NSAppearance.Name) -> NSWindow {
        let page = ContentView()
            .environmentObject(store)
            .frame(minWidth: Self.smallestContent.width, minHeight: Self.smallestContent.height)
        return open(page, size: size, appearance: appearance)
    }

    private func open(_ view: some View, size: NSSize, appearance: NSAppearance.Name) -> NSWindow {
        let window = StageWindow(
            contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: appearance)
        window.contentView = NSHostingView(rootView: view)
        window.setContentSize(size)
        window.makeKeyAndOrderFront(nil)
        return window
    }

    /// A picture with a name stays in SCREENSHOT_DIR.
    private func photograph(_ window: NSWindow, as name: String? = nil) throws -> NSBitmapImageRep {
        let view = try XCTUnwrap(window.contentView)
        view.layoutSubtreeIfNeeded()
        // Twice the points, to be sharp on any screen.
        let picture = try XCTUnwrap(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(view.bounds.width) * 2, pixelsHigh: Int(view.bounds.height) * 2, bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ))
        picture.size = view.bounds.size
        view.cacheDisplay(in: view.bounds, to: picture)

        if let name, let path = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"] {
            let folder = URL(fileURLWithPath: path)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try picture.representation(using: .png, properties: [:])?.write(to: folder.appendingPathComponent("\(name).png"))
        }
        return picture
    }

    /// Like the application does: the event leaves the queue, key equivalents have the first word, then the focused view and the window.
    private func press(_ characters: String, keyCode: UInt16, isHeld: Bool = false, in window: NSWindow) async throws {
        let key = try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: keyCode > 120 ? [.function, .numericPad] : [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber, context: nil, characters: characters, charactersIgnoringModifiers: characters,
            isARepeat: isHeld, keyCode: keyCode
        ))
        NSApplication.shared.postEvent(key, atStart: true)
        let event = try XCTUnwrap(NSApplication.shared.nextEvent(matching: .keyDown, until: nil, inMode: .default, dequeue: true))
        if !window.performKeyEquivalent(with: event) {
            window.sendEvent(event)
        }
        try await Task.sleep(nanoseconds: 100_000_000)
    }

    private func colorCount(in picture: NSBitmapImageRep) -> Int {
        var colors = Set<[Int]>()
        for x in stride(from: 0, to: picture.pixelsWide, by: 48) {
            for y in stride(from: 0, to: picture.pixelsHigh, by: 48) {
                guard let color = picture.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB) else { continue }
                colors.insert([color.redComponent, color.greenComponent, color.blueComponent].map { Int($0 * 31) })
            }
        }
        return colors.count
    }
}
