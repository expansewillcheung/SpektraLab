//  CullAnalyzer.swift — one photograph measured for culling, on this Mac: nothing is downloaded or uploaded.
//
//  | what | by |
//  |---|---|
//  | faces, their eyes, where they look | Vision: `VNDetectFaceRectanglesRequest` rev 3 (yaw, pitch), `VNDetectFaceLandmarksRequest` rev 3 |
//  | a face's quality | Vision: `VNDetectFaceCaptureQualityRequest` rev 3 |
//  | what draws the eye, where there is no face | Vision: `VNGenerateAttentionBasedSaliencyImageRequest` |
//  | the same picture again | Vision: `VNGenerateImageFeaturePrintRequest` rev 2 |
//  | taste, among pictures of one moment | Vision: `VNCalculateImageAestheticsScoresRequest`, from macOS 15 |
//  | a blink, where the eyes are only narrow | Core Image: `CIDetector`'s `CIDetectorEyeBlink` |
//  | who | Core ML: `SFace.mlpackage` (`FaceEmbedder`), and macOS 27's Media Intelligence (`CullFaceGroups`) |
//  | focus, exposure | `FocusMeter`, `CullTones`: the system has no measure of either |
//
//  Vision's revisions are pinned, as `SubjectFinder`'s are: the thresholds in `CullRules` are of these.
//
//  What is measured is the picture at `longEdge`: for a RAW its camera's embedded preview (no develop), decoded only
//  where that preview is under half that. A missed focus of a pixel or two in a 60 MP original is not seen at 2,048 px;
//  it is not seen in a print of that size either.

import CoreImage
import CoreML
import Foundation
import ImageIO
import UniformTypeIdentifiers
import Vision

enum CullAnalyzer {
    static let longEdge = 2048

    enum Failure: Error { case unreadable }

    /// Concurrent, and not the cooperative pool: a request waits on the Neural Engine, and a pool thread must not.
    private static let queue = DispatchQueue(label: "culling.measure", qos: .userInitiated, attributes: .concurrent)

    static func off<T: Sendable>(_ body: @escaping @Sendable () throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { done in
            queue.async { done.resume(with: Result { try autoreleasepool { try body() } }) }
        }
    }

    // MARK: the picture

    /// `url` upright, at most `longEdge` px on its long side.
    static func picture(_ url: URL, longEdge: Int = longEdge) throws -> CGImage {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary)
        else { throw Failure.unreadable }
        let isRAW = (CGImageSourceGetType(source) as String?).flatMap { UTType($0) }?.conforms(to: .rawImage) ?? false
        let options: [CFString: Any] = [
            (isRAW ? kCGImageSourceCreateThumbnailFromImageIfAbsent : kCGImageSourceCreateThumbnailFromImageAlways): true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: longEdge,
        ]
        let made = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        if isRAW, made.map({ max($0.width, $0.height) < longEdge / 2 }) ?? true, let raw = ImportService.rawDecoded(url, longEdge: longEdge) { return raw }
        guard let made else { throw Failure.unreadable }
        return made
    }

    /// `url` upright at its own size, for a look at its pixels: a RAW's embedded picture where that is most of the RAW's
    /// size (many cameras embed one as large as the RAW), else the RAW decoded, which takes longer.
    static func whole(_ url: URL) throws -> CGImage {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let w = properties[kCGImagePropertyPixelWidth] as? Int, let h = properties[kCGImagePropertyPixelHeight] as? Int, max(w, h) > 0
        else { throw Failure.unreadable }
        let long = max(w, h)
        let isRAW = (CGImageSourceGetType(source) as String?).flatMap { UTType($0) }?.conforms(to: .rawImage) ?? false
        let options: [CFString: Any] = [
            (isRAW ? kCGImageSourceCreateThumbnailFromImageIfAbsent : kCGImageSourceCreateThumbnailFromImageAlways): true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: long,
        ]
        let made = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        if isRAW, made.map({ max($0.width, $0.height) < long * 9 / 10 }) ?? true, let raw = ImportService.rawDecoded(url, longEdge: long) { return raw }
        guard let made else { throw Failure.unreadable }
        return made
    }

    /// 8-bit grey, top row first.
    static func greyed(_ image: CGImage) -> [UInt8]? {
        let w = image.width, h = image.height
        guard let space = CGColorSpace(name: CGColorSpace.genericGrayGamma2_2) else { return nil }
        var out = [UInt8](repeating: 0, count: w * h)
        let drawn = out.withUnsafeMutableBytes { p -> Bool in
            guard let c = CGContext(data: p.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: space,
                                    bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            c.interpolationQuality = .none
            c.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        return drawn ? out : nil
    }

    // MARK: measuring

    static func measure(_ url: URL) throws -> CullMeasure {
        let image = try picture(url)
        guard let grey = greyed(image) else { throw Failure.unreadable }
        let size = CGSize(width: image.width, height: image.height)
        let handler = VNImageRequestHandler(cgImage: image, options: [:])

        let rectangles = VNDetectFaceRectanglesRequest()
        rectangles.revision = VNDetectFaceRectanglesRequestRevision3
        let saliency = VNGenerateAttentionBasedSaliencyImageRequest()
        let print = VNGenerateImageFeaturePrintRequest()
        print.revision = VNGenerateImageFeaturePrintRequestRevision2
        try handler.perform([rectangles, saliency, print])
        // Asked by itself: a Mac the model does not run on refuses it, and the rest still stands.
        var aesthetics: Double?
        if #available(iOS 18.0, macOS 15.0, *) {
            let taste = VNCalculateImageAestheticsScoresRequest()
            if (try? handler.perform([taste])) != nil { aesthetics = taste.results?.first.map { Double($0.overallScore) } }
        }

        let meter = FocusMeter(grey: grey, width: image.width, height: image.height)
        let found = rectangles.results ?? []
        let faces = found.isEmpty ? [] : try measured(found, in: image, grey: grey, meter: meter, handler: handler, size: size)
        let subject = saliency.results?.first?.salientObjects?.max { $0.confidence < $1.confidence }.map { box($0.boundingBox) }
        return CullMeasure(width: image.width, height: image.height, focus: meter?.sharpest(),
                           subjectFocus: subject.flatMap { meter?.sharpest(in: $0) }, tones: CullTones(grey: grey),
                           faces: faces, print: print.results?.first.map(floats) ?? [], aesthetics: aesthetics)
    }

    /// Vision's boxes stand on the bottom left; ours hang from the top left.
    static func box(_ r: CGRect) -> CullBox {
        CullBox(x: Double(r.minX), y: Double(1 - r.maxY), width: Double(r.width), height: Double(r.height))
    }

    private static func floats(_ p: VNFeaturePrintObservation) -> [Float] {
        switch p.elementType {
        case .float: p.data.withUnsafeBytes { Array($0.bindMemory(to: Float.self).prefix(p.elementCount)) }
        case .double: p.data.withUnsafeBytes { $0.bindMemory(to: Double.self).prefix(p.elementCount).map { Float($0) } }
        default: []
        }
    }

    private static func measured(_ found: [VNFaceObservation], in image: CGImage, grey: [UInt8], meter: FocusMeter?,
                                 handler: VNImageRequestHandler, size: CGSize) throws -> [CullFace] {
        let landmarks = VNDetectFaceLandmarksRequest()
        landmarks.revision = VNDetectFaceLandmarksRequestRevision3
        landmarks.inputFaceObservations = found
        let quality = VNDetectFaceCaptureQualityRequest()
        quality.revision = VNDetectFaceCaptureQualityRequestRevision3
        quality.inputFaceObservations = found
        try handler.perform([landmarks, quality])
        // The answers are matched by place: Vision does not promise them in the order asked.
        func same(_ list: [VNFaceObservation]?, _ b: CullBox) -> VNFaceObservation? {
            list?.map { (face: $0, on: box($0.boundingBox).overlap(b)) }.max { $0.on < $1.on }.flatMap { $0.on > 0.3 ? $0.face : nil }
        }
        return found.map { f in
            let b = box(f.boundingBox)
            let detail = same(landmarks.results, b)
            let yaw = f.yaw?.doubleValue ?? detail?.yaw?.doubleValue
            let eyes = detail?.landmarks.flatMap { Eyes($0, size: size) }
            let luma = mean(grey, image.width, image.height, b)
            var face = CullFace(id: UUID(), box: b, focus: nil, leftEye: eyes?.left.openness, rightEye: eyes?.right.openness,
                                blinkSeen: nil, yaw: yaw, pitch: f.pitch?.doubleValue, pupilOffset: eyes?.pupilOffset,
                                quality: same(quality.results, b)?.faceCaptureQuality.map { Double($0) }, luma: luma, embedding: nil)
            if let eyes { face.focus = meter?.eyes(eyes.band(size), luma: luma) }
            // The second opinion is asked only where it decides (`CullRules.isShut`): it is a detector of its own.
            if let open = [face.leftEye, face.rightEye].compactMap({ $0 }).max(), open >= CullRules.shut, open < CullRules.narrow {
                face.blinkSeen = blink(in: image, b)
            }
            // Under 40 px a face is a guess, and past a profile's turn SFace was not made for it.
            if b.width * Double(size.width) >= 40, abs(yaw ?? 0) < 1.05, let points = eyes?.five {
                face.embedding = FaceEmbedder.shared?.embedding(image, points: points)
            }
            return face
        }
    }

    /// The mean luminance of a face's middle.
    private static func mean(_ grey: [UInt8], _ w: Int, _ h: Int, _ b: CullBox) -> Double? {
        let x0 = max(Int((b.x + b.width * 0.2) * Double(w)), 0), x1 = min(Int((b.x + b.width * 0.8) * Double(w)), w)
        let y0 = max(Int((b.y + b.height * 0.2) * Double(h)), 0), y1 = min(Int((b.y + b.height * 0.8) * Double(h)), h)
        guard x1 > x0, y1 > y0 else { return nil }
        var sum = 0
        for y in y0..<y1 { for x in x0..<x1 { sum += Int(grey[y * w + x]) } }
        return Double(sum) / Double((x1 - x0) * (y1 - y0)) / 255
    }

    /// Whether Core Image's detector sees both eyes shut; nil where it finds no face in the box.
    private static func blink(in image: CGImage, _ b: CullBox) -> Bool? {
        let w = Double(image.width), h = Double(image.height)
        let r = CGRect(x: (b.x - b.width * 0.4) * w, y: (b.y - b.height * 0.4) * h, width: b.width * 1.8 * w, height: b.height * 1.8 * h)
            .intersection(CGRect(x: 0, y: 0, width: w, height: h)).integral
        guard let crop = image.cropping(to: r),
              let detector = CIDetector(ofType: CIDetectorTypeFace, context: nil, options: [CIDetectorAccuracy: CIDetectorAccuracyHigh]),
              let face = detector.features(in: CIImage(cgImage: crop), options: [CIDetectorEyeBlink: true])
                  .compactMap({ $0 as? CIFaceFeature }).max(by: { $0.bounds.width < $1.bounds.width })
        else { return nil }
        return face.leftEyeClosed && face.rightEyeClosed
    }
}

/// A face's eyes, nose and mouth in the picture's pixels, origin at the top left.
private struct Eyes {
    typealias Point = (x: Double, y: Double)
    struct Eye {
        var centre: Point
        var width: Double
        /// Its height over its width; nil under 8 px, where the outline is Vision's guess.
        var openness: Double?
        /// The unit vector along it.
        var along: Point

        init?(_ p: [Point]) {
            guard p.count >= 4 else { return nil }
            // Its corners are the two points furthest apart, so a tilted head measures as an upright one.
            var a = p[0], b = p[1], far = -1.0
            for i in p.indices { for j in p.indices where j > i { let d = hypot(p[i].x - p[j].x, p[i].y - p[j].y); if d > far { far = d; a = p[i]; b = p[j] } } }
            guard far > 0 else { return nil }
            if a.x > b.x { swap(&a, &b) }
            width = far
            centre = ((a.x + b.x) / 2, (a.y + b.y) / 2)
            let unit: Point = ((b.x - a.x) / far, (b.y - a.y) / far)
            let up = p.map { (q: Point) -> Double in (q.y - a.y) * unit.x - (q.x - a.x) * unit.y }
            along = unit
            openness = far >= 8 ? (up.max()! - up.min()!) / far : nil
        }
    }

    /// Left and right as they lie in the picture.
    let left: Eye, right: Eye
    let pupilOffset: Double?
    /// SFace's five points, in `FaceAlignment.template`'s order.
    let five: [Point]?

    init?(_ marks: VNFaceLandmarks2D, size: CGSize) {
        func points(_ r: VNFaceLandmarkRegion2D?) -> [Point] {
            (r?.pointsInImage(imageSize: size) ?? []).map { (x: Double($0.x), y: Double(size.height - $0.y)) }
        }
        guard let e = Eye(points(marks.leftEye)), let f = Eye(points(marks.rightEye)) else { return nil }
        let swapped = e.centre.x > f.centre.x
        left = swapped ? f : e
        right = swapped ? e : f
        let pupils = [points(marks.leftPupil).first, points(marks.rightPupil).first]
        let off = zip([e, f], pupils).compactMap { eye, pupil -> Double? in
            guard let pupil, eye.openness != nil else { return nil }
            return ((pupil.x - eye.centre.x) * eye.along.x + (pupil.y - eye.centre.y) * eye.along.y) / eye.width
        }
        // Both eyes one way: one alone is as likely the outline's error.
        pupilOffset = off.count == 2 ? abs(off[0] + off[1]) / 2 : nil

        let lips = points(marks.outerLips), nose = points(marks.noseCrest) + points(marks.nose)
        let across: Point = (right.centre.x - left.centre.x, right.centre.y - left.centre.y)
        let length = hypot(across.x, across.y)
        guard length > 1, lips.count >= 4, !nose.isEmpty else { five = nil; return }
        let ax: Point = (across.x / length, across.y / length)
        func run(_ p: Point) -> Double { p.x * ax.x + p.y * ax.y }
        // The nose's tip: of the crest's points the one furthest down the face from the eyes.
        let crest = points(marks.noseCrest).isEmpty ? nose : points(marks.noseCrest)
        let tip = crest.max { (p: Point, q: Point) in p.y * ax.x - p.x * ax.y < q.y * ax.x - q.x * ax.y }!
        five = [left.centre, right.centre, tip, lips.min { run($0) < run($1) }!, lips.max { run($0) < run($1) }!]
    }

    /// The band across both eyes, where a portrait's focus belongs.
    func band(_ size: CGSize) -> CullBox {
        let w = max(left.width, right.width)
        let x0 = min(left.centre.x, right.centre.x) - w * 0.7, x1 = max(left.centre.x, right.centre.x) + w * 0.7
        let y0 = min(left.centre.y, right.centre.y) - w * 0.5, y1 = max(left.centre.y, right.centre.y) + w * 0.5
        return CullBox(x: x0 / Double(size.width), y: y0 / Double(size.height), width: (x1 - x0) / Double(size.width), height: (y1 - y0) / Double(size.height))
    }
}

/// SFace through Core ML: an aligned face as 128 numbers, near for one person and far for two.
///
/// The model is OpenCV Zoo's `face_recognition_sface_2021dec.onnx` (Yaoyao Zhong, Apache-2.0), converted by
/// `tools/sface_to_coreml.py`; its input is RGB. Checked at the conversion: PyTorch against ONNX cosine 1.0 on four
/// inputs. The Core ML package's own numbers are `tools/cull_model_check.swift`'s, on a Mac.
final class FaceEmbedder: @unchecked Sendable {
    /// Nil in a build without the model, or where it does not load: people are then the system's alone.
    static let shared: FaceEmbedder? = {
        do { return try FaceEmbedder() } catch {
            Log.warn(.library, "culling: the face model did not load", ["error": Log.words(error)])
            return nil
        }
    }()

    private let model: MLModel
    /// `MLModel` is one caller at a time; a face takes it a few milliseconds.
    private let lock = NSLock()

    private init() throws {
        let compiled: URL
        if let made = Bundle.main.url(forResource: "SFace", withExtension: "mlmodelc") { compiled = made }
        else if let package = Bundle.main.url(forResource: "SFace", withExtension: "mlpackage") { compiled = try MLModel.compileModel(at: package) }
        else { throw CocoaError(.fileNoSuchFile) }
        let configuration = MLModelConfiguration()
        configuration.computeUnits = .all
        model = try MLModel(contentsOf: compiled, configuration: configuration)
    }

    func embedding(_ image: CGImage, points: [(x: Double, y: Double)]) -> [Float]? {
        guard let face = Self.aligned(image, points: points) else { return nil }
        lock.lock()
        defer { lock.unlock() }
        guard let input = try? MLFeatureValue(cgImage: face, pixelsWide: FaceAlignment.side, pixelsHigh: FaceAlignment.side,
                                              pixelFormatType: kCVPixelFormatType_32BGRA, options: nil),
              let answer = try? model.prediction(from: MLDictionaryFeatureProvider(dictionary: ["face": input])),
              let v = answer.featureValue(for: "embedding")?.multiArrayValue else { return nil }
        // Read one by one: `Float16` is not a type of an Intel Mac's build.
        let out = (0..<v.count).map { v[$0].floatValue }
        return out.allSatisfy(\.isFinite) ? out : nil
    }

    /// The face turned and scaled onto SFace's template.
    static func aligned(_ image: CGImage, points: [(x: Double, y: Double)]) -> CGImage? {
        guard let t = FaceAlignment(points: points), let space = CGColorSpace(name: CGColorSpace.sRGB),
              let c = CGContext(data: nil, width: FaceAlignment.side, height: FaceAlignment.side, bitsPerComponent: 8, bytesPerRow: 0,
                                space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        let h = Double(image.height), side = Double(FaceAlignment.side)
        // The alignment's origins are at the top left and a bitmap context's at the bottom left, on both sides.
        c.concatenate(CGAffineTransform(a: t.a, b: -t.b, c: t.b, d: t.a, tx: t.tx - t.b * h, ty: side - t.a * h - t.ty))
        c.interpolationQuality = .high
        c.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return c.makeImage()
    }
}
