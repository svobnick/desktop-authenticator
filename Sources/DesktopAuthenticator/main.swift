import AppKit

MainActor.assumeIsolated {
    let app = NSApplication.shared
    #if DEBUG
    if CommandLine.arguments.contains("--record-demo") {
        app.setActivationPolicy(.prohibited)
        DemoRecorder.run()
        exit(0)
    }
    #endif
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    withExtendedLifetime(delegate) { app.run() }
}
