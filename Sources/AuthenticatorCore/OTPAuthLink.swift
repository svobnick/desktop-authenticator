import Foundation

/// `otpauth://totp/Issuer:name?secret=…&issuer=…&algorithm=…&digits=…&period=…`,
/// the link a site's setup QR code holds.
public enum OTPAuthLink {
    public static func account(from link: String) throws -> Account {
        guard let components = URLComponents(string: link.trimmingCharacters(in: .whitespacesAndNewlines)),
              components.scheme?.lowercased() == "otpauth"
        else { throw ImportError.notALink }

        let type = components.host?.lowercased() ?? ""
        guard type == "totp" else { throw ImportError.unsupportedType(type.isEmpty ? "unknown" : type) }

        var query: [String: String] = [:]
        for item in components.queryItems ?? [] {
            query[item.name.lowercased()] = item.value ?? ""
        }
        guard let secret = query["secret"].flatMap(Base32.decode) else { throw ImportError.invalidSecret }

        let label = String(components.path.drop(while: { $0 == "/" }))
        let (issuer, name) = Account.split(label: label, issuer: query["issuer"] ?? "")
        let algorithm = OTPAlgorithm(rawValue: (query["algorithm"] ?? "SHA1").uppercased()) ?? .sha1
        let digits = Int(query["digits"] ?? "") ?? 6
        let period = Int(query["period"] ?? "") ?? 30

        return Account(
            issuer: issuer,
            name: name,
            secret: secret,
            algorithm: algorithm,
            digits: (6...8).contains(digits) ? digits : 6,
            period: period > 0 ? period : 30
        )
    }

    /// The link for one account, the same a site's setup QR code holds, which any authenticator reads.
    public static func link(for account: Account) -> String {
        var components = URLComponents()
        components.scheme = "otpauth"
        components.host = "totp"
        let label = account.issuer.isEmpty ? account.name : "\(account.issuer):\(account.name)"
        components.path = "/" + label
        var items = [URLQueryItem(name: "secret", value: Base32.encode(account.secret))]
        if !account.issuer.isEmpty { items.append(URLQueryItem(name: "issuer", value: account.issuer)) }
        if account.algorithm != .sha1 { items.append(URLQueryItem(name: "algorithm", value: account.algorithm.rawValue)) }
        if account.digits != 6 { items.append(URLQueryItem(name: "digits", value: String(account.digits))) }
        if account.period != 30 { items.append(URLQueryItem(name: "period", value: String(account.period))) }
        components.queryItems = items
        return components.string ?? ""
    }
}
