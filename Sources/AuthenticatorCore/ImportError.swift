import Foundation

public enum ImportError: LocalizedError, Equatable {
    case notALink
    case unsupportedType(String)
    case invalidSecret
    case invalidData
    case noAccounts

    public var errorDescription: String? {
        switch self {
        case .notALink: "This is not an otpauth:// or otpauth-migration:// link."
        case .unsupportedType(let type): "\(type.uppercased()) accounts are not supported, only TOTP."
        case .invalidSecret: "The secret key is not valid base32."
        case .invalidData: "The link's data could not be read."
        case .noAccounts: "The link holds no accounts that can be added."
        }
    }
}
