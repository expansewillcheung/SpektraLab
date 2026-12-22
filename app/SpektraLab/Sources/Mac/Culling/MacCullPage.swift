//  MacCullPage.swift — the culling page: the pictures of a collection, or the chosen ones, with what the analysis says
//  of each and the person's word over it. A cover over the library's page, as Export is.
//
//  The bar: what is being culled, Analyze (or its progress and Stop), Apply Labels, Done. The picture at the left with
//  its verdict, what is wrong with it, its faces close up (a blink is judged on a face, not on a frame) and the pictures
//  taken with it, the best first; at the right all of them, by verdict.
//
//  Keys: ← → ↑ ↓, P pick, X reject, U the person's word taken back; with Settings' "advance after rating" on, P and X
//  go on to the next picture as a rating does. Nothing here deletes: *Show in Library* leaves with the library filtered
//  to the rejects, where Remove is.

import SwiftUI

struct MacCullPage: View {
    let store: any MacLibraryData
    let request: MacCulling.Request
    let done: () -> Void

    enum Tab: Hashable, CaseIterable { case all, picks, review, rejects, similar }

    /// Every cell of the scope, and one per file: a verdict is a file's, a label is a variant's.
    @State private var rows: [MacImage]?
    @State private var pictures: [MacImage] = []
    @State private var tab = Tab.all
    @State private var focus: MacImage.ID?
    @State private var asksApply = false
    @State private var said: String?
    @Environment(AppServices.self) private var model

    private var culling: MacCulling { MacCulling.shared }

    var body: some View {
        let tally = counts()
        let shown = pictures.filter { belongs($0, tab) }
        let image = shown.first { $0.id == focus } ?? shown.first
        VStack(spacing: 0) {
            bar
            Rectangle().fill(Theme.wall).frame(height: 1)
            if rows == nil {
                ProgressView().tint(Theme.secondaryText).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                HStack(spacing: 0) {
                    viewer(image, shown)
                    Rectangle().fill(Theme.wall).frame(width: 1)
                    browser(shown, tally, current: image?.id).frame(width: MacMetric.pt(380))
                }
            }
        }
        .background(Theme.background.ignoresSafeArea())
        .background { keys(shown, image) }
        .macPageActions(confirm: done, cancel: done)
        .task { await open() }
        .alert(L("Apply colour labels?"), isPresented: $asksApply) {
            Button(L("Cancel"), role: .cancel) {}
            Button(L("Apply Labels")) { apply() }
        } message: {
            Text(L("Picks get a green label and rejects a red one. Pictures you have labelled yourself are left as they are. No file is changed or deleted."))
        }
        .alert(said ?? "", isPresented: Binding(get: { said != nil }, set: { if !$0 { said = nil } })) {
            Button(L("OK"), role: .cancel) {}
        }
    }

    private func open() async {
        guard rows == nil else { return }
        await culling.load()
        // The whole collection as the filters leave it, not only the pages the grid has shown.
        if request.chosen.isEmpty { await store.loadAll() }
        take()
        focus = MacLibraryBrowser.shared.focus.flatMap { f in pictures.contains { $0.id == f } ? f : nil } ?? pictures.first?.id
    }

    /// The scope's rows as the library has them now (a label given shows).
    private func take() {
        let chosen = Set(request.chosen)
        let all = store.images.filter { (chosen.isEmpty || chosen.contains($0.id)) && MacCulling.takes($0) }
        var seen: Set<String> = []
        rows = all
        pictures = all.filter { seen.insert(culling.key($0)).inserted }
    }

    // MARK: the bar

    private var bar: some View {
        HStack(spacing: MacMetric.pt(10)) {
            Text(L("Culling")).font(MacMetric.font(14, .semibold)).foregroundStyle(Theme.text).fixedSize()
                .accessibilityAddTraits(.isHeader)
            Text(L("\(pictures.count.formatted()) pictures")).font(MacMetric.font(12)).foregroundStyle(Theme.dim).fixedSize()
            Spacer(minLength: 0)
            if let run = culling.run {
                ProgressView(value: run.total == 0 ? nil : Double(run.done), total: Double(max(run.total, 1)))
                    .progressViewStyle(.linear).frame(width: MacMetric.pt(140))
                Text(CullWords.line(run)).font(MacMetric.font(12)).monospacedDigit().foregroundStyle(Theme.secondaryText).fixedSize()
                CullButton(title: L("Stop")) { culling.stop() }
            } else {
                if let note = culling.note { Text(note).font(MacMetric.font(12)).foregroundStyle(Theme.dim) }
                CullButton(title: L("Analyze"), symbol: "sparkle.magnifyingglass", primary: !hasMarks) { culling.analyze(pictures, library: store) }
                    .rowEnabled(!pictures.isEmpty)
                    .accessibilityIdentifier("mac.cull.analyze")
                CullButton(title: L("Apply Labels…"), symbol: "tag") { asksApply = true }
                    .rowEnabled(hasMarks)
                    .accessibilityIdentifier("mac.cull.apply")
            }
            CullButton(title: L("Done"), primary: hasMarks && !culling.isRunning, action: done)
        }
        .padding(.horizontal, MacMetric.pt(12))
        .frame(height: MacMetric.pt(44))
        .background(Theme.panel.ignoresSafeArea())
    }

    private var hasMarks: Bool { pictures.contains { culling.verdict($0) != nil } }

    private func apply() {
        guard let rows else { return }
        Task {
            do {
                let r = try await culling.apply(to: rows, library: store)
                take()
                said = r.skipped == 0 ? L("\(r.picks) picks labelled green, \(r.rejects) rejects labelled red.")
                    : L("\(r.picks) picks labelled green, \(r.rejects) rejects labelled red. \(r.skipped) kept the label they had.")
            } catch { said = error.localizedDescription }
        }
    }

    // MARK: the picture

    @ViewBuilder private func viewer(_ image: MacImage?, _ shown: [MacImage]) -> some View {
        VStack(spacing: 0) {
            GeometryReader { geo in
                let pad = MacMetric.pt(12)
                ZStack {
                    if let image {
                        MacFileThumb(url: image.url, box: CGSize(width: max(geo.size.width - pad * 2, 1), height: max(geo.size.height - pad * 2, 1)))
                            .id(image.id)
                    } else {
                        Text(pictures.isEmpty ? L("No photographs to cull here.") : L("No picture here.")).font(MacMetric.font(13)).foregroundStyle(Theme.dim)
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height)
                .overlay(alignment: .bottom) {
                    if let image { verdictBar(image, shown).padding(.bottom, MacMetric.pt(18)) }
                }
            }
            if let image { details(image) }
        }
        .frame(maxWidth: .infinity)
    }

    /// The one thing that floats on the picture: glass from macOS 26, the panel's colour before.
    private func verdictBar(_ image: MacImage, _ shown: [MacImage]) -> some View {
        let mine = culling.decision(image)
        return HStack(spacing: MacMetric.pt(2)) {
            verdictButton(L("Reject"), "xmark", "X", on: mine == .reject) { decide(.reject, image, shown) }
            verdictButton(L("Undecided"), "arrow.uturn.backward", "U", on: false) { decide(nil, image, shown) }
                .rowEnabled(mine != nil)
            verdictButton(L("Pick"), "checkmark", "P", on: mine == .pick) { decide(.pick, image, shown) }
        }
        .padding(MacMetric.pt(4))
        .modifier(CullFloat())
    }

    private func verdictButton(_ title: String, _ symbol: String, _ key: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label("\(title)  \(key)", systemImage: symbol)
                .font(MacMetric.font(13, .medium)).foregroundStyle(on ? Theme.onSelection : Theme.text)
                .padding(.horizontal, MacMetric.pt(12)).frame(height: MacMetric.pt(28))
                .background { if on { Capsule().fill(Theme.selection) } }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// The verdict in words, the faces, the pictures taken with it.
    private func details(_ image: MacImage) -> some View {
        let key = culling.key(image), mark = culling.marks[key]
        let faces = culling.faces.values.filter { $0.key == key }.sorted { $0.box.area > $1.box.area }.prefix(12)
        let group = mark?.leader.map { l in pictures.filter { culling.mark($0)?.leader == l } } ?? []
        return VStack(alignment: .leading, spacing: MacMetric.pt(8)) {
            HStack(spacing: MacMetric.pt(8)) {
                if let v = culling.verdict(key) { CullBadge(verdict: v, size: 13) }
                Text(sentence(key, mark)).font(MacMetric.font(12)).foregroundStyle(Theme.text)
                Spacer(minLength: 0)
                Text(image.fileName).font(MacMetric.font(12)).foregroundStyle(Theme.dim).lineLimit(1).truncationMode(.middle)
            }
            if !faces.isEmpty || group.count > 1 {
                ScrollView(.horizontal) {
                    HStack(spacing: MacMetric.pt(6)) {
                        ForEach(Array(faces)) { CullFaceThumb(face: $0, side: MacMetric.pt(64)) }
                        if !faces.isEmpty, group.count > 1 { Rectangle().fill(Theme.wall).frame(width: 1, height: MacMetric.pt(56)) }
                        if group.count > 1 {
                            ForEach(group.sorted { (culling.mark($0)?.score ?? 0) > (culling.mark($1)?.score ?? 0) }) { g in
                                cell(g, side: MacMetric.pt(64), current: image.id)
                            }
                        }
                    }
                }
                .frame(height: MacMetric.pt(66))
            }
        }
        .padding(.horizontal, MacMetric.pt(12)).padding(.vertical, MacMetric.pt(8))
        .background(Theme.panel)
    }

    private func sentence(_ key: String, _ mark: MacCulling.Mark?) -> String {
        guard let mark else { return culling.decisions[key] == nil ? L("Not analyzed yet") : L("Your choice") }
        var parts = [culling.verdict(key).map(CullWords.title) ?? ""]
        if culling.decisions[key] != nil { parts.append(L("Your choice")) }
        parts += mark.issues.map(CullWords.title)
        if mark.isBest { parts.append(L("Best of Similar")) }
        return parts.joined(separator: " · ")
    }

    // MARK: all of them

    private func belongs(_ i: MacImage, _ t: Tab) -> Bool {
        switch t {
        case .all: true
        case .picks: culling.verdict(i) == .pick
        case .review: culling.verdict(i) == .review
        case .rejects: culling.verdict(i) == .reject
        case .similar: culling.mark(i)?.leader != nil
        }
    }

    private func counts() -> [Tab: Int] {
        var out: [Tab: Int] = [:]
        for t in Tab.allCases { out[t] = pictures.reduce(0) { $0 + (belongs($1, t) ? 1 : 0) } }
        return out
    }

    private func title(_ t: Tab) -> String {
        switch t {
        case .all: L("All")
        case .picks: L("Picks")
        case .review: L("Review", as: "culling")
        case .rejects: L("Rejects")
        case .similar: L("Similar")
        }
    }

    private static let columns = 3

    private func browser(_ shown: [MacImage], _ counts: [Tab: Int], current: MacImage.ID?) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: MacMetric.pt(2)) {
                ForEach(Tab.allCases, id: \.self) { t in
                    let on = tab == t
                    Button { tab = t } label: {
                        VStack(spacing: 0) {
                            Text(title(t)).font(MacMetric.font(12, on ? .semibold : .regular))
                            Text((counts[t] ?? 0).formatted()).font(MacMetric.font(10)).monospacedDigit().opacity(0.7)
                        }
                        .foregroundStyle(on ? Theme.onSelection : Theme.text)
                        .frame(maxWidth: .infinity).frame(height: MacMetric.pt(34))
                        .background { if on { RoundedRectangle(cornerRadius: MacMetric.pt(6), style: .continuous).fill(Theme.selection) } }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .padding(MacMetric.pt(6))
            if tab == .rejects, !shown.isEmpty {
                Button {
                    var q = store.query.cleared
                    q.culling = [.reject]
                    Task { await store.apply(q) }
                    done()
                } label: {
                    Text(L("Show in Library")).font(MacMetric.font(12, .medium)).foregroundStyle(Theme.accent)
                        .frame(height: MacMetric.pt(24)).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            Rectangle().fill(Theme.wall).frame(height: 1)
            ScrollViewReader { proxy in
                ScrollView {
                    let side = MacMetric.pt(116)
                    LazyVGrid(columns: Array(repeating: GridItem(.fixed(side), spacing: MacMetric.pt(6)), count: Self.columns), spacing: MacMetric.pt(6)) {
                        ForEach(shown) { cell($0, side: side, current: current).id($0.id) }
                    }
                    .padding(MacMetric.pt(8))
                }
                .onChange(of: focus) { _, id in if let id { proxy.scrollTo(id) } }
            }
        }
        .background(Theme.panel)
    }

    private func cell(_ image: MacImage, side: CGFloat, current: MacImage.ID?) -> some View {
        Button { show(image) } label: {
            MacFileThumb(url: image.url, box: CGSize(width: side - MacMetric.pt(6), height: side - MacMetric.pt(6)))
                .frame(width: side, height: side)
                .background(Theme.background, in: RoundedRectangle(cornerRadius: MacMetric.pt(4), style: .continuous))
                .overlay(alignment: .bottomTrailing) {
                    HStack(spacing: MacMetric.pt(2)) {
                        if culling.mark(image)?.isBest == true {
                            Image(systemName: "star.fill").font(MacMetric.font(10)).foregroundStyle(Theme.accent).accessibilityLabel(L("Best of Similar"))
                        }
                        if let v = culling.verdict(image) { CullBadge(verdict: v, size: 12) }
                    }
                    .padding(MacMetric.pt(2)).background(Theme.panel, in: Capsule()).padding(MacMetric.pt(3))
                }
                .overlay {
                    if image.id == current {
                        RoundedRectangle(cornerRadius: MacMetric.pt(4), style: .continuous).strokeBorder(Theme.selectionFrame, lineWidth: 2)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(image.fileName)
        .accessibilityValue(culling.verdict(image).map(CullWords.title) ?? "")
        .accessibilityAddTraits(image.id == current ? .isSelected : [])
    }

    /// A picture of the strip may be another tab's.
    private func show(_ image: MacImage) {
        if !belongs(image, tab) { tab = .all }
        focus = image.id
    }

    // MARK: the keys

    private func decide(_ d: CullDecision?, _ image: MacImage, _ shown: [MacImage]) {
        let i = shown.firstIndex { $0.id == image.id } ?? 0
        let next = i + 1 < shown.count ? shown[i + 1].id : nil
        culling.decide(d, for: [image])
        // Decided out of the tab it was seen in, the picture is gone from it: the next takes its place.
        if !belongs(image, tab) { focus = next ?? (i > 0 ? shown[i - 1].id : nil) }
        else if d != nil, model.settings.advanceAfterRating, let next { focus = next }
        else { focus = image.id }
    }

    private func keys(_ shown: [MacImage], _ image: MacImage?) -> some View {
        func move(_ step: Int) {
            guard !shown.isEmpty else { return }
            let i = shown.firstIndex { $0.id == image?.id } ?? 0
            focus = shown[min(max(i + step, 0), shown.count - 1)].id
        }
        let free = !asksApply && said == nil
        return Group {
            HiddenKeyEquivalent(title: L("Previous"), key: .leftArrow, enabled: free) { move(-1) }
            HiddenKeyEquivalent(title: L("Next"), key: .rightArrow, enabled: free) { move(1) }
            HiddenKeyEquivalent(title: L("Up"), key: .upArrow, enabled: free) { move(-Self.columns) }
            HiddenKeyEquivalent(title: L("Down"), key: .downArrow, enabled: free) { move(Self.columns) }
            HiddenKeyEquivalent(title: L("Pick"), key: "p", enabled: free && image != nil) { if let image { decide(.pick, image, shown) } }
            HiddenKeyEquivalent(title: L("Reject"), key: "x", enabled: free && image != nil) { if let image { decide(.reject, image, shown) } }
            HiddenKeyEquivalent(title: L("Undecided"), key: "u", enabled: free && image != nil) { if let image { decide(nil, image, shown) } }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - parts

/// A verdict's mark: a symbol of its own shape as well as its colour.
struct CullBadge: View {
    let verdict: CullVerdict
    var size: CGFloat = 9
    var body: some View {
        Image(systemName: CullWords.symbol(verdict)).font(MacMetric.font(size, .semibold))
            .foregroundStyle(verdict == .pick ? MacWords.color(MacColorLabel.green.rawValue) ?? Theme.text : verdict == .reject ? Theme.danger : Theme.dim)
            .accessibilityLabel(CullWords.title(verdict))
    }
}

/// The bar's button: a small capsule, the accent for the one that is next.
struct CullButton: View {
    let title: String
    var symbol: String? = nil
    var primary = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: MacMetric.pt(5)) {
                if let symbol { Image(systemName: symbol).font(MacMetric.font(11, .medium)) }
                Text(title).font(MacMetric.font(12, .medium))
            }
            .foregroundStyle(primary ? Theme.onSelection : Theme.text)
            .padding(.horizontal, MacMetric.pt(12)).frame(height: MacMetric.pt(26))
            .background(primary ? Theme.accent : Theme.card, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .fixedSize()
    }
}

private struct CullFloat: ViewModifier {
    @ViewBuilder func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.glassEffect(.regular, in: Capsule())
        } else {
            content.background(Theme.panel, in: Capsule())
        }
    }
}

/// A face, cut from its picture with some room round it.
struct CullFaceThumb: View {
    let face: CullFaceRef
    let side: CGFloat
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: MacMetric.pt(6), style: .continuous).fill(Theme.plot)
            if let image { Image(uiImage: image).resizable().aspectRatio(contentMode: .fill) }
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: MacMetric.pt(6), style: .continuous))
        .task(id: face.id) { image = await CullFacePictures.shared.picture(face) }
        .accessibilityLabel(L("Face"))
    }
}

/// Faces cut out, kept while there is room. Four at a time: each is its picture read again.
actor CullFacePictures {
    static let shared = CullFacePictures()
    private let kept = NSCache<NSUUID, UIImage>()
    private var busy = 0
    private var waiting: [CheckedContinuation<Void, Never>] = []

    init() { kept.countLimit = 1500 }

    func picture(_ face: CullFaceRef) async -> UIImage? {
        if let hit = kept.object(forKey: face.id as NSUUID) { return hit }
        if busy >= 4 { await withCheckedContinuation { waiting.append($0) } } else { busy += 1 }
        defer { if waiting.isEmpty { busy -= 1 } else { waiting.removeFirst().resume() } }
        // Scrolled away while it waited.
        guard !Task.isCancelled else { return nil }
        let made: UIImage? = try? await CullAnalyzer.off {
            let whole = try CullAnalyzer.picture(URL(fileURLWithPath: face.key))
            let w = Double(whole.width), h = Double(whole.height)
            // A square round the face, half as large again.
            let side = max(face.box.width * w, face.box.height * h) * 1.5
            let r = CGRect(x: (face.box.x + face.box.width / 2) * w - side / 2, y: (face.box.y + face.box.height / 2) * h - side / 2, width: side, height: side)
                .intersection(CGRect(x: 0, y: 0, width: w, height: h)).integral
            guard let cut = whole.cropping(to: r) else { throw CullAnalyzer.Failure.unreadable }
            // Drawn small, so the cache does not hold the whole picture behind the cut.
            let to = min(192, max(r.width, r.height)), k = to / max(r.width, r.height)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            return UIGraphicsImageRenderer(size: CGSize(width: r.width * k, height: r.height * k), format: format).image { _ in
                UIImage(cgImage: cut).draw(in: CGRect(x: 0, y: 0, width: r.width * k, height: r.height * k))
            }
        }
        if let made { kept.setObject(made, forKey: face.id as NSUUID) }
        return made
    }
}
