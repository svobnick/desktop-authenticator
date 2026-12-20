import CommonCrypto
import CryptoKit
import Foundation

/// An encrypted file with every account, safe to keep in a cloud folder: without the password it
/// is noise. The key comes from the password through PBKDF2-HMAC-SHA256 with a random salt, and the
/// accounts are sealed with AES-256-GCM, which also detects any change to the file.
///
/// The file is JSON, so it says what it is:
/// `{"format":"desktop-authenticator-backup","version":2,"iterations":600000,"salt":"…","sealed":"…"}`
///
/// Version 2 binds the header (format, version, iterations, salt) to the ciphertext as GCM
/// associated data, so no part of the file can be changed unnoticed, and normalizes the password
/// to Unicode NFC, so the same password typed on another keyboard opens it. Version 1 files, which
/// had neither, still open.
public enum Backup {
    public static let fileExtension = "dabackup"
    public static let defaultIterations = 600_000
    /// PBKDF2 rounds a file may ask for: fewer would be too weak to have been written by this app,
    /// more would hang the app on a crafted file.
    static let allowedIterations = 100_000...10_000_000
    public static let minimumPasswordLength = 12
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
        let key = try deriveKey(password: normalized(password), salt: salt, iterations: iterations)
        let plaintext = try JSONEncoder().encode(accounts)
        let header = header(version: 2, iterations: iterations, salt: salt)
        guard let sealed = try AES.GCM.seal(plaintext, using: key, authenticating: header).combined
        else { throw Failure.notABackup }
        let envelope = Envelope(format: format, version: 2, iterations: iterations, salt: salt, sealed: sealed)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(envelope)
    }

    public static func open(_ data: Data, password: String) throws -> [Account] {
        guard let envelope = try? JSONDecoder().decode(Envelope.self, from: data), envelope.format == format else {
            throw Failure.notABackup
        }
        guard envelope.version <= 2 else { throw Failure.newerVersion }
        guard envelope.version >= 1, allowedIterations.contains(envelope.iterations), envelope.salt.count >= 16
        else { throw Failure.notABackup }
        let isV1 = envelope.version == 1
        let key = try deriveKey(password: isV1 ? password : normalized(password),
                                salt: envelope.salt, iterations: envelope.iterations)
        guard let box = try? AES.GCM.SealedBox(combined: envelope.sealed) else { throw Failure.notABackup }
        let plaintext: Data
        do {
            plaintext = isV1
                ? try AES.GCM.open(box, using: key)
                : try AES.GCM.open(box, using: key,
                                   authenticating: header(version: 2, iterations: envelope.iterations, salt: envelope.salt))
        } catch {
            throw Failure.wrongPassword
        }
        return try JSONDecoder().decode([Account].self, from: plaintext)
    }

    /// What the ciphertext is bound to: everything in the file besides the ciphertext.
    private static func header(version: Int, iterations: Int, salt: Data) -> Data {
        Data("\(format)\n\(version)\n\(iterations)\n\(salt.base64EncodedString())".utf8)
    }

    private static func normalized(_ password: String) -> String {
        password.precomposedStringWithCanonicalMapping
    }

    static func deriveKey(password: String, salt: Data, iterations: Int) throws -> SymmetricKey {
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
