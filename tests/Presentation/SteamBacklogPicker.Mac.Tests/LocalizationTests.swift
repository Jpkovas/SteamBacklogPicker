import XCTest
@testable import SteamBacklogPickerMac

final class LocalizationTests: XCTestCase {
    /// What the other apps say about things that cannot happen in this one.
    private static let onlyElsewhere: Set = [
        // This app reads the profile once, keeps its settings with the system and has no other way to fail.
        "Sync_Problem_ProfileChanged", "Sync_Problem_NetworkChoiceNotSaved", "Sync_Problem_Unexpected",
        // Nor does it ask about the games that Steam's files already describe.
        "Sync_Confirming"
    ]

    /// Texts about keys and places that are different on a Mac.
    private static let differentHere: Set = ["Duel_Keys", "Draw_ModeNeedsStoreData", "Insights_NoDataHelp", "Shortcut_KeysPages"]

    /// Texts of the Linux windows that this app leaves out.
    private static let notShownHere: Set = [
        // Small print above a title that already says it.
        "Workspace_Connection", "Workspace_Ready",
        // The button says Filters_DrawButton.
        "Workspace_Pick"
    ]

    /// Texts that the other apps leave out.
    private static let shownOnlyHere: Set = [
        // They say the same with other words.
        "Filters_DrawButton", "Filters_DrawButton_HelpText", "Filters_PanelAutomationName", "Filters_RefreshButton", "Filters_RequireInstalled",
        "Filters_SelectCollection_HelpText", "Filters_Title", "GameDetails_InstallState_FamilySharing", "GameDetails_InstallationAutomation",
        "GameDetails_NextGameTitle", "GameDetails_PanelAutomationName", "GameDetails_SelectedTitleAutomation", "Header_Tagline",
        "Language_English", "Language_Portuguese", "Search_Clear", "Status_Title",
        // A Mac has a menu bar, which also says when it cannot open Steam.
        "GameLaunch_OpenFailed", "Menu_Copy", "Menu_Cut", "Menu_Edit", "Menu_File", "Menu_Game", "Menu_Paste", "Menu_Quit", "Menu_SelectAll",
        "Menu_View", "Shortcut_KeysClassify"
    ]

    func testTextsAreTheOnesOfTheOtherApps() throws {
        let source = try String(
            contentsOfFile: "src/Presentation/SteamBacklogPicker.AppCore/Services/Localization/LocalizationService.cs",
            encoding: .utf8
        )
        let halves = source.components(separatedBy: " English = ")
        XCTAssertEqual(halves.count, 2)

        for (language, half) in zip([AppLanguage.portuguese, .english], halves) {
            let texts = matches(of: #"\["(\w+)"\] = "(.*)",\n"#, in: half).map { (key: $0[0], text: $0[1]) }
            XCTAssertGreaterThan(texts.count, 300)
            for (key, text) in texts where !Self.onlyElsewhere.contains(key) {
                let here = Localization.text(key, language: language)
                XCTAssertNotEqual(here, key, "Missing \(key) for \(language.rawValue)")
                if !Self.differentHere.contains(key) {
                    XCTAssertEqual(
                        here.replacingOccurrences(of: "%ld", with: "%@"),
                        text.replacingOccurrences(of: #"\{\d\}"#, with: "%@", options: .regularExpression)
                            .replacingOccurrences(of: #"\""#, with: "\""),
                        "\(key) for \(language.rawValue)"
                    )
                }
            }
        }
    }

    /// Whoever adds something to the windows of the other apps finds out here that this one lacks it.
    func testEveryTextOfTheLinuxWindowsIsShownHere() throws {
        let windows = try sources(in: "src/Presentation/SteamBacklogPicker.Linux/Views", withExtension: "axaml")
        let wanted = Set(matches(of: #"\{DynamicResource (\w+_\w+)\}"#, in: windows).map { $0[0] })
        XCTAssertGreaterThan(wanted.count, 50)

        XCTAssertEqual(wanted.subtracting(try textsShownHere()).sorted(), Self.notShownHere.sorted())
    }

    /// And whoever adds something only here finds out that the other apps lack it.
    func testEveryTextShownHereIsShownByTheOtherApps() throws {
        let theirs = try [
            sources(in: "src/Presentation/SteamBacklogPicker.AppCore", withExtension: "cs", except: "LocalizationService.cs"),
            sources(in: "src/Presentation/SteamBacklogPicker.Linux", withExtension: "cs"),
            sources(in: "src/Presentation/SteamBacklogPicker.Linux/Views", withExtension: "axaml")
        ].joined(separator: "\n")
        let named = Set(matches(of: #""(\w+_\w+)"|\{DynamicResource (\w+_\w+)\}"#, in: theirs).map { $0[0] + $0[1] })
        // Some names are put together, as in "Sort_" + sort.
        let beginnings = Set(matches(of: #""(\w+_)(?:"\s*\+|\{)"#, in: theirs).map { $0[0] })

        let missing = try textsShownHere().subtracting(named).filter { text in !beginnings.contains(where: text.hasPrefix) }

        XCTAssertEqual(missing.sorted(), Self.shownOnlyHere.sorted())
    }

    func testSharedDesktopLocalizationKeysResolveForBothLanguages() {
        let keys = [
            "Filters_PanelAutomationName",
            "Filters_SelectCollection",
            "Filters_SelectCollection_HelpText",
            "Filters_RefreshButton_Automation",
            "Filters_DrawButton_Automation",
            "Filters_DrawButton_HelpText",
            "Status_Title",
            "GameDetails_PanelAutomationName",
            "GameDetails_StorefrontLabel",
            "GameDetails_ArtworkLabel",
            "GameDetails_MetadataLabel",
            "GameDetails_SelectedTitleAutomation",
            "GameDetails_InstallationAutomation",
            "GameDetails_PlayButton_Automation",
            "GameDetails_InstallButton_Automation",
            "GameDetails_DrawingOverlay",
            "Storefront_Unknown",
            "Common_GameCount_Singular",
            "Common_GameCount_Plural",
            "GameLaunch_UnsupportedStorefront",
            "GameLaunch_LaunchNotInstalled",
            "GameLaunch_SteamMissingAppId",
            "GameLaunch_SteamAlreadyInstalled",
            "GameLaunch_OpenFailed"
        ]

        for language in AppLanguage.allCases {
            for key in keys {
                XCTAssertNotEqual(Localization.text(key, language: language), key, "Missing \(key) for \(language.rawValue)")
            }
        }
    }

    func testWorkspaceGameCountFormatsNumericArgumentsInBothLanguages() {
        XCTAssertEqual(Localization.format("Workspace_CountSummary", language: .portuguese, 2, 10), "2 de 10 jogos")
        XCTAssertEqual(Localization.format("Workspace_CountSummary", language: .english, 2, 10), "2 of 10 games")
    }

    func testLaunchFailureLocalizationMatchesSharedDesktopStrings() {
        let expected: [(String, AppLanguage, String)] = [
            (
                "GameLaunch_UnsupportedStorefront",
                .portuguese,
                "Esta loja ainda não oferece suporte ao lançamento pelo SteamBacklog Picker."
            ),
            (
                "GameLaunch_UnsupportedStorefront",
                .english,
                "This storefront does not support launching from SteamBacklog Picker yet."
            ),
            (
                "GameLaunch_LaunchNotInstalled",
                .portuguese,
                "Instale o jogo antes de executá-lo."
            ),
            (
                "GameLaunch_LaunchNotInstalled",
                .english,
                "Install the game before launching it."
            ),
            (
                "GameLaunch_SteamMissingAppId",
                .portuguese,
                "O identificador do aplicativo Steam está ausente para este jogo."
            ),
            (
                "GameLaunch_SteamMissingAppId",
                .english,
                "The Steam app identifier is missing for this game."
            ),
            (
                "GameLaunch_SteamAlreadyInstalled",
                .portuguese,
                "O jogo já está instalado via Steam."
            ),
            (
                "GameLaunch_SteamAlreadyInstalled",
                .english,
                "The game is already installed via Steam."
            )
        ]

        for (key, language, value) in expected {
            XCTAssertEqual(Localization.text(key, language: language), value, "\(key) \(language.rawValue)")
        }
    }

    /// The groups of every match.
    private func matches(of pattern: String, in text: String) -> [[String]] {
        let regex = try! NSRegularExpression(pattern: pattern)
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).map { match in
            (1..<match.numberOfRanges).map { Range(match.range(at: $0), in: text).map { String(text[$0]) } ?? "" }
        }
    }

    private func textsShownHere() throws -> Set<String> {
        let code = try sources(in: "src/Presentation/SteamBacklogPicker.Mac", withExtension: "swift", except: "Localization.swift")
        var shown = Set(matches(of: #"(?<!accessibilityIdentifier\()"(\w+_\w+)""#, in: code).map { $0[0] })
        shown.formUnion(LibraryQuery.Status.options.map(\.textKey))
        shown.formUnion(BacklogStatus.menuOrder.map { "Backlog_" + $0.name })
        shown.formUnion(LibraryQuery.Owner.allCases.map { "Workspace_" + $0.rawValue })
        shown.formUnion(AppPage.allCases.map { "Workspace_" + $0.rawValue })
        return shown.filter { Localization.text($0, language: .english) != $0 }
    }

    private func sources(in directory: String, withExtension fileExtension: String, except name: String = "") throws -> String {
        let files = try XCTUnwrap(FileManager.default.enumerator(at: URL(fileURLWithPath: directory), includingPropertiesForKeys: nil))
            .compactMap { $0 as? URL }
            .filter { $0.pathExtension == fileExtension && $0.lastPathComponent != name }
        return try files.map { try String(contentsOf: $0, encoding: .utf8) }.joined(separator: "\n")
    }
}
