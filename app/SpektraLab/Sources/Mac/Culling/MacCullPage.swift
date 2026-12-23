//  MacCullPage.swift — the culling page: the pictures of a collection, or the chosen ones, with what the analysis says
//  of each and the person's word over it. A cover over the library's page, as Export is.
//
//  The bar: what is being culled, Analyze (or its progress and Stop), Apply Labels, Done. The picture at the left with
//  its verdict, what is wrong with it, its faces close up (a blink is judged on a face, not on a frame) and the pictures
//  taken with it, the best first; at the right all of them, by verdict.
//
//  Keys: ← → ↑ ↓, P pick, X reject, U the person's word taken back; ⇧P keeps this one alone of the pictures taken with it;
//  0–5 the rating, − * + the labels, as in the library; Z or Space the picture at 100 %, C two side by side; ⌘Z and ⇧⌘Z
//  walk back all of these. With "advance after rating" on (the bar's switch), P, X and a rating go on to the next
//  picture. Nothing here deletes: *Show in Library* leaves with the library filtered
//  to the rejects, where Remove is, or to the picks, to be developed.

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
    /// 100 %, in one place for every picture.
    @State private var close = CullCloseUp()
    /// The picture held at the left while others are looked at beside it.
    @State private var pinned: MacImage.ID?
    @State private var steps = CullSteps<Step>()
    /// Ratings and labels are written in the order they were given.
    @State private var writing: Task<Void, Never>?
    @Environment(AppServices.self) private var model

    /// What ⌘Z puts back.
    enum Step {
        case decisions([String: CullDecision?])
        case rating(MacImage.ID, Int)
        case label(MacImage.ID, MacColorLabel?)
    }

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
        .macFlowUndo(undo: { steps.undo(take(back:)) }, redo: { steps.redo(take(back:)) })
        .task { await open() }
        // A picture of the same burst is looked at where the last one was; another, on its own face.
        .onChange(of: image?.id) { old, _ in
            guard close.on, let image else { return }
            let before = pictures.first { $0.id == old }.flatMap { culling.mark($0)?.leader }
            if before == nil || before != culling.mark(image)?.leader, let face = self.face(image) { close.centre = face }
        }
        .onDisappear { CullWholePictures.shared.empty() }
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
            CullToggle(title: L("Advance after rating"), on: model.settings.advanceAfterRating) { model.settings.advanceAfterRating.toggle() }
                .accessibilityIdentifier("mac.cull.advance")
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
            let left = pinned.flatMap { p in pictures.first { $0.id == p } }
            let after = image.flatMap { i in shown.firstIndex { $0.id == i.id } }.map { $0 + 1 }
            HStack(spacing: MacMetric.pt(8)) {
                if let image {
                    if let left, left.id != image.id { picture(left, next: nil, held: true) }
                    picture(image, next: after.flatMap { $0 < shown.count ? shown[$0].url : nil }, held: false)
                } else {
                    Text(pictures.isEmpty ? L("No photographs to cull here.") : L("No picture here.")).font(MacMetric.font(13)).foregroundStyle(Theme.dim)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .padding(MacMetric.pt(12))
            .overlay(alignment: .bottom) {
                if let image { verdictBar(image, shown).padding(.bottom, MacMetric.pt(18)) }
            }
            if let image { details(image, shown) }
        }
        .frame(maxWidth: .infinity)
    }

    /// One picture; side by side each says which it is, and what it is rated.
    private func picture(_ image: MacImage, next: URL?, held: Bool) -> some View {
        CullPicture(image: image, close: $close, next: next)
            .id(image.id)
            .overlay(alignment: .topLeading) {
                if pinned != nil {
                    HStack(spacing: MacMetric.pt(6)) {
                        if held { Image(systemName: "pin.fill").font(MacMetric.font(10)) }
                        Text(image.fileName).font(MacMetric.font(11, .medium)).lineLimit(1)
                        if let v = culling.verdict(image) { CullBadge(verdict: v, size: 11) }
                    }
                    .foregroundStyle(Theme.text)
                    .padding(.horizontal, MacMetric.pt(8)).frame(height: MacMetric.pt(22))
                    .background(Theme.panel, in: Capsule()).padding(MacMetric.pt(6))
                    .allowsHitTesting(false)
                }
            }
    }

    /// The one thing that floats on the picture: glass from macOS 26, the panel's colour before.
    private func verdictBar(_ image: MacImage, _ shown: [MacImage]) -> some View {
        let mine = culling.decision(image)
        return HStack(spacing: MacMetric.pt(2)) {
            verdictButton(L("Reject"), "xmark", "X", on: mine == .reject) { decide(.reject, image, shown) }
            verdictButton(L("Undecided"), "arrow.uturn.backward", "U", on: false) { decide(nil, image, shown) }
                .rowEnabled(mine != nil)
            verdictButton(L("Pick"), "checkmark", "P", on: mine == .pick) { decide(.pick, image, shown) }
            Rectangle().fill(Theme.wall).frame(width: 1, height: MacMetric.pt(18)).padding(.horizontal, MacMetric.pt(4))
            verdictButton(L("Actual Size"), "plus.magnifyingglass", "Z", on: close.on) { look(image) }
            verdictButton(L("Compare"), "rectangle.split.2x1", "C", on: pinned != nil) { compare(image, shown) }
                .rowEnabled(pinned != nil || shown.count > 1)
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
    private func details(_ image: MacImage, _ shown: [MacImage]) -> some View {
        let key = culling.key(image), mark = culling.marks[key]
        let faces = culling.faces.values.filter { $0.key == key }.sorted { $0.box.area > $1.box.area }.prefix(12)
        let group = self.group(of: image)
        return VStack(alignment: .leading, spacing: MacMetric.pt(8)) {
            HStack(spacing: MacMetric.pt(8)) {
                if let v = culling.verdict(key) { CullBadge(verdict: v, size: 13) }
                Text(sentence(key, mark)).font(MacMetric.font(12)).foregroundStyle(Theme.text)
                Spacer(minLength: 0)
                if group.count > 1 {
                    CullButton(title: L("Keep Only This") + "  ⇧P") { keepOnly(image, shown) }
                        .accessibilityIdentifier("mac.cull.keep-only")
                }
                MacColorTag(label: image.colorLabel)
                MacRatingDots(rating: image.rating)
                Text(image.fileName).font(MacMetric.font(12)).foregroundStyle(Theme.dim).lineLimit(1).truncationMode(.middle)
            }
            if !faces.isEmpty || group.count > 1 {
                ScrollView(.horizontal) {
                    HStack(spacing: MacMetric.pt(6)) {
                        ForEach(Array(faces)) { CullFaceThumb(face: $0, side: MacMetric.pt(64)) }
                        if !faces.isEmpty, group.count > 1 { Rectangle().fill(Theme.wall).frame(width: 1, height: MacMetric.pt(56)) }
                        if group.count > 1 {
                            ForEach(group) { g in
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
            if tab == .rejects || tab == .picks, !shown.isEmpty {
                Button {
                    var q = store.query.cleared
                    q.culling = [tab == .picks ? .pick : .reject]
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
        let key = culling.key(image)
        if culling.decisions[key] != d { steps.record(undo: .decisions(culling.put([key: d]))) }
        // Decided out of the tab it was seen in, the picture is gone from it: the next takes its place.
        if !belongs(image, tab) { focus = next ?? (i > 0 ? shown[i - 1].id : nil) }
        else if d != nil, model.settings.advanceAfterRating, let next { focus = next }
        else { focus = image.id }
    }

    /// The pictures taken with `image`, the best first; empty where it stands alone.
    private func group(of image: MacImage) -> [MacImage] {
        guard let l = culling.mark(image)?.leader else { return [] }
        return pictures.filter { culling.mark($0)?.leader == l }
            .sorted { (culling.mark($0)?.score ?? 0) > (culling.mark($1)?.score ?? 0) }
    }

    private func keepOnly(_ image: MacImage, _ shown: [MacImage]) {
        let group = self.group(of: image)
        guard group.count > 1 else { return }
        let next = CullFlow.afterGroup(image.id, in: shown.map(\.id)) { id in shown.first { $0.id == id }.flatMap { culling.mark($0)?.leader } }
        let new = CullFlow.keepOnly(culling.key(image), of: group.map(culling.key), decisions: culling.decisions)
        if !new.isEmpty { steps.record(undo: .decisions(culling.put(new))) }
        pinned = nil
        focus = next ?? image.id
    }

    /// The middle of the largest face. A picture its camera cropped is shown cut, and its faces were found on the whole:
    /// none is named for it.
    private func face(_ image: MacImage) -> CullPoint? {
        guard let reading = MacCameraCrops.shared.known(image.url), reading.crop == nil else { return nil }
        let key = culling.key(image)
        return CullCloseUp.face(culling.faces.values.filter { $0.key == key }.map(\.box))
    }

    /// 100 % by the key: on the face where there is one, else where the last look was.
    private func look(_ image: MacImage) {
        if !close.on, let face = self.face(image) { close.centre = face }
        close.on.toggle()
    }

    /// The picture held at the left, and the best of the others taken with it (else the next) brought beside it.
    private func compare(_ image: MacImage, _ shown: [MacImage]) {
        if pinned != nil { pinned = nil; return }
        guard let other = CullFlow.rival(of: image.id, group: group(of: image).map(\.id), in: shown.map(\.id)) else { return }
        pinned = image.id
        focus = other
    }

    /// Only a catalog or a session keeps ratings and labels (the library's own rule for these keys).
    private var rates: Bool { store.selectedSource?.isHelperBacked == true }

    private func rate(_ stars: Int, _ image: MacImage, _ shown: [MacImage]) {
        guard rates else { return }
        if image.rating != stars { steps.record(undo: set(rating: stars, image.id)) }
        if model.settings.advanceAfterRating, let i = shown.firstIndex(where: { $0.id == image.id }), i + 1 < shown.count { focus = shown[i + 1].id }
    }

    private func label(_ label: MacColorLabel, _ image: MacImage) {
        guard rates, image.colorLabel != label else { return }
        steps.record(undo: set(label: label, image.id))
    }

    /// Does `step`, and answers with its opposite.
    private func take(back step: Step) -> Step {
        switch step {
        case .decisions(let d):
            // What changed is brought to the front, or an undo out of sight would seem to have done nothing.
            if let image = pictures.first(where: { d[culling.key($0)] != nil }) { defer { show(image) }; return .decisions(culling.put(d)) }
            return .decisions(culling.put(d))
        case .rating(let id, let stars):
            if let image = pictures.first(where: { $0.id == id }) { show(image) }
            return set(rating: stars, id)
        case .label(let id, let label):
            if let image = pictures.first(where: { $0.id == id }) { show(image) }
            return set(label: label, id)
        }
    }

    private func set(rating stars: Int, _ id: MacImage.ID) -> Step {
        let old = pictures.first { $0.id == id }?.rating ?? 0
        write(id, { $0.rating = stars }, back: { $0.rating = old }) { try await store.setRating(stars, for: [id]) }
        return .rating(id, old)
    }

    private func set(label: MacColorLabel?, _ id: MacImage.ID) -> Step {
        let old = pictures.first { $0.id == id }?.colorLabel
        write(id, { $0.colorLabel = label }, back: { $0.colorLabel = old }) { try await store.setColorLabel(label ?? .unlabelled, for: [id]) }
        return .label(id, old)
    }

    /// Shown at once and written behind; a write that fails is said, and the picture says again what the library has.
    private func write(_ id: MacImage.ID, _ change: @escaping (inout MacImage) -> Void, back: @escaping (inout MacImage) -> Void,
                       _ body: @escaping @MainActor () async throws -> Void) {
        func edit(_ e: (inout MacImage) -> Void) {
            if let i = pictures.firstIndex(where: { $0.id == id }) { e(&pictures[i]) }
            if let i = rows?.firstIndex(where: { $0.id == id }) { e(&rows![i]) }
        }
        edit(change)
        let before = writing
        writing = Task {
            await before?.value
            do { try await body() } catch { edit(back); said = error.localizedDescription }
        }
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
            lookKeys(shown, image, free: free)
        }
        .accessibilityHidden(true)
    }

    /// The close look, the pair, the burst, and what the library keeps of a picture.
    @ViewBuilder private func lookKeys(_ shown: [MacImage], _ image: MacImage?, free: Bool) -> some View {
        let on = free && image != nil
        Group {
            HiddenKeyEquivalent(title: L("Keep Only This"), key: "p", modifiers: .shift, enabled: on) { if let image, !MacAppKitEdit.isKeyRepeat { keepOnly(image, shown) } }
            HiddenKeyEquivalent(title: L("Actual Size"), key: "z", enabled: on) { if let image, !MacAppKitEdit.isKeyRepeat { look(image) } }
            HiddenKeyEquivalent(title: L("Actual Size"), key: .space, enabled: on) { if let image, !MacAppKitEdit.isKeyRepeat { look(image) } }
            HiddenKeyEquivalent(title: L("Compare"), key: "c", enabled: on) { if let image, !MacAppKitEdit.isKeyRepeat { compare(image, shown) } }
            ForEach(0...5, id: \.self) { r in
                HiddenKeyEquivalent(title: MacWords.rating(r), key: KeyEquivalent(Character(String(r))), enabled: on && rates) {
                    // A digit held down is one rating, not one for each picture it would run through.
                    if let image, !MacAppKitEdit.isKeyRepeat { rate(r, image, shown) }
                }
            }
            MacShortcutButton(.red, enabled: on && rates) { if let image { label(.red, image) } }
            MacShortcutButton(.yellow, enabled: on && rates) { if let image { label(.yellow, image) } }
            MacShortcutButton(.green, enabled: on && rates) { if let image { label(.green, image) } }
        }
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

/// A switch of the bar, in the buttons' shape: what is on is filled, as everywhere.
private struct CullToggle: View {
    let title: String
    let on: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: MacMetric.pt(5)) {
                Image(systemName: on ? "checkmark.square.fill" : "square").font(MacMetric.font(12))
                Text(title).font(MacMetric.font(12))
            }
            .foregroundStyle(on ? Theme.text : Theme.dim)
            .frame(height: MacMetric.pt(26)).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .fixedSize()
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

private struct CullFloat: ViewModifier {
    @ViewBuilder func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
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
    @State private var image: FrameImage?

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: MacMetric.pt(6), style: .continuous).fill(Theme.plot)
            if let image { Image(frame: image).resizable().aspectRatio(contentMode: .fill) }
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
    private let kept = NSCache<NSUUID, FrameImage>()
    private var busy = 0
    private var waiting: [CheckedContinuation<Void, Never>] = []

    init() { kept.countLimit = 1500 }

    func picture(_ face: CullFaceRef) async -> FrameImage? {
        if let hit = kept.object(forKey: face.id as NSUUID) { return hit }
        if busy >= 4 { await withCheckedContinuation { waiting.append($0) } } else { busy += 1 }
        defer { if waiting.isEmpty { busy -= 1 } else { waiting.removeFirst().resume() } }
        // Scrolled away while it waited.
        guard !Task.isCancelled else { return nil }
        let made: FrameImage? = try? await CullAnalyzer.off {
            let whole = try CullAnalyzer.picture(URL(fileURLWithPath: face.key))
            let w = Double(whole.width), h = Double(whole.height)
            // A square round the face, half as large again.
            let side = max(face.box.width * w, face.box.height * h) * 1.5
            let r = CGRect(x: (face.box.x + face.box.width / 2) * w - side / 2, y: (face.box.y + face.box.height / 2) * h - side / 2, width: side, height: side)
                .intersection(CGRect(x: 0, y: 0, width: w, height: h)).integral
            guard let cut = whole.cropping(to: r) else { throw CullAnalyzer.Failure.unreadable }
            // Drawn small, so the cache does not hold the whole picture behind the cut.
            let to = min(192, max(r.width, r.height)), k = to / max(r.width, r.height)
            let size = CGSize(width: r.width * k, height: r.height * k)
            guard let small = BitmapCanvas.image(size: size, { ctx in
                ctx.interpolationQuality = .high
                ctx.drawUpright(cut, in: CGRect(origin: .zero, size: size))
            }) else { throw CullAnalyzer.Failure.unreadable }
            return FrameImage(cgImage: small)
        }
        if let made { kept.setObject(made, forKey: face.id as NSUUID) }
        return made
    }
}
