//  MacDisplay.swift — the display a window is on, as Actual Size needs it (2026-10-24).
//
//  The owner: "A 1:1 size replication should be there as well, but this should take inspiration from how
//  Xcode reads the display and resolution information and handles the 1:1." Xcode's Simulator, at *Physical
//  Size*, draws a device at its real millimetres on whatever display its window is on, from what that
//  display says of itself. So does the table (`MacActualSize`, `LightTableMacMath.swift`):
//
//  - **Which display**: the window's own (`NSWindow.screen`), its `NSScreenNumber` the CoreGraphics display.
//  - **Its size and its mode**, from CoreGraphics: `CGDisplayScreenSize` (the panel's
//    millimetres, from its EDID) and `CGDisplayCopyDisplayMode` (the mode's points and its backing pixels).
//    Measured here, 2026-10-24: display 3, an LG HDR 5K, 797.84 × 330.51 mm, 2,560 × 1,080 points over 5,120 × 2,160 pixels (163 ppi).
//  - A point of the window is a Mac point (`macPointsPerScenePoint` 1; it was 0.77 under Mac Catalyst).
//  - Read again when the window moves to another display or a display changes its mode (`watch`), so 1:1
//    stays 1:1 on the display the window is on now.
//
//  No display size is assumed when this reading is unavailable: Actual Size is then disabled.

import AppKit

@MainActor
enum MacDisplay {
    /// Why the last reading had none (the check's report).
    private(set) static var problem: String?

    /// The reading for the display `window` is on, or nil where it is on none.
    static func reading(for window: NSWindow?) -> MacDisplayReading? {
        guard let window else { problem = "no window"; return nil }
        guard let screen = window.screen ?? NSScreen.main else { problem = "no screen"; return nil }
        guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
            problem = "no screen number"; return nil
        }
        let display = CGDirectDisplayID(number.uint32Value)
        guard let mode = CGDisplayCopyDisplayMode(display) else { problem = "no display mode"; return nil }
        problem = nil
        return MacDisplayReading(
            displayID: display,
            name: screen.localizedName,
            builtin: CGDisplayIsBuiltin(display) != 0,
            millimetres: CGDisplayScreenSize(display),
            points: CGSize(width: mode.width, height: mode.height),
            pixels: CGSize(width: mode.pixelWidth, height: mode.pixelHeight),
            macPointsPerScenePoint: 1,
            drawableScale: Double(window.backingScaleFactor))
    }

    /// Points a millimetre on the display `window` is on; nil where it does not know its size.
    static func pointsPerMM(for window: NSWindow?) -> Double? {
        reading(for: window).flatMap(MacActualSize.scenePointsPerMM)
    }

    /// The window's number, its frame on the screen and its content's place in it (y up), for a check's capture
    /// of the window as the display shows it.
    static func windowFacts(for window: NSWindow) -> (number: Int, frame: CGRect, content: CGRect, backing: Double)? {
        guard window.windowNumber > 0 else { return nil }
        return (window.windowNumber, window.frame, window.contentLayoutRect, Double(window.backingScaleFactor))
    }

    /// The app's windows, as found: their class, whether shown, their content's size.
    static func nsWindows() -> [String] {
        NSApp.windows.map { "\(type(of: $0)) visible \($0.isVisible) \($0.contentLayoutRect.size)" }
    }

    /// News of a window on another display, or a display changed: `changed` is called on the main actor.
    static func watch(_ changed: @escaping @MainActor () -> Void) -> [NSObjectProtocol] {
        [NSWindow.didChangeScreenNotification, NSApplication.didChangeScreenParametersNotification,
         NSWindow.didChangeBackingPropertiesNotification].map { name in
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { changed() }
            }
        }
    }
}
