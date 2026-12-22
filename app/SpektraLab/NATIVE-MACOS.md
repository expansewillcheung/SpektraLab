# The app as a native macOS app

Since December 2026 the app is a plain macOS target: SwiftUI for the interface, AppKit where SwiftUI has no API of its
own. It was a Mac Catalyst app before (UIKit on the Mac). No file imports UIKit, no class is reached through
`NSClassFromString`, and there is no `#if targetEnvironment(macCatalyst)`. The floor is macOS 14, the SDK Xcode 26 or 27.

## Rules

- **SwiftUI first.** An `NSViewRepresentable` only for what SwiftUI cannot do on macOS 14: the scroll wheel's events, a
  layer-backed Metal canvas, a cursor over a brush, a file panel.
- **AppKit is called directly**: `NSEvent.addLocalMonitorForEvents`, `NSOpenPanel`, `NSCursor`, `NSScreen`.
- **A point is a Mac point.** Catalyst drew a point at 0.77 of one. `MacMetric.scale` is 1, `InterfaceScale` carries what
  the pages are drawn at, and nothing multiplies or divides by 0.77 any more.
- **y runs down** in every number the app keeps. AppKit's runs up: a custom `NSView` overrides `isFlipped`.

## The pieces (`Sources/Support/Native`)

| UIKit | here |
|---|---|
| `UIImage` | `FrameImage`, `Image(frame:)` |
| `UIGraphicsImageRenderer` | `BitmapCanvas.image`, `CGContext.drawUpright` |
| `UIKeyModifierFlags` | `NSEvent.ModifierFlags` (`.option`, `.capsLock`) |
| `UIGestureRecognizer.State` | `PressState` |
| recognisers through `UIGestureRecognizerRepresentable` | `macClick`, `macClickAt`, `macPointClick`, `macMarquee`, `macPress`, `dragBesideScroll` |
| the hovering pointer, a point in a window | `MacPointer`, `WindowPlace` (`.windowPlace(_:)`), `.onWindow` |
| `fullScreenCover` | `windowCover`, drawn by the root's `windowCoverHost` |
| the scene's key window | `MacPointer.mainWindow` |
| the memory warning | `.spkMemoryWarning` (`MemoryRelease`) |
| `didEnterBackground` | none: a Mac app in the back still works. Save at `willResignActive` and `willTerminate` |

An `NSView` inside a page stands under SwiftUI's `scaleEffect` (`interfaceScaled`). Do not trust `convert(_:from:)`
there; ask `WindowPlace`.
