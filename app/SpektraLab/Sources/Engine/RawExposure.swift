// One RAW source recipe. Parameter readback and pixels use the same filter;
// EXIF exposure/ISO are provenance, never a second gain. Shared with the
// simulator qualification harness so the tested decode is the shipped one.
import CoreImage
import Foundation
import ImageIO

enum RawExposure {
    struct Prepared {
        var image: CIImage
        var asShot: (temperature: Double, tint: Double)
        var facts: RawExposureFacts
        /// The decode's own pixels before it is made smaller: what Core Image holds while it makes the picture,
        /// and what a scaled picture is rendered in bands of (`FrameDecoder.rawBandSourcePixels`).
        var sourcePixels: Double
        /// The black repair's pedestal as `how` names it (`RawBlack`): "" for every file it does not repair.
        var black = ""
        /// A LibRaw decode's camera calibration (`LibRawDecode`), which its neutral pick inverts; nil for Core Image's.
        var calibration: LibRawDecode.Calibration? = nil
        var how: String {
            "RAW \(facts.decoderVersion) [\(facts.treatment.rawValue); baseline=\(facts.baselineExposureEV); shadow=\(facts.appliedShadowBias)\(black)]"
        }
    }

    /// `lens`: the frame's lens correction as resolved; nil asks the resolver (`LensResolver.current`), as every decode does.
    /// It also says whether the file's black is repaired (`LensResolution.rawBlack`, `RawBlack`): a found file's pedestal
    /// is added to Core Image's linear output, before anything reads the pixels.
    ///
    /// Settings' RAW decoder (`RawDecoderChoice`, 2.4.2) chooses whose pixels: LibRaw's, in its helper (`LibRawDecode`);
    /// Core Image's otherwise — every release's before 2.4.2. `decoder` is the one the asker's keys name, taken when they
    /// were made (`EngineHost.Request.decoder`, `FindSource.decoder`): a decode that runs after Settings has moved is still
    /// the decoder its keys say. Under LibRaw a file the helper does not decode is `LibRawDecode.Refusal`, never Apple's
    /// picture under LibRaw's keys (2.5.0); nil is a file Core Image cannot read.
    static func prepared(_ url: URL, settings: DecodeSettings, longEdge: Int?, lens: LensResolution? = nil,
                         decoder: RawDecoderChoice = .current) throws -> Prepared? {
        if decoder == .libraw {
            #if DEBUG
            // `--export-preview-check-break fallback`: 2.4.2's rule, an Apple decode under LibRaw's keys.
            if fallsBackToApple, let prepared = try? LibRawDecode.prepare(url, settings: settings, longEdge: longEdge, lens: lens) {
                return prepared
            } else if fallsBackToApple { return apple(url, settings: settings, longEdge: longEdge, lens: lens) }
            #endif
            return try LibRawDecode.prepare(url, settings: settings, longEdge: longEdge, lens: lens)
        }
        return apple(url, settings: settings, longEdge: longEdge, lens: lens, decoder: decoder)
    }

    /// `prepared`, nil for any failure: for an asker with no words for one (a meter, a probe).
    static func prepare(_ url: URL, settings: DecodeSettings, longEdge: Int?, lens: LensResolution? = nil,
                        decoder: RawDecoderChoice = .current) -> Prepared? {
        (try? prepared(url, settings: settings, longEdge: longEdge, lens: lens, decoder: decoder)) ?? nil
    }

    /// Whether a decode's own words (`Prepared.how`, `DecodeReport.how`, a proxy's header) say `decoder` made it: LibRaw's
    /// say "libraw" (`LibRawDecode`'s version), Core Image's never do; RAW 9's say "RAW 9" or "RAW 9.dng".
    static func madeBy(_ decoder: RawDecoderChoice, how: String) -> Bool {
        let how = how.lowercased()
        switch decoder {
        case .libraw: return how.contains("libraw")
        case .raw9: return how.contains("raw 9") && !how.contains("libraw")
        case .system: return !how.contains("libraw")
        }
    }

    // MARK: RAW 9

    /// Told what a file said of RAW 9 (`Raw9Verdicts.record`, set at launch).
    nonisolated(unsafe) static var raw9Verdict: (URL, Bool) -> Void = { _, _ in }

    /// The RAW 9 `filter` can decode its file with ("9", or "9.dng" for a DNG), nil where it has none. By the version's
    /// raw value: nothing here needs macOS 27's own symbols, and an older system lists no 9.
    ///
    /// A DNG of a camera Apple knows lists both, and they are two pictures (R0030032.DNG on macOS 27.4: 0.19 EV apart), so
    /// it is not the list's first: the one of the kind Core Image opened the file with ("8" → "9", "8.dng" → "9.dng").
    static func raw9(of filter: CIRAWFilter) -> CIRAWDecoderVersion? {
        let nines = filter.supportedDecoderVersions.filter { $0.rawValue.split(separator: ".").first == "9" }
        let dng = filter.decoderVersion.rawValue.hasSuffix(".dng")
        return nines.first { $0.rawValue.hasSuffix(".dng") == dng } ?? nines.first
    }

    /// Core Image's filter for `url` under `decoder`, and under RAW 9 the frame the library planned for: the size of the
    /// version Core Image opens the file with (`ImportService.rawSize`), which RAW 9's output is made to (`conformed`).
    ///
    /// **The version is set before anything else is read or set**: setting it resets the filter's other settings. A file RAW 9
    /// does not support is decoded by Core Image's own version, and is remembered, so its next request says so.
    static func filter(_ url: URL, decoder: RawDecoderChoice) -> (filter: CIRAWFilter, planned: CGSize?)? {
        guard let filter = CIRAWFilter(imageURL: url) else { return nil }
        // Asked by RAW 9's choice whichever decoder the file has now: a camera an update brought to RAW 9 is found again.
        guard decoder == .raw9 || (decoder == .system && RawDecoderChoice.current == .raw9) else { return (filter, nil) }
        let nine = raw9(of: filter)
        raw9Verdict(url, nine != nil)
        guard decoder == .raw9, let nine else { return (filter, nil) }
        let planned = filter.outputImage?.extent.integral.size
        filter.decoderVersion = nine
        return (filter, planned)
    }

    /// `image` in whole pixels at the `planned` size, where it is within four pixels of it: a fractional extent leaves a
    /// half-covered row at an edge, and every size the app planned is the planned one's. The edge row is repeated where
    /// there is less. Anything further off is left as it was made.
    static func conformed(_ image: CIImage, to planned: CGSize?) -> CIImage {
        let e = image.extent
        guard let planned, !e.isInfinite, e != CGRect(origin: e.integral.origin, size: planned),
              abs(e.width - planned.width) <= 4, abs(e.height - planned.height) <= 4 else { return image }
        let x0 = e.minX.rounded(.up), y0 = e.minY.rounded(.up)
        let inner = CGRect(x: x0, y: y0, width: e.maxX.rounded(.down) - x0, height: e.maxY.rounded(.down) - y0)
        guard inner.width > 0, inner.height > 0 else { return image }
        return image.cropped(to: inner).clampedToExtent().cropped(to: CGRect(origin: inner.origin, size: planned))
    }

    #if DEBUG
    /// A check's switch (`MacExportPreviewRawCheck`): on, LibRaw's failure is Apple's decode, as 2.4.2 had it.
    nonisolated(unsafe) static var fallsBackToApple = false
    #endif

    /// Core Image's decode of `url`, by RAW 9 where `decoder` says so.
    private static func apple(_ url: URL, settings: DecodeSettings, longEdge: Int?, lens: LensResolution?,
                              decoder: RawDecoderChoice = .system) -> Prepared? {
        guard let (filter, planned) = Self.filter(url, decoder: decoder) else { return nil }
        let asShot = (Double(filter.neutralTemperature), Double(filter.neutralTint))
        let baseline = filter.baselineExposure
        guard baseline.isFinite else { return nil }
        let exif = filter.properties[kCGImagePropertyExifDictionary as String] as? [String: Any] ?? [:]
        func number(_ key: CFString) -> Double? { (exif[key as String] as? NSNumber)?.doubleValue }
        var facts = RawExposureFacts(sourcePath: url.standardizedFileURL.path,
            treatment: settings.rawExposureTreatment, decoderVersion: filter.decoderVersion.rawValue,
            baselineExposureEV: Double(baseline), initialExposureEV: Double(filter.exposure),
            initialShadowBias: Double(filter.shadowBias), appliedExposureEV: Double(filter.exposure),
            appliedShadowBias: Double(filter.shadowBias), captureBiasEV: number(kCGImagePropertyExifExposureBiasValue),
            captureISO: (exif[kCGImagePropertyExifISOSpeedRatings as String] as? [NSNumber])?.first?.doubleValue,
            captureSeconds: number(kCGImagePropertyExifExposureTime), captureFNumber: number(kCGImagePropertyExifFNumber))
        recipe(filter, settings: settings)
        // The frame's lens correction as resolved (`LensResolver`): Core Image's where it really corrects (the flag set as
        // it always was, so those frames' pixels do not move); the app's step of the file's own or a database profile.
        let resolution = lens ?? LensResolver.current(url, decode: settings)
        LensCorrection.prepare(filter, url: url, decode: settings, coreImageAlways: true, resolution: resolution)
        whiteBalance(filter, settings: settings)
        facts.appliedExposureEV = Double(filter.exposure)
        facts.appliedShadowBias = Double(filter.shadowBias)
        guard var image = filter.outputImage.map({ conformed($0, to: planned) }) else { return nil }
        let whole = image.extent.integral
        // A file whose deep shadows Core Image leaves below zero (`RawBlack`): its pedestal, and its shadows' colour faded to
        // neutral where the clamp destroyed it, in linear light, before the scale and everything after it. Nothing is done
        // to any other file, whose decode is what it was bit for bit.
        var how = ""
        if resolution.rawBlack {
            let pedestal = RawBlack.pedestal(url, settings: settings)
            if !pedestal.isZero {
                image = RawBlack.repair(pedestal, to: image)
                how = " black=" + pedestal.text + (RawBlack.fades ? ",neutral" : "")
            }
        }
        var prepared = Prepared(image: scaled(image, toLongEdge: longEdge), asShot: asShot, facts: facts,
                                sourcePixels: Double(whole.width) * Double(whole.height))
        prepared.black = how
        return prepared
    }

    /// The engine's recipe on `filter`, but the lens and the white balance: the file's own exposure reference kept,
    /// Apple's boosts, gamut mapping, local tone map and extended range off. Shared with `RawBlack`'s measurement.
    static func recipe(_ filter: CIRAWFilter, settings: DecodeSettings) {
        if settings.rawExposureTreatment.keepsSourceReference {
            // Preserve the per-file reference once, inside this decoder. In
            // particular do not add baseline, EXIF bias or ISO after decode.
            // `source-reference.2` adds its one stop here (`sourceOffsetEV`).
            filter.baselineExposure = filter.baselineExposure
            filter.exposure = Float(settings.rawExposureTreatment.sourceOffsetEV)
            filter.shadowBias = 0
        }
        filter.boostAmount = 0
        filter.boostShadowAmount = 0
        filter.isGamutMappingEnabled = false
        filter.localToneMapAmount = 0
        filter.extendedDynamicRangeAmount = 0
    }

    /// The frame's white balance on `filter`: as shot, a preset's kelvin, or the custom temperature and tint — each
    /// axis by its own mode since 2.4.1 (`DecodeSettings.tintAsShot`): an As Shot axis is the filter's own, the camera's.
    /// The temperature is set before the tint, as before: Core Image reads the pair at the output.
    static func whiteBalance(_ filter: CIRAWFilter, settings: DecodeSettings) {
        switch settings.whiteBalance {
        case .asShot: break
        case .custom: filter.neutralTemperature = Float(settings.temperature)
        default:
            if let kelvin = settings.whiteBalance.kelvin { filter.neutralTemperature = Float(kelvin) }
        }
        if settings.appliesTint { filter.neutralTint = Float(settings.tint) }
    }

    /// Same bounded, clamped Lanczos recipe as FrameDecoder; never use RAW
    /// scaleFactor (the RAW 9 extent fault is recorded in the October audit).
    static func scaled(_ image: CIImage, toLongEdge longEdge: Int?) -> CIImage {
        let whole = image.extent.integral
        let long = max(whole.width, whole.height)
        guard let longEdge, long > CGFloat(longEdge), let scale = CIFilter(name: "CILanczosScaleTransform") else { return image }
        let k = CGFloat(longEdge) / long
        scale.setValue(image.transformed(by: .init(translationX: -whole.origin.x, y: -whole.origin.y)).clampedToExtent(), forKey: kCIInputImageKey)
        scale.setValue(k, forKey: kCIInputScaleKey)
        scale.setValue(1.0, forKey: kCIInputAspectRatioKey)
        guard let out = scale.outputImage else { return image }
        return out.cropped(to: CGRect(x: 0, y: 0, width: (whole.width * k).rounded(), height: (whole.height * k).rounded()))
    }
}
