//  LightTableExportSheet.swift — Share on the light table: Poster or Contact Sheet, then the system's sheet.
//
//  The owner, 2026-10-17: "allow the user to choose different exports … we click into the sharing,
//  and we may choose this. Grey out options that's not selectable, particularly for the poster
//  version." The table's *Share* opens this sheet; its button draws the picture offscreen and hands
//  the **file** to the system's share menu (`NSSharingServicePicker`), with *Save* in it, so the file saved
//  keeps a PNG's transparency and its full size.
//
//      ┌ Share                                  ⓧ ┐   the app's sheet: `SheetHeader`, its plot colour
//      │ 8 films · A4 (· Landscape)               │
//      │ [   Poster   |   Contact Sheet    ]      │   the two pictures (`SegmentedSwitch`, as Save to)
//      │ ┌ Style    [With Light Table|Layout Only]│   one grouped box, the Export sheet's rows
//      │ │ Format                     [PNG | JPG] │
//      │ │ Size                         2,000 px  │
//      │ │ 1,000 ───────●──────────────── 5,000   │   1,000 to 5,000 by 100 (HIG: a slider with its value)
//      │ └ File 2,316 × 3,203  ·  7.4 MP          │   the file's real pixels, the shadow's margin included
//      │ what this picture is, and why a row is grey  │
//      │ (            Share Contact Sheet        ) │   the accent capsule; Stop while it draws
//      └──────────────────────────────────────────┘
//
//  - **Poster**: Style, Format and Size are shown with the poster's fixed values (the table with its
//    rim, JPG, 1,568 × 2,400) and greyed, as the Export sheet greys what cannot be chosen.
//  - **With Light Table**: JPG greyed (no transparency in a JPG), the note says so.
//  - **Layout Only**: everything open.
//  - The last choice is remembered (`@AppStorage`, the device's own defaults: a convenience, not a
//    setting). While it draws, the note becomes the status line with the share done, and the
//    button *Stop*; leaving the sheet stops it too.
//
//  Presented by the table's page with SwiftUI's `.sheet` (`LightTablePane`), at `size`: a sheet on the Mac is as
//  large as its content.

import SwiftUI
import AppKit
import UniformTypeIdentifiers

extension LightTableExportKind {
    var title: String { self == .poster ? L("Poster") : L("Contact Sheet") }
}

extension LightTableExportStyle {
    var title: String { self == .withTable ? L("With Light Table") : L("Layout Only") }
}

struct LightTableExportSheet: View {
    let table: LightTableController
    /// Closes the sheet.
    let close: () -> Void

    enum Keys {
        static let kind = "lighttable.export.kind"
        static let style = "lighttable.export.style"
        static let format = "lighttable.export.format"
        static let shortEdge = "lighttable.export.shortEdge"
    }

    @AppStorage(Keys.kind) private var kind = LightTableExportKind.poster
    @AppStorage(Keys.style) private var style = LightTableExportStyle.withTable
    @AppStorage(Keys.format) private var format = LightTableExportFormat.jpg
    @AppStorage(Keys.shortEdge) private var shortEdge = LightTableExportPlan.defaultShortEdge
    /// 0…1 while the picture is drawn; nil otherwise.
    @State private var progress: Double?
    @State private var cancel: LightTableExportCancel?
    @State private var problem: String?

    /// The system's share menu, from over the button.
    @State private var sharer = LightTableSharer()

    static let size = CGSize(width: 560, height: 470)

    private var choice: LightTableExportChoice {
        LightTableExportChoice(kind: kind, style: style, format: format, shortEdge: LightTableExportPlan.clampShortEdge(shortEdge))
    }

    private var poster: Bool { kind == .poster }

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(title: L("Share"), subtitle: subtitle) {
                cancel?.cancel()
                close()
            }
            // Should the rows be taller than the sheet (a longer language) they scroll, and the button stays at the foot.
            ScrollView {
                VStack(spacing: 0) {
                    SegmentedSwitch(options: LightTableExportKind.allCases, selection: $kind, title: \.title, height: 32, track: Theme.card)
                        .padding(.horizontal, Theme.Metric.margin)
                        .padding(.top, 8)
                        .allowsHitTesting(progress == nil)
                        .accessibilityIdentifier("lighttable.export.kind")
                    GroupBox(radius: 14) {
                        styleRow
                        RowSeparator(leading: 14)
                        formatRow
                        RowSeparator(leading: 14)
                        sizeRow
                    }
                    .padding(.horizontal, Theme.Metric.margin)
                    .padding(.top, 16)
                    Group {
                        if let progress {
                            VStack(alignment: .leading, spacing: 10) {
                                StatusLine(text: L("Drawing \(dimensions)") + Fmt.dot + "\(Int((progress * 100).rounded()))%")
                                GeometryReader { geo in
                                    ZStack(alignment: .leading) {
                                        Capsule().fill(Theme.card)
                                        Capsule().fill(Theme.accent).frame(width: max(4, geo.size.width * progress))
                                    }
                                }
                                .frame(height: 4)
                                .accessibilityHidden(true)
                            }
                        } else {
                            Note(problem ?? note, color: problem == nil ? Theme.dim : Theme.danger)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 12)
                }
                .padding(.bottom, 12)
            }
            .scrollBounceBehavior(.basedOnSize)
            Group {
                if progress != nil {
                    CapsuleButton(title: L("Stop"), primary: false, height: 48) { cancel?.cancel() }
                } else {
                    CapsuleButton(title: poster ? L("Share Poster") : L("Share Contact Sheet"), height: 48) { start() }
                        .accessibilityIdentifier("lighttable.export.share")
                }
            }
            .glassControls()
            .padding(.horizontal, Theme.Metric.margin)
            .background(ShareAnchor(sharer: sharer))
            .padding(.bottom, SheetLayout.buttonBottom)
        }
        .frame(width: Self.size.width, height: Self.size.height, alignment: .top)
        .background(Theme.sheet.ignoresSafeArea())
        .background {
            Button(L("Cancel")) { cancel?.cancel(); close() }.keyboardShortcut(.cancelAction).opacity(0).accessibilityHidden(true)
        }
        .foregroundStyle(Theme.text)
        .appColorScheme()
        .onDisappear { cancel?.cancel() }
    }

    // MARK: the rows

    private var styleRow: some View {
        row(L("Style"), enabled: !poster && progress == nil) {
            SegmentedSwitch(options: LightTableExportStyle.allCases, selection: poster ? .constant(.withTable) : $style,
                            title: \.title, segmentWidth: 118)
        }
    }

    private var formatRow: some View {
        // With Light Table is PNG only: JPG is shown, greyed, and cannot be chosen.
        let selection: Binding<LightTableExportFormat> = poster ? .constant(.jpg) : (style == .withTable ? .constant(.png) : $format)
        return row(L("Format"), enabled: !poster && progress == nil) {
            SegmentedSwitch(options: LightTableExportFormat.allCases, selection: selection, title: \.title, segmentWidth: 58,
                            disabled: !poster && style == .withTable ? [.jpg] : [])
        }
    }

    private var sizeRow: some View {
        let range = Double(LightTableExportPlan.shortEdges.lowerBound)...Double(LightTableExportPlan.shortEdges.upperBound)
        let value = Binding<Double>(
            get: { Double(poster ? posterShort : choice.shortEdge) },
            set: { shortEdge = LightTableExportPlan.clampShortEdge(Int($0.rounded())) })
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(L("Size")).font(Theme.Font.ui(14, .semibold))
                Spacer(minLength: 8)
                Text(poster ? dimensions : "\(Fmt.thousands(choice.shortEdge)) px")
                    .font(Theme.Font.ui(14, .medium)).monospacedDigit()
                    .foregroundStyle(Theme.secondaryText)
            }
            .frame(height: 30)
            Slider(value: value, in: range, step: Double(LightTableExportPlan.shortEdgeStep)) {
                Text(L("Size"))
            } minimumValueLabel: {
                Text(Fmt.thousands(LightTableExportPlan.shortEdges.lowerBound)).font(Theme.Font.ui(11.5, .medium)).foregroundStyle(Theme.dim)
            } maximumValueLabel: {
                Text(Fmt.thousands(LightTableExportPlan.shortEdges.upperBound)).font(Theme.Font.ui(11.5, .medium)).foregroundStyle(Theme.dim)
            }
            .tint(Theme.accent)
            .accessibilityValue(poster ? dimensions : L("\(Fmt.thousands(choice.shortEdge)) pixels"))
            Text(fileLine).font(Theme.Font.ui(11.5, .medium)).foregroundStyle(Theme.dim).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 14)
        .padding(.top, 8)
        .padding(.bottom, 12)
        .rowEnabled(!poster && progress == nil)
    }

    private func row<C: View>(_ label: String, enabled: Bool, @ViewBuilder control: () -> C) -> some View {
        HStack(spacing: 8) {
            Text(label).font(Theme.Font.ui(14, .semibold)).lineLimit(1)
            Spacer(minLength: 8)
            control()
        }
        .padding(.horizontal, 14)
        .frame(height: 46)
        .rowEnabled(enabled)
    }

    // MARK: words

    /// "8 films  ·  A4", "8 films  ·  A5  ·  Landscape".
    private var subtitle: String { LightTablePane.films(table.model.pile.count) + Fmt.dot + LightTablePane.tableName(table.model) }

    private var pixels: (width: Int, height: Int) { LightTableExport.pixels(choice, half: table.model.half) }

    private var posterShort: Int { let p = LightTableExportPlan.posterPixels(half: table.model.half); return min(p.width, p.height) }

    /// "1,568 × 2,400".
    private var dimensions: String { "\(Fmt.thousands(pixels.width)) × \(Fmt.thousands(pixels.height))" }

    /// "File 2,316 × 3,203  ·  7.4 MP", "JPG  ·  1,568 × 2,400".
    private var fileLine: String {
        let mp = Fmt.megapixels(Double(pixels.width) * Double(pixels.height) / 1e6)
        return L("File \(dimensions)") + Fmt.dot + mp
    }

    /// What the picture is, and why a row is grey.
    private var note: String {
        switch (kind, style) {
        case (.poster, _):
            L("A picture to share: the table on a white desk, with the SpektraLab mark and a code to the app. Its style, format and size are fixed.")
        case (.contactSheet, .withTable):
            L("The table with its rim and its light, on a clear ground under a soft shadow. PNG only: a JPG cannot keep the clear ground. Size is the table's short edge; the shadow adds a margin.")
        case (.contactSheet, .layoutOnly):
            L("The \(table.model.paper.name) sheet alone, flat, with its scale and every film at its size. Size is the sheet's short edge; it prints at \(table.model.paper.name).")
        }
    }

    // MARK: drawing

    private func start() {
        guard progress == nil else { return }
        problem = nil
        let c = LightTableExportCancel()
        cancel = c
        progress = 0
        let choice = self.choice
        Task { @MainActor in
            do {
                let made = try await LightTableExport.run(choice, table: table, cancel: c) { p in
                    if progress != nil { progress = p }
                }
                progress = nil
                cancel = nil
                sharer.share(made.url) { used in
                    // One that was used is left to the temporary folder: a copy on the pasteboard, a message being
                    // sent, still read it.
                    if used { close() } else { try? FileManager.default.removeItem(at: made.url.deletingLastPathComponent()) }
                }
            } catch {
                progress = nil
                cancel = nil
                switch error as? LightTableExportFailure {
                case .cancelled: break
                case .memory: problem = L("There is not enough memory for this size just now. Try a smaller one.")
                default: problem = L("The picture could not be made.")
                }
            }
        }
    }
}

// MARK: - handing the file over

/// The system's share menu for one file, with *Save* in it.
@MainActor
final class LightTableSharer: NSObject, NSSharingServicePickerDelegate, NSSharingServiceDelegate {
    /// What the menu opens over.
    fileprivate weak var anchor: NSView?
    private var picker: NSSharingServicePicker?
    /// The menu's own *Save*, which says itself when it is done.
    private var saver: NSSharingService?
    private var file: URL?
    private var done: ((Bool) -> Void)?

    /// `done(true)` once the file was shared or saved, `done(false)` when it was not.
    func share(_ url: URL, _ done: @escaping (Bool) -> Void) {
        guard let anchor, anchor.window != nil else { done(false); return }
        file = url
        self.done = done
        let p = NSSharingServicePicker(items: [url])
        p.delegate = self
        picker = p
        p.show(relativeTo: anchor.bounds, of: anchor, preferredEdge: .maxY)
    }

    private func finish(_ used: Bool) {
        let done = self.done
        self.done = nil
        picker = nil
        saver = nil
        file = nil
        done?(used)
    }

    /// A copy where the person says.
    private func save() {
        guard let file, let window = anchor?.window else { finish(false); return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = file.lastPathComponent
        if let type = UTType(filenameExtension: file.pathExtension) { panel.allowedContentTypes = [type] }
        panel.canCreateDirectories = true
        panel.beginSheetModal(for: window) { [weak self] answer in
            MainActor.assumeIsolated {
                guard let self else { return }
                guard answer == .OK, let to = panel.url else { self.finish(false); return }
                do {
                    try? FileManager.default.removeItem(at: to)         // the panel has asked before replacing it
                    try FileManager.default.copyItem(at: file, to: to)
                    self.finish(true)
                } catch {
                    NSAlert(error: error).beginSheetModal(for: window) { _ in }
                    self.finish(false)
                }
            }
        }
    }

    // MARK: the menu's own calls

    func sharingServicePicker(_ sharingServicePicker: NSSharingServicePicker, sharingServicesForItems items: [Any],
                              proposedSharingServices proposedServices: [NSSharingService]) -> [NSSharingService] {
        let image = NSImage(systemSymbolName: "square.and.arrow.down", accessibilityDescription: nil) ?? NSImage()
        let save = NSSharingService(title: L("Save"), image: image, alternateImage: nil) { [weak self] in
            MainActor.assumeIsolated { self?.save() }
        }
        saver = save
        return [save] + proposedServices
    }

    func sharingServicePicker(_ sharingServicePicker: NSSharingServicePicker,
                              delegateFor sharingService: NSSharingService) -> NSSharingServiceDelegate? {
        sharingService === saver ? nil : self
    }

    func sharingServicePicker(_ sharingServicePicker: NSSharingServicePicker, didChoose service: NSSharingService?) {
        if service == nil { finish(false) }         // put away with nothing chosen
    }

    func sharingService(_ sharingService: NSSharingService, didShareItems items: [Any]) { finish(true) }

    func sharingService(_ sharingService: NSSharingService, didFailToShareItems items: [Any], error: Error) { finish(false) }
}

/// The view the share menu opens over: the button's place.
private struct ShareAnchor: NSViewRepresentable {
    let sharer: LightTableSharer
    func makeNSView(context: Context) -> NSView {
        let v = NSView()
        sharer.anchor = v
        return v
    }
    func updateNSView(_ view: NSView, context: Context) { sharer.anchor = view }
}
