import AppKit
import AuthenticatorCore
import LocalAuthentication
import ServiceManagement
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    /// `--args --demo` shows made-up accounts and keeps the Keychain out of it.
    private let store = AccountStore(demo: CommandLine.arguments.contains("--demo"))
    private let preferences = Preferences()
    private let backup = BackupController()
    private let model = PopoverModel()
    private let popover = NSPopover()
    private var statusItem: NSStatusItem!
    private var hotKey: HotKey!
    private var keyMonitor: Any?
    private var outsideClickMonitor: Any?
    private var windows: [String: NSWindow] = [:]

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            button.image = Self.statusImage("lock.shield.fill")
            button.target = self
            button.action = #selector(statusItemClicked)
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }

        let actions = PopoverActions(
            copy: { [unowned self] in copy($0) },
            rename: { [unowned self] in rename($0) },
            delete: { [unowned self] in delete($0) },
            add: { [unowned self] in showAddAccount() },
            export: { [unowned self] in showExport() },
            settings: { [unowned self] in showSettings() },
            quit: { NSApp.terminate(nil) }
        )
        let host = NSHostingController(rootView: PopoverView(store: store, model: model, preferences: preferences, actions: actions))
        host.sizingOptions = .preferredContentSize
        popover.contentViewController = host
        popover.behavior = .transient
        popover.animates = false
        popover.delegate = self

        hotKey = HotKey { [unowned self] in togglePopover() }
        registerShortcut()
        launchAtLoginOnFirstRun()
        observeLocking()
        store.onSave = { [unowned self] accounts in backup.backUp(accounts) }

        // `open -a … --args --show` opens the popover at launch, for checking it without the shortcut.
        // `--add` opens the add-account window the same way.
        if CommandLine.arguments.contains("--show") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self.togglePopover() }
        }
        if CommandLine.arguments.contains("--add") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self.showAddAccount() }
        }
    }

    /// A menu bar tool is only useful when it is already running, so the first launch from an
    /// Applications folder turns on launch at login, once. Settings can turn it off for good.
    private func launchAtLoginOnFirstRun() {
        let key = "launchAtLoginChosen"
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: key), Bundle.main.bundlePath.contains("/Applications/") else { return }
        defaults.set(true, forKey: key)
        if SMAppService.mainApp.status != .enabled {
            try? SMAppService.mainApp.register()
        }
    }

    // MARK: Touch ID

    private var authenticating = false

    /// Runs `action` once the accounts are in memory: right away when they are, after Touch ID
    /// (or the login password) when the Mac has locked since, or after a plain Keychain read when
    /// Touch ID is off in Settings.
    private func withUnlocked(_ action: @escaping () -> Void) {
        if store.isUnlocked {
            action()
            return
        }
        let context = LAContext()
        guard preferences.requiresTouchID, context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else {
            store.unlock()
            action()
            return
        }
        guard !authenticating else { return }
        authenticating = true
        context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "show your two-factor codes") { success, _ in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self.authenticating = false
                    guard success else { return }
                    self.store.unlock()
                    action()
                }
            }
        }
    }

    /// Locking the screen, sleeping or switching users drops the accounts from memory.
    private func observeLocking() {
        let lock: @Sendable (Notification) -> Void = { [weak self] _ in
            MainActor.assumeIsolated { self?.lockAccounts() }
        }
        DistributedNotificationCenter.default().addObserver(
            forName: .init("com.apple.screenIsLocked"), object: nil, queue: .main, using: lock
        )
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [
            NSWorkspace.willSleepNotification,
            NSWorkspace.screensDidSleepNotification,
            NSWorkspace.sessionDidResignActiveNotification,
        ] {
            workspace.addObserver(forName: name, object: nil, queue: .main, using: lock)
        }
    }

    private func lockAccounts() {
        guard preferences.requiresTouchID else { return }
        if popover.isShown { closePopover(returnFocus: false) }
        windows["add"]?.close()
        windows["export"]?.close()
        store.lock()
    }

    func registerShortcut() {
        if !hotKey.register(preferences.shortcut) {
            NSLog("Desktop Authenticator: \(preferences.shortcut.display) is taken by another app")
        }
    }

    // MARK: Status item

    @objc private func statusItemClicked() {
        if NSApp.currentEvent?.type == .rightMouseUp || NSApp.currentEvent?.modifierFlags.contains(.control) == true {
            showMenu()
        } else {
            togglePopover()
        }
    }

    private func showMenu() {
        let menu = NSMenu()
        menu.addItem(withTitle: "Add Account…", action: #selector(addAccountMenu), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Export to Google Authenticator…", action: #selector(exportMenu), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Settings…", action: #selector(settingsMenu), keyEquivalent: ",").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Desktop Authenticator", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    /// Filled and heavier, to sit as large as the neighbours' glyphs.
    private static func statusImage(_ symbol: String) -> NSImage? {
        let image = NSImage(systemSymbolName: symbol, accessibilityDescription: "Desktop Authenticator")?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 17, weight: .semibold))
        image?.isTemplate = true
        return image
    }

    private var iconResetWork: DispatchWorkItem?

    /// A checkmark in place of the shield for a second and a half after a copy.
    private func flashStatusIcon() {
        statusItem.button?.image = Self.statusImage("checkmark.shield.fill")
        iconResetWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.statusItem.button?.image = Self.statusImage("lock.shield.fill")
        }
        iconResetWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: work)
    }

    @objc private func addAccountMenu() { showAddAccount() }
    @objc private func settingsMenu() { showSettings() }
    @objc private func exportMenu() { showExport() }

    // MARK: Popover

    func togglePopover() {
        if popover.isShown {
            closePopover(returnFocus: true)
            return
        }
        withUnlocked { [weak self] in self?.showPopover() }
    }

    private func showPopover() {
        guard let button = statusItem.button, !popover.isShown else { return }
        model.reset()
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
        startKeyMonitor()
        // A transient popover only notices outside clicks while the app is active, and an
        // accessory app is not always made active, so clicks in other apps close it here.
        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.closePopover(returnFocus: false) }
        }
    }

    func applicationDidResignActive(_ notification: Notification) {
        if popover.isShown { closePopover(returnFocus: false) }
    }

    /// Closes the popover; with `returnFocus` the app you came from gets the keyboard back,
    /// so ⌘V lands where the code is wanted.
    private func closePopover(returnFocus: Bool) {
        popover.performClose(nil)
        if returnFocus && !windows.values.contains(where: \.isVisible) {
            NSApp.hide(nil)
        }
    }

    func popoverDidClose(_ notification: Notification) {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
        if let outsideClickMonitor { NSEvent.removeMonitor(outsideClickMonitor) }
        outsideClickMonitor = nil
    }

    /// Arrows move the highlight, Return copies it, ⌘1…⌘9 copy a row, Escape closes;
    /// holding ⌘ reveals the row numbers.
    private func startKeyMonitor() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { [unowned self] event in
            guard popover.isShown, event.window == popover.contentViewController?.view.window else { return event }
            if event.type == .flagsChanged {
                model.commandHeld = event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command
                return event
            }
            let matches = model.matches(in: store.accounts)
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            switch Int(event.keyCode) {
            case 125: model.move(1, count: matches.count); return nil      // ↓
            case 126: model.move(-1, count: matches.count); return nil     // ↑
            case 36, 76:                                                     // Return, Enter
                if matches.indices.contains(model.selection) { copy(matches[model.selection]) }
                return nil
            case 53: closePopover(returnFocus: true); return nil            // Escape
            default:
                if flags == .command, let digit = Int(event.charactersIgnoringModifiers ?? ""), (1...9).contains(digit) {
                    if matches.indices.contains(digit - 1) { copy(matches[digit - 1]) }
                    return nil
                }
                return event
            }
        }
    }

    // MARK: Accounts

    /// Copies, lets the row say "Copied" for a moment so the copy is seen, then closes and hands
    /// the focus back; the menu bar shield keeps a checkmark a little longer.
    private func copy(_ account: Account) {
        guard model.copiedID == nil else { return }
        Clipboard.copy(account.code(at: Date()), clearAfter: preferences.clipboardLifetime)
        model.copiedID = account.id
        flashStatusIcon()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in
            guard let self, model.copiedID == account.id else { return }
            closePopover(returnFocus: true)
            model.copiedID = nil
        }
    }

    private func rename(_ account: Account) {
        closePopover(returnFocus: false)
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "Rename Account"
        let issuerField = NSTextField(string: account.issuer)
        issuerField.placeholderString = "Service"
        let nameField = NSTextField(string: account.name)
        nameField.placeholderString = "Account"
        let stack = NSStackView(views: [issuerField, nameField])
        stack.orientation = .vertical
        stack.frame = NSRect(x: 0, y: 0, width: 260, height: 52)
        issuerField.widthAnchor.constraint(equalToConstant: 260).isActive = true
        nameField.widthAnchor.constraint(equalToConstant: 260).isActive = true
        alert.accessoryView = stack
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Cancel")
        alert.window.initialFirstResponder = issuerField
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        perform { try store.rename(account, issuer: issuerField.stringValue, name: nameField.stringValue) }
    }

    private func delete(_ account: Account) {
        closePopover(returnFocus: false)
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Delete \(account.title)\(account.subtitle.isEmpty ? "" : " (\(account.subtitle))")?"
        alert.informativeText = "Its codes will no longer be shown here. Make sure you can still sign in another way."
        alert.addButton(withTitle: "Delete").hasDestructiveAction = true
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        perform { try store.delete(account) }
    }

    private func perform(_ change: () throws -> Void) {
        do { try change() } catch { NSAlert(error: error).runModal() }
    }

    // MARK: Windows

    private func showAddAccount() {
        withUnlocked { [unowned self] in
            showWindow(id: "add", title: "Add Account") { [unowned self] close in
                AddAccountView(store: self.store, close: close)
            }
        }
    }

    /// Every secret at once, so it always asks for Touch ID (or the password), unlocked or not.
    private func showExport() {
        closePopover(returnFocus: false)
        let reveal = { [unowned self] in
            store.unlock()
            let export = GoogleMigration.export(store.accounts)
            windows["export"]?.close()
            showWindow(id: "export", title: "Export to Google Authenticator") { close in
                ExportView(export: export, close: close)
            }
            // The codes are secrets: keep them out of screenshots and screen sharing.
            windows["export"]?.sharingType = .none
        }
        let context = LAContext()
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else { return reveal() }
        context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "export your two-factor keys") { success, _ in
            DispatchQueue.main.async { MainActor.assumeIsolated { if success { reveal() } } }
        }
    }

    private func showSettings() {
        showWindow(id: "settings", title: "Desktop Authenticator Settings") { [unowned self] _ in
            SettingsView(
                preferences: preferences,
                backup: backup,
                apply: { [unowned self] shortcut in hotKey.register(shortcut) },
                turnOnBackup: { [unowned self] folder, password, done in
                    withUnlocked {
                        do {
                            if let earlier = try BackupController.existingAccounts(in: folder, password: password) {
                                try self.store.add(earlier)
                            }
                            try self.backup.turnOn(folder: folder, password: password, accounts: self.store.accounts)
                            done(nil)
                        } catch {
                            done(error.localizedDescription)
                        }
                    }
                },
                backUpNow: { [unowned self] in
                    withUnlocked { self.backup.backUp(self.store.accounts) }
                }
            )
        }
    }

    private func showWindow<Content: View>(id: String, title: String, content: (@escaping () -> Void) -> Content) {
        closePopover(returnFocus: false)
        if let window = windows[id] {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        let window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: false)
        let close: () -> Void = { [weak window] in window?.close() }
        window.contentViewController = NSHostingController(rootView: content(close))
        window.title = title
        window.isReleasedWhenClosed = false
        window.center()
        windows[id] = window
        NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: .main) {
            [unowned self] _ in MainActor.assumeIsolated { windows[id] = nil }
        }
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}
