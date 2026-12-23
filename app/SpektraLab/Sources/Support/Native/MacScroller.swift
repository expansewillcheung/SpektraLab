//  MacScroller.swift — the width a scroll view keeps for its bar.
//
//  With a mouse, or where System Settings says so, macOS shows scroll bars always and beside the content, which is that
//  much narrower. A grid that counts its columns from the room round the scroll view asks here for what is left.

import AppKit
import Observation

@MainActor @Observable
final class MacScroller {
    static let shared = MacScroller()
    private(set) var width = MacScroller.now

    private init() {
        // Kept for the app's life.
        _ = NotificationCenter.default.addObserver(forName: NSScroller.preferredScrollerStyleDidChangeNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { MacScroller.shared.width = MacScroller.now }
        }
    }

    private static var now: CGFloat {
        NSScroller.preferredScrollerStyle == .legacy ? NSScroller.scrollerWidth(for: .regular, scrollerStyle: .legacy) : 0
    }

    /// What a vertical scroll view `outer` wide leaves its content.
    func room(in outer: CGFloat) -> CGFloat { max(0, outer - width) }
}
