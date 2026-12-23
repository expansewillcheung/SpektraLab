//  AutoAnalyzer.swift — one photograph measured for Auto (`AutoRules`), on this Mac: nothing is downloaded or uploaded.
//
//  | what | by |
//  |---|---|
//  | how far its exposure and its colour are from a published photograph's | Core ML: `AutoTone.mlpackage` (`tools/autotone_train.py`) |
//  | what it is of | Vision: `VNClassifyImageRequest` |
//  | faces, and where they look | Vision: `VNDetectFaceRectanglesRequest` rev 3 |
//  | what draws the eye | Vision: `VNGenerateAttentionBasedSaliencyImageRequest` |
//  | the horizon | Vision: `VNDetectHorizonRequest` |
//  | which of the best few crops looks best | Vision: `VNCalculateImageAestheticsScoresRequest`, from macOS 15 |
//  | the reduction, the averages | Core Image |
//
//  **What is measured is the camera's rendition, not the edit**: a RAW by the app's own recipe (`RawExposure`) with its
//  white balance As Shot, any other file as it is; no film, no crop. So the answer is the photograph's and does not move
//  when a suggestion is applied. Vision is shown it after the exposure the model asks for: a face three stops under is
//  not found.

import CoreGraphics
import CoreImage
import CoreML
import Foundation
import ImageIO
import Vision

/// The model: the scene in linear light, 64 × 64, as six numbers (`AutoCorrection(model:)`).
final class AutoTone: @unchecked Sendable {
    static let side = 64
    /// Nil in a build without the model, or where it does not load: Auto then suggests a film and a crop alone.
    static let shared: AutoTone? = {
        do { return try AutoTone() } catch {
            Log.warn(.library, "auto: the tone model did not load", ["error": Log.words(error)])
            return nil
        }
    }()

    private let model: MLModel
    /// `MLModel` is one caller at a time.
    private let lock = NSLock()

    init(package: URL? = nil, units: MLComputeUnits = .all) throws {
        let compiled: URL
        if let package { compiled = try MLModel.compileModel(at: package) }
        else if let made = Bundle.main.url(forResource: "AutoTone", withExtension: "mlmodelc") { compiled = made }
        else if let raw = Bundle.main.url(forResource: "AutoTone", withExtension: "mlpackage") { compiled = try MLModel.compileModel(at: raw) }
        else { throw CocoaError(.fileNoSuchFile) }
        let configuration = MLModelConfiguration()
        configuration.computeUnits = units
        model = try MLModel(contentsOf: compiled, configuration: configuration)
    }

    /// `scene` is 64 × 64 already, sRGB: given another size Core ML would scale it its own way.
    func numbers(_ scene: CGImage) throws -> [Double] {
        lock.lock()
        defer { lock.unlock() }
        let input = try MLFeatureValue(cgImage: scene, pixelsWide: Self.side, pixelsHigh: Self.side, pixelFormatType: kCVPixelFormatType_32BGRA, options: nil)
        let answer = try model.prediction(from: MLDictionaryFeatureProvider(dictionary: ["scene": input]))
        guard let v = answer.featureValue(for: "correction")?.multiArrayValue else { return [] }
        return (0..<v.count).map { v[$0].doubleValue }
    }
}

enum AutoAnalyzer {
    /// The picture Vision is shown.
    static let longEdge = 1024

    /// Which step had no answer: the log's only clue to a file that is not measured.
    enum Failure: Error { case unreadable(String) }

    /// What one photograph came to. (`CGImage` never changes once made.)
    struct Reading: @unchecked Sendable {
        var scene: AutoScene
        /// The picture as Vision saw it: the crops are shown on it.
        var picture: CGImage
        /// Vision's taste of the whole picture, −1…1.
        var taste: Double?
    }

    private static let linear = CGColorSpace(name: CGColorSpace.extendedLinearSRGB)!
    private static let srgb = CGColorSpace(name: CGColorSpace.sRGB)!
    private static let context = CIContext(options: [.workingColorSpace: linear, .cacheIntermediates: false])

    // MARK: the picture

    /// `url`'s scene in linear light, upright, origin at zero, `longEdge` at most; a RAW's camera white balance with it.
    static func scene(_ url: URL, isRAW: Bool, decode: DecodeSettings, decoder: RawDecoderChoice) throws
        -> (image: CIImage, kelvin: Double?, iso: Double?) {
        if isRAW {
            var asShot = decode
            asShot.setAsShot()
            guard let made = try RawExposure.prepared(url, settings: asShot, longEdge: longEdge, decoder: decoder) else { throw Failure.unreadable("decode") }
            return (atOrigin(made.image), made.asShot.temperature, made.facts.captureISO)
        }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
              let small = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: longEdge,
                  kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceShouldCacheImmediately: true] as [CFString: Any] as CFDictionary)
        else { throw Failure.unreadable("file") }
        let all = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        let exif = all?[kCGImagePropertyExifDictionary] as? [CFString: Any]
        return (CIImage(cgImage: small), nil, (exif?[kCGImagePropertyExifISOSpeedRatings] as? [NSNumber])?.first?.doubleValue)
    }

    private static func atOrigin(_ i: CIImage) -> CIImage {
        let e = i.extent.integral
        return e.origin == .zero ? i : i.transformed(by: .init(translationX: -e.origin.x, y: -e.origin.y))
    }

    /// The scene's pixels, linear sRGB, the top row first.
    struct Pixels {
        var width: Int, height: Int
        /// Red, green, blue and alpha, one after another.
        var values: [Float]

        /// What a render gave, if it gave a picture. **A render that failed can say nothing**, and its buffer, all zero, is
        /// a black photograph to everything after (a cloud Mac, 2026-12-22): but it has no opacity anywhere, which no
        /// picture has. The odd pixel that is not a number would take every mean it is in with it, and is black; a picture
        /// with many of them was not made.
        func checked() throws -> Pixels {
            guard stride(from: 3, to: values.count, by: 4).contains(where: { values[$0] > 0 }) else { throw Failure.unreadable("an empty render") }
            var out = self, odd = 0
            for i in values.indices where !values[i].isFinite { out.values[i] = 0; odd += 1 }
            guard odd * 100 <= values.count else { throw Failure.unreadable("\(odd) of \(values.count) values are no numbers") }
            return out
        }

        /// The mean of a box, normalised; nil where it holds no pixel.
        func mean(_ b: AutoBox) -> SIMD3<Double>? {
            let x0 = max(Int(b.x * Double(width)), 0), x1 = min(Int((b.maxX * Double(width)).rounded(.up)), width)
            let y0 = max(Int(b.y * Double(height)), 0), y1 = min(Int((b.maxY * Double(height)).rounded(.up)), height)
            guard x1 > x0, y1 > y0 else { return nil }
            var sum = SIMD4<Float>(), total = SIMD3<Double>()
            for y in y0..<y1 {
                sum = .zero       // a row at a time: a float holds a row's sum and not a picture's
                for x in x0..<x1 {
                    let i = (y * width + x) * 4
                    sum += SIMD4(values[i], values[i + 1], values[i + 2], 0)
                }
                total += SIMD3(Double(sum.x), Double(sum.y), Double(sum.z))
            }
            return total / Double((x1 - x0) * (y1 - y0))
        }

        /// `side` × `side` triples, each the mean of what it covers.
        func reduced(to side: Int) -> [Float] {
            var out = [Float]()
            out.reserveCapacity(side * side * 3)
            for j in 0..<side {
                for i in 0..<side {
                    let m = mean(AutoBox(x: Double(i) / Double(side), y: Double(j) / Double(side), width: 1 / Double(side), height: 1 / Double(side))) ?? .zero
                    out += [Float(m.x), Float(m.y), Float(m.z)]
                }
            }
            return out
        }
    }

    static func pixels(_ image: CIImage) throws -> Pixels {
        let e = image.extent.integral, w = Int(e.width), h = Int(e.height)
        func rendered() throws -> Pixels {
            // Not a number until it is written: what a failed render leaves out is then seen, and not read as black.
            var px = [Float](repeating: .nan, count: w * h * 4)
            context.render(image, toBitmap: &px, rowBytes: w * 16, bounds: e, format: .RGBAf, colorSpace: linear)
            return try Pixels(width: w, height: h, values: px).checked()
        }
        // Once more, with what Core Image kept let go: a Mac short of memory for one moment has it the next.
        do { return try rendered() } catch {
            context.clearCaches()
            return try rendered()
        }
    }

    /// Linear triples as the 8-bit sRGB picture the model was trained on.
    static func encoded(_ p: [Float], side: Int) -> CGImage? {
        guard p.count == side * side * 3 else { return nil }
        var bytes = [UInt8](repeating: 255, count: side * side * 4)
        for i in 0..<side * side {
            for c in 0..<3 { bytes[4 * i + c] = UInt8((AutoTones.encoded(Double(p[3 * i + c])) * 255).rounded()) }
        }
        return bytes.withUnsafeMutableBytes { b in
            CGContext(data: b.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4, space: srgb,
                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)?.makeImage()
        }
    }

    /// The pixels as a picture, `lift` stops up: from the one render, so what Vision sees is what was measured.
    static func shown(_ p: Pixels, lift: Double) -> CGImage? {
        let gain = Float(exp2(lift)), steps = 4096
        // The curve once, by the square root of the light: fine in the shadows, where it is steep.
        let curve = (0...steps).map { i in UInt8((AutoTones.encoded(pow(Double(i) / Double(steps), 2)) * 255).rounded()) }
        var bytes = [UInt8](repeating: 255, count: p.width * p.height * 4)
        for i in 0..<p.width * p.height {
            for c in 0..<3 {
                let v = min(max(p.values[4 * i + c] * gain, 0), 1)
                bytes[4 * i + c] = curve[Int((v.squareRoot() * Float(steps)).rounded())]
            }
        }
        return bytes.withUnsafeMutableBytes { b in
            CGContext(data: b.baseAddress, width: p.width, height: p.height, bitsPerComponent: 8, bytesPerRow: p.width * 4, space: srgb,
                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)?.makeImage()
        }
    }

    // MARK: measuring

    static func read(_ url: URL, isRAW: Bool, decode: DecodeSettings = DecodeSettings(), decoder: RawDecoderChoice = .system,
                     model: AutoTone? = .shared) throws -> Reading {
        let (image, kelvin, iso) = try scene(url, isRAW: isRAW, decode: decode, decoder: decoder)
        let e = image.extent.integral
        guard e.width >= 16, e.height >= 16 else { throw Failure.unreadable("size \(e)") }
        let light = try pixels(image), small = light.reduced(to: AutoTone.side)
        guard let tones = AutoTones(linear: small) else { throw Failure.unreadable("tones") }
        var out = AutoScene(width: Int(e.width), height: Int(e.height), isRAW: isRAW, tones: tones, iso: iso, kelvin: kelvin)
        if let model, let picture = encoded(small, side: AutoTone.side) {
            do { out.correction = AutoCorrection(model: try model.numbers(picture)) }
            catch { Log.warn(.library, "auto: the tone model did not answer", ["error": Log.words(error)]) }
        }
        // Vision's picture: in the light the model asks for, so that a dark one can be seen into.
        let lift = min(max(out.correction?.exposure ?? 0, -2), 3)
        guard let picture = shown(light, lift: lift) else { throw Failure.unreadable("picture") }

        let handler = VNImageRequestHandler(cgImage: picture, options: [:])
        let faces = VNDetectFaceRectanglesRequest()
        faces.revision = VNDetectFaceRectanglesRequestRevision3
        let saliency = VNGenerateAttentionBasedSaliencyImageRequest(), horizon = VNDetectHorizonRequest(), words = VNClassifyImageRequest()
        // Each by itself: a Mac one of them does not run on still has the others.
        for r in [faces, saliency, horizon, words] as [VNImageBasedRequest] {
            do { try handler.perform([r]) }
            catch { Log.warn(.library, "auto: Vision did not answer", ["request": "\(type(of: r))", "error": Log.words(error)]) }
        }
        out.faces = (faces.results ?? []).map { f in
            let r = f.boundingBox
            let b = AutoBox(x: Double(r.minX), y: Double(1 - r.maxY), width: Double(r.width), height: Double(r.height))
            return AutoFace(box: b, level: level(light, b), yaw: f.yaw?.doubleValue)
        }
        if let s = saliency.results?.first {
            out.heat = heat(s.pixelBuffer)
            // Of the boxes it names the surest; of a picture that is all subject, none.
            out.subject = s.salientObjects?.max { $0.confidence < $1.confidence }.map { o in
                let r = o.boundingBox
                return AutoBox(x: Double(r.minX), y: Double(1 - r.maxY), width: Double(r.width), height: Double(r.height))
            }
        }
        if let h = horizon.results?.first { out.level = turn(h) }
        out.edges = edges(picture)
        for w in words.results ?? [] where w.confidence >= 0.1 { out.words[w.identifier] = Double(w.confidence) }
        return Reading(scene: out, picture: picture, taste: taste(picture))
    }

    /// The turn that levels the picture (`Geometry.angle`, clockwise positive), from Vision's horizon.
    ///
    /// Vision's angle is that turn already: positive where the horizon falls to the right. Its documentation does not say so;
    /// measured on macOS 26 and held by `tools/auto_analyzer_selftest.swift`.
    private static func turn(_ h: VNHorizonObservation) -> Double {
        var d = Double(h.angle) * 180 / .pi
        // A line has no direction: the smaller of the two turns.
        while d > 90 { d -= 180 }
        while d < -90 { d += 180 }
        return d
    }

    /// The picture's edges, from its greys at 512 px.
    static func edges(_ picture: CGImage) -> AutoEdges? {
        let k = min(512 / Double(max(picture.width, picture.height)), 1)
        let w = max(Int((Double(picture.width) * k).rounded()), 1), h = max(Int((Double(picture.height) * k).rounded()), 1)
        guard let grey = CGColorSpace(name: CGColorSpace.genericGrayGamma2_2) else { return nil }
        var bytes = [UInt8](repeating: 0, count: w * h)
        let drawn = bytes.withUnsafeMutableBytes { b -> Bool in
            guard let c = CGContext(data: b.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: grey,
                                    bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            c.interpolationQuality = .high
            c.draw(picture, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        return drawn ? AutoEdges(grey: bytes.map { Float($0) / 255 }, width: w, height: h) : nil
    }

    /// The middle of a face, in stops about mid grey.
    private static func level(_ p: Pixels, _ b: AutoBox) -> Double? {
        p.mean(AutoBox(x: b.x + b.width * 0.25, y: b.y + b.height * 0.25, width: b.width * 0.5, height: b.height * 0.55)).map {
            Foundation.log2(max(0.2126 * $0.x + 0.7152 * $0.y + 0.0722 * $0.z, 1e-4) / 0.18)
        }
    }

    /// Vision's heat map (one float a pixel, the top row first) as `AutoHeat`.
    private static func heat(_ b: CVPixelBuffer) -> AutoHeat? {
        CVPixelBufferLockBaseAddress(b, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(b, .readOnly) }
        guard CVPixelBufferGetPixelFormatType(b) == kCVPixelFormatType_OneComponent32Float, let base = CVPixelBufferGetBaseAddress(b) else { return nil }
        let w = CVPixelBufferGetWidth(b), h = CVPixelBufferGetHeight(b), row = CVPixelBufferGetBytesPerRow(b), side = 32
        guard w >= side, h >= side else { return nil }
        var sums = [Float](repeating: 0, count: side * side)
        for y in 0..<h {
            let line = base.advanced(by: y * row).assumingMemoryBound(to: Float.self)
            for x in 0..<w { sums[y * side / h * side + x * side / w] += line[x] }
        }
        return AutoHeat(side: side, values: sums)
    }

    static func taste(_ picture: CGImage) -> Double? {
        guard #available(iOS 18.0, macOS 15.0, *) else { return nil }
        let r = VNCalculateImageAestheticsScoresRequest()
        guard (try? VNImageRequestHandler(cgImage: picture, options: [:]).perform([r])) != nil else { return nil }
        return r.results?.first.map { Double($0.overallScore) }
    }

    /// A crop of the picture drawn, `longEdge` px at most: what the panel shows, and what Vision's taste is asked of.
    static func drawn(_ c: AutoCrop, of picture: CGImage, longEdge: Int = 512) -> CGImage? {
        let W = Double(picture.width), H = Double(picture.height)
        let w = c.box.width * W, h = c.box.height * H, k = min(Double(longEdge) / max(w, h), 1)
        let ow = max(Int((w * k).rounded()), 1), oh = max(Int((h * k).rounded()), 1)
        guard let ctx = CGContext(data: nil, width: ow, height: oh, bitsPerComponent: 8, bytesPerRow: 0, space: srgb,
                                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        ctx.interpolationQuality = .high
        // The context counts from the bottom, so the crop's clockwise turn undone is a counter-clockwise one there: +angle.
        ctx.translateBy(x: Double(ow) / 2, y: Double(oh) / 2)
        ctx.scaleBy(x: k, y: k)
        ctx.rotate(by: c.angle * .pi / 180)
        ctx.translateBy(x: -c.box.midX * W, y: -(1 - c.box.midY) * H)
        ctx.draw(picture, in: CGRect(x: 0, y: 0, width: W, height: H))
        return ctx.makeImage()
    }

    /// The crops to offer, at the picture's shape or `ratio`.
    static func crops(_ r: Reading, ratio: Double? = nil) -> [AutoCrop] {
        let few = AutoRules.crops(r.scene, ratio: ratio)
        return AutoRules.ranked(few, taste: few.map { c in drawn(c, of: r.picture).flatMap(taste) }, whole: r.taste)
    }

    // MARK: the RAW's white balance

    /// The decode's temperature and tint that add these gains to the camera's own: solved on the decode, as the neutral
    /// eyedropper does (`NeutralPick.decodeBalance`), from the picture's mean. Nil where it cannot be read.
    ///
    /// Newton's method with Broyden's update: the slopes are measured once, then learnt from each step, so it is some six
    /// renders and not twenty. **RAW 9's file is solved on Core Image's own version**: the two take the same numbers for the
    /// same light, and this one has no model to run each time.
    static func decodeBalance(_ b: AutoBalance, url: URL, decode: DecodeSettings, decoder: RawDecoderChoice) -> (temperature: Double, tint: Double)? {
        var settings = decode
        settings.setAsShot()
        let decoder = decoder == .raw9 ? .system : decoder
        guard let first = RawExposure.prepare(url, settings: settings, longEdge: 256, decoder: decoder) else { return nil }
        if decoder == .libraw {
            guard let calibration = first.calibration else { return nil }
            // The grey as this decode shows it: what the gains would make even.
            let grey = CIImage(color: CIColor(red: exp2(-b.red) / 4, green: 0.25, blue: exp2(-b.blue) / 4, colorSpace: linear)!)
            var px = [Float](repeating: 0, count: 4)
            context.render(grey, toBitmap: &px, rowBytes: 16, bounds: CGRect(x: 0, y: 0, width: 1, height: 1), format: .RGBAf, colorSpace: LibRawDecode.linearProPhoto)
            return LibRawDecode.neutral(SIMD3(Double(px[0]), Double(px[1]), Double(px[2])), calibration: calibration)
                .map { ($0.temperature.clamped(to: NeutralPick.temperatureRange), $0.tint.clamped(to: NeutralPick.tintRange)) }
        }
        func mean(_ image: CIImage) -> SIMD2<Double>? {
            let m = image.applyingFilter("CIAreaAverage", parameters: [kCIInputExtentKey: CIVector(cgRect: image.extent)])
            var px = [Float](repeating: 0, count: 4)
            context.render(m, toBitmap: &px, rowBytes: 16, bounds: CGRect(x: 0, y: 0, width: 1, height: 1), format: .RGBAf, colorSpace: linear)
            guard px[0] > 1e-5, px[1] > 1e-5, px[2] > 1e-5 else { return nil }
            return SIMD2(Foundation.log2(Double(px[0] / px[1])), Foundation.log2(Double(px[2] / px[1])))
        }
        guard let start = mean(first.image) else { return nil }
        let goal = start + SIMD2(b.red, b.blue)
        // In mireds: the light's colour is near even in them, and in kelvin it is not.
        var at = SIMD2(1e6 / first.asShot.temperature.clamped(to: NeutralPick.temperatureRange), first.asShot.tint)
        func off(_ p: SIMD2<Double>) -> SIMD2<Double>? {
            settings.setCustom(temperature: 1e6 / p.x, tint: p.y)
            return RawExposure.prepare(url, settings: settings, longEdge: 256, decoder: decoder).flatMap { mean($0.image) }.map { $0 - goal }
        }
        guard var f = off(at), let fx = off(at + SIMD2(12, 0)), let fy = off(at + SIMD2(0, 8)) else { return nil }
        var jx = (fx - f) / 12, jy = (fy - f) / 8       // the slopes, by column
        var best = (at: at, off: max(abs(f.x), abs(f.y)))
        for _ in 0..<5 where best.off > 0.015 {
            let det = jx.x * jy.y - jy.x * jx.y
            guard abs(det) > 1e-9 else { break }
            var step = SIMD2(-(jy.y * f.x - jy.x * f.y) / det, -(jx.x * f.y - jx.y * f.x) / det)
            step.x = step.x.clamped(to: -120...120); step.y = step.y.clamped(to: -60...60)
            var next = at + step
            next.x = next.x.clamped(to: (1e6 / NeutralPick.temperatureRange.upperBound)...(1e6 / NeutralPick.temperatureRange.lowerBound))
            next.y = next.y.clamped(to: NeutralPick.tintRange)
            step = next - at
            let length = step.x * step.x + step.y * step.y
            guard length > 1e-6, let g = off(next) else { break }
            let miss = g - f - (jx * step.x + jy * step.y)
            jx += miss * (step.x / length); jy += miss * (step.y / length)
            at = next; f = g
            let o = max(abs(f.x), abs(f.y))
            if o < best.off { best = (at, o) }
        }
        return ((1e6 / best.at.x).rounded(), best.at.y.rounded())
    }
}
