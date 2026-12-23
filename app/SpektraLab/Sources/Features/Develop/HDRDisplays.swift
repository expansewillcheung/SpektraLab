//  HDRDisplays.swift — whether any screen of this Mac can show HDR: the gate every Enable HDR control is behind
//  (HDR port, 2026-11-06, `PRD/HDR-PORT-PLAN-2026-11-06.md` D5).
//
//  "If it is on non-HDR machine we simply hide the HDR toggle throughout the app" (the owner, 2026-11-04). Read
//  once at launch, the main screen's potential headroom would not do: a Mac's screens are not one, and
//  not fixed: an XDR panel beside an SDR monitor, a display plugged in while the app runs. So
//  here the controls are shown while **any** attached screen's *potential* EDR headroom is over 1.05, and that
//  is read again whenever a screen changes (`NSApplication.didChangeScreenParametersNotification`, a
//  window moving to another display, the app coming forward), never latched at launch.
//
//  - **Which reading** (the log's `hdr screens` line): `NSScreen.maximumPotentialExtendedDynamicRangeColorComponentValue`,
//    each screen's. Measured 2026-11-06 on a built-in XDR panel (a debug build, nothing else attached): a potential of
//    16 and a present 1 (EDR not yet on). Two screens (the LG HDR 5K, an SDR monitor) were not measured.
//  - **What it gates** (`FeatureFlags.screenShowsHDR`, which it sets): the switch under Apply Film Emulation, the
//    paste group, Settings' *Enable HDR by Default*, and every page's HDR picture (`HDRLook.of`). **Not a file's
//    map** (`HDRGainMap.supported`: the system's gate): an export is the same file whichever screen the window
//    was on (D5). A frame's own choice is kept while the controls are hidden.
//  - The canvas's strength is not this: it is the window's own screen's headroom (`HDRScreen`).
//
//  A debug build's `--hdr-screen none` hides HDR on any screen; `--hdr-headroom <x>` makes every screen report
//  `x`, so an SDR display can draw the HDR path.

import Foundation
import Observation
import AppKit

@MainActor @Observable
final class HDRDisplays {
    static let shared = HDRDisplays()

    /// One screen as it was read: its name, its potential and its present EDR headroom (1 = SDR white), and whether a
    /// debug build forced them.
    struct Reading: Equatable {
        var name: String
        var potential: Double
        var current: Double
        var by: String
    }

    /// Whether the HDR controls are shown: any screen's potential headroom over `threshold`.
    private(set) var showsHDR = false
    private(set) var screens: [Reading] = []
    /// The line: a panel that can go 5 % over SDR white is an HDR screen.
    static let threshold = 1.05

    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private var lastSaid = ""

    private init() {}

    /// Read now, and again on every screen change from here on. Called once at launch (`AppServices`).
    func start() {
        guard observers.isEmpty else { read(); return }
        read()
        let names = [NSApplication.didBecomeActiveNotification, NSApplication.didChangeScreenParametersNotification,
                     NSWindow.didChangeScreenNotification]
        observers = names.map {
            NotificationCenter.default.addObserver(forName: $0, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { HDRDisplays.shared.read() }
            }
        }
    }

    /// A debug build's forced headroom (`--hdr-headroom <x>`), every screen's.
    static let forced: Double? = {
        #if DEBUG
        let a = CommandLine.arguments
        guard let i = a.firstIndex(of: "--hdr-headroom"), i + 1 < a.count, let v = Double(a[i + 1]), v >= 1 else { return nil }
        return v
        #else
        return nil
        #endif
    }()

    /// A debug build's `--hdr-screen none`.
    static let hiddenByArgument: Bool = {
        #if DEBUG
        let a = CommandLine.arguments
        guard let i = a.firstIndex(of: "--hdr-screen"), i + 1 < a.count else { return false }
        return a[i + 1] == "none"
        #else
        return false
        #endif
    }()

    func read() {
        let found = NSScreen.screens.map { Self.reading($0) }
        screens = found
        let shows = !Self.hiddenByArgument && found.contains { $0.potential > Self.threshold }
        if shows != showsHDR { showsHDR = shows }
        FeatureFlags.screenShowsHDR = shows
        // One line a change of what the screens say.
        let sig = found.map { "\($0.name) \($0.potential)" }.joined(separator: "|") + "|\(shows)"
        guard sig != lastSaid else { return }
        lastSaid = sig
        Log.note(.develop, "hdr screens", [
            "shows_hdr": shows,
            "screens": found.map { ["name": $0.name, "potential": $0.potential, "current": $0.current, "by": $0.by] },
            "forced": Self.forced ?? 0, "hidden": Self.hiddenByArgument])
    }

    /// One screen's EDR headroom, potential and now.
    static func reading(_ screen: NSScreen) -> Reading {
        if let f = forced { return Reading(name: screen.localizedName, potential: f, current: f, by: "AppKit forced") }
        return Reading(name: screen.localizedName,
                       potential: max(1, Double(screen.maximumPotentialExtendedDynamicRangeColorComponentValue)),
                       current: max(1, Double(screen.maximumExtendedDynamicRangeColorComponentValue)), by: "AppKit")
    }

    /// The screen `window` is on: the one with the larger part of it; nil while it is on none.
    static func reading(for window: NSWindow) -> Reading? { window.screen.map { reading($0) } }
}
