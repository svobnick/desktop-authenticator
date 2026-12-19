import AppKit
import Vision

/// Finds QR codes in a picture with Vision; no permission is needed for that.
enum QRReader {
    static func strings(in image: CGImage) -> [String] {
        let request = VNDetectBarcodesRequest()
        request.symbologies = [.qr]
        try? VNImageRequestHandler(cgImage: image).perform([request])
        return (request.results ?? []).compactMap(\.payloadStringValue)
    }

    static func strings(in image: NSImage) -> [String] {
        var rect = CGRect(origin: .zero, size: image.size)
        guard let cgImage = image.cgImage(forProposedRect: &rect, context: nil, hints: nil) else { return [] }
        return strings(in: cgImage)
    }

    /// QR codes in a picture copied to the clipboard, e.g. by ⌃⇧⌘4.
    static func stringsFromClipboard() -> [String] {
        guard let image = NSImage(pasteboard: .general) else { return [] }
        return strings(in: image)
    }
}
