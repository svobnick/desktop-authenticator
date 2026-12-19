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
}
