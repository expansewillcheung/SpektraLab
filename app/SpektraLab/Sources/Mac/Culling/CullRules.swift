//  CullRules.swift — what an analysed photograph is judged by: focus, eyes, exposure, the best of a burst, and who is
//  the same person. Values and arithmetic only (Foundation), so `tools/cull_selftest.swift` runs the same code.
//
//  Nothing here deletes or moves a picture. A verdict is a suggestion; the person's own pick or reject wins over it
//  (`CullDecision`), and only *Apply Labels* writes anything, as a colour label (`MacCulling.apply`).

import Accelerate
import Foundation

/// A box in the picture, 0…1, origin at the top left.
struct CullBox: Codable, Hashable, Sendable {
    var x: Double, y: Double, width: Double, height: Double
    var area: Double { width * height }
}

/// One face, as measured.
struct CullFace: Codable, Hashable, Sendable, Identifiable {
    var id: UUID
    var box: CullBox
    /// `FocusMeter`'s ratio over the eyes; nil where the face is too small or too flat to say.
    var focus: Double?
    /// Each eye's height over its width, from Vision's eye outline.
    var leftEye: Double?
    var rightEye: Double?
    /// Core Image's detector, a second opinion on the same face: both eyes shut. Nil where it found no face.
    var blinkSeen: Bool?
    /// Radians; 0 faces the camera.
    var yaw: Double?
    var pitch: Double?
    /// How far the pupils sit from the middle of the eyes along the eye, 0 centred … ~0.5 at a corner.
    var pupilOffset: Double?
    /// Vision's face capture quality, 0…1: comparable between pictures of one person only.
    var quality: Double?
    /// The face's mean luminance, 0…1.
    var luma: Double?
    /// SFace's 128 numbers, unit length; nil where the face is not good enough to tell who it is.
    var embedding: [Float]?
}

/// What the picture's tones say, 0…1.
struct CullTones: Codable, Hashable, Sendable {
    var median: Double
    var high: Double          // the 95th percentile
    var clipped: Double       // the share at white
    var crushed: Double       // the share at black
    var spread: Double        // the standard deviation
}

/// One analysed file.
struct CullMeasure: Codable, Hashable, Sendable {
    /// Bumped when a measurement changes meaning: an older record is measured again.
    static let version = 1
    var width: Int
    var height: Int
    /// The sharpest tenth of the picture (`FocusMeter`), nil where nothing in it has detail to judge.
    var focus: Double?
    /// The same inside what draws the eye (Vision's attention saliency), nil likewise.
    var subjectFocus: Double?
    var tones: CullTones
    var faces: [CullFace]
    /// Vision's feature print, for "is this the same picture again".
    var print: [Float]
    /// Vision's aesthetics score, −1…1, where the system has it.
    var aesthetics: Double?
}

enum CullIssue: String, Codable, CaseIterable, Hashable, Sendable {
    case missedFocus, soft, eyesClosed, lookingAway, overexposed, underexposed
    /// Enough on its own to suggest rejecting. Exposure is not: these are RAWs, and a stop or two comes back.
    var isFatal: Bool { self == .missedFocus || self == .eyesClosed }
}

enum CullVerdict: String, Codable, CaseIterable, Hashable, Sendable { case pick, review, reject }
/// The person's own word on a picture, which no analysis changes.
enum CullDecision: String, Codable, Hashable, Sendable { case pick, reject }

// MARK: - focus

/// How sharp a grey picture is, as a ratio that does not depend on its contrast: the energy of its finest detail
/// (Laplacian variance) over the same of the picture at half the size. A photograph's detail holds about as much at one
/// octave as at the next; a blur takes the finest octave first, so the ratio falls whatever the subject.
///
/// Measured 2026-12-22 on the seven pictures the repository has (the four RAWs' embedded previews at 2,048 px and three
/// samples), sharpest tenth of an 8 × 8 grid: as shot 0.51–1.25; blurred by σ 0.7 px 0.24–0.46; by σ 1 px 0.16–0.23; by
/// σ 1.5 px and more 0.10–0.15. Noise raises it, so a very noisy missed focus can pass.
struct FocusMeter: Sendable {
    static let missed = 0.18
    static let soft = 0.26
    /// Below this variance at half size a region has no detail to judge (a clear sky, a wall).
    static let leastDetail = 30.0

    let width: Int, height: Int
    /// The Laplacian of the picture, and of the picture at half size.
    private let fine: [Int16], coarse: [Int16]
    private let halfWidth: Int, halfHeight: Int

    init?(grey: [UInt8], width: Int, height: Int) {
        guard width >= 32, height >= 32, grey.count >= width * height else { return nil }
        self.width = width; self.height = height
        halfWidth = width / 2; halfHeight = height / 2
        var half = [UInt8](repeating: 0, count: halfWidth * halfHeight)
        let hw = halfWidth, hh = halfHeight
        grey.withUnsafeBufferPointer { g in
            half.withUnsafeMutableBufferPointer { h in
                for y in 0..<hh {
                    let a = y * 2 * width, b = a + width
                    for x in 0..<hw {
                        let top: Int = Int(g[a + x * 2]) + Int(g[a + x * 2 + 1])
                        let bottom: Int = Int(g[b + x * 2]) + Int(g[b + x * 2 + 1])
                        h[y * hw + x] = UInt8((top + bottom + 2) / 4)
                    }
                }
            }
        }
        fine = Self.laplacian(grey, width, height)
        coarse = Self.laplacian(half, hw, hh)
    }

    private static func laplacian(_ p: [UInt8], _ w: Int, _ h: Int) -> [Int16] {
        var out = [Int16](repeating: 0, count: w * h)
        p.withUnsafeBufferPointer { p in
            out.withUnsafeMutableBufferPointer { o in
                for y in 1..<(h - 1) {
                    let r = y * w
                    for x in 1..<(w - 1) {
                        let i = r + x
                        let beside: Int = Int(p[i - 1]) + Int(p[i + 1])
                        let above: Int = Int(p[i - w]) + Int(p[i + w])
                        let centre: Int = 4 * Int(p[i])
                        o[i] = Int16(beside + above - centre)
                    }
                }
            }
        }
        return out
    }

    private static func variance(_ p: [Int16], _ stride: Int, _ x0: Int, _ y0: Int, _ x1: Int, _ y1: Int) -> Double {
        let n = (x1 - x0) * (y1 - y0)
        guard x1 > x0, y1 > y0 else { return 0 }
        var sum = 0, squares = 0
        p.withUnsafeBufferPointer { p in
            for y in y0..<y1 {
                for i in (y * stride + x0)..<(y * stride + x1) { let v = Int(p[i]); sum += v; squares += v * v }
            }
        }
        let mean = Double(sum) / Double(n)
        return Double(squares) / Double(n) - mean * mean
    }

    /// One region's ratio; nil where it is under 16 px a side or has no detail to judge.
    func ratio(_ box: CullBox) -> Double? {
        func clamp(_ v: Double, _ most: Int) -> Int { min(max(Int(v), 0), most) }
        let x0 = clamp(box.x * Double(width), width), x1 = clamp((box.x + box.width) * Double(width), width)
        let y0 = clamp(box.y * Double(height), height), y1 = clamp((box.y + box.height) * Double(height), height)
        guard x1 - x0 >= 16, y1 - y0 >= 16 else { return nil }
        let c = Self.variance(coarse, halfWidth, x0 / 2, y0 / 2, min(x1 / 2, halfWidth), min(y1 / 2, halfHeight))
        guard c > Self.leastDetail else { return nil }
        return Self.variance(fine, width, x0, y0, x1, y1) / c
    }

    /// A band across a face's eyes. In focus it always holds detail (lashes, the iris's edge), so one with none is not
    /// unknown but blurred past measuring, unless it is too dark to see. Nil where the face is too small.
    func eyes(_ box: CullBox, luma: Double?) -> Double? {
        guard box.width * Double(width) >= 17, box.height * Double(height) >= 17 else { return nil }
        if let r = ratio(box) { return r }
        return (luma ?? 1) < 0.08 ? nil : 0.1
    }

    /// The mean ratio of the sharpest tenth of an 8 × 8 grid over `box`: is anything in here in focus? A blurred
    /// background is not a fault, so the median would be the wrong question.
    func sharpest(in box: CullBox = CullBox(x: 0, y: 0, width: 1, height: 1)) -> Double? {
        let n = 8
        var found: [Double] = []
        for r in 0..<n {
            for c in 0..<n {
                let tile = CullBox(x: box.x + box.width * Double(c) / Double(n), y: box.y + box.height * Double(r) / Double(n),
                                   width: box.width / Double(n), height: box.height / Double(n))
                if let v = ratio(tile) { found.append(v) }
            }
        }
        guard !found.isEmpty else { return nil }
        let top = found.sorted(by: >).prefix(max(1, found.count / 10))
        return top.reduce(0, +) / Double(top.count)
    }
}

extension CullTones {
    init(grey: [UInt8]) {
        var bins = [vImagePixelCount](repeating: 0, count: 256)
        grey.withUnsafeBufferPointer { p in
            guard let base = p.baseAddress, !p.isEmpty else { return }
            var row = vImage_Buffer(data: UnsafeMutableRawPointer(mutating: base), height: 1, width: vImagePixelCount(p.count), rowBytes: p.count)
            _ = vImageHistogramCalculation_Planar8(&row, &bins, vImage_Flags(kvImageNoFlags))
        }
        let n = max(grey.count, 1)
        func percentile(_ p: Double) -> Double {
            var seen = 0
            for (v, c) in bins.enumerated() { seen += Int(c); if Double(seen) >= p * Double(n) { return Double(v) / 255 } }
            return 1
        }
        var mean = 0.0, square = 0.0
        for (v, c) in bins.enumerated() { let x = Double(v) / 255; mean += x * Double(c); square += x * x * Double(c) }
        mean /= Double(n); square /= Double(n)
        self.init(median: percentile(0.5), high: percentile(0.95),
                  clipped: Double(bins[253...].reduce(0, +)) / Double(n), crushed: Double(bins[...3].reduce(0, +)) / Double(n),
                  spread: max(square - mean * mean, 0).squareRoot())
    }
}

// MARK: - judging one picture

enum CullRules {
    /// Eye openings (height over width of Vision's outline). Below `shut` the eye is shut; between the two it is only
    /// where Core Image's detector says so as well. **Not yet measured on photographs**: starting values.
    static let shut = 0.13
    static let narrow = 0.22

    static func isShut(_ f: CullFace) -> Bool {
        let eyes = [f.leftEye, f.rightEye].compactMap { $0 }
        guard !eyes.isEmpty else { return false }
        // Turned well away, one eye is an edge-on sliver and says nothing.
        if let yaw = f.yaw, abs(yaw) > 0.7 { return false }
        let open = eyes.max() ?? 1
        return open < shut || (open < narrow && f.blinkSeen == true)
    }

    static func looksAway(_ f: CullFace) -> Bool {
        if let yaw = f.yaw, abs(yaw) > 0.6 { return true }
        guard !isShut(f), let p = f.pupilOffset else { return false }
        return p > 0.28
    }

    /// The faces the picture is of: within a quarter of the largest one's area, and not a face in a crowd.
    static func subjects(_ m: CullMeasure) -> [CullFace] {
        guard let largest = m.faces.map(\.box.area).max(), largest > 0.0008 else { return [] }
        return m.faces.filter { $0.box.area >= largest / 4 }
    }

    /// The focus the picture is judged by: its people's eyes, else what draws the eye, else its sharpest part. Of
    /// several people the sharpest counts: a wide aperture holds one of them.
    static func focus(_ m: CullMeasure) -> Double? {
        subjects(m).compactMap(\.focus).max() ?? m.subjectFocus ?? m.focus
    }

    static func issues(_ m: CullMeasure) -> [CullIssue] {
        var out: [CullIssue] = []
        let people = subjects(m)
        if let f = focus(m) {
            // A subject saliency chose is a guess: where the rest of the picture is sharp, it is only soft.
            let sure = !people.compactMap(\.focus).isEmpty || (m.focus ?? 0) < FocusMeter.soft
            if f < FocusMeter.missed { out.append(sure ? .missedFocus : .soft) } else if f < FocusMeter.soft { out.append(.soft) }
        } else if m.tones.spread > 0.08 {
            // Tones but no detail anywhere: fog, or a blur past measuring.
            out.append(.soft)
        }
        if !people.isEmpty {
            // One person of a pair blinking spoils it; of a group, a third of them.
            let shut = people.filter(isShut).count
            if shut > 0, people.count <= 2 || shut * 3 >= people.count { out.append(.eyesClosed) }
            else if people.allSatisfy(looksAway) { out.append(.lookingAway) }
        }
        let face = people.compactMap(\.luma).max()
        if m.tones.clipped > 0.25 || (m.tones.clipped > 0.05 && m.tones.median > 0.75) || (face ?? 0) > 0.93 { out.append(.overexposed) }
        else if (m.tones.median < 0.08 && m.tones.high < 0.45) || (face ?? 1) < 0.10 { out.append(.underexposed) }
        return out
    }

    /// 0…1, for ranking pictures of one moment against each other; between unlike pictures it means nothing.
    static func score(_ m: CullMeasure) -> Double {
        func unit(_ v: Double) -> Double { min(max(v, 0), 1) }
        let sharp = unit(((focus(m) ?? 0.1) - 0.1) / 0.6)
        let found = issues(m)
        let exposure = found.contains(.overexposed) || found.contains(.underexposed) ? 0.0 : unit(1 - m.tones.clipped * 4 - m.tones.crushed)
        let taste = unit(((m.aesthetics ?? 0) + 1) / 2)
        let people = subjects(m)
        guard !people.isEmpty else { return sharp * 0.6 + exposure * 0.2 + taste * 0.2 }
        let open = Double(people.filter { !isShut($0) }.count) / Double(people.count)
        let toward = Double(people.filter { !looksAway($0) }.count) / Double(people.count)
        let quality = people.compactMap(\.quality)
        let face = quality.isEmpty ? 0.5 : quality.reduce(0, +) / Double(quality.count)
        return sharp * 0.35 + open * 0.25 + toward * 0.05 + face * 0.2 + exposure * 0.1 + taste * 0.05
    }

    // MARK: several of one moment

    struct Shot: Sendable {
        var key: String
        var time: Date?
        var camera: String?
        var measure: CullMeasure
    }
    struct Judged: Hashable, Sendable {
        var verdict: CullVerdict
        var issues: [CullIssue]
        var score: Double
        /// The group's number where the picture has near-twins, and whether it is the best of them.
        var group: Int?
        var isBest: Bool
    }
    struct Result: Sendable {
        var judged: [String: Judged] = [:]
        /// Groups of two or more, in the order taken; each best first.
        var groups: [[String]] = []
    }

    /// Feature prints this near are one picture taken again: in a burst's seconds, and within a minute. Vision's
    /// revision 2 distances run 0…2. **Not yet measured on photographs**: starting values.
    static let burstSeconds = 3.0, burstDistance = 0.60
    static let nearSeconds = 60.0, nearDistance = 0.35

    static func distance(_ a: [Float], _ b: [Float]) -> Double {
        guard !a.isEmpty, a.count == b.count else { return .infinity }
        var s: Float = 0
        for i in a.indices { let d = a[i] - b[i]; s += d * d }
        return Double(s).squareRoot()
    }

    static func areTwins(_ a: Shot, _ b: Shot) -> Bool {
        guard let s = a.time, let t = b.time, a.camera == b.camera else { return false }
        let gap = abs(t.timeIntervalSince(s))
        guard gap <= nearSeconds else { return false }
        let d = distance(a.measure.print, b.measure.print)
        return d <= (gap <= burstSeconds ? burstDistance : nearDistance)
    }

    static func judge(_ shots: [Shot]) -> Result {
        // By time, then by name: a burst's frames share a second, and its file names count up.
        let order = shots.sorted {
            let a = $0.time ?? .distantPast, b = $1.time ?? .distantPast
            return a != b ? a < b : $0.key.localizedStandardCompare($1.key) == .orderedAscending
        }
        var runs: [[Shot]] = []
        for s in order {
            // Against the run's first as well as its last, so a slow pan does not chain a whole scene together.
            if let run = runs.last, let last = run.last, let first = run.first, areTwins(last, s),
               distance(first.measure.print, s.measure.print) <= burstDistance {
                runs[runs.count - 1].append(s)
            } else { runs.append([s]) }
        }
        var out = Result()
        for run in runs {
            let ranked = run.map { (shot: $0, issues: issues($0.measure), score: score($0.measure)) }.sorted { a, b in
                let x = a.issues.contains(where: \.isFatal), y = b.issues.contains(where: \.isFatal)
                if x != y { return !x }
                return a.score != b.score ? a.score > b.score : a.shot.key < b.shot.key
            }
            let many = ranked.count > 1
            if many { out.groups.append(ranked.map(\.shot.key)) }
            for (i, r) in ranked.enumerated() {
                let fatal = r.issues.contains(where: \.isFatal)
                let verdict: CullVerdict
                if fatal { verdict = many && i == 0 ? .review : .reject }   // the best of a spoilt burst may be all there is
                else if i > 0 || !r.issues.isEmpty { verdict = i == 0 && many ? .pick : .review }
                else { verdict = .pick }
                out.judged[r.shot.key] = Judged(verdict: verdict, issues: r.issues, score: r.score,
                                                group: many ? out.groups.count - 1 : nil, isBest: many && i == 0)
            }
        }
        return out
    }
}

// MARK: - people

/// Who is who. Faces are gathered by the system where it can (`regroup`: macOS 27's `FaceGroupAnalyzer` says which
/// faces are one person), and by how near SFace puts them before that (`add`). Names, joins and "not this person" are
/// the person's, are kept here, and outlast either: a named person is never merged into another by the machine.
struct CullPeople: Codable, Sendable, Equatable {
    struct Person: Codable, Sendable, Equatable, Identifiable {
        var id: UUID
        var name: String = ""
        var hidden = false
        /// The person has said something about them (a name, a join, hidden): the machine adds faces and takes none.
        var kept = false
        /// The unnormalised sum of its faces, whose direction is the person's.
        var sum: [Float]
        /// The faces, by id.
        var faces: [UUID]
    }
    var people: [Person] = []
    /// Faces the person said are not somebody: never put back there.
    var refused: [UUID: Set<UUID>] = [:]

    /// OpenCV's published threshold for two single faces is 0.363. A gathering of many asks more, since one wrong face
    /// draws others in.
    static let same = 0.45
    static let merge = 0.60

    static func cosine(_ a: [Float], _ b: [Float]) -> Double {
        guard a.count == b.count, !a.isEmpty else { return -1 }
        var d: Float = 0, x: Float = 0, y: Float = 0
        for i in a.indices { d += a[i] * b[i]; x += a[i] * a[i]; y += b[i] * b[i] }
        guard x > 0, y > 0 else { return -1 }
        return Double(d / (x * y).squareRoot())
    }

    func person(of face: UUID) -> Person.ID? { people.first { $0.faces.contains(face) }?.id }

    mutating func add(_ faces: [(id: UUID, embedding: [Float])]) {
        var known = Set(people.flatMap(\.faces))
        for f in faces where !known.contains(f.id) {
            known.insert(f.id)
            var best: (i: Int, c: Double)?
            for (i, p) in people.enumerated() where refused[f.id]?.contains(p.id) != true {
                let c = Self.cosine(p.sum, f.embedding)
                if c >= Self.same, c > (best?.c ?? -1) { best = (i, c) }
            }
            if let best { put(f.id, f.embedding, in: best.i) }
            else { people.append(Person(id: UUID(), sum: f.embedding, faces: [f.id])) }
        }
        gather()
    }

    private mutating func put(_ id: UUID, _ e: [Float], in i: Int) {
        if people[i].sum.isEmpty { people[i].sum = e }
        else { for k in people[i].sum.indices where k < e.count { people[i].sum[k] += e[k] } }
        people[i].faces.append(id)
    }

    /// The system's groups, taken whole: each goes to the person most of its faces are already, so people keep their
    /// identity while the system changes its mind. Faces of a person someone named or joined stay; the others follow.
    mutating func regroup(_ groups: [[UUID]], embeddings: [UUID: [Float]]) {
        var home: [UUID: Person.ID] = [:]
        for p in people { for f in p.faces { home[f] = p.id } }
        var at = Dictionary(uniqueKeysWithValues: people.enumerated().map { ($1.id, $0) })
        var taken: Set<Person.ID> = []
        func isKept(_ id: Person.ID) -> Bool { at[id].map { people[$0].kept } ?? false }
        for group in groups.sorted(by: { $0.count > $1.count }) where !group.isEmpty {
            var votes: [Person.ID: Int] = [:]
            for f in group { if let h = home[f] { votes[h, default: 0] += 1 } }
            // An unkept person is one group; a kept one may be several (two groups the person joined).
            let winner = votes.filter { isKept($0.key) || !taken.contains($0.key) }
                .max { a, b in a.value != b.value ? a.value < b.value : (!isKept(a.key) && isKept(b.key)) }?.key
            let target: Person.ID
            if let winner { target = winner } else {
                target = UUID()
                at[target] = people.count
                people.append(Person(id: target, sum: [], faces: []))
            }
            taken.insert(target)
            for f in group where home[f] != target {
                let from = home[f]
                if let from, isKept(from) { continue }
                let e = embeddings[f] ?? []
                if refused[f]?.contains(target) == true {
                    guard from == nil else { continue }
                    let own = Person(id: UUID(), sum: e, faces: [f])
                    at[own.id] = people.count; people.append(own); home[f] = own.id
                    continue
                }
                if let from, let i = at[from] {
                    for k in people[i].sum.indices where k < e.count { people[i].sum[k] -= e[k] }
                    people[i].faces.removeAll { $0 == f }
                }
                put(f, e, in: at[target]!)
                home[f] = target
            }
        }
        people.removeAll { $0.faces.isEmpty && !$0.kept }
    }

    /// Unnamed people who turn out to be one (or a named one) joined.
    private mutating func gather() {
        var i = 0
        while i < people.count {
            var j = i + 1
            while j < people.count {
                let a = people[i], b = people[j]
                let split = a.faces.contains { refused[$0]?.contains(b.id) == true } || b.faces.contains { refused[$0]?.contains(a.id) == true }
                if !split, a.name.isEmpty || b.name.isEmpty, a.hidden == b.hidden, Self.cosine(a.sum, b.sum) >= Self.merge {
                    if a.name.isEmpty, !b.name.isEmpty { people.swapAt(i, j) }
                    join(from: j, into: i)
                    j = i + 1
                } else { j += 1 }
            }
            i += 1
        }
    }

    private mutating func join(from j: Int, into i: Int) {
        let b = people[j]
        people[i].kept = people[i].kept || b.kept
        for k in people[i].sum.indices where k < b.sum.count { people[i].sum[k] += b.sum[k] }
        people[i].faces += b.faces
        people.remove(at: j)
    }

    /// The person says two are one: the first keeps its name, or takes the other's.
    mutating func merge(_ from: Person.ID, into to: Person.ID) {
        guard from != to, let i = people.firstIndex(where: { $0.id == to }), let j = people.firstIndex(where: { $0.id == from }) else { return }
        if people[i].name.isEmpty { people[i].name = people[j].name }
        people[i].kept = true
        join(from: j, into: i)
    }

    mutating func rename(_ id: Person.ID, _ name: String) {
        guard let i = people.firstIndex(where: { $0.id == id }) else { return }
        people[i].name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        people[i].kept = true
    }

    mutating func hide(_ id: Person.ID, _ hidden: Bool) {
        guard let i = people.firstIndex(where: { $0.id == id }) else { return }
        people[i].hidden = hidden
        people[i].kept = true
    }

    /// "Not this person": the face leaves, stands on its own, and is never put back.
    mutating func refuse(_ face: UUID, _ embedding: [Float], from id: Person.ID) {
        guard let i = people.firstIndex(where: { $0.id == id }), people[i].faces.contains(face) else { return }
        refused[face, default: []].insert(id)
        remove([face: embedding])
        people.append(Person(id: UUID(), sum: embedding, faces: [face]))
    }

    /// Faces whose photograph was measured again, or forgotten. A kept person stays, with no face, until the next.
    mutating func remove(_ gone: [UUID: [Float]]) {
        for i in people.indices {
            // The last face gone: the direction is kept, so a named person is found again when the file is measured again.
            let last = people[i].faces.allSatisfy { gone[$0] != nil }
            for f in people[i].faces where !last {
                guard let e = gone[f] else { continue }
                for k in people[i].sum.indices where k < e.count { people[i].sum[k] -= e[k] }
            }
            people[i].faces.removeAll { gone[$0] != nil }
        }
        people.removeAll { $0.faces.isEmpty && !$0.kept }
    }
}

// MARK: - a face laid as SFace expects it

/// Where SFace wants the eyes, the nose's tip and the mouth's corners in its 112 × 112 picture (ArcFace's template, the
/// one OpenCV's `FaceRecognizerSF::alignCrop` uses), and the turn, scale and shift that bring a face's own there.
struct FaceAlignment: Sendable, Equatable {
    static let side = 112
    static let template: [(x: Double, y: Double)] = [(38.2946, 51.6963), (73.5318, 51.5014), (56.0252, 71.7366), (41.5493, 92.3655), (70.7299, 92.2041)]
    /// x′ = a·x − b·y + tx, y′ = b·x + a·y + ty; origins at the top left.
    var a: Double, b: Double, tx: Double, ty: Double

    /// Least squares over the five points, in the template's order; nil where they do not span anything.
    init?(points: [(x: Double, y: Double)]) {
        guard points.count == Self.template.count else { return nil }
        let n = Double(points.count)
        let mx = points.reduce(0) { $0 + $1.x } / n, my = points.reduce(0) { $0 + $1.y } / n
        let ux = Self.template.reduce(0) { $0 + $1.x } / n, uy = Self.template.reduce(0) { $0 + $1.y } / n
        var s = 0.0, p = 0.0, q = 0.0
        for (f, t) in zip(points, Self.template) {
            let x = f.x - mx, y = f.y - my, u = t.x - ux, v = t.y - uy
            s += x * x + y * y; p += x * u + y * v; q += x * v - y * u
        }
        guard s > 1e-6 else { return nil }
        a = p / s; b = q / s
        tx = ux - (a * mx - b * my); ty = uy - (b * mx + a * my)
    }

    func apply(_ x: Double, _ y: Double) -> (x: Double, y: Double) { (a * x - b * y + tx, b * x + a * y + ty) }
}

extension CullBox {
    /// How much two boxes are one: their overlap over their union.
    func overlap(_ o: CullBox) -> Double {
        let w = min(x + width, o.x + o.width) - max(x, o.x), h = min(y + height, o.y + o.height) - max(y, o.y)
        guard w > 0, h > 0 else { return 0 }
        return w * h / (area + o.area - w * h)
    }
}
