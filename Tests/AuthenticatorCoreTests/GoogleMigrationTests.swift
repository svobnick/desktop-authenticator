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

struct GoogleMigrationExportTests {
    @Test func exportsWhatTheImportReadsBack() throws {
        let accounts = (1...10).map {
            Account(issuer: "Service \($0)", name: "user\($0)@example.com", secret: Data("secret-\($0)".utf8))
        } + [Account(issuer: "", name: "vpn", secret: Data("vpn-key".utf8), algorithm: .sha512, digits: 8)]
        let odd = Account(issuer: "Steam", name: "me", secret: Data("x".utf8), period: 60)

        let export = GoogleMigration.export(accounts + [odd], perCode: 4)

        #expect(export.links.count == 3)
        #expect(export.leftOut == [odd])
        let results = try export.links.map(LinkImporter.read)
        #expect(results.map(\.batchIndex) == [0, 1, 2])
        #expect(results.allSatisfy { $0.batchSize == 3 })
        let back = results.flatMap(\.accounts)
        #expect(back.map(\.issuer) == accounts.map(\.issuer))
        #expect(back.map(\.name) == accounts.map(\.name))
        #expect(back.map(\.secret) == accounts.map(\.secret))
        #expect(back.last?.algorithm == .sha512)
        #expect(back.last?.digits == 8)
    }
}
