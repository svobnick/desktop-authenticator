#if DEBUG
import AppKit
import AuthenticatorCore
import SwiftUI

/// Draws the product demo from the app's own views with the made-up `--demo` accounts on a drawn
/// desktop, so no real screen, account or code ends up in the video. It tells one story: sign in to
/// GitHub, then to AWS faster with ⌘1, then move the accounts to a new phone. Each part of the
/// picture is drawn once per state and animated on its own timeline, 60 frames a second. Raw RGBA
/// frames go to standard output; `scripts/record-demo.sh` pipes them into ffmpeg.
@MainActor
enum DemoRecorder {
    static let size = CGSize(width: 800, height: 500)
    static let pixels = (width: 1920, height: 1200)
    static let backdrop = Color(red: 0.86, green: 0.91, blue: 0.97)
    static let ink = Color(white: 0.13)
    static let fps = 60.0
    static let length = 25.6
    /// Where the menu bar shield is, so the popover grows out of it.
    static let shield = CGPoint(x: 648, y: 14)
    /// The popover's ⋯ button and the Export item of its menu, for the pointer.
    static let moreButton = CGPoint(x: 765, y: 60)
    static let exportItem = CGPoint(x: 668, y: 92)

    /// The page in the browser; `none` is a bare desktop, for the part about the phone.
    enum Site: Hashable { case github, aws, none }
    enum Field: Hashable { case empty, typed, signedIn }
    enum Menu: Hashable { case closed, open, exportHighlighted }

    enum Layer: Hashable {
        case desktop(site: Site, field: Field, checked: Bool)
        case popover(query: String, copied: String?, commandHeld: Bool, menu: Menu)
        case touchID
        case export
        case caption(keys: [String], text: String)
        case chapter(number: Int, title: String)
        case end
        case pointer
    }

    /// One part of the picture: which state it shows from when, and how a change animates.
    struct Track {
        var cuts: [(time: Double, layer: Layer?)]
        var fade: Double
        /// How far a newly shown state rises into place, in points.
        var rise: CGFloat = 0
        /// The scale a newly shown state grows from.
        var growFrom: CGFloat = 1
        var anchor: CGPoint = .zero
        /// When true, a change between two shown states is a quick crossfade instead of a new entrance.
        var morphs: (Layer, Layer) -> Bool = { _, _ in true }
        var morphFade = 0.1
    }

    /// The pointer's path: where it is at each time; it glides between these.
    static let pointerPath: [(time: Double, point: CGPoint)] = [
        (16.7, CGPoint(x: 560, y: 300)),
        (16.9, CGPoint(x: 560, y: 300)),
        (17.4, moreButton),
        (17.75, moreButton),
        (18.05, exportItem),
    ]
    static let pointerShown = 16.7...18.35

    static func tracks() -> [Track] {
        func popover(_ query: String = "", copied: String? = nil, command: Bool = false, menu: Menu = .closed) -> Layer {
            .popover(query: query, copied: copied, commandHeld: command, menu: menu)
        }
        let text: (Layer) -> String = { if case .caption(_, let text) = $0 { return text } else { return "" } }
        return [
            Track(cuts: [
                (-1, .desktop(site: .github, field: .empty, checked: false)),
                (5.3, .desktop(site: .github, field: .empty, checked: true)),
                (6.5, .desktop(site: .github, field: .typed, checked: true)),
                (7.5, .desktop(site: .github, field: .signedIn, checked: false)),
                (9.45, .desktop(site: .aws, field: .empty, checked: false)),
                (12.4, .desktop(site: .aws, field: .empty, checked: true)),
                (13.5, .desktop(site: .aws, field: .typed, checked: true)),
                (14.3, .desktop(site: .aws, field: .signedIn, checked: false)),
                (15.85, .desktop(site: .none, field: .empty, checked: false)),
            ], fade: 0.25),
            Track(cuts: [
                (-1, nil),
                (2.75, popover()),
                (3.9, popover("g")), (4.1, popover("gi")), (4.3, popover("git")),
                (5.3, popover("git", copied: "GitHub")),
                (6.0, nil),
                (10.35, popover()),
                (11.2, popover(command: true)),
                (12.4, popover(copied: "AWS", command: true)),
                (13.0, nil),
                (16.5, popover()),
                (17.45, popover(menu: .open)),
                (17.95, popover(menu: .exportHighlighted)),
                (18.3, nil),
            ], fade: 0.24, rise: -10, growFrom: 0.96, anchor: shield, morphFade: 0.12),
            Track(cuts: [(-1, nil), (18.45, .touchID), (19.6, nil)],
                  fade: 0.25, rise: 8, growFrom: 0.95, anchor: CGPoint(x: size.width / 2, y: 200)),
            Track(cuts: [(-1, nil), (19.7, .export), (22.4, nil)],
                  fade: 0.32, rise: 12, growFrom: 0.94, anchor: CGPoint(x: size.width / 2, y: 220)),
            Track(cuts: [
                (-1, nil),
                (1.3, .caption(keys: [], text: "GitHub asks for a two-factor code")),
                (2.6, .caption(keys: ["⌥", "⌘", "A"], text: "Open Desktop Authenticator")),
                (3.9, .caption(keys: ["G"], text: "Type a few letters")),
                (4.1, .caption(keys: ["G", "I"], text: "Type a few letters")),
                (4.3, .caption(keys: ["G", "I", "T"], text: "Type a few letters")),
                (5.3, .caption(keys: ["↩"], text: "Copy the code")),
                (6.3, .caption(keys: ["⌘", "V"], text: "Paste it")),
                (7.5, .caption(keys: [], text: "Signed in, no phone needed")),
                (8.9, nil),
                (10.2, .caption(keys: ["⌥", "⌘", "A"], text: "AWS wants a code too")),
                (11.2, .caption(keys: ["⌘"], text: "Hold ⌘: rows get numbers")),
                (12.4, .caption(keys: ["⌘", "1"], text: "AWS is first: ⌘1 copies it")),
                (13.3, .caption(keys: ["⌘", "V"], text: "Paste it")),
                (14.3, .caption(keys: [], text: "Signed in to AWS")),
                (15.3, nil),
                (16.6, .caption(keys: [], text: "Menu → Export…")),
                (18.45, .caption(keys: [], text: "Export shows every key, so it asks first")),
                (19.7, .caption(keys: [], text: "Scan each code with the new phone")),
                (22.4, nil),
            ], fade: 0.32, rise: 10, anchor: CGPoint(x: size.width / 2, y: 452),
                  morphs: { text($0) == text($1) }, morphFade: 0.08),
            Track(cuts: [
                (-1, .chapter(number: 1, title: "Sign in to GitHub")), (1.1, nil),
                (9.0, .chapter(number: 2, title: "Then AWS, even faster")), (9.9, nil),
                (15.4, .chapter(number: 3, title: "New phone? Take your accounts")), (16.3, nil),
            ], fade: 0.4, rise: 6, anchor: CGPoint(x: size.width / 2, y: 250)),
            Track(cuts: [(-1, nil), (22.6, .end)], fade: 0.6, rise: 8, anchor: CGPoint(x: size.width / 2, y: 250)),
        ]
    }

    static func run() {
        let store = AccountStore(demo: true)
        // Keep each copied code and its pasted copy the same: draw everything inside one 30-second window.
        while TOTP.secondsRemaining(at: Date(), period: 30) < 15 { Thread.sleep(forTimeInterval: 0.5) }
        let now = Date()
        var codes: [Site: String] = [:]
        var ids: [String: UUID] = [:]
        for account in store.accounts {
            ids[account.issuer] = account.id
            if account.issuer == "GitHub" { codes[.github] = account.code(at: now) }
            if account.issuer == "AWS" { codes[.aws] = account.code(at: now) }
        }

        let tracks = tracks()
        let host = NSHostingView(rootView: AnyView(EmptyView()))
        host.appearance = NSAppearance(named: .aqua)
        host.frame = CGRect(origin: .zero, size: size)
        var images: [Layer: CGImage] = [:]
        for layer in tracks.flatMap({ $0.cuts.compactMap(\.layer) }) + [.pointer] where images[layer] == nil {
            let model = PopoverModel()
            if case .popover(let query, let copied, let commandHeld, _) = layer {
                model.query = query
                model.commandHeld = commandHeld
                model.copiedID = copied.flatMap { ids[$0] }
            }
            host.rootView = AnyView(
                LayerView(layer: layer, codes: codes, store: store, model: model)
                    .frame(width: size.width, height: size.height, alignment: .topLeading)
                    .environment(\.colorScheme, .light)
                    .transaction { $0.disablesAnimations = true; $0.animation = nil }
            )
            images[layer] = render(host)
        }

        let width = pixels.width, height = pixels.height
        let pointScale = CGFloat(width) / size.width
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let output = FileHandle.standardOutput
        let frames = Int(length * fps)
        for frame in 0..<frames {
            let time = Double(frame) / fps
            context.setFillColor(CGColor(srgbRed: 0.86, green: 0.91, blue: 0.97, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
            for (index, track) in tracks.enumerated() {
                draw(track, at: time, images: images, in: context, pointScale: pointScale, canvasHeight: CGFloat(height))
                // The pointer moves over the popover, under the dialogs and captions.
                if index == 1 { drawPointer(at: time, image: images[.pointer], in: context, pointScale: pointScale) }
            }
            output.write(Data(bytes: context.data!, count: width * height * 4))
        }
        FileHandle.standardError.write(Data("Wrote \(frames) frames of \(width)x\(height) at \(Int(fps)) fps\n".utf8))
    }

    private static func drawPointer(at time: Double, image: CGImage?, in context: CGContext, pointScale: CGFloat) {
        guard let image, pointerShown.contains(time) else { return }
        let alpha = min(1, (time - pointerShown.lowerBound) / 0.2, (pointerShown.upperBound - time) / 0.15)
        var point = pointerPath[0].point
        for (a, b) in zip(pointerPath, pointerPath.dropFirst()) where time >= a.time {
            let p = smooth(min(1, (time - a.time) / (b.time - a.time)))
            point = CGPoint(x: a.point.x + (b.point.x - a.point.x) * p, y: a.point.y + (b.point.y - a.point.y) * p)
        }
        context.saveGState()
        context.setAlpha(alpha)
        // The pointer layer is drawn with its tip at the canvas's top-left corner.
        context.translateBy(x: point.x * pointScale, y: -point.y * pointScale)
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        context.restoreGState()
    }

    private static func draw(_ track: Track, at time: Double, images: [Layer: CGImage], in context: CGContext,
                             pointScale: CGFloat, canvasHeight: CGFloat) {
        guard let index = track.cuts.lastIndex(where: { $0.time <= time }) else { return }
        let current = track.cuts[index]
        let previous = index > 0 ? track.cuts[index - 1].layer : nil

        if let shown = current.layer, let before = previous, track.morphs(before, shown) {
            let p = smooth(min(1, (time - current.time) / track.morphFade))
            if p < 1 { place(images[before], alpha: 1, lift: 0, scale: 1, track, context, pointScale, canvasHeight) }
            place(images[shown], alpha: p, lift: 0, scale: 1, track, context, pointScale, canvasHeight)
            return
        }
        let p = min(1, (time - current.time) / track.fade)
        if let before = previous, p < 1 {
            // The old state leaves the way it came in, faster than the new one arrives.
            let out = easeIn(min(1, p * 1.6))
            place(images[before], alpha: 1 - out, lift: track.rise * out * 0.5,
                  scale: 1 - (1 - track.growFrom) * out, track, context, pointScale, canvasHeight)
        }
        if let shown = current.layer {
            let q = easeOut(p)
            place(images[shown], alpha: q, lift: track.rise * (1 - q),
                  scale: track.growFrom + (1 - track.growFrom) * q, track, context, pointScale, canvasHeight)
        }
    }

    /// Draws a full-canvas layer image, moved down by `lift` points and scaled about the track's anchor.
    private static func place(_ image: CGImage?, alpha: Double, lift: CGFloat, scale: CGFloat, _ track: Track,
                              _ context: CGContext, _ pointScale: CGFloat, _ canvasHeight: CGFloat) {
        guard let image, alpha > 0.001 else { return }
        context.saveGState()
        context.setAlpha(alpha)
        // CoreGraphics counts y from the bottom; the anchor is given from the top.
        let anchor = CGPoint(x: track.anchor.x * pointScale, y: canvasHeight - track.anchor.y * pointScale)
        context.translateBy(x: anchor.x, y: anchor.y - lift * pointScale)
        context.scaleBy(x: scale, y: scale)
        context.translateBy(x: -anchor.x, y: -anchor.y)
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        context.restoreGState()
    }

    private static func smooth(_ t: Double) -> Double { t * t * (3 - 2 * t) }
    private static func easeOut(_ t: Double) -> Double { 1 - pow(1 - t, 3) }
    private static func easeIn(_ t: Double) -> Double { t * t * t }

    private static func render(_ host: NSHostingView<AnyView>) -> CGImage {
        // Let SwiftUI settle: layout, text fields and the countdown line draw on later passes.
        for _ in 0..<12 {
            host.layoutSubtreeIfNeeded()
            RunLoop.current.run(until: Date().addingTimeInterval(0.03))
        }
        // Drawn at the video's own pixel size, so nothing is scaled up later.
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels.width, pixelsHigh: pixels.height,
                                   bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                   colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        rep.size = size
        host.cacheDisplay(in: host.bounds, to: rep)
        return rep.cgImage!
    }
}

/// One part of the demo picture, drawn on a transparent canvas the size of the video.
private struct LayerView: View {
    let layer: DemoRecorder.Layer
    let codes: [DemoRecorder.Site: String]
    @ObservedObject var store: AccountStore
    @ObservedObject var model: PopoverModel

    var body: some View {
        switch layer {
        case .desktop(let site, let field, let checked):
            ZStack(alignment: .topLeading) {
                DemoRecorder.backdrop
                if site != .none { browser(site: site, field: field).offset(x: 36, y: 64) }
                menuBar(checked: checked)
            }
        case .popover(_, _, _, let menu):
            popover(menu: menu)
        case .touchID:
            touchID
        case .export:
            exportWindow
        case .caption(let keys, let text):
            caption(keys: keys, text: text)
        case .chapter(let number, let title):
            chapter(number: number, title: title)
        case .end:
            endCard
        case .pointer:
            Image(nsImage: NSCursor.arrow.image)
                .offset(x: -NSCursor.arrow.hotSpot.x, y: -NSCursor.arrow.hotSpot.y)
        }
    }

    private func menuBar(checked: Bool) -> some View {
        HStack(spacing: 18) {
            Spacer()
            Image(systemName: checked ? "checkmark.shield.fill" : "lock.shield.fill")
                .font(.system(size: 15, weight: .semibold))
                .frame(width: 24)
            Image(systemName: "wifi").frame(width: 24)
            Text("9:41").monospacedDigit().frame(width: 64, alignment: .trailing)
        }
        .font(.system(size: 13, weight: .medium))
        .foregroundStyle(DemoRecorder.ink)
        .padding(.horizontal, 16)
        .frame(width: DemoRecorder.size.width, height: 28)
        .background(Color.white.opacity(0.5))
    }

    private func trafficLights() -> some View {
        HStack(spacing: 8) {
            ForEach([Color.red, Color.yellow, Color.green], id: \.self) {
                Circle().fill($0.opacity(0.85)).frame(width: 12, height: 12)
            }
        }
    }

    private func browser(site: DemoRecorder.Site, field: DemoRecorder.Field) -> some View {
        let address = site == .github ? "github.com/sessions/two-factor" : "signin.aws.amazon.com/mfa"
        let title = site == .github ? "GitHub" : "AWS"
        let digits = Array(codes[site] ?? "")
        let count = site == .github ? 6 : 8
        let box: CGFloat = count == 6 ? 40 : 32
        return VStack(spacing: 0) {
            HStack(spacing: 8) {
                trafficLights()
                Spacer()
                Label(address, systemImage: "lock.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(Color(white: 0.35))
                    .padding(.horizontal, 12)
                    .frame(height: 24)
                    .background(Capsule().fill(Color(white: 0.9)))
                Spacer()
                Color.clear.frame(width: 52, height: 1)
            }
            .padding(.horizontal, 14)
            .frame(height: 40)
            .background(Color(white: 0.96))

            VStack(spacing: 14) {
                Text(title).font(.system(size: 15, weight: .semibold)).foregroundStyle(Color(white: 0.4))
                Text("Two-factor code").font(.system(size: 22, weight: .medium)).foregroundStyle(.black)
                HStack(spacing: count == 6 ? 8 : 6) {
                    ForEach(0..<count, id: \.self) { i in
                        Text(field != .empty && i < digits.count ? String(digits[i]) : "")
                            .font(.system(size: 21, weight: .medium, design: .monospaced))
                            .foregroundStyle(.black)
                            .frame(width: box, height: 46)
                            .background(RoundedRectangle(cornerRadius: 8).fill(.white))
                            .overlay(RoundedRectangle(cornerRadius: 8)
                                .strokeBorder(Color(white: field == .empty ? 0.8 : 0.55), lineWidth: 1))
                    }
                }
                Group {
                    if field == .signedIn {
                        Label("Signed in", systemImage: "checkmark").foregroundStyle(.white)
                            .frame(width: 296, height: 36)
                            .background(RoundedRectangle(cornerRadius: 8).fill(Color(red: 0.16, green: 0.6, blue: 0.33)))
                    } else {
                        Text("Verify").foregroundStyle(.white)
                            .frame(width: 296, height: 36)
                            .background(RoundedRectangle(cornerRadius: 8).fill(Color(white: 0.15)))
                    }
                }
                .font(.system(size: 14, weight: .medium))
                .padding(.top, 2)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.white)
        }
        .frame(width: 400, height: 300)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .shadow(color: .black.opacity(0.12), radius: 10, y: 4)
    }

    private func popover(menu: DemoRecorder.Menu) -> some View {
        let width: CGFloat = 340
        let shieldX = DemoRecorder.shield.x
        let left = min(shieldX - width / 2, DemoRecorder.size.width - width - 12)
        return ZStack(alignment: .topLeading) {
            VStack(spacing: 0) {
                Triangle()
                    .fill(Color.white)
                    .frame(width: 20, height: 9)
                    .offset(x: shieldX - left - width / 2)
                PopoverView(store: store, model: model, preferences: Preferences(), actions: PopoverActions(
                    copy: { _ in }, rename: { _ in }, delete: { _ in }, add: {}, export: {}, settings: {}, quit: {}))
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.black.opacity(0.08)))
            }
            .shadow(color: .black.opacity(0.14), radius: 10, y: 4)
            .offset(x: left, y: 30)
            if menu != .closed { moreMenu(highlighted: menu == .exportHighlighted) }
        }
    }

    /// The ⋯ menu as macOS draws it, opened under its button.
    private func moreMenu(highlighted: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            menuItem("Export…", highlighted: highlighted)
            menuItem("Settings…", highlighted: false)
            Divider().padding(.vertical, 4).padding(.horizontal, 10)
            menuItem("Quit Desktop Authenticator", highlighted: false)
        }
        .padding(5)
        .frame(width: 220)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color(white: 0.97)))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.black.opacity(0.1)))
        .shadow(color: .black.opacity(0.16), radius: 8, y: 3)
        .offset(x: DemoRecorder.moreButton.x - 200, y: DemoRecorder.moreButton.y + 12)
    }

    private func menuItem(_ title: String, highlighted: Bool) -> some View {
        Text(title)
            .font(.system(size: 13))
            .foregroundStyle(highlighted ? .white : DemoRecorder.ink)
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 22, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 4).fill(highlighted ? Color.accentColor : .clear))
    }

    private var touchID: some View {
        VStack(spacing: 12) {
            Image(systemName: "touchid")
                .font(.system(size: 40, weight: .regular))
                .foregroundStyle(Color(red: 0.95, green: 0.3, blue: 0.35))
            Text("Desktop Authenticator wants to export your two-factor keys")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(DemoRecorder.ink)
                .multilineTextAlignment(.center)
            Text("Touch ID or enter your password to allow this")
                .font(.system(size: 12))
                .foregroundStyle(Color(white: 0.4))
            Text("Cancel")
                .font(.system(size: 13))
                .foregroundStyle(DemoRecorder.ink)
                .frame(width: 220, height: 28)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color(white: 0.92)))
                .padding(.top, 4)
        }
        .padding(20)
        .frame(width: 260)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color(white: 0.98)))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color.black.opacity(0.08)))
        .shadow(color: .black.opacity(0.16), radius: 12, y: 5)
        .offset(x: (DemoRecorder.size.width - 260) / 2, y: 90)
    }

    private var exportWindow: some View {
        VStack(spacing: 0) {
            ZStack {
                Text("Export Accounts").font(.system(size: 13, weight: .semibold)).foregroundStyle(.secondary)
                HStack { trafficLights(); Spacer() }.padding(.horizontal, 14)
            }
            .frame(height: 32)
            ExportView(accounts: store.accounts, mode: .single, close: {})
        }
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.black.opacity(0.08)))
        .shadow(color: .black.opacity(0.14), radius: 10, y: 4)
        .frame(width: 360)
        .scaleEffect(0.66, anchor: .top)
        .offset(x: (DemoRecorder.size.width - 360) / 2, y: 36)
    }

    private func keycaps(_ keys: [String]) -> some View {
        HStack(spacing: 4) {
            ForEach(Array(keys.enumerated()), id: \.offset) { _, key in
                Text(key)
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(DemoRecorder.ink)
                    .padding(.horizontal, 8)
                    .frame(minWidth: 32, minHeight: 32)
                    .background(RoundedRectangle(cornerRadius: 7).fill(Color(white: 0.95)))
                    .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Color(white: 0.8)))
            }
        }
    }

    private func caption(keys: [String], text: String) -> some View {
        HStack(spacing: 12) {
            if !keys.isEmpty { keycaps(keys) }
            Text(text).font(.system(size: 17, weight: .medium)).foregroundStyle(DemoRecorder.ink)
        }
        .padding(.horizontal, 16)
        .frame(height: 52)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color.white))
        .frame(width: DemoRecorder.size.width)
        .offset(y: DemoRecorder.size.height - 74)
    }

    private func chapter(number: Int, title: String) -> some View {
        VStack(spacing: 10) {
            Text("\(number) of 3").font(.system(size: 15, weight: .semibold)).monospacedDigit()
                .foregroundStyle(Color.accentColor)
            Text(title).font(.system(size: 36, weight: .medium)).foregroundStyle(DemoRecorder.ink)
        }
        .frame(width: DemoRecorder.size.width, height: DemoRecorder.size.height)
        .background(DemoRecorder.backdrop)
    }

    private var endCard: some View {
        VStack(spacing: 16) {
            if let icon = NSImage(contentsOfFile: "Resources/AppIcon.icns") {
                // Only the tile: the icon file's baked-in shadow shows as a square on a flat backdrop.
                Image(nsImage: icon).resizable().frame(width: 156, height: 156)
                    .mask(RoundedRectangle(cornerRadius: 28, style: .continuous).frame(width: 125, height: 125))
                    .frame(width: 125, height: 125)
            }
            Text("Desktop Authenticator").font(.system(size: 34, weight: .medium)).foregroundStyle(DemoRecorder.ink)
            keycaps(["⌥", "⌘", "A"]).padding(.top, 4)
            Text("github.com/svobnick/desktop-authenticator")
                .font(.system(size: 14)).foregroundStyle(Color(white: 0.4))
                .padding(.top, 12)
        }
        .frame(width: DemoRecorder.size.width, height: DemoRecorder.size.height)
        .background(DemoRecorder.backdrop)
    }
}

private struct Triangle: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.midX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.closeSubpath()
        }
    }
}
#endif
