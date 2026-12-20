import Foundation

extension GoogleMigration {
    /// What can go to Google Authenticator: the export links, one per QR code, and the accounts
    /// left out because Google's format has no place for them (a period other than 30 seconds,
    /// or a digit count other than 6 or 8).
    public struct Export: Sendable {
        public var links: [String]
        public var leftOut: [Account]
    }

    /// Writes accounts as `otpauth-migration://` links, `perCode` accounts to a link, so each
    /// QR code stays small enough for a phone camera to read from a screen.
    public static func export(_ accounts: [Account], perCode: Int = 8) -> Export {
        let fits = accounts.filter { $0.period == 30 && ($0.digits == 6 || $0.digits == 8) }
        let leftOut = accounts.filter { !($0.period == 30 && ($0.digits == 6 || $0.digits == 8)) }
        let size = max(1, perCode)
        let batches = stride(from: 0, to: fits.count, by: size).map { Array(fits[$0..<min($0 + size, fits.count)]) }
        let batchID = UInt64(UInt32.random(in: 1...UInt32(Int32.max)))
        let links = batches.enumerated().map { index, batch in
            var payload = ProtobufWriter()
            for account in batch {
                var parameters = ProtobufWriter()
                parameters.bytes(1, account.secret)
                parameters.string(2, account.issuer.isEmpty ? account.name : "\(account.issuer):\(account.name)")
                parameters.string(3, account.issuer)
                parameters.varint(4, [.sha1: 1, .sha256: 2, .sha512: 3][account.algorithm] ?? 1)
                parameters.varint(5, account.digits == 8 ? 2 : 1)
                parameters.varint(6, 2)  // TOTP
                payload.bytes(1, parameters.data)
            }
            payload.varint(2, 1)
            payload.varint(3, UInt64(batches.count))
            payload.varint(4, UInt64(index))
            payload.varint(5, batchID)
            let encoded = payload.data.base64EncodedString()
                .addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
            return "otpauth-migration://offline?data=" + encoded
        }
        return Export(links: links, leftOut: leftOut)
    }
}

/// Just enough of the protobuf wire format to write the export.
struct ProtobufWriter {
    private(set) var data = Data()

    mutating func varint(_ field: UInt64, _ value: UInt64) {
        append(field << 3)
        append(value)
    }

    mutating func bytes(_ field: UInt64, _ value: Data) {
        append(field << 3 | 2)
        append(UInt64(value.count))
        data.append(value)
    }

    mutating func string(_ field: UInt64, _ value: String) {
        bytes(field, Data(value.utf8))
    }

    private mutating func append(_ value: UInt64) {
        var value = value
        repeat {
            var byte = UInt8(value & 0x7F)
            value >>= 7
            if value != 0 { byte |= 0x80 }
            data.append(byte)
        } while value != 0
    }
}
