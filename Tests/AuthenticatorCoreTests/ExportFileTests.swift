import Foundation
import Testing
@testable import AuthenticatorCore

struct ExportFileTests {
    @Test func readsAListOfLinks() throws {
        let text = """
        otpauth://totp/GitHub:me?secret=JBSWY3DPEHPK3PXP&issuer=GitHub
        otpauth://hotp/Old:me?secret=JBSWY3DPEHPK3PXP&counter=1

        otpauth://totp/Mail:me?secret=JBSWY3DPEHPK3PXP&digits=8
        """
        let result = try ExportFile.read(Data(text.utf8))
        #expect(result.accounts.map(\.issuer) == ["GitHub", "Mail"])
        #expect(result.accounts[1].digits == 8)
        #expect(result.skipped == 1)
    }

    @Test func readsTwoFAS() throws {
        let json = """
        {"schemaVersion":4,"services":[
          {"name":"GitHub","secret":"JBSWY3DPEHPK3PXP",
           "otp":{"account":"me","issuer":"GitHub","digits":6,"period":30,"algorithm":"SHA256","tokenType":"TOTP"}},
          {"name":"Old","secret":"JBSWY3DPEHPK3PXP","otp":{"tokenType":"HOTP"}}]}
        """
        let result = try ExportFile.read(Data(json.utf8))
        let account = try #require(result.accounts.first)
        #expect(result.accounts.count == 1 && result.skipped == 1)
        #expect(account.issuer == "GitHub" && account.name == "me" && account.algorithm == .sha256)
    }

    @Test func readsAegis() throws {
        let json = """
        {"version":1,"header":{"slots":null,"params":null},"db":{"version":2,"entries":[
          {"type":"totp","name":"me","issuer":"Mail","info":{"secret":"JBSWY3DPEHPK3PXP","algo":"SHA1","digits":8,"period":60}}]}}
        """
        let account = try #require(try ExportFile.read(Data(json.utf8)).accounts.first)
        #expect(account.issuer == "Mail" && account.digits == 8 && account.period == 60)
    }

    @Test func saysEncryptedExportsCannotBeRead() {
        #expect(throws: ImportError.encryptedFile("Aegis")) {
            try ExportFile.read(Data(#"{"version":1,"header":{"slots":[]},"db":"c2VhbGVk"}"#.utf8))
        }
        #expect(throws: ImportError.encryptedFile("2FAS")) {
            try ExportFile.read(Data(#"{"services":[],"servicesEncrypted":"abc"}"#.utf8))
        }
        #expect(throws: ImportError.unknownFile) { try ExportFile.read(Data("hello".utf8)) }
    }

    @Test func writesALinkAnyAuthenticatorReads() throws {
        let account = Account(issuer: "My Bank", name: "me@example.com", secret: Data("1234567890".utf8),
                              algorithm: .sha256, digits: 8, period: 60)
        let link = OTPAuthLink.link(for: account)
        let back = try OTPAuthLink.account(from: link)
        #expect(back.issuer == account.issuer && back.name == account.name && back.secret == account.secret)
        #expect(back.algorithm == .sha256 && back.digits == 8 && back.period == 60)
        #expect(Base32.encode(Data("foobar".utf8)) == "MZXW6YTBOI")
    }
}
