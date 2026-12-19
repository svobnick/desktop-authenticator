import Foundation
import Testing
@testable import AuthenticatorCore

struct GoogleMigrationTests {
    @Test func readsAnExportBatch() throws {
        let totp = message([
            bytesField(1, Data("1234567890".utf8)),
            bytesField(2, Data("Google:me@gmail.com".utf8)),
            bytesField(3, Data("Google".utf8)),
            varintField(4, 2), varintField(5, 2), varintField(6, 2),
        ])
        let hotp = message([bytesField(1, Data("x".utf8)), varintField(6, 1)])
        let payload = message([
            bytesField(1, totp), bytesField(1, hotp),
            varintField(2, 1), varintField(3, 3), varintField(4, 1), varintField(5, 777),
        ])
        let link = "otpauth-migration://offline?data="
            + payload.base64EncodedString().addingPercentEncoding(withAllowedCharacters: .alphanumerics)!

        let result = try LinkImporter.read(link)

        #expect(result.accounts.count == 1)
        #expect(result.skipped == 1)
        #expect(result.batchIndex == 1)
        #expect(result.batchSize == 3)
        let account = try #require(result.accounts.first)
        #expect(account.issuer == "Google")
        #expect(account.name == "me@gmail.com")
        #expect(account.secret == Data("1234567890".utf8))
        #expect(account.algorithm == .sha256)
        #expect(account.digits == 8)
    }

    @Test func refusesBrokenData() {
        #expect(throws: ImportError.invalidData) {
            try LinkImporter.read("otpauth-migration://offline?data=CgI%3D")
        }
    }

    // A tiny protobuf writer, enough for the test payloads.
    private func varint(_ value: UInt64) -> Data {
        var value = value, out = Data()
        repeat {
            var byte = UInt8(value & 0x7F)
            value >>= 7
            if value != 0 { byte |= 0x80 }
            out.append(byte)
        } while value != 0
        return out
    }
    private func varintField(_ number: UInt64, _ value: UInt64) -> Data { varint(number << 3) + varint(value) }
    private func bytesField(_ number: UInt64, _ value: Data) -> Data {
        varint(number << 3 | 2) + varint(UInt64(value.count)) + value
    }
    private func message(_ fields: [Data]) -> Data { fields.reduce(Data(), +) }
}
