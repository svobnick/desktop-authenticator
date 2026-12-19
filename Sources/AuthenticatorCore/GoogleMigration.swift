import Foundation

/// What one scanned code gave.
public struct ImportResult: Equatable, Sendable {
    public var accounts: [Account]
    /// HOTP and other accounts the app cannot show codes for.
    public var skipped: Int
    /// Google splits a large export into several QR codes: which of them this was, from 0.
    public var batchIndex: Int
    public var batchSize: Int

    public init(accounts: [Account], skipped: Int = 0, batchIndex: Int = 0, batchSize: Int = 1) {
        self.accounts = accounts
        self.skipped = skipped
        self.batchIndex = batchIndex
        self.batchSize = batchSize
    }
}

/// Google Authenticator's "Transfer accounts → Export" QR code:
/// `otpauth-migration://offline?data=<base64 protobuf MigrationPayload>`.
///
/// ```proto
/// message MigrationPayload {
///   repeated OtpParameters otp_parameters = 1;
///   int32 version = 2; int32 batch_size = 3; int32 batch_index = 4; int32 batch_id = 5;
/// }
/// message OtpParameters {
///   bytes secret = 1; string name = 2; string issuer = 3;
///   Algorithm algorithm = 4;  // 1 SHA1, 2 SHA256, 3 SHA512, 4 MD5
///   DigitCount digits = 5;    // 1 six, 2 eight
///   OtpType type = 6;         // 1 HOTP, 2 TOTP
///   int64 counter = 7;
/// }
/// ```
public enum GoogleMigration {
    public static func read(link: String) throws -> ImportResult {
        guard let components = URLComponents(string: link.trimmingCharacters(in: .whitespacesAndNewlines)),
              components.scheme?.lowercased() == "otpauth-migration"
        else { throw ImportError.notALink }
        guard var base64 = components.queryItems?.first(where: { $0.name == "data" })?.value else {
            throw ImportError.invalidData
        }
        // Some QR readers hand back "+" as a space; base64url turns up too.
        base64 = base64.replacingOccurrences(of: " ", with: "+")
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        base64 += String(repeating: "=", count: (4 - base64.count % 4) % 4)
        guard let data = Data(base64Encoded: base64) else { throw ImportError.invalidData }
        return try read(payload: data)
    }

    static func read(payload: Data) throws -> ImportResult {
        var reader = ProtobufReader(payload)
        var result = ImportResult(accounts: [])
        while let (field, wire) = try reader.nextField() {
            switch (field, wire) {
            case (1, .lengthDelimited):
                var parameters = ProtobufReader(try reader.bytes())
                if let account = try account(from: &parameters) {
                    result.accounts.append(account)
                } else {
                    result.skipped += 1
                }
            case (3, .varint): result.batchSize = max(1, Int(try reader.varint()))
            case (4, .varint): result.batchIndex = Int(try reader.varint())
            default: try reader.skip(wire)
            }
        }
        if result.accounts.isEmpty && result.skipped == 0 { throw ImportError.noAccounts }
        return result
    }

    private static func account(from reader: inout ProtobufReader) throws -> Account? {
        var secret = Data(), name = "", issuer = ""
        var algorithm = 1, digits = 1, type = 2
        while let (field, wire) = try reader.nextField() {
            switch (field, wire) {
            case (1, .lengthDelimited): secret = try reader.bytes()
            case (2, .lengthDelimited): name = String(decoding: try reader.bytes(), as: UTF8.self)
            case (3, .lengthDelimited): issuer = String(decoding: try reader.bytes(), as: UTF8.self)
            case (4, .varint): algorithm = Int(try reader.varint())
            case (5, .varint): digits = Int(try reader.varint())
            case (6, .varint): type = Int(try reader.varint())
            default: try reader.skip(wire)
            }
        }
        let algorithms: [Int: OTPAlgorithm] = [0: .sha1, 1: .sha1, 2: .sha256, 3: .sha512]
        guard type != 1, !secret.isEmpty, let otpAlgorithm = algorithms[algorithm] else { return nil }
        let (splitIssuer, splitName) = Account.split(label: name, issuer: issuer)
        return Account(
            issuer: splitIssuer,
            name: splitName,
            secret: secret,
            algorithm: otpAlgorithm,
            digits: digits == 2 ? 8 : 6
        )
    }
}

/// Just enough of the protobuf wire format to read the export.
struct ProtobufReader {
    enum Wire: UInt64 { case varint = 0, fixed64 = 1, lengthDelimited = 2, fixed32 = 5 }

    private let buffer: [UInt8]
    private var index = 0

    init(_ data: Data) { buffer = Array(data) }

    mutating func nextField() throws -> (Int, Wire)? {
        guard index < buffer.count else { return nil }
        let key = try varint()
        guard let wire = Wire(rawValue: key & 0x7) else { throw ImportError.invalidData }
        return (Int(key >> 3), wire)
    }

    mutating func varint() throws -> UInt64 {
        var value: UInt64 = 0
        var shift: UInt64 = 0
        while true {
            guard index < buffer.count, shift < 64 else { throw ImportError.invalidData }
            let byte = buffer[index]
            index += 1
            value |= UInt64(byte & 0x7F) << shift
            if byte & 0x80 == 0 { return value }
            shift += 7
        }
    }

    mutating func bytes() throws -> Data {
        let length = Int(try varint())
        guard length >= 0, index + length <= buffer.count else { throw ImportError.invalidData }
        defer { index += length }
        return Data(buffer[index..<index + length])
    }

    mutating func skip(_ wire: Wire) throws {
        switch wire {
        case .varint: _ = try varint()
        case .lengthDelimited: _ = try bytes()
        case .fixed64: try advance(8)
        case .fixed32: try advance(4)
        }
    }

    private mutating func advance(_ count: Int) throws {
        guard index + count <= buffer.count else { throw ImportError.invalidData }
        index += count
    }
}
