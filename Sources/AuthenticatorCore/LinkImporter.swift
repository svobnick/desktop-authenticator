import Foundation

/// Reads whatever a QR code or a pasted line holds: a site's otpauth:// link or Google's export.
public enum LinkImporter {
    public static func read(_ text: String) throws -> ImportResult {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.lowercased().hasPrefix("otpauth-migration:") {
            return try GoogleMigration.read(link: trimmed)
        }
        return ImportResult(accounts: [try OTPAuthLink.account(from: trimmed)])
    }

    /// A setup key typed by hand, with the names the person gave it.
    public static func account(secret: String, issuer: String, name: String) throws -> Account {
        guard let data = Base32.decode(secret) else { throw ImportError.invalidSecret }
        return Account(
            issuer: issuer.trimmingCharacters(in: .whitespaces),
            name: name.trimmingCharacters(in: .whitespaces),
            secret: data
        )
    }
}
