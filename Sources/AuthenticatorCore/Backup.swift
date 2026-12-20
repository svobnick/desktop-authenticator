import CommonCrypto
import CryptoKit
import Foundation

/// An encrypted file with every account, safe to keep in a cloud folder: without the password it
/// is noise. The key comes from the password through PBKDF2-HMAC-SHA256 with a random salt, and the
/// accounts are sealed with AES-256-GCM, which also detects any change to the file.
///
/// The file is JSON, so it says what it is:
/// `{"format":"desktop-authenticator-backup","version":1,"iterations":600000,"salt":"…","sealed":"…"}`
public enum Backup {
    public static let fileExtension = "dabackup"
    public static let defaultIterations = 600_000
    static let format = "desktop-authenticator-backup"

    public enum Failure: LocalizedError, Equatable {
        case notABackup
        case newerVersion
        case wrongPassword

        public var errorDescription: String? {
            switch self {
            case .notABackup: "This file is not a Desktop Authenticator backup"
            case .newerVersion: "This backup was made by a newer version of the app"
            case .wrongPassword: "Wrong password, or the file was changed"
            }
        }
    }

    private struct Envelope: Codable {
        var format: String
        var version: Int
        var iterations: Int
        var salt: Data
        var sealed: Data
    }

    public static func seal(_ accounts: [Account], password: String, iterations: Int = defaultIterations) throws -> Data {
        var salt = Data(count: 16)
        _ = salt.withUnsafeMutableBytes { SecRandomCopyBytes(kSecRandomDefault, 16, $0.baseAddress!) }
        let key = try deriveKey(password: password, salt: salt, iterations: iterations)
        let plaintext = try JSONEncoder().encode(accounts)
        guard let sealed = try AES.GCM.seal(plaintext, using: key).combined else { throw Failure.notABackup }
        let envelope = Envelope(format: format, version: 1, iterations: iterations, salt: salt, sealed: sealed)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(envelope)
    }

    public static func open(_ data: Data, password: String) throws -> [Account] {
        guard let envelope = try? JSONDecoder().decode(Envelope.self, from: data), envelope.format == format else {
            throw Failure.notABackup
        }
        guard envelope.version == 1 else { throw Failure.newerVersion }
        let key = try deriveKey(password: password, salt: envelope.salt, iterations: envelope.iterations)
        guard let box = try? AES.GCM.SealedBox(combined: envelope.sealed),
              let plaintext = try? AES.GCM.open(box, using: key)
        else { throw Failure.wrongPassword }
        return try JSONDecoder().decode([Account].self, from: plaintext)
    }

    private static func deriveKey(password: String, salt: Data, iterations: Int) throws -> SymmetricKey {
        let passwordBytes = Array(password.utf8)
        var key = [UInt8](repeating: 0, count: 32)
        let status = salt.withUnsafeBytes { saltBytes in
            CCKeyDerivationPBKDF(
                CCPBKDFAlgorithm(kCCPBKDF2),
                passwordBytes.map { CChar(bitPattern: $0) }, passwordBytes.count,
                saltBytes.bindMemory(to: UInt8.self).baseAddress, salt.count,
                CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), UInt32(max(1, iterations)),
                &key, key.count
            )
        }
        guard status == kCCSuccess else { throw Failure.notABackup }
        return SymmetricKey(data: key)
    }
}
