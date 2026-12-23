//  SnapshotHarness.swift — page-layout PNGs in a controlled Mac window.
//  SpektraLab --snapshot <dir> [--only A1,B2] [--size 1440x900] [--scale 2]
//  The harness cannot prove the Metal canvas draws. Use MacWindowCapture for that.

import SwiftUI
import AppKit

/// One page in one state, and the drawing it is held against.
struct SnapshotPage: Identifiable {
    /// The flow map's id: "A1", "B2", "C3". A second state of a page takes a
    /// suffix: "A2-shutter".
    let id: String
    let title: String
    var scenario: DemoLibrary.Scenario = .home
    /// Drawn in a window this tall, whatever `--size` says: a page that
    /// scrolls, shown whole (the picker's papers are under twenty-four films).
    var tall: CGFloat? = nil
    let view: @MainActor (AppServices) -> AnyView

    init<V: View>(_ id: String, _ title: String, scenario: DemoLibrary.Scenario = .home,
                  @ViewBuilder view: @escaping @MainActor (AppServices) -> V) {
        self.id = id; self.title = title; self.scenario = scenario
        self.view = { AnyView(view($0)) }
    }
}

struct SnapshotRequest {
    var directory: URL
    var only: Set<String>?
    var size = CGSize(width: 1440, height: 900)
    var scale: CGFloat = 2
    /// `--insets top,left,bottom,right`: an explicit safe area for a layout check.
    var insets: EdgeInsets?
    /// `--switch-to zh-Hans`: each page is put up in the language of the launch, the language is
    /// then changed as Settings changes it, and the page is drawn as it stands a moment later —
    /// without being made again. Held against the same pages launched in that language
    /// (`tools/snapshot.sh --language`), it is the check that a change of language reaches every
    /// page at once.
    var switchTo: AppLanguage?

    init?(arguments: [String]) {
        guard let i = arguments.firstIndex(of: "--snapshot"), i + 1 < arguments.count else { return nil }
        directory = URL(fileURLWithPath: arguments[i + 1])
        func value(_ flag: String) -> String? {
            guard let j = arguments.firstIndex(of: flag), j + 1 < arguments.count else { return nil }
            return arguments[j + 1]
        }
        if let ids = value("--only") { only = Set(ids.split(separator: ",").map(String.init)) }
        if let s = value("--size") {
            let parts = s.lowercased().split(separator: "x").compactMap { Double($0) }
            if parts.count == 2 { size = CGSize(width: parts[0], height: parts[1]) }
        }
        if let s = value("--scale"), let v = Double(s) { scale = CGFloat(v) }
        if let s = value("--switch-to") { switchTo = AppLanguage(rawValue: s) }
        if let s = value("--insets") {
            let parts = s.split(separator: ",").compactMap { Double($0) }
            if parts.count == 4 { insets = EdgeInsets(top: parts[0], leading: parts[1], bottom: parts[2], trailing: parts[3]) }
        }
    }
}

@MainActor
enum SnapshotHarness {
    /// Every page the app has, in the flow map's order.
    static var pages: [SnapshotPage] {
        WorkspaceSnapshots.pages + LibrarySideSnapshots.pages + DarkroomSnapshots.pages + Layer2Snapshots.pages + FilmEdgeSnapshots.pages + PairEntrySnapshots.pages + PairSnapshots.pages
            + BlackAndWhiteSnapshots.pages
            + DesignGallerySnapshots.pages
            + StripProbeSnapshots.pages
            + LightTableSnapshots.pages
            + Review250Snapshots.pages
    }

    /// The drawings' own day: 30 September 2026, or 1 October once the card is in.
    static func clock(for scenario: DemoLibrary.Scenario) -> Date {
        scenario == .home || scenario == .empty ? DemoLibrary.date(2026, 9, 30, 12, 0) : DemoLibrary.date(2026, 10, 1, 18, 0)
    }

    static func run(_ request: SnapshotRequest) {
        // The run's language (`--language zh-Hans`): the harness runs before the app and its
        // `AppServices.launch`, which starts the language for it: without this it drew every page in English (seen 2026-11-25).
        Language.shared.start(arguments: CommandLine.arguments)
        try? FileManager.default.createDirectory(at: request.directory, withIntermediateDirectories: true)
        var index: [[String: String]] = []
        for page in pages where request.only?.contains(page.id) ?? true {
            var size = request.size
            if let tall = page.tall { size.height = max(size.height, tall) }
            let insets = request.insets ?? EdgeInsets()
            let model = AppServices(scenario: page.scenario, pinnedNow: clock(for: page.scenario), persists: false,
                                 isSnapshot: true, engineSpeed: 50)
            // The window's shape, so the page draws the Mac's column.
            #if DEBUG
            model.window.harnessSize = size
            #endif
            let root = page.view(model)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Theme.background.ignoresSafeArea())
                .safeAreaPadding(insets)
                .appEnvironment(model)
                .environment(\.displayScale, request.scale)
                .environment(\.dynamicTypeSize, CommandLine.arguments.contains("--large-text") ? .accessibility3 : .large)
                .preferredColorScheme(.dark)
                .transaction { $0.disablesAnimations = true }
            // A window of no frame far off every display: AppKit lays out and draws a page only in a window that is up.
            let window = NSWindow(contentRect: CGRect(origin: CGPoint(x: -20_000, y: -20_000), size: size),
                                  styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.appearance = NSAppearance(named: .darkAqua)
            window.backgroundColor = .black
            let host = NSHostingView(rootView: root)
            host.sizingOptions = []
            host.frame = CGRect(origin: .zero, size: size)
            window.contentView = host
            window.orderFrontRegardless()
            host.layoutSubtreeIfNeeded()
            // Let `.task` and `.onAppear` run, and layout settle.
            RunLoop.main.run(until: Date().addingTimeInterval(0.35))
            let launched = Language.shared.current
            if let to = request.switchTo {
                Language.shared.choose(to)
                RunLoop.main.run(until: Date().addingTimeInterval(0.35))
            }
            defer { Language.shared.choose(launched) }
            let url = request.directory.appendingPathComponent("\(page.id).png")
            do {
                guard let png = picture(host, scale: request.scale) else { throw CocoaError(.fileWriteUnknown) }
                try png.write(to: url)
                print("snapshot \(page.id)  \(page.title)  ->  \(url.lastPathComponent)")
            } catch {
                print("snapshot \(page.id) FAILED: \(error)")
            }
            index.append(["id": page.id, "title": page.title])
            window.contentView = nil
            window.close()
        }
        if let data = try? JSONSerialization.data(withJSONObject: index, options: [.prettyPrinted]) {
            try? data.write(to: request.directory.appendingPathComponent("index.json"))
        }
        print("snapshots: \(index.count) pages -> \(request.directory.path)")
    }

    /// `view` drawn at `scale` pixels a point, whatever the display's is, as sRGB.
    private static func picture(_ view: NSView, scale: CGFloat) -> Data? {
        let size = view.bounds.size
        guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int((size.width * scale).rounded()),
                                            pixelsHigh: Int((size.height * scale).rounded()), bitsPerSample: 8, samplesPerPixel: 4,
                                            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0,
                                            bitsPerPixel: 0)?.retagging(with: .sRGB) else { return nil }
        bitmap.size = size
        view.layoutSubtreeIfNeeded()
        view.cacheDisplay(in: view.bounds, to: bitmap)
        return bitmap.representation(using: .png, properties: [:])
    }
}
