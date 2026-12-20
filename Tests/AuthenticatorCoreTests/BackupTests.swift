import CryptoKit
import Foundation
import Testing
@testable import AuthenticatorCore

struct BackupTests {
    let accounts = [
        Account(issuer: "GitHub", name: "me", secret: Data("1234567890".utf8)),
        Account(issuer: "AWS", name: "root", secret: Data("abcdefghij".utf8), algorithm: .sha256, digits: 8),
    ]

    @Test func opensWhatItSealed() throws {
        let file = try Backup.seal(accounts, password: "correct horse", iterations: 100_000)
        #expect(try Backup.open(file, password: "correct horse") == accounts)
        #expect(!String(decoding: file, as: UTF8.self).contains("GitHub"))
    }

    @Test func refusesAWrongPasswordOrAChangedFile() throws {
        let file = try Backup.seal(accounts, password: "correct horse", iterations: 100_000)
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

    @Test func bindsTheHeaderAndBoundsTheRounds() throws {
        let file = try Backup.seal(accounts, password: "correct horse", iterations: 100_000)
        var envelope = try JSONSerialization.jsonObject(with: file) as! [String: Any]
        #expect(envelope["version"] as? Int == 2)

        envelope["version"] = 1
        let downgraded = try JSONSerialization.data(withJSONObject: envelope)
        #expect(throws: Backup.Failure.wrongPassword) { try Backup.open(downgraded, password: "correct horse") }

        envelope["version"] = 2
        envelope["iterations"] = 2_000_000_000
        let crafted = try JSONSerialization.data(withJSONObject: envelope)
        #expect(throws: Backup.Failure.notABackup) { try Backup.open(crafted, password: "correct horse") }
    }

    @Test func opensWithThePasswordTypedEitherWay() throws {
        let file = try Backup.seal(accounts, password: "caf\u{E9} au lait", iterations: 100_000)
        #expect(try Backup.open(file, password: "cafe\u{301} au lait") == accounts)
    }

    @Test func stillOpensVersionOneFiles() throws {
        let salt = Data(repeating: 7, count: 16)
        let key = try Backup.deriveKey(password: "correct horse", salt: salt, iterations: 100_000)
        let sealed = try AES.GCM.seal(try JSONEncoder().encode(accounts), using: key).combined!
        let file = try JSONSerialization.data(withJSONObject: [
            "format": "desktop-authenticator-backup", "version": 1, "iterations": 100_000,
            "salt": salt.base64EncodedString(), "sealed": sealed.base64EncodedString(),
        ])
        #expect(try Backup.open(file, password: "correct horse") == accounts)
    }
}
