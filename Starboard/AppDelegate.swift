import AppKit
import ServiceManagement
import StarboardKit
import SwiftUI

/// Keeps the glass panels on the desktop and a small menu in the menu bar to manage with.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let store = PanelStore()
    private let loader = AccountLoader()
    private let updateChecker = UpdateChecker()
    private var panels: [GlassPanel] = []
    private var settingsWindows: [UUID: NSWindow] = [:]
    private var statusItem: NSStatusItem?
    private var refreshTimer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let saved = store.load()
        if saved.isEmpty {
            // Nothing is set up yet: start with one panel and show where the account goes.
            edit(add(PanelSettings()))
            NSApp.activate(ignoringOtherApps: true)
        } else {
            for settings in saved {
                add(settings)
            }
        }

        let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            let image = NSImage(systemSymbolName: "star.circle", accessibilityDescription: "Starboard")
            image?.isTemplate = true
            button.image = image
        }
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
        self.statusItem = statusItem
        installMainMenu()

        // GitHub lets anonymous clients make 60 requests an hour, so asking more often is pointless.
        let timer = Timer(timeInterval: 15 * 60, target: self, selector: #selector(refreshAll), userInfo: nil, repeats: true)
        RunLoop.main.add(timer, forMode: .default)
        refreshTimer = timer
    }

    func applicationWillTerminate(_ notification: Notification) {
        refreshTimer?.invalidate()
        refreshTimer = nil
    }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
        true
    }

    /// A menu of its own, so that an account name can be pasted into the settings and the app quit.
    private func installMainMenu() {
        // The app's items go to the application; the editing ones to whatever has the keyboard.
        func entry(_ title: String, _ action: Selector, _ key: String = "", to target: AnyObject? = nil) -> NSMenuItem {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
            item.target = target
            return item
        }

        let main = NSMenu()

        let app = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(entry(Strings.menuAbout, #selector(NSApplication.orderFrontStandardAboutPanel(_:)), to: NSApp))
        appMenu.addItem(.separator())
        appMenu.addItem(entry(Strings.menuHide, #selector(NSApplication.hide(_:)), "h", to: NSApp))
        appMenu.addItem(.separator())
        appMenu.addItem(entry(Strings.menuQuit, #selector(NSApplication.terminate(_:)), "q", to: NSApp))
        app.submenu = appMenu
        main.addItem(app)

        let edit = NSMenuItem()
        let editMenu = NSMenu(title: Strings.menuEditTitle)
        editMenu.addItem(entry(Strings.menuUndo, Selector(("undo:")), "z"))
        editMenu.addItem(entry(Strings.menuRedo, Selector(("redo:")), "Z"))
        editMenu.addItem(.separator())
        editMenu.addItem(entry(Strings.menuCut, #selector(NSText.cut(_:)), "x"))
        editMenu.addItem(entry(Strings.menuCopy, #selector(NSText.copy(_:)), "c"))
        editMenu.addItem(entry(Strings.menuPaste, #selector(NSText.paste(_:)), "v"))
        editMenu.addItem(entry(Strings.menuSelectAll, #selector(NSText.selectAll(_:)), "a"))
        edit.submenu = editMenu
        main.addItem(edit)

        // The menu bar is only seen while a window of the app is in front.
        NSApp.mainMenu = main
    }

    // MARK: Panels

    @discardableResult
    private func add(_ settings: PanelSettings) -> GlassPanel {
        let model = PanelModel(settings: settings, loader: loader)
        let panel = GlassPanel(model: model)
        model.onChange = { [weak self, weak panel] _ in
            panel?.fit()
            self?.save()
        }
        model.onLoad = { [weak panel] in panel?.fit() }
        model.onEdit = { [weak self, weak panel] in
            if let panel { self?.edit(panel) }
        }
        model.onAdd = { [weak self, weak model] in
            self?.insertPanel(username: model?.settings.username)
        }
        model.onRemove = { [weak self, weak panel] in
            if let panel { self?.remove(panel) }
        }
        model.onMove = { [weak panel] dx, dy in panel?.move(dx: dx, dy: dy) }
        panels.append(panel)
        keepApart(panel)
        save()
        Task { await model.reload() }
        return panel
    }

    /// A new panel starts at the top right; when that is taken, it goes below the panels there.
    private func keepApart(_ panel: GlassPanel) {
        guard !panel.hadPlace else { return }
        let frame = panel.window.frame
        let others = panels.dropLast().map(\.window.frame)
        guard others.contains(where: { $0.intersects(frame) }) else { return }
        let lowest = others.map(\.minY).min() ?? frame.minY
        var below = frame
        below.origin.y = lowest - frame.height - 12
        panel.window.setFrame(panel.window.constrainFrameRect(below, to: nil), display: true)
        panel.window.saveFrame(usingName: panel.autosaveName)
    }

    private func remove(_ panel: GlassPanel) {
        settingsWindows.removeValue(forKey: panel.model.settings.id)?.close()
        panel.close()
        panels.removeAll { $0 === panel }
        save()
    }

    private func save() {
        store.save(panels.map(\.model.settings))
    }

    @objc private func refreshAll() {
        Task {
            for panel in panels {
                await panel.model.reload()
            }
        }
    }

    private func edit(_ panel: GlassPanel) {
        let id = panel.model.settings.id
        let window: NSWindow
        if let open = settingsWindows[id] {
            window = open
        } else {
            window = PanelSettingsWindow(model: panel.model)
            settingsWindows[id] = window
        }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private var openAtLogin: Bool {
        SMAppService.mainApp.status == .enabled
    }

    // MARK: Menu bar

    @objc private func editFromMenu(_ sender: NSMenuItem) {
        if let panel = sender.representedObject as? GlassPanel {
            edit(panel)
        }
    }

    @objc private func addPanel() {
        insertPanel(username: panels.first?.model.settings.username)
    }

    /// A further panel most often shows an account already on the desktop at another size, so it
    /// starts with that account's name.
    private func insertPanel(username: String?) {
        edit(add(PanelSettings(username: username ?? "")))
    }

    @objc private func toggleOpenAtLogin() {
        do {
            if openAtLogin {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            NSAlert(error: error).runModal()
        }
    }

    @objc private func checkForUpdates() {
        let rawVersion = (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "1.0"
        let current = StarboardVersion(rawVersion) ?? StarboardVersion(major: 1, minor: 0, patch: 0)
        Task {
            let outcome = await updateChecker.check(currentVersion: current)
            NSApp.activate(ignoringOtherApps: true)
            let alert = NSAlert()
            switch outcome {
            case .upToDate:
                alert.messageText = Strings.updateUpToDateTitle
                alert.informativeText = Strings.updateUpToDateBody(current.displayString)
                alert.addButton(withTitle: Strings.ok)
                alert.runModal()
            case .noReleaseYet:
                alert.messageText = Strings.updateNoneYetTitle
                alert.informativeText = Strings.updateNoneYetBody
                alert.addButton(withTitle: Strings.ok)
                alert.runModal()
            case .updateAvailable(let release):
                alert.messageText = Strings.updateAvailableTitle(release.tagName)
                alert.informativeText = Strings.updateAvailableBody(
                    current: current.displayString,
                    latest: release.tagName
                )
                alert.addButton(withTitle: Strings.updateOpenRelease)
                alert.addButton(withTitle: Strings.cancel)
                if alert.runModal() == .alertFirstButtonReturn {
                    NSWorkspace.shared.open(release.htmlURL)
                }
            case .failed(let reason):
                alert.messageText = Strings.updateFailedTitle
                alert.informativeText = reason
                alert.addButton(withTitle: Strings.ok)
                alert.runModal()
            }
        }
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }

    private func item(_ title: String, _ action: Selector, object: Any? = nil) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        item.representedObject = object
        return item
    }
}

extension AppDelegate: NSMenuDelegate {
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        for panel in panels {
            let settings = panel.model.settings
            let account = settings.username.isEmpty ? "…" : "@\(settings.username)"
            menu.addItem(item("\(account) · \(Strings.panelSize(settings.size))", #selector(editFromMenu), object: panel))
        }
        menu.addItem(.separator())
        menu.addItem(item(Strings.menuNewPanel, #selector(addPanel)))
        menu.addItem(item(Strings.menuRefreshAll, #selector(refreshAll)))
        menu.addItem(.separator())
        let atLogin = item(Strings.menuOpenAtLogin, #selector(toggleOpenAtLogin))
        atLogin.state = openAtLogin ? .on : .off
        menu.addItem(atLogin)
        menu.addItem(item(Strings.menuCheckForUpdates, #selector(checkForUpdates)))
        menu.addItem(.separator())
        menu.addItem(item(Strings.menuQuit, #selector(quit)))
    }
}
