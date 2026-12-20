import AppKit
import ServiceManagement
import SwiftUI

struct SettingsView: View {
    @ObservedObject var preferences: Preferences
    @ObservedObject var backup: BackupController
    /// Registers a shortcut and says whether the system let us have it.
    let apply: (Shortcut) -> Bool
    let turnOnBackup: (URL, String, @escaping (String?) -> Void) -> Void
    let backUpNow: () -> Void

    @State private var recording = false
    @State private var monitor: Any?
    @State private var shortcutTaken = false
    @State private var launchesAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?

    var body: some View {
        Form {
            LabeledContent("Open with") {
                HStack(spacing: 8) {
                    if recording {
                        Text("Press keys…").foregroundStyle(.secondary)
                        Button("Cancel", action: stopRecording)
                    } else {
                        Keycaps(keys: preferences.shortcut.keys)
                        Button("Change", action: toggleRecording)
                        if preferences.shortcut != .standard {
                            Button("Reset") { set(.standard) }
                        }
                    }
                }
            }
            if shortcutTaken {
                Text("Another app uses this shortcut, pick a different one")
                    .font(.callout).foregroundStyle(.red)
            }

            Toggle("Launch at login", isOn: $launchesAtLogin)
                .onChange(of: launchesAtLogin) { setLaunchAtLogin(launchesAtLogin) }
            if let loginError {
                Text(loginError).font(.callout).foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Toggle("Ask for Touch ID after the Mac locks", isOn: $preferences.requiresTouchID)

            Toggle("Clear a copied code from the clipboard after 30 seconds", isOn: $preferences.clearsClipboard)

            BackupSettingsSection(backup: backup, turnOn: turnOnBackup, backUpNow: backUpNow)
        }
        .formStyle(.grouped)
        // A grouped Form scrolls and reports no height of its own, which left the window a bare
        // title bar; without scrolling it sizes to its rows.
        .scrollDisabled(true)
        .fixedSize(horizontal: false, vertical: true)
        .frame(width: 440)
        .onDisappear(perform: stopRecording)
    }

    private func toggleRecording() {
        if recording { stopRecording(); return }
        recording = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53 && event.modifierFlags.intersection(.deviceIndependentFlagsMask).isEmpty {
                stopRecording()          // Escape alone cancels
                return nil
            }
            guard let shortcut = Shortcut(event: event) else { return nil }  // needs ⌘, ⌥ or ⌃
            set(shortcut)
            stopRecording()
            return nil
        }
    }

    private func stopRecording() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        recording = false
    }

    private func set(_ shortcut: Shortcut) {
        let previous = preferences.shortcut
        if apply(shortcut) {
            preferences.shortcut = shortcut
            shortcutTaken = false
        } else {
            _ = apply(previous)
            shortcutTaken = true
        }
    }

    private func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginError = nil
        } catch {
            loginError = "\(error.localizedDescription) Launch at login works for the copy in an Applications folder."
            launchesAtLogin = SMAppService.mainApp.status == .enabled
        }
    }
}
