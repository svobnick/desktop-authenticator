import Foundation

public enum ImportError: LocalizedError, Equatable {
    case notALink
    case unsupportedType(String)
    case invalidSecret
    case invalidData
    case noAccounts
    case encryptedFile(String)
    case unknownFile

    public var errorDescription: String? {
        switch self {
        case .notALink: "This is not an otpauth:// or otpauth-migration:// link"
        case .unsupportedType(let type): "\(type.uppercased()) accounts are not supported, only TOTP"
        case .invalidSecret: "The secret key is not valid base32"
        case .invalidData: "The link's data could not be read"
        case .noAccounts: "No accounts that can be added were found"
        case .encryptedFile(let app): "This \(app) export is encrypted: export it again without a password, add it, then delete the file"
        case .unknownFile: "This file is not an export this app can read"
        }
    }
}
