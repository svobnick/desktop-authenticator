import Foundation

/// Export files of other authenticators:
/// - a text file of `otpauth://` (or `otpauth-migration://`) links, one per line, as Ente Auth,
///   Aegis, andOTP and others write it;
/// - 2FAS's `.2fas` JSON (`services[]` with `secret` and `otp`);
/// - Aegis's plain JSON (`db.entries[]` with `info.secret`).
/// Encrypted exports cannot be read without that app's password scheme, and say so.
public enum ExportFile {
    public static func read(_ data: Data) throws -> ImportResult {
        if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if json["services"] != nil || json["servicesEncrypted"] != nil { return try twoFAS(json) }
            if json["db"] != nil { return try aegis(json) }
            throw ImportError.unknownFile
        }
        guard let text = String(data: data, encoding: .utf8) else { throw ImportError.unknownFile }
        return try links(text)
    }

    static func links(_ text: String) throws -> ImportResult {
        let lines = text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { $0.lowercased().hasPrefix("otpauth") }
        guard !lines.isEmpty else { throw ImportError.unknownFile }
        var result = ImportResult(accounts: [])
        for line in lines {
            if let read = try? LinkImporter.read(line) {
                result.accounts += read.accounts
                result.skipped += read.skipped
            } else {
                result.skipped += 1
            }
        }
        return try nonEmpty(result)
    }

    static func twoFAS(_ json: [String: Any]) throws -> ImportResult {
        let services = json["services"] as? [[String: Any]] ?? []
        if services.isEmpty, let sealed = json["servicesEncrypted"] as? String, !sealed.isEmpty {
            throw ImportError.encryptedFile("2FAS")
        }
        var result = ImportResult(accounts: [])
        for service in services {
            let otp = service["otp"] as? [String: Any] ?? [:]
            let type = (otp["tokenType"] as? String ?? "TOTP").uppercased()
            guard type == "TOTP",
                  let secret = (service["secret"] as? String).flatMap(Base32.decode)
            else { result.skipped += 1; continue }
            let issuer = otp["issuer"] as? String ?? service["name"] as? String ?? ""
            result.accounts.append(Account(
                issuer: issuer,
                name: otp["account"] as? String ?? otp["label"] as? String ?? "",
                secret: secret,
                algorithm: algorithm(otp["algorithm"]),
                digits: otp["digits"] as? Int ?? 6,
                period: otp["period"] as? Int ?? 30
            ))
        }
        return try nonEmpty(result)
    }

    static func aegis(_ json: [String: Any]) throws -> ImportResult {
        guard let db = json["db"] as? [String: Any] else { throw ImportError.encryptedFile("Aegis") }
        var result = ImportResult(accounts: [])
        for entry in db["entries"] as? [[String: Any]] ?? [] {
            let info = entry["info"] as? [String: Any] ?? [:]
            guard (entry["type"] as? String ?? "").lowercased() == "totp",
                  let secret = (info["secret"] as? String).flatMap(Base32.decode)
            else { result.skipped += 1; continue }
            result.accounts.append(Account(
                issuer: entry["issuer"] as? String ?? "",
                name: entry["name"] as? String ?? "",
                secret: secret,
                algorithm: algorithm(info["algo"]),
                digits: info["digits"] as? Int ?? 6,
                period: info["period"] as? Int ?? 30
            ))
        }
        return try nonEmpty(result)
    }

    private static func algorithm(_ value: Any?) -> OTPAlgorithm {
        OTPAlgorithm(rawValue: (value as? String ?? "SHA1").uppercased()) ?? .sha1
    }

    private static func nonEmpty(_ result: ImportResult) throws -> ImportResult {
        guard !result.accounts.isEmpty else { throw ImportError.noAccounts }
        return result
    }
}
