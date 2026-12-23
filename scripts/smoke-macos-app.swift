// Opens the packaged app with a small invented library, plays with every page and photographs what it finds.
// Use: swift scripts/smoke-macos-app.swift <SteamBacklogPicker.app> <folder for the pictures>
import AppKit
import ApplicationServices

guard CommandLine.arguments.count == 3 else {
    print("Use: swift scripts/smoke-macos-app.swift <SteamBacklogPicker.app> <folder for the pictures>")
    exit(2)
}

let pictures = URL(fileURLWithPath: CommandLine.arguments[2])
let steam = FileManager.default.temporaryDirectory.appendingPathComponent("SmokeSteam-\(UUID().uuidString)")
let process = Process()

var problems: [String] = []

func finish(_ problem: String? = nil) -> Never {
    if process.isRunning {
        process.terminate()
    }
    try? FileManager.default.removeItem(at: steam)
    problems += problem.map { [$0] } ?? []
    problems.forEach { print("FAILED: \($0)") }
    if problems.isEmpty {
        print("Every page answered.")
    }
    exit(problems.isEmpty ? 0 : 1)
}

// MARK: A Steam folder

func write(_ content: String, to path: String) throws {
    let file = steam.appendingPathComponent(path)
    try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    try content.write(to: file, atomically: true, encoding: .utf8)
}

func createSteamFolder() throws {
    let games: [(title: String, minutes: Int, idleDays: Int?, gigabytes: Int?)] = [
        ("Last Lantern", 0, nil, 4), ("Neon Orchard", 41, 412, 3), ("Drift Cartographer", 7_350, 2, 11), ("Paper Kingdoms", 14_210, 95, 7),
        ("Brass Monsoon", 0, nil, 92), ("Quiet Orbit", 262, 611, nil), ("Salt and Circuit", 95, 9, 3), ("Moss Engine", 0, nil, nil),
        ("Cinder Rally", 540, 190, 38), ("Tiny Parliament", 28, 233, nil), ("Volt Monastery", 0, nil, 2), ("Copper Saints", 0, nil, nil)
    ]
    let now = Int(Date().timeIntervalSince1970)
    var activity = ""
    for (index, game) in games.enumerated() {
        let id = 90_000_010 + index * 10
        let session = game.idleDays.map { #""LastPlayed" "\#(now - $0 * 86_400)""# } ?? ""
        activity += #""\#(id)" { "name" "\#(game.title)" "Playtime" "\#(game.minutes)" "Playtime2wks" "\#(min(game.minutes, 200))" \#(session) } "#
        if let gigabytes = game.gigabytes {
            try write(
                #""AppState" { "appid" "\#(id)" "name" "\#(game.title)" "StateFlags" "4" "SizeOnDisk" "\#(gigabytes << 30)" }"#,
                to: "steamapps/appmanifest_\(id).acf"
            )
        }
    }
    try write(#""LibraryFolders" { "0" { "path" "\#(steam.path)" } }"#, to: "steamapps/libraryfolders.vdf")
    try write(#""users" { "76561198000000000" { "MostRecent" "1" } }"#, to: "config/loginusers.vdf")
    try write(
        #""UserLocalConfigStore" { "Software" { "Valve" { "Steam" { "apps" { \#(activity) } } } } }"#,
        to: "userdata/39734272/config/localconfig.vdf"
    )
}

// MARK: The app, as assistive technologies see it

func attribute(_ name: String, of element: AXUIElement) -> CFTypeRef? {
    var value: CFTypeRef?
    return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
}

func children(of element: AXUIElement) -> [AXUIElement] {
    attribute(kAXChildrenAttribute, of: element) as? [AXUIElement] ?? []
}

func find(_ identifier: String) -> AXUIElement? {
    var pending = attribute(kAXWindowsAttribute, of: AXUIElementCreateApplication(process.processIdentifier)) as? [AXUIElement] ?? []
    while let element = pending.popLast() {
        if attribute(kAXIdentifierAttribute, of: element) as? String == identifier {
            return element
        }
        pending += children(of: element)
    }
    return nil
}

func waitFor(_ identifier: String, enabled: Bool = false) -> AXUIElement {
    for _ in 0..<60 {
        if let element = find(identifier), !enabled || attribute(kAXEnabledAttribute, of: element) as? Bool == true {
            return element
        }
        guard process.isRunning else { finish("The app closed while showing \(identifier).") }
        usleep(250_000)
    }
    describe()
    finish("\(identifier) did not show up.")
}

func click(_ identifier: String) {
    AXUIElementPerformAction(waitFor(identifier, enabled: true), kAXPressAction as CFString)
    usleep(400_000)
}

/// Notes a text that differs from the expected one, and goes on.
func check(_ identifier: String, shows expected: String, after action: String) {
    let shown = attribute(kAXValueAttribute, of: waitFor(identifier)) as? String ?? ""
    print("After \(action): \(shown)")
    if !shown.contains(expected) {
        problems.append("Expected \"\(expected)\" after \(action), and found \"\(shown)\".")
    }
}

func press(_ key: CGKeyCode, _ flags: CGEventFlags = [], isHeld: Bool = false) {
    for isDown in [true, false] {
        let event = CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: isDown)
        event?.flags = flags
        event?.setIntegerValueField(.keyboardEventAutorepeat, value: isHeld && isDown ? 1 : 0)
        event?.postToPid(process.processIdentifier)
    }
    usleep(400_000)
}

/// Prints what a screen reader finds in the window.
func describe() {
    func line(_ element: AXUIElement, depth: Int) {
        let texts = [kAXRoleAttribute, kAXIdentifierAttribute, kAXDescriptionAttribute, kAXTitleAttribute, kAXValueAttribute, kAXHelpAttribute]
            .map { attribute($0, of: element).map { "\($0)" } ?? "" }
        print(String(repeating: "  ", count: depth) + texts.joined(separator: " | "))
        children(of: element).forEach { line($0, depth: depth + 1) }
    }
    (attribute(kAXWindowsAttribute, of: AXUIElementCreateApplication(process.processIdentifier)) as? [AXUIElement] ?? []).forEach { line($0, depth: 0) }
}

func photograph(_ name: String) {
    let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
    let window = windows.first {
        $0[kCGWindowOwnerPID as String] as? Int32 == process.processIdentifier && $0[kCGWindowLayer as String] as? Int == 0
    }
    guard let number = window?[kCGWindowNumber as String] as? Int else { finish("The app has no window for \(name).") }
    let camera = Process()
    camera.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
    camera.arguments = ["-x", "-o", "-l", String(number), pictures.appendingPathComponent("app-\(name).png").path]
    try? camera.run()
    camera.waitUntilExit()
}

// MARK: The visit

try createSteamFolder()
try FileManager.default.createDirectory(at: pictures, withIntermediateDirectories: true)
process.executableURL = URL(fileURLWithPath: CommandLine.arguments[1]).appendingPathComponent("Contents/MacOS/SteamBacklogPickerMac")
process.arguments = ["-AppleLocale", "pt_BR", "-AppleLanguages", "(\"pt-BR\")"]
process.environment = ProcessInfo.processInfo.environment.merging(["STEAM_PATH": steam.path]) { $1 }
try process.run()
print("Accessibility: \(AXIsProcessTrusted()), screen recording: \(CGPreflightScreenCaptureAccess())")

let digit2: CGKeyCode = 19, digit3: CGKeyCode = 20, letterD: CGKeyCode = 2, letterZ: CGKeyCode = 6
let leftArrow: CGKeyCode = 123, rightArrow: CGKeyCode = 124, delete: CGKeyCode = 51
let arrowFlags: CGEventFlags = [.maskNumericPad, .maskSecondaryFn]

sleep(4)
let app = AXUIElementCreateApplication(process.processIdentifier)
print("Brought to the front: \(AXUIElementSetAttributeValue(app, kAXFrontmostAttribute as CFString, kCFBooleanTrue) == .success)")
print("In front: \(NSWorkspace.shared.frontmostApplication?.localizedName ?? "nobody")")
photograph("start")
_ = waitFor("Filters_DrawButton", enabled: true)
photograph("discover-empty")
describe()

click("Draw_Mode_NeverPlayed")
press(letterD, .maskCommand)
_ = waitFor("GameDetails_DrawSummary")
usleep(600_000)
photograph("discover")
describe()

press(digit2, .maskCommand)
click("Draw_Mode_Surprise")
_ = waitFor("Duel_Start", enabled: true)
photograph("duel-intro")
click("Duel_Start")
check("Duel_Progress", shows: "duelo 1 de 4", after: "the start")
photograph("duel")
describe()
press(leftArrow, arrowFlags)
check("Duel_Progress", shows: "duelo 2 de 4", after: "the left arrow")
press(leftArrow, arrowFlags, isHeld: true)
check("Duel_Progress", shows: "duelo 2 de 4", after: "holding the left arrow")
press(delete)
check("Duel_Progress", shows: "duelo 1 de 4", after: "Delete")
press(rightArrow, arrowFlags)
check("Duel_Progress", shows: "duelo 2 de 4", after: "the right arrow")
press(letterZ, .maskCommand)
check("Duel_Progress", shows: "duelo 1 de 4", after: "Command and Z")
for _ in 0..<7 where find("Duel_RightCard") != nil {
    click("Duel_RightCard")
}
_ = waitFor("Duel_ChampionTitle")
photograph("duel-result")
describe()

press(digit3, .maskCommand)
sleep(1)
photograph("insights")
describe()
_ = waitFor("Insights_Headline")
finish()
