import Foundation
import Testing
@testable import AuthenticatorCore

struct BackupTests {
    let accounts = [
        Account(issuer: "GitHub", name: "me", secret: Data("1234567890".utf8)),
        Account(issuer: "AWS", name: "root", secret: Data("abcdefghij".utf8), algorithm: .sha256, digits: 8),
    ]

    @Test func opensWhatItSealed() throws {
        let file = try Backup.seal(accounts, password: "correct horse", iterations: 1_000)
        #expect(try Backup.open(file, password: "correct horse") == accounts)
        #expect(!String(decoding: file, as: UTF8.self).contains("GitHub"))
    }

    @Test func refusesAWrongPasswordOrAChangedFile() throws {
        let file = try Backup.seal(accounts, password: "correct horse", iterations: 1_000)
        #expect(throws: Backup.Failure.wrongPassword) { try Backup.open(file, password: "battery staple") }

        var envelope = try JSONSerialization.jsonObject(with: file) as! [String: Any]
        var sealed = Data(base64Encoded: envelope["sealed"] as! String)!
        sealed[sealed.count - 1] ^= 0x01
        envelope["sealed"] = sealed.base64EncodedString()
        let changed = try JSONSerialization.data(withJSONObject: envelope)
        #expect(throws: Backup.Failure.wrongPassword) { try Backup.open(changed, password: "correct horse") }
    }

    @Test func refusesOtherFiles() {
        #expect(throws: Backup.Failure.notABackup) { try Backup.open(Data("{}".utf8), password: "x") }
    }
}
