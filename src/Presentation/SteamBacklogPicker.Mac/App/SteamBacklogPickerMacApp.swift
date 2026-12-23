import AppKit
import SwiftUI
import UniformTypeIdentifiers

private enum WindowMetrics {
    static let initialSize = NSSize(width: 1100, height: 700)
    static let minSize = NSSize(width: 900, height: 650)
    static let maxSize = NSSize(width: 1168, height: 830)
}

@main
enum SteamBacklogPickerMacMain {
    @MainActor
    private static let delegate = SteamBacklogPickerMacApp()

    @MainActor
    static func main() {
        let application = NSApplication.shared
        application.delegate = delegate
        application.setActivationPolicy(.regular)
        application.finishLaunching()
        application.run()
    }
}

@MainActor
private final class SteamBacklogPickerMacApp: NSObject, NSApplicationDelegate, NSMenuItemValidation, NSWindowDelegate {
    private var store: AppStore!
    private var window: NSWindow?

    func applicationWillFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        configureMenu()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Covers that Steam never downloaded come from the store. Room to keep them spares a request each time.
        URLCache.shared.diskCapacity = 256 << 20
        store = AppStore(synchronizer: .saving(), backlogURL: BacklogStore.defaultURL())
        store.languageDidChange = { [weak self] in
            self?.configureMenu()
        }
        store.isMotionAllowed = { !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
        store.chooseExportFile = { [weak self] name, format in
            await self?.chooseFile(named: name, format: format)
        }
        configureMenu()
        showMainWindow()
        Task { await store.checkForUpdates() }
        Task { await store.refreshLibrary() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            showMainWindow()
        }
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        if menuItem.action == #selector(refreshLibrary(_:)) {
            return store?.canRefresh == true
        }
        if menuItem.action == #selector(drawGame(_:)) {
            return store?.canDraw == true
        }
        if menuItem.action == #selector(exportCsv(_:)) || menuItem.action == #selector(exportJson(_:)) {
            return store?.canExport == true
        }
        if menuItem.action == #selector(classifyGame(_:)) {
            guard let store, let game = store.gameToClassify else {
                menuItem.state = .off
                return false
            }
            menuItem.state = store.status(of: game).rawValue == menuItem.tag ? .on : .off
            return true
        }
        if menuItem.action == #selector(undoStep(_:)) {
            return typingToUndo != nil || store?.canUndo == true
        }
        if menuItem.action == #selector(showPage(_:)) {
            menuItem.state = menuItem.representedObject as? String == store?.page.rawValue ? .on : .off
            return store != nil
        }
        return true
    }

    private func showMainWindow() {
        if let window {
            window.makeKeyAndOrderFront(nil)
            window.orderFrontRegardless()
            NSApp.activate(ignoringOtherApps: true)
            NSRunningApplication.current.activate(options: [.activateAllWindows, .activateIgnoringOtherApps])
            return
        }

        let contentView = ContentView()
            .environmentObject(store)
            .frame(minWidth: WindowMetrics.minSize.width, minHeight: WindowMetrics.minSize.height)
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: WindowMetrics.initialSize),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )

        window.title = "Steam Backlog Picker"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = false
        window.isReleasedWhenClosed = false
        window.minSize = WindowMetrics.minSize
        window.maxSize = WindowMetrics.maxSize
        window.collectionBehavior = [.fullScreenNone]
        window.standardWindowButton(.zoomButton)?.isEnabled = false
        window.delegate = self
        window.center()
        window.contentView = NSHostingView(rootView: contentView)
        clampWindowToAllowedSize(window)

        self.window = window
        window.makeKeyAndOrderFront(nil)
        // The search field would take the focus, and with it the first keys of someone who only wants to draw.
        window.makeFirstResponder(nil)
        window.orderFrontRegardless()
        NSApp.activate(ignoringOtherApps: true)
        NSRunningApplication.current.activate(options: [.activateAllWindows, .activateIgnoringOtherApps])
    }

    func windowWillResize(_ sender: NSWindow, to frameSize: NSSize) -> NSSize {
        clampedWindowSize(frameSize)
    }

    func windowDidResize(_ notification: Notification) {
        guard let window = notification.object as? NSWindow else {
            return
        }

        clampWindowToAllowedSize(window)
    }

    func windowShouldZoom(_ window: NSWindow, toFrame newFrame: NSRect) -> Bool {
        clampWindowToAllowedSize(window)
        return false
    }

    private func clampedWindowSize(_ size: NSSize) -> NSSize {
        NSSize(
            width: min(max(size.width, WindowMetrics.minSize.width), WindowMetrics.maxSize.width),
            height: min(max(size.height, WindowMetrics.minSize.height), WindowMetrics.maxSize.height)
        )
    }

    private func clampWindowToAllowedSize(_ window: NSWindow) {
        let currentFrame = window.frame
        let clampedSize = clampedWindowSize(currentFrame.size)

        guard currentFrame.size != clampedSize else {
            return
        }

        var clampedFrame = currentFrame
        clampedFrame.size = clampedSize
        clampedFrame.origin.y = currentFrame.maxY - clampedSize.height
        window.setFrame(clampedFrame, display: true)
    }

    private func configureMenu() {
        let mainMenu = NSMenu()

        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu()
        let settingsItem = pageItem(.settings, keyEquivalent: ",")
        settingsItem.title += "…"
        appMenu.addItem(settingsItem)
        appMenu.addItem(.separator())
        appMenu.addItem(
            NSMenuItem(
                title: menuText("Menu_Quit"),
                action: #selector(NSApplication.terminate(_:)),
                keyEquivalent: "q"
            )
        )
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        let fileMenuItem = NSMenuItem()
        let fileMenu = NSMenu(title: menuText("Menu_File"))
        let refreshItem = NSMenuItem(
            title: menuText("Filters_RefreshButton"),
            action: #selector(refreshLibrary(_:)),
            keyEquivalent: "r"
        )
        refreshItem.target = self
        fileMenu.addItem(refreshItem)

        let drawItem = NSMenuItem(
            title: menuText("Filters_DrawButton"),
            action: #selector(drawGame(_:)),
            keyEquivalent: "d"
        )
        drawItem.target = self
        fileMenu.addItem(drawItem)
        fileMenu.addItem(.separator())

        let csvItem = NSMenuItem(title: menuText("Workspace_ExportCsv"), action: #selector(exportCsv(_:)), keyEquivalent: "e")
        csvItem.target = self
        fileMenu.addItem(csvItem)
        // An upper case letter stands for the shift key.
        let jsonItem = NSMenuItem(title: menuText("Workspace_ExportJson"), action: #selector(exportJson(_:)), keyEquivalent: "E")
        jsonItem.target = self
        fileMenu.addItem(jsonItem)
        fileMenuItem.submenu = fileMenu
        mainMenu.addItem(fileMenuItem)

        let editMenuItem = NSMenuItem()
        let editMenu = NSMenu(title: menuText("Menu_Edit"))
        let undoItem = NSMenuItem(
            title: menuText("Workspace_Undo"),
            action: #selector(undoStep(_:)),
            keyEquivalent: "z"
        )
        undoItem.target = self
        editMenu.addItem(undoItem)
        editMenu.addItem(.separator())
        // Without a target, these reach the text field with the focus.
        editMenu.addItem(NSMenuItem(title: menuText("Menu_Cut"), action: #selector(NSText.cut(_:)), keyEquivalent: "x"))
        editMenu.addItem(NSMenuItem(title: menuText("Menu_Copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c"))
        editMenu.addItem(NSMenuItem(title: menuText("Menu_Paste"), action: #selector(NSText.paste(_:)), keyEquivalent: "v"))
        editMenu.addItem(NSMenuItem(title: menuText("Menu_SelectAll"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a"))
        editMenu.addItem(.separator())

        let searchItem = NSMenuItem(title: menuText("Shortcut_Search"), action: #selector(searchLibrary(_:)), keyEquivalent: "f")
        searchItem.target = self
        editMenu.addItem(searchItem)
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)

        let gameMenuItem = NSMenuItem()
        let gameMenu = NSMenu(title: menuText("Menu_Game"))
        for (index, status) in BacklogStatus.menuOrder.enumerated() {
            if status == .none {
                gameMenu.addItem(.separator())
            }
            let statusItem = NSMenuItem(
                title: menuText("Backlog_" + status.name),
                action: #selector(classifyGame(_:)),
                keyEquivalent: status == .none ? "0" : String(index + 1)
            )
            statusItem.keyEquivalentModifierMask = [.command, .option]
            statusItem.tag = status.rawValue
            statusItem.target = self
            gameMenu.addItem(statusItem)
        }
        gameMenuItem.submenu = gameMenu
        mainMenu.addItem(gameMenuItem)

        let viewMenuItem = NSMenuItem()
        let viewMenu = NSMenu(title: menuText("Menu_View"))
        for (index, page) in AppPage.allCases.enumerated() {
            viewMenu.addItem(pageItem(page, keyEquivalent: String(index + 1)))
        }
        viewMenuItem.submenu = viewMenu
        mainMenu.addItem(viewMenuItem)

        NSApp.mainMenu = mainMenu
    }

    private func pageItem(_ page: AppPage, keyEquivalent: String) -> NSMenuItem {
        let item = NSMenuItem(
            title: menuText("Workspace_" + page.rawValue),
            action: #selector(showPage(_:)),
            keyEquivalent: keyEquivalent
        )
        item.representedObject = page.rawValue
        item.target = self
        return item
    }

    private func menuText(_ key: String) -> String {
        store?.text(key) ?? Localization.text(key, language: AppLanguage.preferred())
    }

    @objc private func refreshLibrary(_ sender: Any?) {
        Task { await store?.refreshLibrary() }
    }

    @objc private func drawGame(_ sender: Any?) {
        Task { await store?.drawGame() }
    }

    @objc private func classifyGame(_ sender: NSMenuItem) {
        guard let store, let game = store.gameToClassify, let status = BacklogStatus(rawValue: sender.tag) else { return }
        store.classify(game, as: status)
    }

    @objc private func exportCsv(_ sender: Any?) {
        Task { await store?.exportLibrary(as: .csv) }
    }

    @objc private func exportJson(_ sender: Any?) {
        Task { await store?.exportLibrary(as: .json) }
    }

    /// The save panel already asks before it replaces a file.
    private func chooseFile(named name: String, format: LibraryExportFormat) async -> URL? {
        showMainWindow()
        guard let window else { return nil }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = name
        panel.allowedContentTypes = [format == .csv ? .commaSeparatedText : .json]
        panel.canCreateDirectories = true
        return await panel.beginSheetModal(for: window) == .OK ? panel.url : nil
    }

    /// Someone who is typing wants the text back, and not an earlier step of the app.
    private var typingToUndo: UndoManager? {
        guard let undoManager = (window?.firstResponder as? NSTextView)?.undoManager, undoManager.canUndo else { return nil }
        return undoManager
    }

    @objc private func undoStep(_ sender: Any?) {
        if let typingToUndo {
            typingToUndo.undo()
        } else {
            store?.undo()
        }
    }

    @objc private func searchLibrary(_ sender: Any?) {
        showMainWindow()
        store?.search()
    }

    @objc private func showPage(_ sender: NSMenuItem) {
        guard let rawValue = sender.representedObject as? String, let page = AppPage(rawValue: rawValue) else { return }
        store?.page = page
        showMainWindow()
    }
}
