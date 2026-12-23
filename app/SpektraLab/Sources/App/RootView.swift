//  RootView.swift — the Library as home, and everything presented from it.

import SwiftUI
import AppKit

struct RootView: View {
    @Environment(AppServices.self) private var model
    @AppStorage(InterfaceScale.key) private var interfaceScale = InterfaceScale.standard.rawValue

    var body: some View {
        @Bindable var router = model.router
        stack(router)
        #if DEBUG
        // The window's windows (2026-10-20): every push and pop, for `log show … "[navtrace]"`.
        .onChange(of: router.path) { old, new in NSLog("[navtrace] path %@ -> %@", String(describing: old), String(describing: new)) }
        #endif
        // The window's pages run to its top edge, under the close, minimise and zoom buttons, which their bars clear
        // (`clearsWindowControls`). A cover is laid out below them (`windowCoverHost`).
        .ignoresSafeArea(.container, edges: .top)
        .modifier(SheetHost(level: 0, active: router.cover == nil))
        .windowCover(item: $router.cover) { cover in
            CoverContent(route: cover)
                .modifier(SheetHost(level: 0))
                .appEnvironment(model)
                .appColorScheme()
        }
        .windowCoverHost()
        .background(Theme.background.ignoresSafeArea())
        // the window itself: its title hidden, its least size, and the room its controls take, for the top bars to
        // clear (Sources/Mac/MacWindow.swift).
        .onWindow { MacWindow.adopt($0, shape: model.window) }
        // the appearance Settings chose, Dark or Light.
        .appColorScheme()
        .tint(Theme.accent)
        // Where SwiftUI takes the window's least size from.
        .frame(minWidth: MacWindow.leastContent.width, maxWidth: .infinity, minHeight: MacWindow.leastContent.height, maxHeight: .infinity)
        .followsWindow(model.window)                                      // window: the window's shape picks the layout (WindowLayout.swift)
        // `--tour <dir>`: walk every presentation in this real window (Tour.swift).
        .onAppear { Tour.startIfAsked(model: model) }
        .onChange(of: interfaceScale) { _, _ in MacWindow.applyMinimumSize() }   // no narrow window, at any scale (InterfaceScale.swift)
        #if DEBUG
        .onAppear { MacDriver.startIfAsked(model: model) }               // the Mac: `--mac-drive` (Sources/Mac)
        .onAppear { MacLibraryCheck.startIfAsked(model: model) }         // the Mac: `--library-check <dir>` (Sources/Mac/Library)
        .onAppear { MacLibraryEntryCheck.startIfAsked(model: model) }    // --library-entry-check: picker dispatch and metadata persistence
        .onAppear { MacImportCheck.startIfAsked(model: model) }          // the Mac: `--import-check <dir>` (Sources/Mac/Import)
        .onAppear { MacImportDropCheck.startIfAsked(model: model) }      // the Mac: `--drop-check <dir>` (Sources/Mac/Import)
        .onAppear { MacExportCheck.startIfAsked(model: model) }          // the Mac: `--export-check <dir>` (Sources/Mac/Export)
        .onAppear { MacExportHDRCheck.startIfAsked(model: model) }       // the Mac: `--export-hdr-check <dir>` (Enable HDR's files)
        .onAppear { MacWatermarkCheck.startIfAsked(model: model) }       // the Mac: `--watermark-export-check <dir>` (水印 in the files)
        .onAppear { MacWatermarkCanvasCheck.startIfAsked(model: model) } // the Mac: `--watermark-canvas-check <dir>` (水印 on the canvas)
        .onAppear { MacStockGridCheck.startIfAsked(model: model) }       // the Mac: `--stock-grid-check <dir>` (the Film and Paper grids)
        .onAppear { MacRenderCheck.startIfAsked(model: model) }          // the Mac: `--render-check <dir>` (Sources/Mac/Render)
        .onAppear { MacMemoryCheck.startIfAsked(model: model) }          // the Mac: `--memory-check <dir>` (Sources/Mac/Render)
        .onAppear { MacSettingsCheck.startIfAsked(model: model) }        // the Mac: `--settings-check <dir>` (Sources/Mac/Settings)
        .onAppear { MacLightTableCheck.startIfAsked(model: model) }      // the Mac: `--lighttable-check <dir>` (Sources/Mac/LightTable)
        .onAppear { MacHistoryCheck.startIfAsked(model: model) }         // the Mac: `--history-check <dir>` (Sources/Mac/History)
        .onAppear { MacHDRChoiceCheck.startIfAsked(model: model) }       // the Mac: `--hdr-choice-check <dir>` (Enable HDR remembered)
        .onAppear { MacEditRefreshCheck.startIfAsked(model: model) }     // the Mac: `--edit-refresh-check <dir>` (issue #123)
        .onAppear { MacEditPresetsCheck.startIfAsked(model: model) }     // the Mac: `--edit-presets-check <dir>` (2.5.0 §6)
        .onAppear { MacFilmOffCheck.startIfAsked(model: model) }         // the Mac: `--film-off-check <dir>` (2.5.0 §9)
        .onAppear { MacExportOverlapCheck.startIfAsked(model: model) }   // the Mac: `--export-overlap-check <dir>`
        .onAppear { MacExportPreviewCheck.startIfAsked(model: model) }   // the Mac: `--export-preview-check <dir>` (issue #148)
        .onAppear { MacPrintLayoutCheck.startIfAsked(model: model) }     // the Mac: `--print-layout-check <dir>` (Print Layout)
        .onAppear { MacBatchDevelopCheck.startIfAsked(model: model) }    // the Mac: `--batch-develop-check <dir>` (Develop with Defaults)
        .onAppear { MacRelinkCheck.startIfAsked(model: model) }          // the Mac: `--relink-check <dir>` (Locate Missing Originals)
        #endif
        // The film and paper browser's cost (`--stock-perf-check <dir>`), in Release as in Debug: a scratch home only.
        .onAppear { MacStockPerfCheck.startIfAsked(model: model) }
        #if SPK_LOG_UPLOAD
        .modifier(ShareLogAsk())                                          // the log: may it be shared? (a testers' build's)
        #endif
        .modifier(UpdateAnnounce())                                       // Check for Updates at launch (Settings › General)
        // The scheduler's scene stays `.active`: a Mac app renders on while another is in front or it is hidden.
    }
}

extension RootView {
    /// The window's pages. The root is the persistent window shell (the owner, 2026-10-27) —
    /// the bar, the browser and the mode's content, 图库 or 冲洗/编辑 — and only the
    /// full-window pages above the last develop (`MacShellPath`) are drawn over it, so a mode change is no push.
    ///
    /// Drawn here and not by a `NavigationStack`, whose Mac form brings a title bar, a toolbar and a back button of its
    /// own: the pages draw theirs. What is under a page stays mounted, and hears no pointer, key or wheel.
    @ViewBuilder func stack(_ router: AppRouter) -> some View {
        let stacked = MacShellPath.split(router.path).stacked
        ZStack {
            MainWindowLayout().modifier(UnderPage(covered: !stacked.isEmpty))
            ForEach(Array(stacked.enumerated()), id: \.element) { i, route in
                RouteContent(route: route)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Theme.background.ignoresSafeArea())
                    .contentShape(Rectangle())
                    .modifier(UnderPage(covered: i < stacked.count - 1))
                    .zIndex(Double(i + 1))
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.18), value: stacked)
    }
}

/// A page with another over it in the window.
private struct UnderPage: ViewModifier {
    let covered: Bool
    @Environment(\.coverLevel) private var level

    func body(content: Content) -> some View {
        content
            .allowsHitTesting(!covered)
            .accessibilityHidden(covered)
            .environment(\.coverLevel, covered ? -1 : level)
    }
}

/// The first time the app is opened, a moment after the Library is on the screen: may the log be
/// shared? Asked once; Settings › Diagnostics has the switch from then on. A build with the sending
/// compiled alone (`SPK_LOG_UPLOAD`): any other sends nothing, and asks nothing.
#if SPK_LOG_UPLOAD
private struct ShareLogAsk: ViewModifier {
    @Environment(AppServices.self) private var model
    /// The app asks, once, whether its log may be shared (`Diagnostics`).
    @State private var asks = false

    func body(content: Content) -> some View {
        content
            .task {
                try? await Task.sleep(for: .seconds(1))
                asks = model.diagnostics.shouldAsk
            }
            .alert(DiagnosticsPage.askTitle, isPresented: $asks) {
                Button(L("Share")) { model.diagnostics.answer(share: true) }
                Button(L("Don't Share"), role: .cancel) { model.diagnostics.answer(share: false) }
            } message: {
                Text(DiagnosticsPage.ask)
            }
    }
}
#endif
