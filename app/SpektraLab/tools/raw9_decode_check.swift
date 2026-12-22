// raw9_decode_check.swift — Settings' Apple RAW 9 through the app's own decode (`RawExposure.prepare`), over a folder of RAW
// files, against the same decode by the version Core Image opens each file with.
//
// The bars, for a file RAW 9 supports:
// - its facts say RAW 9 made it, and `RawExposure.madeBy` agrees;
// - the frame is the size the library planned (`ImportService.rawSize`'s rule), whole and scaled, with no edge row
//   darker or brighter than the one inside it by more than `edgeBar` (a fractional extent's band);
// - the same picture: log luminance correlated above `correlationBar`, midtones within `exposureBar`, and the mean colour
//   within `colourBar` (RAW 9 decoded Bayer files in the wrong colour in some working spaces, `FrameDecoder`);
// - the linear-space filter is honoured (`CIRAWFilter.linearSpaceFilter`, where the app's lens step is): one that halves
//   the light halves the picture.
// A file RAW 9 does not support is decoded by the other version, bit for bit as if that had been chosen, and told
// (`raw9Verdict`). Times are printed, not judged.

import CoreImage
import Foundation
import SwiftUI

extension Color { init(hexString: String) { self = .gray } }

/// A linear-space filter that halves the light.
final class HalfLight: CIFilter {
    @objc dynamic var inputImage: CIImage?
    override var outputImage: CIImage? {
        inputImage?.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: 0.5, y: 0, z: 0, w: 0), "inputGVector": CIVector(x: 0, y: 0.5, z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: 0.5, w: 0)])
    }
}

@main
struct Raw9DecodeCheck {
    static let correlationBar = 0.97, exposureBar = 0.25, colourBar = 0.12, edgeBar = 0.35
    static let edge = 256
    static let context = CIContext(options: [.workingColorSpace: CGColorSpace(name: CGColorSpace.extendedLinearSRGB)!,
                                             .workingFormat: CIFormat.RGBAh, .cacheIntermediates: false])

    struct Pixels {
        var w: Int, h: Int, px: [Float]
        func y(_ c: Int, _ r: Int) -> Double {
            let i = (r * w + c) * 4
            return 0.2627 * Double(px[i]) + 0.6780 * Double(px[i + 1]) + 0.0593 * Double(px[i + 2])
        }
        var mean: SIMD3<Double> {
            var s = SIMD3<Double>(0, 0, 0)
            for i in 0..<(w * h) { s += SIMD3(Double(px[4 * i]), Double(px[4 * i + 1]), Double(px[4 * i + 2])) }
            return s / Double(w * h)
        }
        func row(_ r: Int) -> Double { (0..<w).reduce(0) { $0 + y($1, r) } / Double(w) }
        func column(_ c: Int) -> Double { (0..<h).reduce(0) { $0 + y(c, $1) } / Double(h) }
    }

    static func render(_ image: CIImage) -> Pixels {
        let e = image.extent.integral, w = Int(e.width), h = Int(e.height)
        var px = [Float](repeating: 0, count: w * h * 4)
        context.render(image, toBitmap: &px, rowBytes: w * 16, bounds: e, format: .RGBAf, colorSpace: RawBlack.space)
        context.clearCaches()
        return Pixels(w: w, h: h, px: px)
    }

    static func compare(_ a: Pixels, _ b: Pixels) -> (correlation: Double, ev: Double) {
        var xs: [Double] = [], ys: [Double] = []
        for r in 0..<min(a.h, b.h) { for c in 0..<min(a.w, b.w) {
            xs.append(log2(max(a.y(c, r), 1e-5))); ys.append(log2(max(b.y(c, r), 1e-5)))
        } }
        let n = Double(xs.count), mx = xs.reduce(0, +) / n, my = ys.reduce(0, +) / n
        var sxy = 0.0, sxx = 0.0, syy = 0.0
        for i in xs.indices { sxy += (xs[i] - mx) * (ys[i] - my); sxx += (xs[i] - mx) * (xs[i] - mx); syy += (ys[i] - my) * (ys[i] - my) }
        let sorted = xs.sorted(), lo = sorted[sorted.count / 5], hi = sorted[sorted.count * 3 / 5]
        let evs = zip(xs, ys).filter { $0.0 >= lo && $0.0 <= hi }.map { $0.1 - $0.0 }.sorted()
        return (sxy / max((sxx * syy).squareRoot(), 1e-12), evs.isEmpty ? 0 : evs[evs.count / 2])
    }

    static func main() {
        setvbuf(stdout, nil, _IOLBF, 0)
        guard RawDecoderChoice.hasRaw9 else { print("raw9_decode_check: this system has no RAW 9 (macOS 27 and a Neural Engine); nothing checked"); return }
        let folder = URL(fileURLWithPath: CommandLine.arguments[1])
        let kinds: Set = ["arw", "nef", "cr2", "cr3", "raf", "rw2", "orf", "dng"]
        let files = (FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil)?.compactMap { $0 as? URL } ?? [])
            .filter { kinds.contains($0.pathExtension.lowercased()) }.sorted { $0.path < $1.path }
        var failures = 0, supported = 0
        var told: [String: Bool] = [:]
        RawExposure.raw9Verdict = { told[$0.lastPathComponent] = $1 }
        print("| file | version | frame | correlation | midtones EV | colour R/G, B/G | edge | time, s (before → RAW 9) |")
        print("|---|---|---|---|---|---|---|---|")
        for url in files {
            let name = url.lastPathComponent
            func fail(_ why: String) { failures += 1; print("FAIL \(name): \(why)") }
            let settings = DecodeSettings()
            func timed(_ d: RawDecoderChoice) -> (RawExposure.Prepared, Pixels, Double)? {
                guard let p = RawExposure.prepare(url, settings: settings, longEdge: edge, decoder: d) else { return nil }
                let t = Date(), px = render(p.image)
                return (p, px, Date().timeIntervalSince(t))
            }
            guard let (_, a, ta) = timed(.system) else { print("| \(name) | not read by Apple | | | | | | |"); continue }
            guard let (made, b, tb) = timed(.raw9) else { fail("RAW 9's choice gives no picture"); continue }
            guard told[name] == true else {
                if told[name] == nil { fail("nothing was told of its support") }
                if a.px != b.px { fail("unsupported, and not the other version's picture") }
                print("| \(name) | \(made.facts.decoderVersion): RAW 9 does not support it | \(b.w) × \(b.h) | | | | | \(String(format: "%.2f", ta)) |")
                continue
            }
            supported += 1
            if !RawExposure.madeBy(.raw9, how: made.how) { fail("made by \(made.how)") }
            let planned = CIRAWFilter(imageURL: url)?.outputImage?.extent.integral.size ?? .zero
            guard let whole = RawExposure.prepare(url, settings: settings, longEdge: nil, decoder: .raw9)?.image else { fail("no whole frame"); continue }
            if whole.extent.size != planned { fail("the frame is \(whole.extent), planned \(planned)") }
            if (a.w, a.h) != (b.w, b.h) { fail("scaled to \(b.w) × \(b.h), not \(a.w) × \(a.h)") }
            let (r, ev) = compare(a, b)
            if r < correlationBar { fail("correlation \(r)") }
            if abs(ev) > exposureBar { fail("midtones \(ev) EV off") }
            let ma = a.mean, mb = b.mean
            let rg = log2((mb.x / mb.y) / (ma.x / ma.y)), bg = log2((mb.z / mb.y) / (ma.z / ma.y))
            if max(abs(rg), abs(bg)) > colourBar { fail("colour R/G \(rg), B/G \(bg) stops off") }
            // Each edge's own row against the one inside it, both as the other version has them.
            func step(_ outer: (Pixels) -> Double, _ inner: (Pixels) -> Double) -> Double {
                log2(max(outer(b), 1e-5) / max(inner(b), 1e-5)) - log2(max(outer(a), 1e-5) / max(inner(a), 1e-5))
            }
            let band = [step({ $0.row(0) }, { $0.row(2) }), step({ $0.row($0.h - 1) }, { $0.row($0.h - 3) }),
                        step({ $0.column(0) }, { $0.column(2) }), step({ $0.column($0.w - 1) }, { $0.column($0.w - 3) })]
                .map(abs).max() ?? 0
            if band > edgeBar { fail("a band at an edge: \(band) stops") }
            // The linear-space filter: half the light.
            if let filter = RawExposure.filter(url, decoder: .raw9)?.filter {
                RawExposure.recipe(filter, settings: settings)
                filter.isLensCorrectionEnabled = false
                let plain = filter.outputImage.map { render(RawExposure.scaled($0, toLongEdge: edge)) }
                filter.linearSpaceFilter = HalfLight()
                let half = filter.outputImage.map { render(RawExposure.scaled($0, toLongEdge: edge)) }
                if let plain, let half {
                    let k = half.mean.y / max(plain.mean.y, 1e-9)
                    if abs(k - 0.5) > 0.05 { fail("linearSpaceFilter: half the light came out \(k)") }
                } else { fail("no picture for the linear-space filter") }
            }
            print(String(format: "| %@ | %@ | %.0f × %.0f | %.4f | %+.3f | %+.3f, %+.3f | %.3f | %.2f → %.2f |", name, made.facts.decoderVersion,
                         whole.extent.width, whole.extent.height, r, ev, rg, bg, band, ta, tb))
        }
        print("raw9_decode_check: \(files.count) files, \(supported) by RAW 9, \(failures) failed")
        exit(failures == 0 && !files.isEmpty ? 0 : 1)
    }
}
