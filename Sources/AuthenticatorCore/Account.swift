import Foundation

/// One TOTP account: what the list shows and what makes its code.
public struct Account: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var issuer: String
    public var name: String
    public var secret: Data
    public var algorithm: OTPAlgorithm
    public var digits: Int
    public var period: Int

    public init(
        id: UUID = UUID(),
        issuer: String,
        name: String,
        secret: Data,
        algorithm: OTPAlgorithm = .sha1,
        digits: Int = 6,
        period: Int = 30
    ) {
        self.id = id
        self.issuer = issuer
        self.name = name
        self.secret = secret
        self.algorithm = algorithm
        self.digits = digits
        self.period = period
    }

    public func code(at time: Date) -> String {
        TOTP.code(secret: secret, at: time, period: period, digits: digits, algorithm: algorithm)
    }

    /// The bold line: the service, or the account name when no service is known.
    public var title: String { issuer.isEmpty ? name : issuer }

    /// The grey line under it: the account name, when the title is the service.
    public var subtitle: String { issuer.isEmpty ? "" : name }

    /// Splits a label written as `Issuer:name` the way otpauth links and Google's export write it.
    static func split(label: String, issuer: String) -> (issuer: String, name: String) {
        let parts = label.split(separator: ":", maxSplits: 1).map {
            $0.trimmingCharacters(in: .whitespaces)
        }
        if parts.count == 2 {
            return (issuer.isEmpty ? parts[0] : issuer, parts[1])
        }
        return (issuer, label.trimmingCharacters(in: .whitespaces))
    }
}
