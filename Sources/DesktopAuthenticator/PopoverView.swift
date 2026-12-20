import AuthenticatorCore
import SwiftUI

struct PopoverView: View {
    @ObservedObject var store: AccountStore
    @ObservedObject var model: PopoverModel
    @ObservedObject var preferences: Preferences
    let actions: PopoverActions

    @FocusState private var searchFocused: Bool

    static let rowHeight: CGFloat = 56
    private static let maxRows = 8
    private static let listPadding: CGFloat = 8

    var body: some View {
        let matches = model.matches(in: store.accounts)
        VStack(spacing: 0) {
            header
            CountdownLine(period: 30)

            if let error = store.loadError {
                message(error, systemImage: "exclamationmark.triangle") {
                    Button("Try Again") { store.load() }
                }
            } else if store.accounts.isEmpty {
                message("No accounts yet", systemImage: "lock.shield") {
                    Button("Add Account…", action: actions.add)
                    HStack(spacing: 8) {
                        Text("Opens anywhere with").foregroundStyle(.tertiary)
                        Keycaps(keys: preferences.shortcut.keys)
                    }
                    .font(.system(size: 11))
                    .padding(.top, 4)
                }
            } else if matches.isEmpty {
                message("Nothing matches “\(model.query)”", systemImage: "magnifyingglass") { EmptyView() }
            } else {
                list(matches)
            }
        }
        .frame(width: 340)
        .onAppear { searchFocused = true }
        .onChange(of: model.openings) { searchFocused = true }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Search", text: $model.query)
                .textFieldStyle(.plain)
                .font(.system(size: 15))
                .focused($searchFocused)
            Button(action: actions.add) { Image(systemName: "plus") }
                .buttonStyle(.borderless)
                .help("Add account")
            Menu {
                Button("Export to Google Authenticator…", action: actions.export)
                Button("Settings…", action: actions.settings)
                Divider()
                Button("Quit Desktop Authenticator", action: actions.quit)
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
        }
        .padding(12)
    }

    private func list(_ matches: [Account]) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(matches.enumerated()), id: \.element.id) { index, account in
                            AccountRow(
                                account: account,
                                now: context.date,
                                selected: index == model.selection,
                                copied: account.id == model.copiedID,
                                number: index < 9 ? index + 1 : nil,
                                commandHeld: model.commandHeld
                            )
                            .id(account.id)
                            .contentShape(Rectangle())
                            .onTapGesture { actions.copy(account) }
                            .contextMenu {
                                Button("Copy Code") { actions.copy(account) }
                                Button("Rename…") { actions.rename(account) }
                                Divider()
                                Button("Delete…", role: .destructive) { actions.delete(account) }
                            }
                        }
                    }
                    .padding(Self.listPadding)
                }
                .frame(height: CGFloat(min(matches.count, Self.maxRows)) * Self.rowHeight + Self.listPadding * 2)
                .onChange(of: model.selection) {
                    if matches.indices.contains(model.selection) {
                        proxy.scrollTo(matches[model.selection].id)
                    }
                }
            }
        }
    }

    private func message<Extra: View>(
        _ text: String, systemImage: String, @ViewBuilder extra: () -> Extra
    ) -> some View {
        VStack(spacing: 12) {
            Image(systemName: systemImage).font(.system(size: 24)).foregroundStyle(.tertiary)
            Text(text).foregroundStyle(.secondary).multilineTextAlignment(.center)
            extra()
        }
        .padding(24)
        .frame(maxWidth: .infinity)
    }
}

struct PopoverActions {
    var copy: (Account) -> Void
    var rename: (Account) -> Void
    var delete: (Account) -> Void
    var add: () -> Void
    var export: () -> Void
    var settings: () -> Void
    var quit: () -> Void
}

/// One shared countdown for every 30-second code, drawn as the line under the search field.
/// It drains toward the next code and warms up in the last five seconds.
private struct CountdownLine: View {
    let period: Int

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30)) { context in
            let elapsed = context.date.timeIntervalSince1970.truncatingRemainder(dividingBy: Double(period))
            let left = 1 - elapsed / Double(period)
            let urgent = Double(period) - elapsed <= 5
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Rectangle().fill(Color.primary.opacity(0.08))
                    Rectangle()
                        .fill(urgent ? Color.orange : Color.accentColor)
                        .frame(width: geometry.size.width * left)
                }
            }
            .frame(height: 2)
        }
        .accessibilityHidden(true)
    }
}

private struct AccountRow: View {
    let account: Account
    let now: Date
    let selected: Bool
    let copied: Bool
    let number: Int?
    let commandHeld: Bool

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(account.title.isEmpty ? "Unnamed" : account.title)
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)
                if !account.subtitle.isEmpty {
                    Text(account.subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            ZStack(alignment: .trailing) {
                Text(grouped(account.code(at: now)))
                    .font(.system(size: 20, weight: .medium, design: .monospaced))
                    .opacity(copied ? 0 : 1)
                Label("Copied", systemImage: "checkmark")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color.green)
                    .opacity(copied ? 1 : 0)
            }
            if account.period != 30 {
                // Codes off the shared 30-second beat keep their own small countdown.
                let remaining = TOTP.secondsRemaining(at: now, period: account.period)
                Circle()
                    .trim(from: 0, to: CGFloat(remaining) / CGFloat(account.period))
                    .stroke(Color.secondary, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .frame(width: 12, height: 12)
            }
            // Return copies the highlighted row; holding ⌘ shows the number of every row.
            Group {
                if copied {
                    EmptyView()
                } else if commandHeld, let number {
                    Keycaps(keys: ["⌘", "\(number)"])
                } else if selected {
                    Keycaps(keys: ["↩"])
                }
            }
            .frame(width: 44, alignment: .trailing)
        }
        .padding(.horizontal, 12)
        .frame(height: PopoverView.rowHeight)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(copied ? Color.green.opacity(0.14) : selected ? Color.primary.opacity(0.1) : Color.clear)
        )
        .animation(.easeOut(duration: 0.15), value: copied)
    }

    /// "123456" → "123 456", "12345678" → "1234 5678".
    private func grouped(_ code: String) -> String {
        let half = code.count / 2
        return String(code.prefix(half)) + " " + String(code.suffix(code.count - half))
    }
}
