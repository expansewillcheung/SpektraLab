// auto_selftest.swift — Auto's arithmetic (`AutoRules`): what it suggests, and when it says nothing.
//
//     swiftc -parse-as-library Sources/Mac/Auto/AutoRules.swift tools/auto_selftest.swift -o auto_selftest && ./auto_selftest
//
// Foundation alone: it runs on Linux as on a Mac.

import Foundation

@main enum AutoSelftest {
    nonisolated(unsafe) static var failed = 0
    nonisolated(unsafe) static var passed = 0
    static func hold(_ ok: Bool, _ what: String) { if ok { passed += 1 } else { failed += 1; print("FAILED: \(what)") } }
    static func near(_ a: Double, _ b: Double, _ e: Double, _ what: String) { hold(abs(a - b) <= e, "\(what): \(a), not \(b)") }

    static func scene(_ c: AutoCorrection? = nil, tones: AutoTones = AutoTones(low: -4, middle: -1, high: 1.5), faces: [AutoFace] = [],
                      heat: AutoHeat? = nil, width: Int = 6000, height: Int = 4000, level: Double? = nil, words: [String: Double] = [:],
                      iso: Double? = 200, kelvin: Double? = 5400) -> AutoScene {
        AutoScene(width: width, height: height, isRAW: true, tones: tones, correction: c, faces: faces, heat: heat, subject: nil, level: level,
                  words: words, iso: iso, kelvin: kelvin)
    }
    static func sure(_ ev: Double, red: Double = 0, blue: Double = 0) -> AutoCorrection {
        AutoCorrection(exposure: ev, red: red, blue: blue, exposureSpread: 0.2, redSpread: 0.1, blueSpread: 0.1)
    }
    /// A blob of attention at a point.
    static func heat(_ x: Double, _ y: Double, _ width: Double = 0.07) -> AutoHeat {
        let n = 32
        return AutoHeat(side: n, values: (0..<n * n).map { i in
            let u = (Double(i % n) + 0.5) / Double(n) - x, v = (Double(i / n) + 0.5) / Double(n) - y
            return Float(exp(-(u * u + v * v) / (2 * width * width)))
        })!
    }

    static func main() {
        exposure(); balance(); tones(); films(); crops()
        print("auto_selftest: \(passed) passed, \(failed) failed")
        exit(failed == 0 ? 0 : 1)
    }

    static func exposure() {
        hold(AutoRules.exposure(scene()) == nil, "no model, no exposure")
        hold(AutoRules.exposure(scene(sure(0.1))) == nil, "a tenth of a stop is let be")
        let up = AutoRules.exposure(scene(sure(1.03)))
        near(up?.ev ?? 0, 1.0, 1e-9, "a stop up, to a tenth"); hold(up?.reason == .dark, "because it is dark")
        hold(AutoRules.exposure(scene(sure(-0.8)))?.reason == .bright, "down because it is bright")
        near(AutoRules.exposure(scene(sure(9)))?.ev ?? 0, 3, 1e-9, "never over three stops")
        var unsure = sure(1); unsure.exposureSpread = 1.7
        hold(AutoRules.exposure(scene(unsure)) == nil, "an unsure model changes nothing")
        unsure.exposureSpread = 0.975
        near(AutoRules.exposure(scene(unsure))?.ev ?? 0, 0.5, 1e-9, "a half sure one does half")
        // Highlights.
        let hot = AutoTones(low: -5, middle: -2, high: 2.2)
        near(AutoRules.exposure(scene(sure(2), tones: hot), slide: true)?.ev ?? 0, 0.4, 1e-9, "a slide's highlights hold it back")
        near(AutoRules.exposure(scene(sure(2), tones: hot))?.ev ?? 0, 2, 1e-9, "a negative's do not")
        // Faces: skin is not graded, only rescued.
        func face(_ level: Double) -> AutoFace { AutoFace(box: AutoBox(x: 0.4, y: 0.2, width: 0.2, height: 0.3), level: level, yaw: 0) }
        for level in [-1.7, -1.0, 0, 0.7, 1.3] {
            hold(AutoRules.exposure(scene(sure(0), faces: [face(level)])) == nil, "a face at \(level) stops is let be, light or dark")
        }
        let shade = AutoRules.exposure(scene(sure(0), faces: [face(-2.8)]))
        near(shade?.ev ?? 0, 1.0, 1e-9, "a face in the shade is brought to the band's edge"); hold(shade?.reason == .faceDark, "and says so")
        hold(AutoRules.exposure(scene(sure(0), faces: [face(2.2)]))?.reason == .faceBright, "a burnt face goes down")
        var passer = face(-3); passer.box = AutoBox(x: 0.9, y: 0.4, width: 0.03, height: 0.05)
        hold(AutoRules.exposure(scene(sure(0), faces: [face(0), passer])) == nil, "a passer-by's face sets nothing")
        hold(AutoCorrection(model: [0, 0, .nan, 0, 0, 0]) == nil && AutoCorrection(model: [1]) == nil, "a broken answer is none")
        near(AutoCorrection(model: [0, 0, 0, log(0.25), 0, 0])?.exposureSpread ?? 0, 0.5, 1e-9, "a log variance as a deviation")
        near(AutoCorrection(model: [AutoCorrection.restingEV, 0, 0, 0, 0, 0])?.exposure ?? 9, 0, 1e-9, "what a finished picture is asked for is nothing")
    }

    static func balance() {
        hold(AutoRules.balance(scene(sure(0, red: 0.03, blue: -0.03))) == nil, "a cast nobody sees is let be")
        hold(AutoRules.balance(scene(sure(0, red: -0.5, blue: 0.5)))?.cast == .warm, "less red, more blue: it was warm")
        hold(AutoRules.balance(scene(sure(0, red: 0.5, blue: -0.5)))?.cast == .cool, "the other way: cool")
        hold(AutoRules.balance(scene(sure(0, red: 0.4, blue: 0.4)))?.cast == .green, "both up against green: it was green")
        hold(AutoRules.balance(scene(sure(0, red: -0.4, blue: -0.4)))?.cast == .magenta, "both down: magenta")
        near(AutoRules.angle(red: 0, blue: 0), 0, 1e-6, "grey is no cast")
        // Edit's sliders do what is asked: their gains, on encoded values, in the light's own stops.
        for (r, b) in [(0.3, -0.3), (-0.2, 0.25), (0.1, 0.12), (-0.1, -0.15)] {
            let p = AutoRules.printBalance(AutoBalance(red: r, blue: b, cast: .warm))
            let gr = 1 + 0.18 * p.temperature / 100, gg = 1 - 0.12 * p.tint / 100, gb = 1 - 0.18 * p.temperature / 100
            near(2.2 * log2(gr / gg), r, 0.03, "Edit's red"); near(2.2 * log2(gb / gg), b, 0.03, "Edit's blue")
        }
    }

    static func tones() {
        let grey = AutoTones(linear: [Float](repeating: 0.18, count: 300))!
        near(grey.middle, 0, 1e-3, "mid grey is no stops"); near(grey.chroma, 0, 1e-6, "and has no colour"); near(grey.range, 0, 1e-6, "nor range")
        let red = AutoTones(linear: (0..<100).flatMap { _ in [Float(1), 0, 0] })!
        hold(red.chroma > 0.9 && red.clipped == 1, "a red at the limit")
        hold(AutoTones(linear: []) == nil && AutoTones(linear: [.nan, 0, 0]) == nil, "nothing, and nonsense, are not measured")
    }

    static func films() {
        func top(_ s: AutoScene) -> AutoFilmChoice { AutoRules.films(s)[0] }
        let soft = AutoTones(low: -3, middle: -0.5, high: 1.5, chroma: 0.18), vivid = AutoTones(low: -3, middle: -0.5, high: 2, chroma: 0.36)
        let face = AutoFace(box: AutoBox(x: 0.35, y: 0.2, width: 0.25, height: 0.35), level: 0, yaw: 0)
        let portrait = top(scene(tones: soft, faces: [face], iso: 400))
        hold(["kodak_portra_400", "kodak_portra_160", "fujifilm_pro_400h"].contains(portrait.id) && portrait.reason == .portrait, "a portrait: \(portrait)")
        let land = top(scene(tones: vivid, words: ["mountain": 0.9, "land": 0.9], iso: 100))
        hold(["fujifilm_velvia_100", "kodak_ektar_100"].contains(land.id), "a vivid landscape: \(land)")
        let wide = top(scene(tones: AutoTones(low: -7, middle: -1, high: 2.4, chroma: 0.3), words: ["mountain": 0.9], iso: 100))
        hold(!AutoRules.isSlide(wide.id), "a range no slide holds is not given one: \(wide)")
        let night = top(scene(tones: soft, words: ["street": 0.8, "night_sky": 0.7], iso: 3200, kelvin: 3000))
        hold(["cinestill_800t", "kodak_vision3_500t"].contains(night.id), "lamps at night: \(night)")
        let day = AutoRules.films(scene(tones: soft, words: ["street": 0.8], iso: 200, kelvin: 5500))
        hold(!day.contains { ["cinestill_800t", "kodak_vision3_500t"].contains($0.id) }, "no tungsten film by day: \(day.map(\.id))")
        let fog = AutoRules.films(scene(tones: AutoTones(low: -4, middle: -1, high: 1.5, chroma: 0.03), words: ["street": 0.6], iso: 400))
        hold(["kodak_tri_x_400", "ilford_hp5_plus_400", "fujifilm_neopan_acros_100_ii"].contains(fog[2].id) && fog[2].reason == .monochrome,
             "a picture without colour is offered a black-and-white film, and keeps its colour until that is chosen: \(fog)")
        let crossing = AutoRules.films(scene(tones: soft, words: ["street": 0.8, "people": 0.6], iso: 400))
        hold(!crossing.contains { $0.reason == .portrait }, "people with no face to be seen are no portrait: \(crossing)")
        // Every scene: three, all different, one of them black-and-white, and the same three when asked again.
        var g = SystemRandomNumberGenerator()
        for _ in 0..<500 {
            let s = scene(tones: AutoTones(low: .random(in: -8 ... -2, using: &g), middle: -1, high: .random(in: 0...2.4, using: &g), chroma: .random(in: 0...0.5, using: &g)),
                          faces: Bool.random() ? [face] : [], words: ["mountain": .random(in: 0...1), "street": .random(in: 0...1), "flower": .random(in: 0...1)],
                          iso: Bool.random() ? nil : .random(in: 50...12800), kelvin: Bool.random() ? nil : .random(in: 2200...9000))
            let a = AutoRules.films(s)
            guard Set(a.map(\.id)).count == 3, a == AutoRules.films(s), a.allSatisfy(\.score.isFinite), a[0].score >= a[1].score,
                  a.map({ c in AutoFilm.shelf.first { $0.id == c.id }!.mono }) == [false, false, true] else { hold(false, "three films of any scene: \(s)"); break }
        }
        hold(AutoRules.films(scene(), among: { $0 == "kodak_gold_200" }).map(\.id) == ["kodak_gold_200"], "only stocks the app has")
    }

    static func crops() {
        // Geometry.
        for aspect in [1.5, 1, 2 / 3.0] {
            for angle in [0.0, 1, -3, 7] {
                let k = AutoRules.kept(angle: angle, aspect: aspect)
                func box(_ k: Double) -> AutoBox { AutoBox(x: 0.5 - k / 2, y: 0.5 - k / 2, width: k, height: k) }
                hold(AutoRules.fits(box(k - 1e-6), angle: angle, aspect: aspect), "\(k) of it holds at \(angle)° in \(aspect)")
                hold(angle == 0 || !AutoRules.fits(box(k + 1e-3), angle: angle, aspect: aspect), "and no more does")
            }
        }
        // A picture framed well is let be.
        hold(AutoRules.crops(scene(heat: heat(1 / 3.0, 0.4, 0.16))).isEmpty, "a subject on a third, large: let be")
        // A small subject low in a corner is brought in, and kept.
        let far = AutoRules.crops(scene(heat: heat(0.78, 0.75, 0.05)))
        hold(!far.isEmpty, "a small subject in a corner: something is offered")
        for c in far { hold(heat(0.78, 0.75, 0.05).inside(c.box).mass > 0.9, "and it is in the picture: \(c.box)") }
        // Horizon.
        let crooked = AutoRules.crops(scene(heat: heat(1 / 3.0, 0.4, 0.16), level: 2.13))
        hold(crooked.contains { $0.angle == 2.1 && $0.reason == .level }, "a crooked horizon is levelled")
        hold(AutoRules.crops(scene(heat: heat(1 / 3.0, 0.4, 0.16), level: 0.2)).isEmpty, "a fifth of a degree is let be")
        hold(AutoRules.levelling(scene(level: 15)) == 0, "a picture tilted on purpose is let be")
        // The edges have the last word: a dark band falling 3° to the right.
        func band(_ down: Double) -> AutoEdges {
            let w = 300, h = 200, slope = tan(down * .pi / 180)
            let g: [Float] = (0..<w * h).map { (i: Int) -> Float in
                let edge = 100 + (Double(i % w) - 150) * slope, y = Double(i / w)
                return Float(0.8 - 0.6 * min(max(y - edge, 0), 1))
            }
            return AutoEdges(grey: g, width: w, height: h)!
        }
        var sea = scene(level: 3)
        sea.edges = band(3)
        hold(AutoRules.levelling(sea) == 3, "a turn the edges agree with is made")
        sea.level = -3
        hold(AutoRules.levelling(sea) == 0, "one to the wrong side is not")
        sea.edges = band(0); sea.level = 3
        hold(AutoRules.levelling(sea) == 0, "nor one of a level picture")
        hold(AutoEdges(grey: [Float](repeating: 0.5, count: 900), width: 30, height: 30) == nil, "a picture with no edge has none to ask")
        let close = AutoFace(box: AutoBox(x: 0.3, y: 0.2, width: 0.3, height: 0.45), level: 0, yaw: 0)
        hold(AutoRules.levelling(scene(faces: [close], level: 3)) == 0, "and a close portrait")
        // Whatever is asked: inside the picture, in shape, faces whole.
        var g = SystemRandomNumberGenerator()
        var offered = 0
        for n in 0..<120 {
            let wide = Bool.random(), w = wide ? 6000 : 4000, h = wide ? 4000 : 6000
            let faces = (0..<Int.random(in: 0...3, using: &g)).map { _ -> AutoFace in
                let s = Double.random(in: 0.05...0.3, using: &g)
                return AutoFace(box: AutoBox(x: .random(in: 0...(1 - s), using: &g), y: .random(in: 0...(1 - s), using: &g), width: s, height: s), level: 0, yaw: .random(in: -1...1, using: &g))
            }
            let s = scene(faces: faces, heat: heat(.random(in: 0.1...0.9, using: &g), .random(in: 0.1...0.9, using: &g), .random(in: 0.04...0.2, using: &g)),
                          width: w, height: h, level: Bool.random() ? nil : .random(in: -8...8, using: &g))
            for ratio in [nil, 1.0, 0.8, 16 / 9.0] as [Double?] {
                for c in AutoRules.crops(s, ratio: ratio) {
                    offered += 1
                    guard AutoRules.fits(c.box, angle: c.angle, aspect: s.aspect, slack: 1e-5) else { hold(false, "\(n): outside: \(c)"); return }
                    guard abs(c.box.width * s.aspect / c.box.height - (ratio ?? s.aspect)) < 1e-6 else { hold(false, "\(n): not the shape asked: \(c)"); return }
                    if c.reason != .level {
                        guard faces.allSatisfy({ $0.box.shared(c.box) > 0.999 * $0.box.area }) else { hold(false, "\(n): a face is cut: \(c)"); return }
                    }
                }
            }
        }
        hold(offered > 100, "\(offered) crops of 120 scenes")
        // Taste.
        let two = [AutoCrop(box: .full, angle: 0, reason: .thirds, score: 0.5), AutoCrop(box: AutoBox(x: 0, y: 0, width: 0.8, height: 0.8), angle: 0, reason: .thirds, score: 0.45)]
        hold(AutoRules.ranked(two, taste: [0.1, 0.4], whole: 0.2).first?.box.width == 0.8, "taste orders what the rules allowed")
        hold(AutoRules.ranked(two, taste: [0.1, -0.2], whole: 0.2).count == 1, "and drops what it dislikes")
        hold(AutoRules.ranked(two, taste: [nil, nil], whole: nil) == two, "without it the rules' order stands")
        // The search is quick enough to be asked for on every picture.
        let start = Date()
        _ = AutoRules.crops(scene(heat: heat(0.7, 0.7)))
        print("a search for crops: \(Int(Date().timeIntervalSince(start) * 1000)) ms")
    }
}
