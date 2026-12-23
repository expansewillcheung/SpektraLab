//  MacWindow.swift — the Mac window's least size (the owner, 2026-10-23): no upright or narrow layout on
//  the Mac **at all**. The window cannot be made narrower than the column needs, and `WindowLayout`
//  answers `.column` for any Mac window (WindowLayoutRule.swift), so a tall window is the column too.
//
//  And what SwiftUI has no word for of the one window: it is made `MacPointer.mainWindow`, its title is hidden, and
//  the room its close, minimise and zoom buttons take is told to `WindowShape`.

import AppKit

@MainActor
enum MacWindow {
    /// In the develop page's own points (`InterfaceScale.padPoints`). The picture side keeps room for the bar's way
    /// back, the frame count and its ten controls beside the 393 pt column; the Library its 260 pt sidebar and a grid
    /// five pictures wide.
    static let minimumSize = CGSize(width: 1100, height: 700)

    /// The least size of the window's content, in its own points: `minimumSize` at the interface scale kept, never
    /// under the first develop page's (0.77 of a point), and never past nine tenths of the display, where a window must
    /// still fit.
    static var leastContent: CGSize {
        let f = max(0.77, InterfaceScale.current(.padPoints))
        let room = (MacPointer.mainWindow?.screen ?? NSScreen.main)?.visibleFrame.size ?? CGSize(width: 1440, height: 900)
        return CGSize(width: min(minimumSize.width * f, room.width * 0.9), height: min(minimumSize.height * f, room.height * 0.9))
    }

    private static weak var shape: WindowShape?
    private static var watching: [NSObjectProtocol] = []

    /// `window` is the one the root page is in now (nil: it has left one).
    static func adopt(_ window: NSWindow?, shape: WindowShape) {
        guard let window else { return }
        self.shape = shape
        guard window !== MacPointer.mainWindow else { return }
        MacPointer.mainWindow = window
        // The owner, 2026-10-24: no "SpektraLab" at the top of the window, in either mode. The window keeps its name for
        // the Window menu and Mission Control.
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.titlebarSeparatorStyle = .none
        watching.forEach(NotificationCenter.default.removeObserver)
        func on(_ name: Notification.Name, _ run: @escaping @MainActor () -> Void) {
            watching.append(NotificationCenter.default.addObserver(forName: name, object: window, queue: .main) { _ in
                MainActor.assumeIsolated { run() }
            })
        }
        on(NSWindow.didResizeNotification) { measureControls() }
        on(NSWindow.willEnterFullScreenNotification) { shape.followControls(leading: 0, top: 0) }
        on(NSWindow.didEnterFullScreenNotification) { measureControls() }
        on(NSWindow.didExitFullScreenNotification) { measureControls() }
        // SwiftUI writes the least size of its own reckoning now and then: ours again before a hand's resize.
        on(NSWindow.willStartLiveResizeNotification) { applyMinimumSize() }
        on(NSWindow.didChangeScreenNotification) { applyMinimumSize() }
        // The window is being put together: a turn later its frame, its buttons and SwiftUI's own settings stand.
        DispatchQueue.main.async { applyMinimumSize(); measureControls() }
    }

    /// The window's least size, as it appears and as the interface scale changes (`RootView`). From 2026-10-24
    /// it grows with the develop page's scale (InterfaceScale.swift), so the page has the room it had. A window smaller
    /// than it is made as large.
    static func applyMinimumSize() {
        guard let window = MacPointer.mainWindow else { return }
        let least = leastContent
        window.contentMinSize = least
        guard !window.styleMask.contains(.fullScreen), let now = window.contentView?.frame.size,
              now.width < least.width - 0.5 || now.height < least.height - 0.5 else { return }
        resize(to: CGSize(width: max(now.width, least.width), height: max(now.height, least.height)))
    }

    /// The window's content made `size`, its top left corner where it was (a driver's too). Smaller than
    /// `leastContent` and the page is cut off, not made narrower.
    static func resize(to size: CGSize) {
        guard let window = MacPointer.mainWindow else { return }
        var frame = window.frameRect(forContentRect: CGRect(origin: .zero, size: size))
        frame.origin = CGPoint(x: window.frame.minX, y: window.frame.maxY - frame.height)
        window.setFrame(frame, display: true)
    }

    /// The room the close, minimise and zoom buttons take at the top leading corner; none in full screen, where they are
    /// away with the menu bar.
    private static func measureControls() {
        guard let shape, let window = MacPointer.mainWindow else { return }
        let buttons = [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton].compactMap { window.standardWindowButton($0) }
            .filter { !$0.isHidden && $0.window === window }
        guard !window.styleMask.contains(.fullScreen), !buttons.isEmpty, let content = window.contentView else {
            shape.followControls(leading: 0, top: 0)
            return
        }
        let inWindow = buttons.map { $0.convert($0.bounds, to: nil) }.reduce(CGRect.null) { $0.union($1) }
        let height = content.convert(content.bounds, to: nil).maxY
        let gap: CGFloat = 10
        shape.followControls(leading: (inWindow.maxX + gap).rounded(.up), top: (height - inWindow.minY + 4).rounded(.up))
    }
}
