//  MacCulling.swift — culling and people, as the window sees them: the analysis under way, each file's verdict, the
//  person's own word, who is who, and what the library's filters ask.
//
//  - **Nothing runs until it is asked** (the owner's rule for the library): *Analyze* measures the pictures it is given,
//    once each; a file that has not changed is not measured again. Stop keeps what is done.
//  - **It suggests.** No picture is deleted, moved, rated or labelled by an analysis. *Apply Labels* gives picks green
//    and rejects red, and leaves a label it did not give itself. Taking rejects out is the library's own Remove.
//  - A verdict is a **file's**: every variant of a picture has it.
//
//  The kept part is `CullStore`; the arithmetic is `CullRules`; the measuring is `CullAnalyzer`.

import Foundation
import Observation

@MainActor
@Observable
final class MacCulling {
    static let shared = MacCulling()

    /// The last verdict on a file.
    struct Mark: Codable, Hashable, Sendable {
        var verdict: CullVerdict
        var issues: [CullIssue]
        var score: Double
        /// The best of the pictures taken with it (its key), itself where it is that; nil where it stands alone.
        var leader: String?
        var isBest: Bool
    }

    struct Run: Equatable {
        enum Phase { case measuring, people }
        var phase: Phase
        var done: Int
        var total: Int
    }

    struct Applied: Equatable { var picks = 0, rejects = 0, skipped = 0 }

    /// What the culling page was asked for: these pictures, or the whole collection where none is given.
    struct Request: Identifiable, Equatable {
        let id = UUID()
        var chosen: [MacImage.ID] = []
    }

    // MARK: what a view reads

    private(set) var marks: [String: Mark] = [:]
    private(set) var decisions: [String: CullDecision] = [:]
    private(set) var people = CullPeople()
    private(set) var faces: [UUID: CullFaceRef] = [:]
    private(set) var run: Run?
    /// The last thing worth a line: files that could not be read, a store that could not be written.
    private(set) var note: String?
    /// The culling page, over the library's.
    var request: Request?

    var isRunning: Bool { run != nil }
    /// Everybody with a picture, the named first, then by how often they are there.
    var shownPeople: [CullPeople.Person] {
        people.people.filter { !$0.hidden && !$0.faces.isEmpty }.sorted { a, b in
            a.name.isEmpty != b.name.isEmpty ? !a.name.isEmpty
                : a.faces.count != b.faces.count ? a.faces.count > b.faces.count
                : a.id.uuidString < b.id.uuidString
        }
    }
    var hiddenPeople: [CullPeople.Person] { people.people.filter { $0.hidden && !$0.faces.isEmpty } }

    // MARK: plumbing

    @ObservationIgnored private let store: CullStore
    @ObservationIgnored private var applied: [String: Int] = [:]
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var writing: Task<Void, Never>?
    @ObservationIgnored private var loading: Task<Bool, Never>?
    /// `key(path)` once per path: a grid asks for every cell's on every pass.
    @ObservationIgnored private var keys: [String: String] = [:]

    init(store: CullStore = CullStore()) { self.store = store }

    func key(_ image: MacImage) -> String {
        let path = image.url.path
        if let k = keys[path] { return k }
        let k = CatalogSourcesStore.key(path)
        keys[path] = k
        return k
    }

    /// The kept part, read once. False where it could not be: nothing is then written over it.
    @discardableResult func load() async -> Bool {
        if let loading { return await loading.value }
        let t = Task { () -> Bool in
            do {
                let kept = try await store.load()
                marks = kept.marks; decisions = kept.decisions; applied = kept.applied; people = kept.people
                faces = Dictionary(kept.faces.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
                return true
            } catch {
                fail("not read", error)
                return false
            }
        }
        loading = t
        return await t.value
    }

    private func fail(_ what: String, _ error: Error) {
        note = L("The culling data could not be read or kept.")
        Log.warn(.library, "culling: \(what)", ["error": (error as? CullStore.Failure)?.why ?? Log.words(error)])
    }

    /// A change kept, in the order asked; a failure is said once and the window goes on.
    private func keep(_ what: String, _ body: @escaping @Sendable (CullStore) async throws -> Void) {
        let store = store, before = writing
        writing = Task {
            await before?.value
            do { try await body(store) } catch { fail(what, error) }
        }
    }

    // MARK: - verdicts

    func mark(_ image: MacImage) -> Mark? { marks[key(image)] }
    func decision(_ image: MacImage) -> CullDecision? { decisions[key(image)] }

    /// The person's word where there is one, else the analysis's.
    func verdict(_ key: String) -> CullVerdict? {
        switch decisions[key] {
        case .pick: .pick
        case .reject: .reject
        case nil: marks[key]?.verdict
        }
    }
    func verdict(_ image: MacImage) -> CullVerdict? { verdict(key(image)) }

    /// The person's pick or reject; nil takes it back and the analysis's stands again.
    func decide(_ decision: CullDecision?, for images: [MacImage]) {
        let keys = Array(Set(images.map(key)))
        guard !keys.isEmpty else { return }
        for k in keys { decisions[k] = decision }
        keep("a decision") { try await $0.put(decision: decision, for: keys) }
    }

    /// Several decisions at once, by file; what they were, to put back.
    @discardableResult func put(_ new: [String: CullDecision?]) -> [String: CullDecision?] {
        var old: [String: CullDecision?] = [:]
        for (k, d) in new { old.updateValue(decisions[k], forKey: k); decisions[k] = d }
        for (d, keys) in Dictionary(grouping: new.keys, by: { new[$0] ?? nil }) {
            keep("a decision") { try await $0.put(decision: d, for: keys) }
        }
        return old
    }

    // MARK: - the analysis

    /// How many of `images` an analysis would look at: photographs whose file is there, once each.
    static func takes(_ image: MacImage) -> Bool { (image.kind == .raw || image.kind == .raster) && !image.isOffline }

    func analyze(_ images: [MacImage], library: any MacLibraryData) {
        guard task == nil else { return }
        note = nil
        run = Run(phase: .measuring, done: 0, total: 0)
        task = Task {
            await analyzing(images)
            run = nil
            task = nil
            // The grid's rows, where they are filtered by what has just changed.
            if library.query.asksCulling { await library.apply(library.query) } else { (library as? CatalogSourcesStore)?.refreshCullingFacets() }
        }
    }

    func stop() { task?.cancel() }

    /// Pictures at once. Each is a 2,048 px picture and Vision's requests on one Neural Engine: past four they wait on
    /// each other, and each holds ~20 MB. **Not yet measured on a Mac**: a starting value.
    nonisolated static var width: Int { min(4, max(2, ProcessInfo.processInfo.activeProcessorCount / 2)) }

    private func analyzing(_ images: [MacImage]) async {
        guard await load() else { return }
        var files: [String: MacImage] = [:]
        for i in images where Self.takes(i) { files[key(i)] = files[key(i)] ?? i }
        let urls = files.mapValues(\.url)
        guard let stamps = try? await CullAnalyzer.off({ urls.compactMapValues { CullStore.Stamp($0) } }) else { return }
        let wanted: [String]
        do { wanted = try await store.unmeasured(stamps).sorted() } catch { fail("not read", error); return }
        run = Run(phase: .measuring, done: 0, total: wanted.count)

        var unreadable = files.count - stamps.count, fresh: Set<String> = []
        await withTaskGroup(of: (String, CullMeasure?).self) { group in
            var next = wanted.makeIterator()
            func more() {
                guard !Task.isCancelled, let k = next.next(), let url = urls[k] else { return }
                group.addTask { (k, try? await CullAnalyzer.off { try CullAnalyzer.measure(url) }) }
            }
            for _ in 0..<Self.width { more() }
            for await (k, measure) in group {
                if let measure, let stamp = stamps[k], let image = files[k] {
                    if await took(measure, key: k, stamp: stamp, image: image) { fresh.insert(k) }
                } else { unreadable += 1 }
                run?.done += 1
                more()
            }
        }
        await judge(Array(stamps.keys))
        await gather(fresh: fresh)
        if unreadable > 0 { note = unreadable == 1 ? L("1 picture could not be read.") : L("\(unreadable) pictures could not be read.") }
    }

    /// One picture measured: kept, its faces in the place of the last measure's.
    private func took(_ measure: CullMeasure, key: String, stamp: CullStore.Stamp, image: MacImage) async -> Bool {
        var m = measure
        // A face where one was is that face: what the person said of it ("Anna", "not Anna") holds.
        let before = faces.values.filter { $0.key == key }
        var left = before
        for i in m.faces.indices {
            guard let j = left.indices.max(by: { left[$0].box.overlap(m.faces[i].box) < left[$1].box.overlap(m.faces[i].box) }),
                  left[j].box.overlap(m.faces[i].box) > 0.5 else { continue }
            m.faces[i].id = left.remove(at: j).id
        }
        do {
            // Their vectors are the last measure's: read before it is written over.
            let old = left.isEmpty ? [:] : try await store.vectors(of: key)
            try await store.put(m, key: key, stamp: stamp, taken: image.captureDate, camera: image.cameraModel)
            for f in left { faces[f.id] = nil }
            if !left.isEmpty { people.remove(Dictionary(uniqueKeysWithValues: left.map { ($0.id, old[$0.id] ?? []) })) }
            for f in m.faces { faces[f.id] = CullFaceRef(id: f.id, key: key, box: f.box) }
            return true
        } catch { fail("a measure", error); return false }
    }

    private func judge(_ asked: [String]) async {
        // With the rest of the pictures they were taken with, so choosing two of a burst of nine does not make a
        // burst of two.
        let leaders = Set(asked.compactMap { marks[$0]?.leader })
        let all = Set(asked).union(leaders.isEmpty ? [] : marks.filter { $0.value.leader.map(leaders.contains) ?? false }.map(\.key))
        do {
            let shots = try await store.shots(Array(all))
            guard !shots.isEmpty else { return }
            let new = await Task.detached(priority: .userInitiated) { () -> [String: Mark] in
                let r = CullRules.judge(shots)
                return r.judged.mapValues { j in
                    Mark(verdict: j.verdict, issues: j.issues, score: j.score, leader: j.group.map { r.groups[$0][0] }, isBest: j.isBest)
                }
            }.value
            marks.merge(new) { _, n in n }
            try await store.put(marks: new)
        } catch { fail("the verdicts", error) }
    }

    /// Who is who among every face known: the system's groups where it has them (macOS 27), else SFace's distances.
    private func gather(fresh: Set<String>) async {
        guard !faces.isEmpty, !Task.isCancelled else { return }
        run = Run(phase: .people, done: 0, total: 0)
        do {
            let vectors = try await store.vectors()
            var groups: [[UUID]]?
            if CullFaceGroups.isAvailable {
                do {
                    groups = try await CullFaceGroups.groups(Dictionary(grouping: faces.values, by: \.key), fresh: fresh) { done, total in
                        Task { @MainActor in
                            if self.run?.phase == .people { self.run = Run(phase: .people, done: done, total: total) }
                        }
                    }
                } catch is CancellationError { return } catch {
                    Log.warn(.library, "culling: the system did not group the faces; the face model does", ["error": Log.words(error)])
                }
            }
            let order = vectors.map { (id: $0.key, embedding: $0.value) }.sorted { $0.id.uuidString < $1.id.uuidString }
            // Off the main thread on a copy; where the person changed something meanwhile, once more on what they left.
            while true {
                let base = people
                let new = await Task.detached(priority: .userInitiated) { [groups] () -> CullPeople in
                    var p = base
                    if let groups { p.regroup(groups, embeddings: vectors) } else { p.add(order) }
                    return p
                }.value
                if people == base { people = new; break }
            }
            try await store.put(people: people)
        } catch { fail("people", error) }
    }

    // MARK: - labels

    /// Picks green and rejects red, as colour labels in the library. A label the person gave, or the library came with,
    /// is left; one this gave before may change.
    func apply(to images: [MacImage], library: any MacLibraryData) async throws -> Applied {
        var out = Applied(), given: [String: Int] = [:]
        var picks: [MacImage.ID] = [], rejects: [MacImage.ID] = []
        for i in images {
            let k = key(i)
            guard let v = verdict(k), v != .review else { continue }
            let want: MacColorLabel = v == .pick ? .green : .red
            let has = i.colorLabel.flatMap { $0 == .unlabelled ? nil : $0 }
            if has == want { continue }
            if let has, applied[k] != has.rawValue { out.skipped += 1; continue }
            given[k] = want.rawValue
            if v == .pick { picks.append(i.id) } else { rejects.append(i.id) }
        }
        // In hundreds: one call names every variant it writes.
        for (ids, label) in [(picks, MacColorLabel.green), (rejects, .red)] {
            for start in stride(from: 0, to: ids.count, by: 200) {
                try await library.setColorLabel(label, for: Array(ids[start..<min(start + 200, ids.count)]))
            }
        }
        out.picks = picks.count; out.rejects = rejects.count
        applied.merge(given) { _, n in n }
        keep("the labels given") { [given] in try await $0.put(applied: given) }
        return out
    }

    // MARK: - people

    private func changePeople(_ change: (inout CullPeople) -> Void) {
        change(&people)
        let now = people
        keep("people") { try await $0.put(people: now) }
    }

    func rename(_ id: CullPeople.Person.ID, _ name: String) { changePeople { $0.rename(id, name) } }
    func hide(_ id: CullPeople.Person.ID, _ hidden: Bool) { changePeople { $0.hide(id, hidden) } }
    func merge(_ from: CullPeople.Person.ID, into to: CullPeople.Person.ID) { changePeople { $0.merge(from, into: to) } }

    func refuse(_ face: UUID, from person: CullPeople.Person.ID) {
        guard let key = faces[face]?.key else { return }
        Task {
            let vector = (try? await store.vectors(of: key))?[face] ?? []
            changePeople { $0.refuse(face, vector, from: person) }
        }
    }

    /// Everything known of people, here and in the system's gallery, gone from this Mac. The verdicts stay.
    func forgetPeople() async {
        guard task == nil else { return }
        do {
            try await store.forgetPeople()
            people = CullPeople(); faces = [:]
        } catch { fail("people not forgotten", error) }
        await CullFaceGroups.purge()
    }

    /// The files a person is in.
    func files(of person: CullPeople.Person) -> Set<String> { Set(person.faces.compactMap { faces[$0]?.key }) }
    func name(_ p: CullPeople.Person) -> String { p.name.isEmpty ? L("Unnamed") : p.name }

    // MARK: - what the library's filters ask

    /// The files that pass the query's culling ticks and its person; nil where it has neither.
    func files(for q: MacImageQuery) -> Set<String>? {
        guard q.asksCulling else { return nil }
        var out: Set<String>?
        func meet(_ s: Set<String>) { out = out?.intersection(s) ?? s }
        for facet in [MacCullFilter.verdicts, MacCullFilter.problems] {
            let ticks = q.culling.intersection(facet)
            if !ticks.isEmpty { meet(ticks.reduce(into: []) { $0.formUnion(files($1)) }) }
        }
        if let id = q.person { meet(people.people.first { $0.id == id }.map(files(of:)) ?? []) }
        return out
    }

    func files(_ f: MacCullFilter) -> Set<String> {
        let known = Set(marks.keys).union(decisions.keys)
        func problem(_ i: CullIssue) -> Set<String> { Set(marks.filter { $0.value.issues.contains(i) }.keys) }
        switch f {
        case .pick: return known.filter { verdict($0) == .pick }
        case .review: return known.filter { verdict($0) == .review }
        case .reject: return known.filter { verdict($0) == .reject }
        case .best: return Set(marks.filter(\.value.isBest).keys)
        case .missedFocus: return problem(.missedFocus)
        case .soft: return problem(.soft)
        case .eyesClosed: return problem(.eyesClosed)
        case .lookingAway: return problem(.lookingAway)
        case .overexposed: return problem(.overexposed)
        case .underexposed: return problem(.underexposed)
        }
    }
}

/// Culling's words and symbols.
@MainActor
enum CullWords {
    static func title(_ v: CullVerdict) -> String {
        switch v {
        case .pick: L("Pick")
        case .review: L("Review", as: "culling")
        case .reject: L("Reject")
        }
    }
    static func symbol(_ v: CullVerdict) -> String {
        switch v {
        case .pick: "checkmark.circle.fill"
        case .review: "questionmark.circle"
        case .reject: "xmark.circle.fill"
        }
    }
    static func title(_ i: CullIssue) -> String {
        switch i {
        case .missedFocus: L("Missed Focus")
        case .soft: L("Slightly Soft")
        case .eyesClosed: L("Eyes Closed")
        case .lookingAway: L("Looking Away")
        case .overexposed: L("Overexposed")
        case .underexposed: L("Underexposed")
        }
    }
    static func title(_ f: MacCullFilter) -> String {
        switch f {
        case .pick: title(CullVerdict.pick)
        case .review: title(CullVerdict.review)
        case .reject: title(CullVerdict.reject)
        case .best: L("Best of Similar")
        case .missedFocus: title(CullIssue.missedFocus)
        case .soft: title(CullIssue.soft)
        case .eyesClosed: title(CullIssue.eyesClosed)
        case .lookingAway: title(CullIssue.lookingAway)
        case .overexposed: title(CullIssue.overexposed)
        case .underexposed: title(CullIssue.underexposed)
        }
    }
    static func line(_ r: MacCulling.Run) -> String {
        switch r.phase {
        case .measuring: r.total == 0 ? L("Getting ready…") : L("Analyzing \(r.done) of \(r.total)")
        case .people: r.total == 0 ? L("Grouping people…") : L("Grouping people, \(r.done) of \(r.total)")
        }
    }
}
