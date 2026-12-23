//  MacWindowCapture.swift — the Mac's real window, written to a PNG from inside the app.
//
//      SpektraLab --capture-window <dir>
//      notifyutil -p com.spektralab.mac.capture        # one more capture, now
//
//  Not the snapshot harness (a page drawn in a window that is never shown) and not
//  the tour (the router walked by a script): the window as it stands on the Mac,
//  whatever was clicked, at the moment it is asked for. Each capture is
//  <dir>/NN.png (key window), plus NN+k.png for every other window of the app —
//  a sheet is a window of its own. The picture is the window server's of the app's own
//  window, which needs no Screen Recording permission and has what Metal draws in it.

import AppKit
import QuartzCore
import notify

@MainActor
enum MacWindowCapture {
    private static var directory: URL?
    private static var count = 0
    private static var token: Int32 = 0

    static func startIfAsked(arguments: [String] = CommandLine.arguments) {
        guard let i = arguments.firstIndex(of: "--capture-window"), i + 1 < arguments.count else { return }
        let dir = URL(fileURLWithPath: arguments[i + 1])
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        directory = dir
        notify_register_dispatch("com.spektralab.mac.capture" + notifyTag(arguments), &token, .main) { _ in
            MainActor.assumeIsolated { capture() }
        }
        // As a person sees it, in front: a window behind has its controls greyed.
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { NSApp.activate(ignoringOtherApps: true) }
        // The first, once the window has drawn its first page.
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { capture() }
    }

    /// `--notify-tag <t>`: this instance listens on `….capture.<t>` and `….drive.<t>.<step>`
    /// instead, so two debug builds driven at once (parallel worktrees) do not answer each
    /// other's notifications — Darwin notifications are system-wide. Empty without it.
    static func notifyTag(_ arguments: [String] = CommandLine.arguments) -> String {
        guard let i = arguments.firstIndex(of: "--notify-tag"), i + 1 < arguments.count else { return "" }
        return "." + arguments[i + 1]
    }

    /// One capture now, as `<name>.png` (key window) and `<name>+k.png`, for a check that knows what it shows.
    static func capture(named name: String) {
        guard directory != nil else { return }
        named = name
        capture()
        named = nil
    }
    private static var named: String?

    static func capture() {
        guard let directory else { return }
        count += 1
        let windows = NSApplication.shared.windows.filter { $0.isVisible && $0.frame.width > 0 && $0.contentView != nil }
        let key = windows.first(where: \.isKeyWindow) ?? MacPointer.mainWindow ?? windows.first
        var others = 0
        for w in windows {
            let image = picture(of: w)
            let name: String
            let stem = named ?? String(format: "%02d", count)
            if w === key { name = stem + ".png" } else { others += 1; name = stem + "+\(others).png" }
            try? image.flatMap { FrameImage(cgImage: $0).pngData() }?.write(to: directory.appendingPathComponent(name))
        }
        print("capture \(count): \(windows.count) window(s), key \(key.map { "\(Int($0.frame.width))x\(Int($0.frame.height))" } ?? "-")")
    }

    /// `window` as it stands: the window server's picture of it, else (one that is not on a display) what AppKit draws of
    /// its content, where a Metal layer is empty.
    static func picture(of window: NSWindow) -> CGImage? {
        // A window on another Space or behind others is not redrawn by the display link: what changed
        // since is laid out now, so the capture is the window's state, not its last frame (2026-10-23).
        window.contentView?.needsLayout = true
        window.contentView?.layoutSubtreeIfNeeded()
        window.displayIfNeeded()
        CATransaction.flush()
        let including: UInt32 = 1 << 3, ignoringFraming: UInt32 = 1 << 0, best: UInt32 = 1 << 3
        if window.windowNumber > 0,
           let image = windowPicture?(.null, including, UInt32(window.windowNumber), ignoringFraming | best)?.takeRetainedValue(),
           image.width > 1 { return image }
        guard let content = window.contentView, let bitmap = content.bitmapImageRepForCachingDisplay(in: content.bounds) else { return nil }
        content.cacheDisplay(in: content.bounds, to: bitmap)
        return bitmap.cgImage
    }

    /// `CGWindowListCreateImage`, looked up: the SDK has it no more, and its successor (ScreenCaptureKit) asks a person for
    /// the screen even for the app's own window.
    private typealias WindowPicture = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
    private static let windowPicture: WindowPicture? = {
        guard let f = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImage") else { return nil }   // RTLD_DEFAULT
        return unsafeBitCast(f, to: WindowPicture.self)
    }()
}
