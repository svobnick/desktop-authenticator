import AuthenticatorCore
import SwiftUI

struct PopoverView: View {
    @ObservedObject var store: AccountStore
    @ObservedObject var model: PopoverModel
    let actions: PopoverActions

    @FocusState private var searchFocused: Bool

    static let rowHeight: CGFloat = 54
    private static let maxRows = 8

    var body: some View {
        let matches = model.matches(in: store.accounts)
        VStack(spacing: 0) {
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
                    Button("Add Account…", action: actions.add)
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
            .padding(.horizontal, 12)
            .padding(.vertical, 10)

            Divider()

            if let error = store.loadError {
                message(error, systemImage: "exclamationmark.triangle") {
                    Button("Try Again") { store.load() }
                }
            } else if store.accounts.isEmpty {
                message("No accounts yet", systemImage: "lock.shield") {
                    Button("Add Account…", action: actions.add)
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
                                number: index < 9 ? index + 1 : nil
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
                    .padding(6)
                }
                .frame(height: CGFloat(min(matches.count, Self.maxRows)) * Self.rowHeight + 12)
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
        VStack(spacing: 10) {
            Image(systemName: systemImage).font(.system(size: 26)).foregroundStyle(.secondary)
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
    var settings: () -> Void
    var quit: () -> Void
}

private struct AccountRow: View {
    let account: Account
    let now: Date
    let selected: Bool
    let copied: Bool
    let number: Int?

    var body: some View {
        let remaining = TOTP.secondsRemaining(at: now, period: account.period)
        let urgent = remaining <= 5
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(account.title.isEmpty ? "Unnamed" : account.title)
                    .font(.system(size: 13, weight: .semibold))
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
                    .foregroundStyle(urgent ? Color.red : Color.primary)
                    .opacity(copied ? 0 : 1)
                Label("Copied", systemImage: "checkmark.circle.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color.green)
                    .opacity(copied ? 1 : 0)
                    .scaleEffect(copied ? 1 : 0.6)
            }
            ZStack {
                Circle().stroke(Color.secondary.opacity(0.25), lineWidth: 2.5)
                Circle()
                    .trim(from: 0, to: CGFloat(remaining) / CGFloat(account.period))
                    .stroke(urgent ? Color.red : Color.accentColor, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            .frame(width: 16, height: 16)
            Text(number.map { "⌘\($0)" } ?? "")
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)
                .frame(width: 22, alignment: .trailing)
        }
        .padding(.horizontal, 10)
        .frame(height: PopoverView.rowHeight)
        .background(
            RoundedRectangle(cornerRadius: 7)
                .fill(copied ? Color.green.opacity(0.22) : selected ? Color.accentColor.opacity(0.18) : Color.clear)
        )
        .animation(.spring(response: 0.25, dampingFraction: 0.6), value: copied)
    }

    /// "123456" → "123 456", "12345678" → "1234 5678".
    private func grouped(_ code: String) -> String {
        let half = code.count / 2
        return String(code.prefix(half)) + " " + String(code.suffix(code.count - half))
    }
}
