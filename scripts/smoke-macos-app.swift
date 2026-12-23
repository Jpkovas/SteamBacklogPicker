// Opens the packaged app with a small invented library, plays with every page and photographs what it finds.
// It also exports the library, to the folder that the save panel suggests, and removes the files at once.
// The last clicks are of the real pointer, so leave the mouse alone.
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
var announcements: [String] = []
var openMenu: AXUIElement?
var listener: AXObserver?

func finish(_ problem: String? = nil) -> Never {
    if process.isRunning {
        process.terminate()
    }
    try? FileManager.default.removeItem(at: steam)
    problems += problem.map { [$0] } ?? []
    print("Told to VoiceOver: \(announcements)")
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
        activity += #""\#(id)" { "name" "\#(game.title)" "AppType" "game" "Playtime" "\#(game.minutes)" "Playtime2wks" "\#(min(game.minutes, 200))" \#(session) } "#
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

/// Follows what the app asks VoiceOver to say, and the menus that it opens.
func listen(to app: AXUIElement) {
    AXObserverCreateWithInfoCallback(process.processIdentifier, { _, element, name, details, _ in
        if name as String == kAXMenuOpenedNotification {
            openMenu = element
        } else {
            announcements.append((details as NSDictionary)[kAXAnnouncementKey] as? String ?? "")
        }
    }, &listener)
    guard let listener, [kAXAnnouncementRequestedNotification, kAXMenuOpenedNotification].allSatisfy({
        AXObserverAddNotification(listener, app, $0 as CFString, nil) == .success
    }) else {
        finish("Nobody can follow the announcements of the app.")
    }
    CFRunLoopAddSource(CFRunLoopGetCurrent(), AXObserverGetRunLoopSource(listener), .defaultMode)
}

/// Lets the announcements arrive. Without a listener it returns at once.
func idle(for seconds: TimeInterval) {
    RunLoop.current.run(until: Date(timeIntervalSinceNow: seconds))
}

func attribute(_ name: String, of element: AXUIElement) -> CFTypeRef? {
    var value: CFTypeRef?
    return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
}

func children(of element: AXUIElement) -> [AXUIElement] {
    attribute(kAXChildrenAttribute, of: element) as? [AXUIElement] ?? []
}

func find(where matches: (AXUIElement) -> Bool) -> AXUIElement? {
    find(in: attribute(kAXWindowsAttribute, of: AXUIElementCreateApplication(process.processIdentifier)) as? [AXUIElement] ?? [], where: matches)
}

func find(in elements: [AXUIElement], where matches: (AXUIElement) -> Bool) -> AXUIElement? {
    var pending = elements
    while let element = pending.popLast() {
        if matches(element) {
            return element
        }
        pending += children(of: element)
    }
    return nil
}

func find(_ identifier: String) -> AXUIElement? {
    find { attribute(kAXIdentifierAttribute, of: $0) as? String == identifier }
}

func waitFor(_ name: String, enabled: Bool = false, _ find: () -> AXUIElement?) -> AXUIElement {
    for _ in 0..<60 {
        if let element = find(), !enabled || attribute(kAXEnabledAttribute, of: element) as? Bool == true {
            return element
        }
        guard process.isRunning else { finish("The app closed while showing \(name).") }
        idle(for: 0.25)
    }
    describe()
    finish("\(name) did not show up.")
}

func waitFor(_ identifier: String, enabled: Bool = false) -> AXUIElement {
    waitFor(identifier, enabled: enabled) { find(identifier) }
}

/// Keys and announcements need the app in front, and somebody may be using this computer.
func bringToFront() {
    for _ in 0..<20 where !isInFront() {
        AXUIElementSetAttributeValue(app, kAXFrontmostAttribute as CFString, kCFBooleanTrue)
        idle(for: 0.1)
    }
}

func isInFront() -> Bool {
    attribute(kAXFrontmostAttribute, of: app) as? Bool == true
}

func click(_ identifier: String) {
    bringToFront()
    AXUIElementPerformAction(waitFor(identifier, enabled: true), kAXPressAction as CFString)
    idle(for: 0.4)
}

/// Empty when the element is not on screen.
func value(of identifier: String, _ name: String = kAXValueAttribute) -> String {
    find(identifier).flatMap { attribute(name, of: $0) } as? String ?? ""
}

/// The game that the arrows chose in the library.
func selectedRow() -> String {
    let rows = find("Library_List").flatMap { attribute(kAXSelectedRowsAttribute, of: $0) } as? [AXUIElement] ?? []
    let game = find(in: rows) { (attribute(kAXIdentifierAttribute, of: $0) as? String ?? "").hasPrefix("Library_Row_") }
    return game.flatMap { attribute(kAXDescriptionAttribute, of: $0) } as? String ?? ""
}

/// Who gets the keys.
func focus() -> String {
    guard let element = attribute(kAXFocusedUIElementAttribute, of: app) else { return "nobody" }
    return [kAXRoleAttribute, kAXIdentifierAttribute].map { attribute($0, of: element as! AXUIElement) as? String ?? "" }.joined(separator: " ")
}

/// Notes a value that never becomes the expected one, and goes on.
func check(_ identifier: String, _ name: String = kAXValueAttribute, is expected: String, after action: String) {
    for _ in 0..<20 where value(of: identifier, name) != expected {
        idle(for: 0.25)
    }
    let found = value(of: identifier, name)
    print("After \(action): \(found)")
    if found != expected {
        problems.append("Expected \"\(expected)\" after \(action), and found \"\(found)\".")
    }
}

func checkMatch(_ number: Int, after action: String) {
    check("Duel_Progress", is: "Quartas de final, duelo \(number) de 4", after: action)
}

/// Notes an announcement that never comes, and goes on.
func checkAnnouncement(_ expected: String) {
    for _ in 0..<20 where !announcements.contains(expected) {
        idle(for: 0.25)
    }
    if !announcements.contains(expected) {
        problems.append("VoiceOver was never told \"\(expected)\".\(isInFront() ? "" : " The app is no longer in front.")")
    }
}

func press(_ key: CGKeyCode, _ flags: CGEventFlags = [], isHeld: Bool = false) {
    bringToFront()
    for isDown in [true, false] {
        let event = CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: isDown)
        event?.flags = flags
        event?.setIntegerValueField(.keyboardEventAutorepeat, value: isHeld && isDown ? 1 : 0)
        event?.postToPid(process.processIdentifier)
    }
    idle(for: 0.4)
}

func type(_ text: String) {
    bringToFront()
    for character in text.utf16 {
        for isDown in [true, false] {
            let event = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: isDown)
            event?.keyboardSetUnicodeString(stringLength: 1, unicodeString: [character])
            event?.postToPid(process.processIdentifier)
        }
    }
    idle(for: 0.4)
}

/// The middle of an element, on the screen.
func center(of element: AXUIElement) -> CGPoint {
    var origin = CGPoint.zero
    var size = CGSize.zero
    if let position = attribute(kAXPositionAttribute, of: element), let extent = attribute(kAXSizeAttribute, of: element) {
        AXValueGetValue(position as! AXValue, .cgPoint, &origin)
        AXValueGetValue(extent as! AXValue, .cgSize, &size)
    }
    return CGPoint(x: origin.x + size.width / 2, y: origin.y + size.height / 2)
}

/// Clicks with the pointer itself, which has to get through the list to what is inside its rows. Never clicks on another app.
func point(at element: AXUIElement, _ button: CGMouseButton = .left) {
    let place = center(of: element)
    var target: AXUIElement?
    var owner: pid_t = 0
    AXUIElementCopyElementAtPosition(AXUIElementCreateSystemWide(), Float(place.x), Float(place.y), &target)
    if let target {
        AXUIElementGetPid(target, &owner)
    }
    guard owner == process.processIdentifier else {
        problems.append("The pointer found \(NSRunningApplication(processIdentifier: owner)?.localizedName ?? "nobody") at \(place).")
        return
    }
    let click: [CGEventType] = button == .left ? [.leftMouseDown, .leftMouseUp] : [.rightMouseDown, .rightMouseUp]
    for type in [.mouseMoved] + click {
        CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: place, mouseButton: button)?.post(tap: .cghidEventTap)
    }
    idle(for: 0.4)
}

/// Picks from the menu that a click of the pointer opens.
func choose(_ title: String, fromMenuOf identifier: String, _ button: CGMouseButton = .left) {
    openMenu = nil
    bringToFront()
    point(at: waitFor(identifier, enabled: true), button)
    for _ in 0..<20 where openMenu == nil {
        idle(for: 0.25)
    }
    let choices = openMenu.map { children(of: $0) } ?? []
    let titles = choices.map { attribute(kAXTitleAttribute, of: $0) as? String ?? "" }
    guard let index = titles.firstIndex(of: title) else {
        problems.append("Expected \"\(title)\" in the menu of \(identifier), and found \(titles).")
        press(escape)
        return
    }
    point(at: choices[index])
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

/// The panel belongs to the system, so nobody promises its identifiers, nor the language of its titles.
func saveInPanel() {
    let save = waitFor("The save panel", enabled: true) {
        find("OKButton") ?? find { attribute(kAXRoleAttribute, of: $0) as? String == kAXButtonRole
            && ["Salvar", "Save"].contains(attribute(kAXTitleAttribute, of: $0) as? String) }
    }
    photograph("save-panel")
    AXUIElementPerformAction(save, kAXPressAction as CFString)
}

/// Exports the library, reads the file that the app says it wrote, and removes it.
func checkExport(_ button: String, gamesIn content: (Data) throws -> Int?) {
    click(button)
    saveInPanel()
    let message = "12 jogos exportados para "
    for _ in 0..<40 where !value(of: "StatusMessage").hasPrefix(message) {
        idle(for: 0.25)
    }
    let status = value(of: "StatusMessage")
    print("After \(button): \(status)")
    guard status.hasPrefix(message) else {
        problems.append("\(button) ended with \"\(status)\".")
        return
    }
    let file = URL(fileURLWithPath: String(status.dropFirst(message.count)))
    defer { try? FileManager.default.removeItem(at: file) }
    do {
        let games = try content(Data(contentsOf: file))
        if games != 12 {
            problems.append("\(button) wrote \(games.map(String.init) ?? "no") games.")
        }
    } catch {
        problems.append("The file of \(button) cannot be read: \(error.localizedDescription)")
    }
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

guard AXIsProcessTrusted() else {
    finish("This terminal may not control other apps. Allow it in System Settings, Privacy & Security, Accessibility.")
}
try createSteamFolder()
try FileManager.default.createDirectory(at: pictures, withIntermediateDirectories: true)
process.executableURL = URL(fileURLWithPath: CommandLine.arguments[1]).appendingPathComponent("Contents/MacOS/SteamBacklogPickerMac")
process.arguments = ["-AppleLocale", "pt_BR", "-AppleLanguages", "(\"pt-BR\")"]
process.environment = ProcessInfo.processInfo.environment.merging(["STEAM_PATH": steam.path]) { $1 }
try process.run()
print("Screen recording: \(CGPreflightScreenCaptureAccess())")

let digit1: CGKeyCode = 18, digit2: CGKeyCode = 19, digit3: CGKeyCode = 20, digit4: CGKeyCode = 21, digit5: CGKeyCode = 23, digit6: CGKeyCode = 22
let letterD: CGKeyCode = 2, letterF: CGKeyCode = 3, letterZ: CGKeyCode = 6
let leftArrow: CGKeyCode = 123, rightArrow: CGKeyCode = 124, downArrow: CGKeyCode = 125
let returnKey: CGKeyCode = 36, delete: CGKeyCode = 51, escape: CGKeyCode = 53
let arrowFlags: CGEventFlags = [.maskNumericPad, .maskSecondaryFn]

sleep(4)
let app = AXUIElementCreateApplication(process.processIdentifier)
bringToFront()
print("In front: \(NSWorkspace.shared.frontmostApplication?.localizedName ?? "nobody")")
listen(to: app)
photograph("start")
_ = waitFor("Filters_DrawButton", enabled: true)
photograph("suggestion")
describe()
if attribute(kAXFocusedAttribute, of: waitFor("Search")) as? Bool == true {
    problems.append("The search field took the focus before anyone asked for it.")
}

click("Draw_Mode_NeverPlayed")
press(letterD, .maskCommand)
_ = waitFor("GameDetails_DrawSummary")
let drawn = "Jogo sorteado: \(value(of: "GameDetails_SelectedTitle"))"
check("StatusMessage", is: drawn, after: "the draw")
checkAnnouncement(drawn)
photograph("discover")
describe()

press(digit2, .maskCommand)
click("Draw_Mode_Surprise")
_ = waitFor("Duel_Start", enabled: true)
photograph("duel-intro")
click("Duel_Start")
checkMatch(1, after: "the start")
check("Duel_LeftCard", kAXRoleAttribute, is: kAXButtonRole, after: "the start")
photograph("duel")
describe()
press(leftArrow, arrowFlags)
checkMatch(2, after: "the left arrow")
checkAnnouncement("Quartas de final, duelo 2 de 4")
press(leftArrow, arrowFlags, isHeld: true)
checkMatch(2, after: "holding the left arrow")
press(delete)
checkMatch(1, after: "Delete")
press(rightArrow, arrowFlags)
checkMatch(2, after: "the right arrow")
press(letterZ, .maskCommand)
checkMatch(1, after: "Command and Z")
for _ in 0..<7 where find("Duel_RightCard") != nil {
    click("Duel_RightCard")
}
_ = waitFor("Duel_ChampionTitle")
checkAnnouncement("Vencedor do duelo: \(value(of: "Duel_ChampionTitle"))")
photograph("duel-result")
describe()

press(digit3, .maskCommand)
check("Library_Count", is: "12 de 12 jogos", after: "Command and 3")
photograph("library")
describe()
press(downArrow, arrowFlags)
press(downArrow, arrowFlags)
if selectedRow() != "Cinder Rally" {
    problems.append("Two arrows chose \"\(selectedRow())\", and the keys go to \(focus()).")
}
photograph("library-row")
press(returnKey)
check("GameDetails_SelectedTitle", is: "Cinder Rally", after: "two arrows and Return in the library")
press(digit1, [.maskCommand, .maskAlternate])
check("StatusMessage", is: "Preferência salva. Você pode desfazer.", after: "Option, Command and 1")
press(letterZ, .maskCommand)

press(letterF, .maskCommand)
type("lantern")
check("Library_Count", is: "1 de 12 jogos", after: "a search")
photograph("library-search")
press(escape)
check("Library_Count", is: "12 de 12 jogos", after: "Escape")

press(digit4, .maskCommand)
_ = waitFor("Insights_Headline")
idle(for: 1)
photograph("insights")
describe()

press(digit5, .maskCommand)
_ = waitFor("History_Row_0")
photograph("history")
describe()

press(digit6, .maskCommand)
_ = waitFor("Settings_ExportCsv", enabled: true)
_ = waitFor("Settings_Connect", enabled: true)
photograph("settings")
describe()
checkExport("Settings_ExportJson") { ((try JSONSerialization.jsonObject(with: $0) as? [String: Any])?["games"] as? [Any])?.count }
// The first line names the columns, and the last one also ends.
checkExport("Settings_ExportCsv") { String(decoding: $0, as: UTF8.self).components(separatedBy: "\r\n").count - 2 }

let copperSaints = "steam:90000120"
press(digit3, .maskCommand)
point(at: waitFor("Library_Row_\(copperSaints)", enabled: true))
check("GameDetails_SelectedTitle", is: "Copper Saints", after: "a click on a row")
press(digit3, .maskCommand)
choose("Jogando", fromMenuOf: "Library_Status_\(copperSaints)")
check("Library_Status_\(copperSaints)", is: "Jogando", after: "a choice on the button of a row")
photograph("library-status")
press(letterZ, .maskCommand)
choose("Concluído", fromMenuOf: "Library_Row_\(copperSaints)", .right)
check("Library_Count", is: "11 de 12 jogos", after: "a choice on a right click")
press(letterZ, .maskCommand)
check("Library_Count", is: "12 de 12 jogos", after: "taking it back")
finish()
