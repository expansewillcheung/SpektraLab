//  cull_selftest.swift — culling's rules and people (`Sources/Mac/Culling/CullRules.swift`): the focus ratio on a drawn
//  texture blurred by known amounts, the issues, the best of a burst, and who is gathered with whom.
//  With arguments (`FILE.pgm …`, 8-bit binary), prints each picture's ratio as shot instead.
import Foundation

@main enum CullSelftest {
    static var count = 0, failed = 0
    static func hold(_ ok: Bool, _ what: String) { if ok { count += 1 } else { failed += 1; print("FAIL: \(what)") } }

    /// Noise whose energy is even over octaves, as a photograph's is: value noise summed at halving sizes.
    static func texture(_ w: Int, _ h: Int) -> [Double] {
        var seed: UInt64 = 88172645463325252
        func random() -> Double { seed ^= seed << 13; seed ^= seed >> 7; seed ^= seed << 17; return Double(seed % 10_000) / 10_000 - 0.5 }
        var out = [Double](repeating: 128, count: w * h)
        var cell = 64
        while cell >= 1 {
            let gw = w / cell + 2, gh = h / cell + 2
            let g = (0..<(gw * gh)).map { _ in random() }
            let amount = 60.0 * pow(Double(cell) / 64, 0.3)
            for y in 0..<h {
                for x in 0..<w {
                    let fx = Double(x) / Double(cell), fy = Double(y) / Double(cell), i = Int(fx), j = Int(fy)
                    let u = fx - Double(i), v = fy - Double(j)
                    let a = g[j * gw + i] * (1 - u) + g[j * gw + i + 1] * u, b = g[(j + 1) * gw + i] * (1 - u) + g[(j + 1) * gw + i + 1] * u
                    out[y * w + x] += amount * (a * (1 - v) + b * v)
                }
            }
            cell /= 2
        }
        return out
    }
    static func blur(_ p: [Double], _ w: Int, _ h: Int, _ sigma: Double) -> [Double] {
        guard sigma > 0 else { return p }
        let r = Int((sigma * 3).rounded(.up))
        var k = (-r...r).map { exp(-Double($0 * $0) / (2 * sigma * sigma)) }
        let t = k.reduce(0, +); k = k.map { $0 / t }
        func pass(_ q: [Double], _ dx: Int, _ dy: Int) -> [Double] {
            var o = q
            for y in 0..<h { for x in 0..<w {
                var s = 0.0
                for (i, v) in k.enumerated() { s += v * q[min(max(y + (i - r) * dy, 0), h - 1) * w + min(max(x + (i - r) * dx, 0), w - 1)] }
                o[y * w + x] = s
            } }
            return o
        }
        return pass(pass(p, 1, 0), 0, 1)
    }
    static func bytes(_ p: [Double]) -> [UInt8] { p.map { UInt8(min(max($0.rounded(), 0), 255)) } }

    static let fine = CullTones(median: 0.4, high: 0.8, clipped: 0, crushed: 0, spread: 0.2)
    static func face(_ area: Double = 0.04, focus: Double? = 0.6, eyes: Double = 0.35, blink: Bool? = false, yaw: Double = 0) -> CullFace {
        let side = area.squareRoot()
        return CullFace(id: UUID(), box: CullBox(x: 0.3, y: 0.3, width: side, height: side), focus: focus, leftEye: eyes, rightEye: eyes,
                        blinkSeen: blink, yaw: yaw, pitch: 0, pupilOffset: 0.05, quality: 0.5, luma: 0.5, embedding: nil)
    }
    static func measure(focus: Double? = 0.8, subject: Double? = nil, tones: CullTones = fine, faces: [CullFace] = [], print: [Float] = [1, 0]) -> CullMeasure {
        CullMeasure(width: 2048, height: 1365, focus: focus, subjectFocus: subject, tones: tones, faces: faces, print: print, aesthetics: nil)
    }

    static func main() {
        if CommandLine.arguments.count > 1 {
            for path in CommandLine.arguments.dropFirst() {
                guard let d = FileManager.default.contents(atPath: path) else { continue }
                // "P5\nW H\n255\n" and the bytes.
                let head = d.prefix(64).split(separator: 10, maxSplits: 3)
                let size = String(decoding: head[1], as: UTF8.self).split(separator: " ").compactMap { Int($0) }
                let start = head[0].count + head[1].count + head[2].count + 3
                let grey = [UInt8](d.dropFirst(start)), clock = Date()
                let meter = FocusMeter(grey: grey, width: size[0], height: size[1])
                let v = meter?.sharpest()
                print((path as NSString).lastPathComponent, v.map { String(format: "%.3f", $0) } ?? "nil", String(format: "%.0f ms", Date().timeIntervalSince(clock) * 1000))
            }
            return
        }
        focus(); issues(); bursts(); people()
        print("culling: \(count) passed, \(failed) failed, 0 skipped")
        if failed > 0 { exit(1) }
    }

    static func focus() {
        let w = 512, h = 384, t = texture(w, h)
        func ratio(_ s: Double, contrast: Double = 1) -> Double? {
            FocusMeter(grey: bytes(blur(t, w, h, s).map { 128 + ($0 - 128) * contrast }), width: w, height: h)?.sharpest()
        }
        let sharp = ratio(0) ?? 0, soft = ratio(1.2) ?? 1
        hold(sharp > FocusMeter.soft, "a sharp picture is sharp (\(sharp))")
        hold(soft < FocusMeter.missed, "σ 1.2 px is a missed focus (\(soft))")
        hold((ratio(0.7) ?? 0) < sharp && (ratio(0.7) ?? 0) > soft, "the ratio falls as the blur grows")
        hold(abs((ratio(0, contrast: 0.6) ?? 0) - sharp) / sharp < 0.1, "contrast does not move it")
        hold(FocusMeter(grey: [UInt8](repeating: 90, count: w * h), width: w, height: h)?.sharpest() == nil, "a flat picture says nothing")
        hold(FocusMeter(grey: [], width: w, height: h) == nil, "a short buffer is refused")
        // Half sharp, half blurred: the sharp half is found, and the blurred box is told apart.
        let b = blur(t, w, h, 2)
        var half = t
        for y in 0..<h { for x in (w / 2)..<w { half[y * w + x] = b[y * w + x] } }
        let m = FocusMeter(grey: bytes(half), width: w, height: h)
        hold((m?.sharpest() ?? 0) > FocusMeter.soft, "a blurred background is not a missed focus")
        let blurred = CullBox(x: 0.6, y: 0.2, width: 0.3, height: 0.5)
        hold((m?.eyes(blurred, luma: 0.5) ?? 1) < FocusMeter.missed, "a face in the blur is blurred, detail left in it or not")
        hold((m?.eyes(CullBox(x: 0.1, y: 0.2, width: 0.3, height: 0.5), luma: 0.5) ?? 0) > FocusMeter.soft, "a face in the sharp half is sharp")
        hold(m?.eyes(CullBox(x: 0.6, y: 0.2, width: 0.02, height: 0.02), luma: 0.5) == nil, "a face too small says nothing")
        let dark = FocusMeter(grey: [UInt8](repeating: 4, count: w * h), width: w, height: h)
        hold(dark?.eyes(blurred, luma: 0.02) == nil && dark?.eyes(blurred, luma: 0.5) == 0.1, "too dark to see is not blurred")
        let tones = CullTones(grey: [0, 0, 255, 255])
        hold(tones.clipped == 0.5 && tones.crushed == 0.5 && abs(tones.spread - 0.5) < 1e-9, "tones")
        // vImage's histogram against a count by hand, and a picture with nothing in it.
        let p = bytes(t), sorted = p.sorted(), of = CullTones(grey: p)
        hold(of.median == Double(sorted[(p.count + 1) / 2 - 1]) / 255, "the median is the middle value (\(of.median))")
        hold(of.clipped == Double(p.filter { $0 >= 253 }.count) / Double(p.count) && of.crushed == Double(p.filter { $0 <= 3 }.count) / Double(p.count), "clipped and crushed are counts")
        hold(CullTones(grey: []).clipped == 0, "an empty picture has no tones and does not stop")
    }

    static func issues() {
        func of(_ m: CullMeasure) -> [CullIssue] { CullRules.issues(m) }
        hold(of(measure()).isEmpty, "nothing wrong")
        hold(of(measure(focus: 0.12)) == [.missedFocus], "nothing sharp anywhere")
        hold(of(measure(focus: 0.9, subject: 0.12)) == [.soft], "saliency's guess alone never rejects")
        hold(of(measure(focus: 0.9, faces: [face(focus: 0.12)])) == [.missedFocus], "sharp background, blurred person")
        hold(of(measure(faces: [face(focus: 0.12), face(focus: 0.7)])).isEmpty, "one of two people in focus is enough")
        hold(of(measure(focus: 0.9, faces: [face(focus: nil)])).isEmpty, "a face too small to judge falls back to the picture")
        hold(of(measure(focus: nil)) == [.soft], "tones without detail")
        hold(of(measure(faces: [face(eyes: 0.08)])) == [.eyesClosed], "shut eyes")
        hold(of(measure(faces: [face(eyes: 0.18, blink: true)])) == [.eyesClosed], "narrow and seen shut")
        hold(of(measure(faces: [face(eyes: 0.18, blink: false)])).isEmpty, "narrow eyes are not shut")
        hold(of(measure(faces: [face(eyes: 0.08, yaw: 1)])) == [.lookingAway], "a profile's eye says nothing about shut")
        hold(of(measure(faces: [face(), face(), face(), face(eyes: 0.05)])).isEmpty, "one blink in a group of four")
        hold(of(measure(faces: [face(), face(eyes: 0.05)])) == [.eyesClosed], "one blink of two")
        hold(of(measure(faces: [face(), face(0.004, eyes: 0.05)])).isEmpty, "a passer-by's blink")
        hold(of(measure(tones: CullTones(median: 0.8, high: 1, clipped: 0.1, crushed: 0, spread: 0.2))) == [.overexposed], "over")
        hold(of(measure(tones: CullTones(median: 0.04, high: 0.2, clipped: 0, crushed: 0.3, spread: 0.1))) == [.underexposed], "under")
        hold(of(measure(tones: CullTones(median: 0.05, high: 0.7, clipped: 0, crushed: 0.3, spread: 0.2))).isEmpty, "a lit night is not under")
    }

    static func bursts() {
        let t = Date(timeIntervalSince1970: 1_000_000)
        func shot(_ k: String, _ s: Double, _ m: CullMeasure, camera: String = "A") -> CullRules.Shot { .init(key: k, time: t.addingTimeInterval(s), camera: camera, measure: m) }
        let r = CullRules.judge([
            shot("3.nef", 0, measure(faces: [face(focus: 0.5, eyes: 0.05)])), shot("1.nef", 0, measure(faces: [face(focus: 0.5)])),
            shot("2.nef", 0, measure(faces: [face(focus: 0.7)])), shot("4.nef", 600, measure()),
        ])
        hold(r.groups == [["2.nef", "1.nef", "3.nef"]], "a burst, best first (\(r.groups))")
        hold(r.judged["2.nef"]?.verdict == .pick && r.judged["2.nef"]?.isBest == true, "the best is picked")
        hold(r.judged["1.nef"]?.verdict == .review, "a good twin is left to the person")
        hold(r.judged["3.nef"]?.verdict == .reject, "the blink is rejected")
        hold(r.judged["4.nef"]?.verdict == .pick && r.judged["4.nef"]?.group == nil, "a lone good one is picked")
        let spoilt = CullRules.judge([shot("a", 0, measure(focus: 0.15)), shot("b", 1, measure(focus: 0.12))])
        hold(spoilt.judged["a"]?.verdict == .review && spoilt.judged["b"]?.verdict == .reject, "the best of a spoilt burst is not rejected")
        let apart = CullRules.judge([shot("a", 0, measure(print: [1, 0])), shot("b", 1, measure(print: [0, 1]))])
        hold(apart.groups.isEmpty, "unlike pictures a second apart")
        hold(CullRules.judge([shot("a", 0, measure()), shot("b", 0, measure(), camera: "B")]).groups.isEmpty, "two cameras")
        hold(CullRules.judge([shot("a", 0, measure()), shot("b", 61, measure())]).groups.isEmpty, "over a minute apart")
        let undated = CullRules.Shot(key: "x", time: nil, camera: "A", measure: measure())
        hold(CullRules.judge([undated, CullRules.Shot(key: "y", time: nil, camera: "A", measure: measure())]).groups.isEmpty, "no time, no burst")
        // A slow pan: each like the last, the end unlike the start.
        let pan = (0..<6).map { i in shot("\(i)", Double(i), measure(print: [Float(cos(Double(i) * 0.4)), Float(sin(Double(i) * 0.4))])) }
        hold(CullRules.judge(pan).groups.allSatisfy { $0.count <= 2 }, "a pan is not one burst")
    }

    static func people() {
        func e(_ a: Double) -> [Float] { [Float(cos(a)), Float(sin(a))] }
        var p = CullPeople()
        let a = UUID(), b = UUID(), c = UUID()
        p.add([(a, e(0)), (b, e(0.3)), (c, e(1.5))])
        hold(p.people.count == 2 && p.person(of: a) == p.person(of: b) && p.person(of: c) != p.person(of: a), "two people")
        p.add([(a, e(0))])
        hold(p.people.flatMap(\.faces).count == 3, "a face is counted once")
        let anna = p.person(of: a)!
        p.rename(anna, "  Anna ")
        hold(p.people.first { $0.id == anna }?.name == "Anna", "a name, trimmed")
        p.refuse(b, e(0.3), from: anna)
        hold(p.person(of: b) != anna, "not this person")
        p.add([(UUID(), e(0.1))])
        hold(p.person(of: b) != anna && p.person(of: b) != nil, "and never put back")
        p.merge(p.person(of: c)!, into: anna)
        hold(p.person(of: c) == anna && p.people.first { $0.id == anna }?.name == "Anna", "two made one")
        var q = CullPeople()
        let f = UUID(), g = UUID()
        q.add([(f, e(0))]); let bo = q.person(of: f)!; q.rename(bo, "Bo")
        q.remove([f: e(0)])
        hold(q.people.map(\.name) == ["Bo"] && q.people[0].faces.isEmpty, "a named person outlives the last face")
        q.add([(g, e(0.05))])
        hold(q.person(of: g) == bo, "and is found again")
        q.add([(UUID(), e(3))]); let other = q.people.last!
        q.remove([other.faces[0]: e(3)])
        hold(q.people.count == 1, "an unnamed one does not")
        var named = CullPeople()
        let x = UUID(), y = UUID()
        named.add([(x, e(0)), (y, e(1.3))])
        named.rename(named.person(of: x)!, "X"); named.rename(named.person(of: y)!, "Y")
        named.add((0..<8).map { (UUID(), e(0.65 + Double($0) * 0.001)) })
        hold(Set(named.people.map(\.name)).isSuperset(of: ["X", "Y"]), "two names are never joined by the machine")
        systemGroups()
        let kept = try? JSONDecoder().decode(CullPeople.self, from: JSONEncoder().encode(p))
        hold(kept == p, "kept and read back")
    }

    /// macOS 27's groups laid over people someone has named, joined and corrected.
    static func systemGroups() {
        func id(_ n: Int) -> [UUID] { (0..<n).map { _ in UUID() } }
        let a = id(3), b = id(2), c = id(1)
        var p = CullPeople()
        p.regroup([a, b], embeddings: [:])
        hold(p.people.count == 2 && Set(a.map { p.person(of: $0) }).count == 1, "the system's groups are people")
        let pa = p.person(of: a[0])!, pb = p.person(of: b[0])!
        p.regroup([a + c, b], embeddings: [:])
        hold(p.person(of: c[0]) == pa && p.person(of: b[0]) == pb, "people keep their identity as groups grow")
        p.regroup([a + c + b], embeddings: [:])
        hold(p.people.map(\.id) == [pa], "two groups the system joins are one")
        p.regroup([a + c, b], embeddings: [:])
        hold(p.people.count == 2 && p.person(of: a[0]) == pa && p.person(of: b[0]) != pa, "and parts again when it does")
        p.merge(p.person(of: b[0])!, into: pa)
        p.regroup([a + c, b], embeddings: [:])
        hold(p.people.map(\.id) == [pa], "two the person joined stay joined")
        p.refuse(c[0], [], from: pa)
        p.regroup([a + c, b], embeddings: [:])
        hold(p.person(of: c[0]) != nil && p.person(of: c[0]) != pa, "a refused face is not put back by the system")
        let d = id(2)
        p.regroup([a, b, d, c], embeddings: [:]); p.rename(p.person(of: d[0])!, "Dee")
        p.regroup([a + d, b, c], embeddings: [:])
        hold(p.people.first { $0.name == "Dee" }?.faces.count == 2, "a named person's faces are not taken")
        hold(Set(p.people.flatMap(\.faces)).count == p.people.flatMap(\.faces).count, "a face is one person's")

        // Culling by hand (`CullFlow`): 100 % stands inside the picture, a drag moves it, a click lands where it was made.
        hold(CullCloseUp.origin(0.5, drawn: 1000, pane: 400) == -300 && CullCloseUp.origin(0, drawn: 1000, pane: 400) == 0
             && CullCloseUp.origin(1, drawn: 1000, pane: 400) == -600, "a close look never leaves the picture")
        hold(CullCloseUp.origin(0.1, drawn: 200, pane: 400) == 100, "a picture smaller than its pane stands in the middle")
        let moved = CullCloseUp.dragged(0, by: -50, drawn: 1000, pane: 400)
        hold(CullCloseUp.origin(moved, drawn: 1000, pane: 400) == -50, "a drag from the edge answers at once")
        hold(CullCloseUp.origin(CullCloseUp.dragged(0.5, by: 9000, drawn: 1000, pane: 400), drawn: 1000, pane: 400) == 0, "and stops at the other")
        hold(CullCloseUp.place(x: 150, y: 100, aspect: 1, width: 300, height: 200) == .middle, "the middle of a fitted picture")
        hold(CullCloseUp.place(x: 10, y: 100, aspect: 1, width: 300, height: 200) == nil, "beside the picture is no place in it")
        hold(CullCloseUp.face([CullBox(x: 0, y: 0, width: 0.1, height: 0.1), CullBox(x: 0.4, y: 0.2, width: 0.4, height: 0.4)])
             .map { abs($0.x - 0.6) < 1e-9 && abs($0.y - 0.4) < 1e-9 } == true && CullCloseUp.face([]) == nil, "the largest face is looked at")

        // Keep only this one: the rest rejected, but for the person's own picks; and back.
        var said: [String: CullDecision] = ["b": .pick, "z": .reject]
        let only = CullFlow.keepOnly("a", of: ["a", "b", "c"], decisions: said)
        hold(only.count == 2 && only["a"] == .some(.some(.pick)) && only["c"] == .some(.some(.reject)), "keep only this one spares the person's picks")
        hold(CullFlow.keepOnly("b", of: ["b"], decisions: said).isEmpty, "nothing to change is no step")
        let of = ["a": "g", "b": "g", "c": "g", "e": "h"]
        hold(CullFlow.afterGroup("a", in: ["a", "b", "c", "d"], leader: { of[$0] }) == "d", "past the burst")
        hold(CullFlow.afterGroup("d", in: ["d", "f"], leader: { of[$0] }) == "f" && CullFlow.afterGroup("c", in: ["a", "c"], leader: { of[$0] }) == nil,
             "one alone goes to the next; the last nowhere")
        hold(CullFlow.rival(of: "a", group: ["a", "c", "b"], in: ["a", "b", "c"]) == "c", "compared with the best of the others")
        hold(CullFlow.rival(of: "a", group: ["a", "c"], in: ["x", "a"]) == "x" && CullFlow.rival(of: "a", group: [], in: ["a"]) == nil, "else with its neighbour")

        // Undo and redo, each step answering with its opposite.
        var steps = CullSteps<[String: CullDecision?]>()
        func put(_ d: [String: CullDecision?]) -> [String: CullDecision?] {
            var old: [String: CullDecision?] = [:]
            for (k, v) in d { old.updateValue(said[k], forKey: k); said[k] = v }
            return old
        }
        let first = said
        steps.record(undo: put(only))
        let kept = said
        steps.undo(put); hold(said == first, "undo puts back every decision of the step")
        steps.redo(put); hold(said == kept && steps.undone.isEmpty, "redo does it again")
        steps.undo(put); steps.record(undo: put(["z": .some(.pick)]))
        hold(steps.undone.isEmpty && steps.done.count == 1, "a new step ends what could be redone")

        var trail = LookTrail<Int>()
        trail.opened(1); hold(trail.previous == nil, "the first picture has none before it")
        trail.opened(2); trail.opened(2); hold(trail.previous == 1, "the library and back is no step")
        trail.opened(1); hold(trail.previous == 2, "back and forth")

        // The template turned, scaled and shifted comes back to itself.
        let turn = 0.4, k = 3.0
        let points = FaceAlignment.template.map { t in (x: k * (cos(turn) * t.x - sin(turn) * t.y) + 50, y: k * (sin(turn) * t.x + cos(turn) * t.y) - 20) }
        let al = FaceAlignment(points: points)
        let worst = zip(points, FaceAlignment.template).map { f, t in let q = al!.apply(f.x, f.y); return max(abs(q.x - t.x), abs(q.y - t.y)) }.max()!
        hold(worst < 1e-6, "a face is laid on SFace's template (\(worst))")
        hold(FaceAlignment(points: Array(repeating: (x: 1, y: 1), count: 5)) == nil, "five points in one place are no face")
        let box = CullBox(x: 0, y: 0, width: 0.5, height: 0.5)
        hold(box.overlap(box) == 1 && box.overlap(CullBox(x: 0.5, y: 0, width: 0.5, height: 0.5)) == 0, "overlap")
    }
}
