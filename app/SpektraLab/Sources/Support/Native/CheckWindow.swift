//  CheckWindow.swift — what a debug build's checks ask of the running app's windows: which are up, laid out now, a view's
//  picture, its place, a walk of its tree, the menu bar. AppKit's own word for each.
//
//  Places are in the window's content, y down from its top left (`MacPointer`, SwiftUI's `.global`), the points
//  `MacHIDPost` takes. Not in a release build but for the scroll views' part.

import AppKit
import SwiftUI

#if DEBUG

@MainActor
enum CheckWindow {
    /// The app's one main window (`MacPointer.mainWindow`), else its largest one up.
    static var main: NSWindow? {
        MacPointer.mainWindow ?? NSApp.windows.filter { $0.isVisible && !($0 is NSPanel) }
            .max { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height }
    }
    /// The main window's content.
    static var content: NSView? { main?.contentView }
    /// Every window up: the main one, a sheet, a popover.
    static var shown: [NSWindow] { NSApp.windows.filter { $0.isVisible && $0.frame.width > 0 } }
    /// What is in front of the main window's pages: its sheet's content, else its own.
    static var front: NSView? { main?.attachedSheet?.contentView ?? content }

    /// What stands over the main window's pages, the lowest first: "cover" for each page over the window
    /// (`WindowCovers`), then "sheet" for each sheet AppKit has on it. Of the screen, never of the model's word.
    static func covers() -> [String] {
        var out = WindowCovers.shared.stack.map { _ in "cover" }
        var sheet = main?.attachedSheet
        while let s = sheet { out.append("sheet"); sheet = s.attachedSheet }
        return out
    }
    /// Takes down whatever stands over the main window's pages: its covers, and every sheet, the top one first.
    static func takeDown() {
        for cover in WindowCovers.shared.stack { WindowCovers.shared.hide(cover.id) }
        while let parent = main, let sheet = parent.attachedSheet {
            var holder = parent, top = sheet
            while let next = top.attachedSheet { holder = top; top = next }
            holder.endSheet(top)
            if holder.attachedSheet === top { return }        // AppKit has not let it go yet
        }
    }

    /// Every window laid out and drawn now. One behind others or on another Space is not drawn by the display link, and
    /// what a page changes in its own `onChange` would never happen there.
    static func layout() {
        for w in shown {
            w.contentView?.needsLayout = true
            w.contentView?.layoutSubtreeIfNeeded()
            w.displayIfNeeded()
        }
        CATransaction.flush()
    }

    /// `view` as it stands, drawn into a bitmap by AppKit; nil where it has no room. A Metal layer's picture is the
    /// window server's and is not in it.
    static func picture(_ view: NSView) -> CGImage? {
        view.layoutSubtreeIfNeeded()
        guard view.bounds.width > 0, view.bounds.height > 0,
              let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
        view.cacheDisplay(in: view.bounds, to: bitmap)
        return bitmap.cgImage
    }

    /// What is in front of the main window's pages (its sheet, else the window), as the window server has it, Metal and
    /// all (`MacWindowCapture.picture(of:)`), cut to its content: `front`'s own room, in pixels.
    static func page() -> CGImage? {
        guard let window = main?.attachedSheet ?? main, let content = window.contentView, window.frame.width > 0,
              let image = MacWindowCapture.picture(of: window) else { return nil }
        let k = CGFloat(image.width) / window.frame.width
        // What AppKit drew of the content alone (a window on no display) is the content already.
        guard abs(CGFloat(image.height) - window.frame.height * k) < 2 else { return image }
        let at = content.convert(content.bounds, to: nil)
        return image.cropping(to: CGRect(x: at.minX * k, y: (window.frame.height - at.maxY) * k, width: at.width * k, height: at.height * k).integral)
    }

    /// The same as a PNG at `url`; whether it was written.
    @discardableResult
    static func capture(to url: URL) -> Bool {
        guard let png = page().flatMap({ FrameImage(cgImage: $0).pngData() }) else { return false }
        return (try? png.write(to: url)) != nil
    }

    /// `view` and every view under it, a parent before its children.
    static func tree(_ view: NSView?) -> [NSView] {
        guard let view else { return [] }
        return [view] + view.subviews.flatMap { tree($0) }
    }
    /// The views of a class in every window up.
    static func all<V: NSView>(_: V.Type) -> [V] { shown.flatMap { tree($0.contentView) }.compactMap { $0 as? V } }

    /// Where `view` is drawn in its window's content.
    static func frame(_ view: NSView) -> CGRect {
        guard let content = view.window?.contentView else { return .null }
        return place(view.convert(view.bounds, to: nil), in: content)
    }
    private static func place(_ r: CGRect, in content: NSView) -> CGRect {
        let q = content.convert(r, from: nil)
        return content.isFlipped ? q : CGRect(x: q.minX, y: content.bounds.height - q.maxY, width: q.width, height: q.height)
    }

    /// The first responder, by class, for a report.
    static var firstResponder: String { main?.firstResponder.map { String(describing: type(of: $0)) } ?? "none" }

    // MARK: the menu bar

    /// The menu bar's menu titled `title`, its items as they stand now (SwiftUI fills a menu as it is asked to update).
    static func menu(_ title: String) -> NSMenu? {
        let menu = NSApp.mainMenu?.items.first { $0.title == title || $0.submenu?.title == title }?.submenu
        fill(menu)
        return menu
    }
    /// What AppKit does to a menu just before it shows it.
    static func fill(_ menu: NSMenu?) {
        guard let menu else { return }
        menu.delegate?.menuNeedsUpdate?(menu)
        menu.update()
    }
    /// Presses the item at `i`, as a hand's click on it does.
    static func press(_ i: Int, of menu: NSMenu) { menu.performActionForItem(at: i) }

    // MARK: menus on the page

    private final class Opened { var menu: NSMenu?; var done = false }

    /// Asks for a menu (`ask`: a click, a press), does `open` while it is on the screen, and closes it. False where none
    /// opened. `ask` runs from the run loop and not from the main queue: a menu holds the thread while it is open, and a
    /// queue whose own block is held runs nothing more — `open` would never be reached. One opened from the queue all the
    /// same is closed after `most` seconds.
    static func whileMenu(most: Double = 15, _ ask: @escaping @MainActor () -> Void,
                          _ open: @escaping @MainActor (NSMenu) async -> Void) async -> Bool {
        let opened = Opened()
        let watch = NotificationCenter.default.addObserver(forName: NSMenu.didBeginTrackingNotification, object: nil, queue: nil) { note in
            let menu = note.object as? NSMenu
            MainActor.assumeIsolated {
                guard opened.menu == nil, let menu else { return }
                opened.menu = menu
                let last = Timer(timeInterval: most, repeats: false) { _ in
                    MainActor.assumeIsolated { menu.cancelTracking(); opened.done = true }
                }
                RunLoop.main.add(last, forMode: .common)
                Task { @MainActor in
                    if !opened.done { await open(menu) }
                    last.invalidate()
                    menu.cancelTracking()
                    opened.done = true
                }
            }
        }
        defer { NotificationCenter.default.removeObserver(watch) }
        RunLoop.main.perform(inModes: [.common]) { MainActor.assumeIsolated { ask() } }
        let end = Date().addingTimeInterval(3)
        while opened.menu == nil, Date() < end { try? await Task.sleep(for: .milliseconds(20)) }
        while opened.menu != nil, !opened.done { try? await Task.sleep(for: .milliseconds(50)) }
        return opened.menu != nil
    }

    /// The menu of a secondary click at `p` of the main window's content: the click itself, given to the window.
    static func whileContextMenu(at p: CGPoint, _ open: @escaping @MainActor (NSMenu) async -> Void) async -> Bool {
        guard let window = main, let content = window.contentView else { return false }
        let at = content.convert(content.isFlipped ? p : CGPoint(x: p.x, y: content.bounds.height - p.y), to: nil)
        guard let click = NSEvent.mouseEvent(with: .rightMouseDown, location: at, modifierFlags: [],
                                             timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                                             context: nil, eventNumber: 0, clickCount: 1, pressure: 1) else { return false }
        return await whileMenu({ window.sendEvent(click) }, open)
    }

    // MARK: a control by its accessibility identifier

    /// The page's control named `id` (`.accessibilityIdentifier`), as assistive software finds and presses it.
    static func element(_ id: String) -> (any NSAccessibilityProtocol)? {
        guard let content else { return nil }
        var left: [any NSAccessibilityProtocol] = [content], seen = 0
        while let e = left.popLast(), seen < 20_000 {
            seen += 1
            if e.accessibilityIdentifier() == id { return e }
            left += (e.accessibilityChildren() ?? []).compactMap { $0 as? any NSAccessibilityProtocol }
        }
        return nil
    }
    /// Where it is in the main window's content.
    static func frame(of element: any NSAccessibilityProtocol) -> CGRect {
        guard let window = main, let content = window.contentView else { return .null }
        return place(window.convertFromScreen(element.accessibilityFrame()), in: content)
    }
}

extension WindowPlace {
    /// A point of the view in the window's content.
    func global(_ p: CGPoint) -> CGPoint { CGPoint(x: frame.minX + p.x * factor, y: frame.minY + p.y * factor) }
}

extension BitmapCanvas {
    /// A drawn picture as the app passes one about: a check's fixture. `size` has room.
    static func frame(size: CGSize, scale: CGFloat = 1, opaque: Bool = false, _ draw: (CGContext) -> Void) -> FrameImage {
        FrameImage(cgImage: image(size: size, scale: scale, opaque: opaque, draw)!, scale: scale)
    }
}
#endif

/// A scroll view as the checks read and move it: SwiftUI's content, y down from its top. (`--stock-perf` runs in a release
/// build too.)
@MainActor
extension NSScrollView {
    /// The window on the content.
    var checkWindow: CGSize { contentView.bounds.size }
    /// The content's own size.
    var checkInside: CGSize { documentView?.frame.size ?? .zero }
    /// Where the window is on the content.
    var checkOffset: CGPoint { contentView.bounds.origin }
    func checkScroll(to p: CGPoint) {
        contentView.setBoundsOrigin(contentView.constrainBoundsRect(NSRect(origin: p, size: contentView.bounds.size)).origin)
        reflectScrolledClipView(contentView)
    }
}
