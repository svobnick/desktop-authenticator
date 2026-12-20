import Foundation

/// RFC 4648 base32, as setup keys are written. Spaces, dashes and padding are ignored, and
/// lower case is read as upper case, because people type keys the way a site shows them.
public enum Base32 {
    private static let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ234567")

    public static func decode(_ string: String) -> Data? {
        let cleaned = string.uppercased().filter { !" -=\t\n\r".contains($0) }
        guard !cleaned.isEmpty else { return nil }
        var out = Data()
        var buffer: UInt32 = 0
        var bits = 0
        for character in cleaned {
            guard let index = alphabet.firstIndex(of: character) else { return nil }
            buffer = ((buffer << 5) | UInt32(index)) & 0xFFFF
            bits += 5
            if bits >= 8 {
                bits -= 8
                out.append(UInt8((buffer >> UInt32(bits)) & 0xFF))
            }
        }
        return out.isEmpty ? nil : out
    }

    /// Upper case, without padding, as otpauth links carry it.
    public static func encode(_ data: Data) -> String {
        var out = ""
        var buffer: UInt32 = 0
        var bits = 0
        for byte in data {
            buffer = (buffer << 8) | UInt32(byte)
            bits += 8
            while bits >= 5 {
                bits -= 5
                out.append(alphabet[Int((buffer >> UInt32(bits)) & 31)])
            }
            buffer &= (1 << UInt32(bits)) - 1
        }
        if bits > 0 { out.append(alphabet[Int((buffer << UInt32(5 - bits)) & 31)]) }
        return out
    }
}
