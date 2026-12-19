import CryptoKit
import Foundation

public enum OTPAlgorithm: String, Codable, CaseIterable, Sendable {
    case sha1 = "SHA1"
    case sha256 = "SHA256"
    case sha512 = "SHA512"
}

/// Time-based one-time passwords, RFC 6238, over the HOTP of RFC 4226.
public enum TOTP {
    public static func code(
        secret: Data,
        at time: Date,
        period: Int = 30,
        digits: Int = 6,
        algorithm: OTPAlgorithm = .sha1
    ) -> String {
        let step = max(0, floor(time.timeIntervalSince1970 / Double(period)))
        return hotp(secret: secret, counter: UInt64(step), digits: digits, algorithm: algorithm)
    }

    /// Seconds left before the code shown at `time` changes.
    public static func secondsRemaining(at time: Date, period: Int = 30) -> Int {
        let elapsed = Int(time.timeIntervalSince1970) % period
        return period - elapsed
    }

    public static func hotp(secret: Data, counter: UInt64, digits: Int, algorithm: OTPAlgorithm) -> String {
        var bigEndian = counter.bigEndian
        let message = Data(bytes: &bigEndian, count: 8)
        let key = SymmetricKey(data: secret)
        let mac: [UInt8]
        switch algorithm {
        case .sha1: mac = Array(HMAC<Insecure.SHA1>.authenticationCode(for: message, using: key))
        case .sha256: mac = Array(HMAC<SHA256>.authenticationCode(for: message, using: key))
        case .sha512: mac = Array(HMAC<SHA512>.authenticationCode(for: message, using: key))
        }
        let offset = Int(mac[mac.count - 1] & 0x0F)
        let truncated = UInt64(mac[offset] & 0x7F) << 24
            | UInt64(mac[offset + 1]) << 16
            | UInt64(mac[offset + 2]) << 8
            | UInt64(mac[offset + 3])
        var modulus: UInt64 = 1
        for _ in 0..<digits { modulus *= 10 }
        let value = String(truncated % modulus)
        return String(repeating: "0", count: max(0, digits - value.count)) + value
    }
}
