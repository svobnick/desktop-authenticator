import Foundation
import Testing
@testable import AuthenticatorCore

struct TOTPTests {
    // RFC 6238, appendix B: the seed for each algorithm is the ASCII digits repeated to its length.
    static let sha1Seed = Data("12345678901234567890".utf8)
    static let sha256Seed = Data("12345678901234567890123456789012".utf8)
    static let sha512Seed = Data(
        "1234567890123456789012345678901234567890123456789012345678901234".utf8
    )

    @Test(arguments: [
        (59.0, "94287082", "46119246", "90693936"),
        (1111111109.0, "07081804", "68084774", "25091201"),
        (1234567890.0, "89005924", "91819424", "93441116"),
        (20000000000.0, "65353130", "77737706", "47863826"),
    ])
    func matchesTheRFCVectors(time: Double, sha1: String, sha256: String, sha512: String) {
        let date = Date(timeIntervalSince1970: time)
        #expect(TOTP.code(secret: Self.sha1Seed, at: date, digits: 8, algorithm: .sha1) == sha1)
        #expect(TOTP.code(secret: Self.sha256Seed, at: date, digits: 8, algorithm: .sha256) == sha256)
        #expect(TOTP.code(secret: Self.sha512Seed, at: date, digits: 8, algorithm: .sha512) == sha512)
    }

    @Test func sixDigitsKeepLeadingZeros() {
        let date = Date(timeIntervalSince1970: 1111111109)
        #expect(TOTP.code(secret: Self.sha1Seed, at: date) == "081804")
    }

    @Test func countsDownWithinThePeriod() {
        #expect(TOTP.secondsRemaining(at: Date(timeIntervalSince1970: 60)) == 30)
        #expect(TOTP.secondsRemaining(at: Date(timeIntervalSince1970: 89)) == 1)
    }

    @Test func readsBase32TheWayPeopleTypeIt() {
        #expect(Base32.decode("GEZDGNBVGY3TQOJQ") == Data("1234567890".utf8))
        #expect(Base32.decode("gezd gnbv-gy3t qojq====") == Data("1234567890".utf8))
        #expect(Base32.decode("not base32!") == nil)
        #expect(Base32.decode("") == nil)
    }
}

struct OTPAuthLinkTests {
    @Test func readsAFullLink() throws {
        let account = try OTPAuthLink.account(from:
            "otpauth://totp/ACME%20Co:john@example.com?secret=GEZDGNBVGY3TQOJQ&issuer=ACME%20Co&algorithm=SHA256&digits=8&period=60"
        )
        #expect(account.issuer == "ACME Co")
        #expect(account.name == "john@example.com")
        #expect(account.secret == Data("1234567890".utf8))
        #expect(account.algorithm == .sha256)
        #expect(account.digits == 8)
        #expect(account.period == 60)
    }

    @Test func takesTheIssuerFromTheLabelWhenTheQueryHasNone() throws {
        let account = try OTPAuthLink.account(from: "otpauth://totp/GitHub:me?secret=GEZDGNBVGY3TQOJQ")
        #expect(account.issuer == "GitHub")
        #expect(account.name == "me")
        #expect(account.digits == 6)
        #expect(account.period == 30)
    }

    @Test func refusesWhatItCannotUse() {
        #expect(throws: ImportError.notALink) { try OTPAuthLink.account(from: "https://example.com") }
        #expect(throws: ImportError.unsupportedType("hotp")) {
            try OTPAuthLink.account(from: "otpauth://hotp/x?secret=GEZDGNBVGY3TQOJQ&counter=1")
        }
        #expect(throws: ImportError.invalidSecret) { try OTPAuthLink.account(from: "otpauth://totp/x?secret=1") }
    }
}
