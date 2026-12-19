import AVFoundation
import AppKit
import SwiftUI
import Vision

/// Reads QR codes from the Mac's camera (or an iPhone through Continuity Camera), so a phone's
/// Google Authenticator export can be held up to it. Each new code is reported once.
final class CameraScanner: NSObject, ObservableObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    enum State: Equatable {
        case idle, starting, running, denied, noCamera
    }

    @MainActor @Published private(set) var state = State.idle
    let session = AVCaptureSession()
    var onCode: (@MainActor (String) -> Void)?

    private let queue = DispatchQueue(label: "camera-scanner")
    private var seen = Set<String>()
    private var frame = 0

    @MainActor
    func start() {
        guard state == .idle || state == .denied else { return }
        state = .starting
        AVCaptureDevice.requestAccess(for: .video) { granted in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    if granted { self.configureAndRun() } else { self.state = .denied }
                }
            }
        }
    }

    @MainActor
    func stop() {
        queue.async { if self.session.isRunning { self.session.stopRunning() } }
        if state == .running || state == .starting { state = .idle }
    }

    @MainActor
    private func configureAndRun() {
        guard let device = AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: device)
        else {
            state = .noCamera
            return
        }
        session.beginConfiguration()
        session.sessionPreset = .high
        session.inputs.forEach(session.removeInput)
        session.outputs.forEach(session.removeOutput)
        if session.canAddInput(input) { session.addInput(input) }
        let output = AVCaptureVideoDataOutput()
        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(self, queue: queue)
        if session.canAddOutput(output) { session.addOutput(output) }
        session.commitConfiguration()
        queue.async { self.session.startRunning() }
        state = .running
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        frame += 1
        guard frame % 4 == 0, let pixels = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let request = VNDetectBarcodesRequest()
        request.symbologies = [.qr]
        try? VNImageRequestHandler(cvPixelBuffer: pixels).perform([request])
        for text in (request.results ?? []).compactMap(\.payloadStringValue) where !seen.contains(text) {
            seen.insert(text)
            DispatchQueue.main.async { MainActor.assumeIsolated { self.onCode?(text) } }
        }
    }
}

/// The camera's live picture, mirrored like a mirror so holding a phone up feels natural.
struct CameraPreview: NSViewRepresentable {
    let session: AVCaptureSession

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspectFill
        layer.connection?.automaticallyAdjustsVideoMirroring = false
        layer.connection?.isVideoMirrored = true
        view.layer = layer
        view.wantsLayer = true
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {}
}
