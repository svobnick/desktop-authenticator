import SwiftUI

/// Keys drawn as small keycaps, the way the app writes every shortcut.
struct Keycaps: View {
    let keys: [String]

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Array(keys.enumerated()), id: \.offset) { _, key in
                Text(key)
                    .font(.system(size: 11, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
                    .frame(minWidth: 20, minHeight: 20)
                    .background(RoundedRectangle(cornerRadius: 4).fill(Color.primary.opacity(0.06)))
                    .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Color.primary.opacity(0.1)))
            }
        }
        .accessibilityElement(children: .combine)
    }
}

extension Shortcut {
    /// Each modifier and the key as separate caps: ⌥ ⌘ A.
    var keys: [String] { display.dropLast(keyLabel.count).map(String.init) + [keyLabel] }
}
