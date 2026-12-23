// auto_analyzer_selftest.swift — Auto on a Mac: the model's numbers, Vision's answers, a RAW's white balance solved, a
// crop drawn where the page would cut it, and a suggestion applied and taken back.
//
//     auto_analyzer_selftest AutoTone.mlpackage PICTURE…
//
// With AUTO_SHEET=<folder> each picture and its crops are written there, to be looked at.
//
// Where Vision has no model to run (some virtual Macs) what it did not answer is counted as skipped, not passed. No
// picture in the repository has a face. Which way a yaw counts was seen once, on three paintings (macOS 26, 2026-12-22):
// positive where the sitter looks to the picture's right, as `AutoFace` has it.

import CoreGraphics
import CoreImage
import Foundation
import ImageIO
import UniformTypeIdentifiers
import Vision

// What AutoAnalyzer asks of the app.
enum LogCategory { case library }
enum Log {
    static func warn(_ c: LogCategory, _ m: String, _ f: [String: Any] = [:]) { print("  log:", m, f) }
    static func words(_ e: Error) -> String { "\(e)" }
}

@main enum AutoAnalyzerSelftest {
    nonisolated(unsafe) static var failed = 0
    nonisolated(unsafe) static var passed = 0
    nonisolated(unsafe) static var skipped = 0
    static func hold(_ ok: Bool, _ what: String) { if ok { passed += 1 } else { failed += 1; print("FAILED: \(what)") } }
    static func skip(_ what: String) { skipped += 1; print("skipped: \(what)") }

    /// PyTorch's answer to the picture drawn in `reference()` (`tools/autotone_train.py` prints it).
    static let reference: [Double] = [0.1303, -0.1413, -0.0383, -1.4499, -2.4505, -2.3283]

    static let srgb = CGColorSpace(name: CGColorSpace.sRGB)!

    static func image(_ w: Int, _ h: Int, _ at: (Int, Int) -> (Double, Double, Double)) -> CGImage {
        var px = [UInt8](repeating: 255, count: w * h * 4)
        for y in 0..<h {
            for x in 0..<w {
                let c = at(x, y), i = (y * w + x) * 4
                px[i] = UInt8(min(max(c.0, 0), 255)); px[i + 1] = UInt8(min(max(c.1, 0), 255)); px[i + 2] = UInt8(min(max(c.2, 0), 255))
            }
        }
        return px.withUnsafeMutableBytes {
            CGContext(data: $0.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: srgb,
                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!.makeImage()!
        }
    }
    static func write(_ i: CGImage, _ url: URL, _ type: UTType = .png) {
        guard let d = CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(d, i, nil)
        CGImageDestinationFinalize(d)
    }

    static func main() throws {
        let arguments = Array(CommandLine.arguments.dropFirst())
        guard let package = arguments.first else { print("auto_analyzer_selftest AutoTone.mlpackage PICTURE…"); exit(2) }
        let model = try AutoTone(package: URL(fileURLWithPath: package), units: .cpuOnly)
        try numbers(model)
        try renders()
        words()
        crops()
        edits()
        try horizons(model)
        let pictures = arguments.dropFirst().map { URL(fileURLWithPath: $0) }
        for p in pictures { photograph(p, model) }
        for p in pictures where p.lastPathComponent.hasPrefix("level-") { try turned(p, model) }
        if let plain = pictures.first(where: { $0.pathExtension.lowercased() == "jpg" }) { try spoiled(plain, model) }
        print("auto_analyzer: \(passed) passed, \(failed) failed, \(skipped) skipped")
        exit(failed == 0 ? 0 : 1)
    }

    static func numbers(_ model: AutoTone) throws {
        let v = try model.numbers(image(64, 64) { x, y in (Double((x * 3 + y) % 256), Double((x + y * 2) % 256), Double((x * y / 16) % 256)) })
        print("model: \(v.map { ($0 * 1000).rounded() / 1000 })")
        hold(v.count == reference.count && zip(v, reference).allSatisfy { abs($0 - $1) < 0.04 }, "the Core ML package gives PyTorch's numbers: \(v) for \(reference)")
    }

    /// A render that came to nothing is refused, and a black photograph is not.
    static func renders() throws {
        func gives(_ px: [Float]) -> AutoAnalyzer.Pixels? { try? AutoAnalyzer.Pixels(width: 20, height: 10, values: px).checked() }
        hold(gives([Float](repeating: 0, count: 800)) == nil, "a buffer no render wrote to is no picture")
        let black = (0..<800).map { i in Float(i % 4 == 3 ? 1 : 0) }
        hold(gives(black) != nil, "a black photograph is one")
        var odd = black; odd[40] = .nan
        hold(gives(odd)?.values[40] == 0, "one pixel that is no number is black")
        hold(gives(black.map { $0 == 0 ? .nan : $0 }) == nil, "a picture of them is refused")
        // The render itself: the right values, the top row first, and the picture made of them.
        let drawn = image(40, 20) { _, y in y < 10 ? (255, 0, 0) : (0, 0, 188) }
        let p = try AutoAnalyzer.pixels(CIImage(cgImage: drawn))
        let top = p.mean(AutoBox(x: 0, y: 0, width: 1, height: 0.4)) ?? .zero, foot = p.mean(AutoBox(x: 0, y: 0.6, width: 1, height: 0.4)) ?? .zero
        hold(abs(top.x - 1) < 0.01 && abs(top.z) < 0.01 && abs(foot.z - 0.503) < 0.01 && abs(foot.x) < 0.01, "a render's values: \(top), \(foot)")
        guard let again = AutoAnalyzer.shown(p, lift: -1) else { return hold(false, "the pixels make a picture") }
        let half = try AutoAnalyzer.pixels(CIImage(cgImage: again)).mean(AutoBox(x: 0, y: 0, width: 1, height: 0.4)) ?? .zero
        hold(abs(half.x - 0.5) < 0.01, "a stop down is half the light: \(half.x)")
    }

    static func words() {
        guard let known = try? VNClassifyImageRequest().supportedIdentifiers(), !known.isEmpty else { return skip("Vision's words") }
        let asked = AutoRules.Kind.allCases.flatMap(\.words), unknown = asked.filter { !known.contains($0) }
        hold(unknown.isEmpty, "Vision knows every word asked for; not \(unknown)")
        if !unknown.isEmpty { print("  Vision's words: \(known.sorted().joined(separator: " "))") }
    }

    /// A crop is drawn where `Geometry` would cut it: a dot in the picture lands where the page's own map says.
    static func crops() {
        let w = 600, h = 400, dot = (x: 390.0, y: 130.0)
        let picture = image(w, h) { x, y in hypot(Double(x) + 0.5 - dot.x, Double(y) + 0.5 - dot.y) < 7 ? (255, 255, 255) : (0, 0, 0) }
        let size = CGSize(width: w, height: h)
        for angle in [0.0, 5, -5] {
            let c = AutoCrop(box: AutoBox(x: 0.3, y: 0.15, width: 0.55, height: 0.6), angle: angle, reason: .thirds, score: 0)
            let g = AutoSuggestion.geometry(c, .free, on: FrameEdit(), size: size)
            hold(g.fits(in: size) && abs(g.crop.width - 0.55) < 1e-6, "the page takes the crop as it is at \(angle)°")
            guard let out = AutoAnalyzer.drawn(c, of: picture), let grey = mass(out) else { hold(false, "a crop is drawn"); continue }
            let want = g.outputPoint(forSource: CGPoint(x: dot.x / Double(w), y: dot.y / Double(h)), imageSize: size)
            hold(abs(grey.x - want.x) < 0.012 && abs(grey.y - want.y) < 0.012, "the dot at \(angle)°: \(grey), the page puts it at \(want)")
        }
        // Every crop the rules make holds in the page's own terms.
        for aspect in [CGSize(width: 6000, height: 4000), CGSize(width: 3000, height: 4000)] {
            for level in [nil, 3.0, -2.2] as [Double?] {
                var s = AutoScene(width: Int(aspect.width), height: Int(aspect.height), isRAW: true, tones: AutoTones(low: -4, middle: -1, high: 1))
                s.level = level
                // One bright spot, low on the right; in steps, for the compiler.
                let spot: [Float] = (0..<1024).map { (i: Int) -> Float in
                    let dx = Double(i % 32) - 25, dy = Double(i / 32) - 24
                    let far: Double = dx * dx + dy * dy
                    return Float(exp(-far / 8))
                }
                s.heat = AutoHeat(side: 32, values: spot)
                for c in AutoRules.crops(s) {
                    let g = AutoSuggestion.geometry(c, .original, on: FrameEdit(), size: aspect)
                    hold(g.fits(in: aspect, epsilon: 1e-4) && abs(g.crop.width - c.box.width) < 2e-3, "a crop of \(aspect) at \(c.angle)° holds")
                }
            }
        }
    }
    static func mass(_ i: CGImage) -> (x: Double, y: Double)? {
        guard let data = i.dataProvider?.data, let p = CFDataGetBytePtr(data) else { return nil }
        var m = 0.0, sx = 0.0, sy = 0.0
        for y in 0..<i.height { for x in 0..<i.width { let v = Double(p[y * i.bytesPerRow + x * 4]); m += v; sx += v * (Double(x) + 0.5); sy += v * (Double(y) + 0.5) } }
        return m > 0 ? (sx / m / Double(i.width), sy / m / Double(i.height)) : nil
    }

    /// Applied, it is seen to be; taken back, the edit is what it was, byte for byte; and nothing else is touched.
    static func edits() {
        let size = CGSize(width: 6000, height: 4000)
        var was = FrameEdit()
        was.params.exposureCompensationEV = 0.3
        was.params.printBrightnessStops = 0.5
        was.params.autoExposure = true
        was.decode.lensCorrection = true
        was.adjustments[.temperature] = 12
        was.geometry = Geometry().straightened(to: 1, in: size)
        let coder = JSONEncoder()
        coder.outputFormatting = .sortedKeys
        func json(_ e: FrameEdit) -> Data { (try? coder.encode(e)) ?? Data() }
        let all: [AutoSuggestion] = [.exposure(0.8), .decodeBalance(temperature: 4800, tint: 6), .printBalance(temperature: -20, tint: 5), .film("kodak_gold_200"),
                                     .crop(AutoCrop(box: AutoBox(x: 0.2, y: 0.2, width: 0.7, height: 0.7), angle: 1.5, reason: .thirds, score: 0), .original)]
        for s in all {
            var e = was
            hold(!s.isApplied(e, size: size), "\(s.kind) is not there before")
            s.apply(to: &e, size: size)
            hold(s.isApplied(e, size: size), "\(s.kind) is there once applied")
            hold(e.params.printBrightnessStops == 0.5 && e.decode.lensCorrection, "\(s.kind) leaves the rest")
            let again = e
            s.apply(to: &e, size: size)
            hold(json(e) == json(again), "\(s.kind) twice is once")
            AutoSuggestion.take(s.kind, of: was, into: &e)
            hold(json(e) == json(was), "\(s.kind) taken back is the edit as it was")
        }
        var turned = FrameEdit(); turned.geometry.quarterTurns = 1
        hold(AutoSuggestion.refusal(.crop, turned, monochrome: false) == .turned, "no crop of a turned picture")
        hold(AutoSuggestion.refusal(.balance, FrameEdit(), monochrome: true) == .monochrome, "no white balance for a black-and-white film")
        var off = FrameEdit(); off.setAppliesFilm(false)
        hold(AutoSuggestion.refusal(.film, off, monochrome: false) == .filmOff && AutoSuggestion.refusal(.crop, off, monochrome: false) == nil, "with the film off, no film, but a crop")
    }

    /// A sea under a sky, tilted: the turn that levels it. What Vision does not see is skipped; what it does see is right.
    static func horizons(_ model: AutoTone) throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("auto-horizons-\(ProcessInfo.processInfo.processIdentifier)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        for down in [4.0, -4.0, 2.0] {      // degrees the horizon falls to the right: the turn wanted
            let slope = tan(down * .pi / 180), url = folder.appendingPathComponent("h\(down).png")
            // Grain without a pattern: Vision finds the lines of one (a sea of drawn waves was levelled by the waves).
            var g = UInt64(7)
            func grain() -> Double {
                g ^= g << 13; g ^= g >> 7; g ^= g << 17
                return Double(g % 17) - 8
            }
            write(image(900, 600) { x, y in
                let line = 280 + (Double(x) - 450) * slope, n = grain()
                // The line's own row is a mixture, as a lens draws it: a hard one is a staircase of level steps.
                let t = Double(y) / 300, sea = min(max(Double(y) + 0.5 - line, 0), 1), sky = 1 - sea
                let r = sky * (120 + 90 * t + n * 0.3) + sea * (28 + n)
                let g = sky * (165 + 60 * t + n * 0.3) + sea * (62 + n)
                let b = sky * (225 + 20 * t) + sea * (92 + n)
                return (r, g, b)
            }, url)
            try levelled(url, by: down, "a drawn horizon falling \(down)°", model)
        }
    }

    /// A photograph known to be level (its name begins "level-"), turned by hand: levelled by as much, or let be.
    static func turned(_ url: URL, _ model: AutoTone) throws {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil), let whole = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            return hold(false, "\(url.lastPathComponent) is read")
        }
        for down in [3.0, -3.0] {
            // A crop turned anticlockwise shows its picture turned clockwise: its horizon falls to the right.
            let c = AutoCrop(box: AutoBox(x: 0.12, y: 0.12, width: 0.76, height: 0.76), angle: -down, reason: .level, score: 0)
            let to = FileManager.default.temporaryDirectory.appendingPathComponent("auto-turned-\(ProcessInfo.processInfo.processIdentifier).png")
            defer { try? FileManager.default.removeItem(at: to) }
            guard let picture = AutoAnalyzer.drawn(c, of: whole, longEdge: 1024) else { hold(false, "it is turned"); continue }
            write(picture, to)
            try levelled(to, by: down, "\(url.lastPathComponent) falling \(down)°", model)
        }
    }

    static func levelled(_ url: URL, by down: Double, _ what: String, _ model: AutoTone) throws {
        let s = try AutoAnalyzer.read(url, isRAW: false, model: model).scene, turn = AutoRules.levelling(s)
        let gain = s.edges.map { $0.upright(after: down) / $0.upright(after: 0) } ?? .nan
        print("\(what): Vision \(s.level.map { "\($0)" } ?? "none"), turn \(turn), the edges for it \(gain)")
        hold(gain > 1, "\(what): more edges are upright after the right turn")
        if turn == 0 { return skip("\(what): no turn suggested") }
        hold(abs(turn - down) < 1.2, "\(what) is levelled by \(turn)")
    }

    static func photograph(_ url: URL, _ model: AutoTone) {
        let name = url.lastPathComponent, raw = !["jpg", "jpeg", "png", "heic", "tif"].contains(url.pathExtension.lowercased())
        do {
            let start = Date()
            let r = try AutoAnalyzer.read(url, isRAW: raw, model: model), took = Date().timeIntervalSince(start)
            let s = r.scene, crops = AutoAnalyzer.crops(r)
            let top = s.words.sorted { $0.value > $1.value }.prefix(6).map { "\($0.key) \(Int($0.value * 100))" }
            print(String(format: "%@: %d × %d, %d ms, %.0f K, ISO %.0f, tones %.1f / %.1f / %.1f, chroma %.2f", name, s.width, s.height, Int(took * 1000),
                         s.kelvin ?? 0, s.iso ?? 0, s.tones.low, s.tones.middle, s.tones.high, s.tones.chroma))
            if let c = s.correction { print(String(format: "  model: %+.2f ± %.2f EV, red %+.2f ± %.2f, blue %+.2f ± %.2f", c.exposure, c.exposureSpread, c.red, c.redSpread, c.blue, c.blueSpread)) }
            print("  exposure \(AutoRules.exposure(s).map { "\($0.ev) \($0.reason)" } ?? "as it is"), balance \(AutoRules.balance(s).map { "\($0.cast)" } ?? "as it is")")
            print("  films \(AutoRules.films(s).map { "\($0.id) (\($0.reason))" })")
            print("  words \(top), faces \(s.faces.map { String(format: "%.2f yaw %.2f level %.1f", $0.box.area, $0.yaw ?? 9, $0.level ?? 9) }), horizon \(s.level ?? .nan), taste \(r.taste ?? .nan)")
            for c in crops { print(String(format: "  crop %.2f %.2f %.2f × %.2f at %.1f°, %@, %.2f", c.box.x, c.box.y, c.box.width, c.box.height, c.angle, c.reason.rawValue, c.score)) }
            hold(s.correction != nil, "\(name): the model answered")
            hold(max(s.width, s.height) <= AutoAnalyzer.longEdge && min(r.picture.width, r.picture.height) > 100, "\(name): the picture's size")
            if s.heat == nil { skip("\(name): no saliency here") }
            if s.words.isEmpty { skip("\(name): no words here") }
            hold(AutoRules.films(s).count == 3, "\(name): three films")
            if raw { balanced(url) }
            if let to = ProcessInfo.processInfo.environment["AUTO_SHEET"] {
                let folder = URL(fileURLWithPath: to)
                write(r.picture, folder.appendingPathComponent(name + ".0.jpg"), .jpeg)
                for (i, c) in crops.enumerated() { AutoAnalyzer.drawn(c, of: r.picture).map { write($0, folder.appendingPathComponent(name + ".\(i + 1)-\(c.reason).jpg"), .jpeg) } }
            }
        } catch {
            // Core Image knows some cameras only from a later system on; the page cannot open such a file there either.
            if raw, RawExposure.prepare(url, settings: DecodeSettings(), longEdge: 256, decoder: .system) == nil {
                return skip("\(name): this system's Core Image does not read it")
            }
            hold(false, "\(name) is read: \(error)")
        }
    }

    /// The RAW's temperature and tint solved for a cast do take that cast out of the decode.
    static func balanced(_ url: URL) {
        func ratios(_ d: DecodeSettings) -> SIMD2<Double>? {
            guard let made = RawExposure.prepare(url, settings: d, longEdge: 256) else { return nil }
            return (try? AutoAnalyzer.pixels(made.image))?.mean(.full).map { SIMD2(log2($0.x / $0.y), log2($0.z / $0.y)) }
        }
        var d = DecodeSettings()
        guard let before = ratios(d) else { return hold(false, "\(url.lastPathComponent) is decoded") }
        for (red, blue) in [(-0.35, 0.35), (0.2, -0.3)] {
            let start = Date()
            guard let wb = AutoAnalyzer.decodeBalance(AutoBalance(red: red, blue: blue, cast: .warm), url: url, decode: DecodeSettings(), decoder: .system) else {
                hold(false, "\(url.lastPathComponent): a balance is found"); continue
            }
            let took = Int(Date().timeIntervalSince(start) * 1000)
            d.setCustom(temperature: wb.temperature, tint: wb.tint)
            guard let after = ratios(d) else { continue }
            let got = after - before
            print(String(format: "  asked %+.2f %+.2f: %.0f K, tint %+.0f gives %+.2f %+.2f (%d ms)", red, blue, wb.temperature, wb.tint, got.x, got.y, took))
            hold(abs(got.x - red) < 0.05 && abs(got.y - blue) < 0.05, "\(url.lastPathComponent): the cast asked for is the cast made")
        }
    }

    /// A photograph two stops under and too warm, against itself: the model asks for the difference.
    static func spoiled(_ url: URL, _ model: AutoTone) throws {
        let whole = try AutoAnalyzer.scene(url, isRAW: false, decode: DecodeSettings(), decoder: .system).image
        let small = try AutoAnalyzer.pixels(whole).reduced(to: AutoTone.side)
        func asked(_ r: Float, _ g: Float, _ b: Float) throws -> AutoCorrection {
            var p = small
            for i in stride(from: 0, to: p.count, by: 3) { p[i] *= r; p[i + 1] *= g; p[i + 2] *= b }
            return AutoCorrection(model: try model.numbers(AutoAnalyzer.encoded(p, side: AutoTone.side)!))!
        }
        let as0 = try asked(1, 1, 1), dark = try asked(0.25, 0.25, 0.25), warm = try asked(1.3, 1, 0.7)
        print(String(format: "spoiled: two stops under asks %+.2f more; red +0.38 blue −0.51 asks %+.2f and %+.2f", dark.exposure - as0.exposure, warm.red - as0.red, warm.blue - as0.blue))
        hold(abs(dark.exposure - as0.exposure - 2) < 0.6, "two stops under is seen as about two")
        hold(warm.red - as0.red < -0.15 && warm.blue - as0.blue > 0.2, "a warm cast is seen as one")
    }
}
