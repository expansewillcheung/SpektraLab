//  PaneDividers.swift — the develop page's shell on a Mac (the owner, 2026-10-24).
//
//  The owner's redesign of the develop page is "for mac and window": the column's header has one Crop where
//  the Library and Share were ("we don't need fast sharing"). The crop is made in the page, not on a page that pops up (`InlineCrop`), and the column and the
//  filmstrip are as wide and as tall as they are dragged (`PaneDividers`, `DividerGrip`), from today's
//  sizes up: "the current width should be the narrowest width".
//  Marked in place as "Mac change ".

import SwiftUI
import AppKit

/// A crop made in the develop page rather than on a page of its own (the owner: "we don't need another
/// page that pops up"): the column's controls are the crop's, and the crop is over the picture, until
/// Done or Cancel (`AppRouter.show`, `CropScreen(inline:)`). The crop page's own model, gestures and
/// controls; only where they stand differs.
struct InlineCrop: Equatable {
    let frameID: LibraryFrame.ID
    let target: CropTarget
    /// Counts the header's Crop pressed while the crop is open: each finishes it as Done does, as a
    /// tool left in Capture One or Photos keeps its crop.
    var finishes = 0
}

/// Where the inline crop's two parts stand in the develop page, which it covers whole: the controls in
/// the column under its header, the crop where the picture is.
struct CropPlacement: Equatable {
    /// The column, at the window's left.
    var columnWidth: CGFloat = 0
    /// The column's header, which stays: the controls start under it.
    var columnTop: CGFloat = 0
    /// The picture side's bar, which stays: the crop starts under it.
    var pictureTop: CGFloat = 0
}

// MARK: - the column's width and the filmstrip's height

/// The column's width and the filmstrip's height as the person dragged them, kept across launches.
/// Each is stored as dragged and fitted to the window where it is used, so a window made smaller and
/// larger again gives the width back. Written when a drag ends, not at every step of it.
@MainActor @Observable
final class PaneDividers {
    static let shared = PaneDividers()

    static let columnKey = "pad.columnWidth"
    static let filmstripKey = "pad.filmstripHeight"
    /// The narrowest column is today's, the host's width (`WindowLayout.columnWidth`).
    static let minColumn = WindowLayout.columnWidth
    /// The lowest filmstrip is today's (`BrowserFilmstrip.height`).
    static let minFilmstrip = BrowserFilmstrip.height
    /// The tallest filmstrip: tiles about three times today's, and never more than this share of the
    /// picture side, so the picture stays the page.
    static let maxFilmstrip: CGFloat = 240
    static let maxFilmstripShare: CGFloat = 0.4

    var columnWidth: CGFloat
    var filmstripHeight: CGFloat
    @ObservationIgnored private let defaults: UserDefaults

    /// `defaults`: the app's own; a check hands in a suite of its own.
    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let column = defaults.double(forKey: Self.columnKey), strip = defaults.double(forKey: Self.filmstripKey)
        columnWidth = max(column > 0 ? CGFloat(column) : Self.minColumn, Self.minColumn)
        filmstripHeight = max(strip > 0 ? CGFloat(strip) : Self.minFilmstrip, Self.minFilmstrip)
    }

    /// The widths a column may take in a page `width` wide: from today's up to as wide as the picture
    /// side beside it — the picture is never the narrower of the two.
    static func columnRange(in width: CGFloat) -> ClosedRange<CGFloat> {
        minColumn...max(minColumn, ((width - 1) / 2).rounded(.down))
    }

    /// The column's width in a page `width` wide.
    func column(in width: CGFloat) -> CGFloat { columnWidth.clamped(to: Self.columnRange(in: width)) }

    /// The heights a filmstrip may take under a picture side `height` tall (its bar included).
    static func filmstripRange(in height: CGFloat) -> ClosedRange<CGFloat> {
        minFilmstrip...max(minFilmstrip, min(maxFilmstrip, (height * maxFilmstripShare).rounded(.down)))
    }

    /// The filmstrip's height under a picture side `height` tall.
    func filmstrip(in height: CGFloat) -> CGFloat { filmstripHeight.clamped(to: Self.filmstripRange(in: height)) }

    /// A drag ended: what it left is kept.
    func save() {
        defaults.set(Double(columnWidth), forKey: Self.columnKey)
        defaults.set(Double(filmstripHeight), forKey: Self.filmstripKey)
    }
}

/// The grip on a dividing line: 10 pt across it, drawn as nothing until the pointer is over it (then a
/// line, and on the Mac the resize cursor) or it is dragged. `grows`: +1 where a drag right or down makes
/// the value larger, −1 where left or up does. VoiceOver adjusts it in steps.
struct DividerGrip: View {
    enum Way { case sideways, upAndDown }
    let way: Way
    let value: CGFloat
    let range: ClosedRange<CGFloat>
    let grows: CGFloat
    let label: String
    let set: (CGFloat) -> Void
    let ended: () -> Void

    @State private var base: CGFloat?
    @State private var hot = false
    @Environment(\.interfaceFactor) private var factor

    static let reach: CGFloat = 10

    var body: some View {
        let sideways = way == .sideways
        Color.clear
            .contentShape(Rectangle())
            .overlay {
                if hot || base != nil {
                    Rectangle().fill(Theme.dim.opacity(0.8))
                        .frame(width: sideways ? 3 : nil, height: sideways ? nil : 3)
                        .allowsHitTesting(false)
                }
            }
            // In the window's space, the travel in the page's points: the grip moves with the line it drags.
            .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .global)
                .onChanged { v in
                    let start = base ?? value
                    if base == nil { base = start }
                    let travel = (sideways ? v.translation.width : v.translation.height) / max(factor, 0.01)
                    set((start + grows * travel).rounded().clamped(to: range))
                    MacCursor.resize(sideways: sideways)
                }
                .onEnded { _ in
                    base = nil
                    if !hot { MacCursor.arrow() }
                    ended()
                })
            .onContinuousHover { phase in
                switch phase {
                case .active: hot = true; MacCursor.resize(sideways: sideways)
                case .ended: hot = false; if base == nil { MacCursor.arrow() }
                }
            }
            .accessibilityElement()
            .accessibilityLabel(label)
            .accessibilityValue(String(Int(value)))
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: set((value + 24).clamped(to: range))
                case .decrement: set((value - 24).clamped(to: range))
                @unknown default: return
                }
                ended()
            }
    }
}

/// The Mac's modifier keys as they are now, held or not, outside any event. For a SwiftUI drag, whose value carries no
/// modifiers (the crop's ⌘-drag line, 2026-10-25).
@MainActor
enum MacKeys {
    static var command: Bool { NSEvent.modifierFlags.contains(.command) }

    /// Whether the event being handled is Esc (keyCode 53) going down or up: a field closed on Esc
    /// tells nobody why, and Esc must put its text back rather than take it (`SliderField`, 2026-11-11).
    static var handlingEscape: Bool {
        guard let event = NSApp.currentEvent, event.type == .keyDown || event.type == .keyUp else { return false }
        return event.keyCode == 53
    }
}

/// AppKit's cursors over the app's own grips and pictures, set again at every move of the pointer (`onContinuousHover`):
/// SwiftUI has no cursor of its own before macOS 15.
@MainActor
enum MacCursor {
    static func resize(sideways: Bool) { (sideways ? NSCursor.resizeLeftRight : NSCursor.resizeUpDown).set() }
    static func arrow() { NSCursor.arrow.set() }
    /// Over the Mac's colour wheel's disc (`MacColourWheel.swift`, 2026-10-24).
    static func crosshair() { NSCursor.crosshair.set() }
    /// Over the picture while a neutral-grey eyedropper is out (`NeutralPick`, 2026-11-11). AppKit has no
    /// eyedropper cursor of its own, so one is made once from the "eyedropper" symbol, black on a white rim
    /// so it reads on any picture, its hot spot at the tip (bottom left).
    static func eyedropper() { (eyedropperCursor ?? .crosshair).set() }

    /// Over the picture while a brush is lit (MASKS-SPEC §6.2: the brush's circle is the cursor, "no arrow"): a
    /// transparent cursor, set as the others are — never `NSCursor.hide`, whose count outlives a view.
    static func hidden() { blankCursor.set() }

    private static let blankCursor = NSCursor(image: NSImage(size: NSSize(width: 16, height: 16), flipped: true) { _ in true },
                                              hotSpot: NSPoint(x: 8, y: 8))

    private static let eyedropperCursor: NSCursor? = {
        let side: CGFloat = 22
        let config = NSImage.SymbolConfiguration(pointSize: 16, weight: .semibold)
        func symbol(_ colour: NSColor) -> NSImage? {
            NSImage(systemSymbolName: "eyedropper", accessibilityDescription: nil)?
                .withSymbolConfiguration(config.applying(NSImage.SymbolConfiguration(paletteColors: [colour])))
        }
        guard let white = symbol(.white), let black = symbol(.black) else { return nil }
        // Drawn at the resolution of the screen the pointer is on; y runs down.
        let image = NSImage(size: NSSize(width: side, height: side), flipped: true) { _ in
            let s = black.size, origin = CGPoint(x: 2, y: side - s.height - 2)
            func draw(_ symbol: NSImage, _ dx: CGFloat, _ dy: CGFloat) {
                symbol.draw(in: CGRect(x: origin.x + dx, y: origin.y + dy, width: s.width, height: s.height), from: .zero,
                            operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            }
            // The rim: the symbol in white, a pixel out in every direction; then the symbol in black.
            for dx: CGFloat in [-1.5, 0, 1.5] { for dy: CGFloat in [-1.5, 0, 1.5] where dx != 0 || dy != 0 { draw(white, dx, dy) } }
            draw(black, 0, 0)
            return true
        }
        // The hot spot counts from the image's top left: the symbol's tip, its bottom-left corner.
        return NSCursor(image: image, hotSpot: NSPoint(x: 3, y: side - 3))
    }()
}
