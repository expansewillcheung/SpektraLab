//  AutoRules.swift — Auto's arithmetic: what was measured of a photograph turned into suggestions for the darkroom.
//
//  Four suggestions, each one of the page's own controls, so each can be moved by hand afterwards:
//
//  | suggestion | the control it sets | decided by |
//  |---|---|---|
//  | exposure | Decode › Film Exposure | the model (`AutoTone`), then the faces, then the film's own latitude |
//  | white balance | Decode › Temperature and Tint of a RAW; Edit's of any other file | the model |
//  | film | Film (and the paper it brings) | Vision's words for the scene, the light's colour, the range, the ISO |
//  | crop | Crop, with the straighten | Vision's horizon, saliency and faces; its taste among the best few |
//
//  - **Every number here is of the camera's own rendition** (As Shot, Film Exposure 0), never of the edit: asked twice,
//    with the first answer applied between, it answers the same.
//  - **Silence is an answer.** A correction smaller than the eye minds, or one the model is not sure of, is not made.
//  - The film table is a judgement: what each stock is known and sold for, not a measurement of its profile. The crop's
//    weights are a judgement too. Neither is calibrated on a set of photographs people chose from.
//
//  Foundation alone, so `tools/auto_selftest.swift` runs it anywhere.

import Foundation

// MARK: - what was measured

/// A box in the upright picture, normalised, origin at the top left.
struct AutoBox: Equatable, Sendable, Codable {
    var x = 0.0, y = 0.0, width = 1.0, height = 1.0
    static let full = AutoBox()
    var midX: Double { x + width / 2 }
    var midY: Double { y + height / 2 }
    var maxX: Double { x + width }
    var maxY: Double { y + height }
    var area: Double { max(width, 0) * max(height, 0) }

    func shared(_ b: AutoBox) -> Double {
        max(min(maxX, b.maxX) - max(x, b.x), 0) * max(min(maxY, b.maxY) - max(y, b.y), 0)
    }
    /// The share of the two together that both cover.
    func overlap(_ b: AutoBox) -> Double {
        let s = shared(b), all = area + b.area - s
        return all > 0 ? s / all : 0
    }
}

/// `AutoTone`'s answer, in stops: what to add, and the standard deviation it claims for each.
struct AutoCorrection: Equatable, Sendable {
    /// Exposure; red against green; blue against green.
    var exposure = 0.0, red = 0.0, blue = 0.0
    var exposureSpread = 1.0, redSpread = 1.0, blueSpread = 1.0

    init(exposure: Double = 0, red: Double = 0, blue: Double = 0, exposureSpread: Double = 1, redSpread: Double = 1, blueSpread: Double = 1) {
        self.exposure = exposure; self.red = red; self.blue = blue
        self.exposureSpread = exposureSpread; self.redSpread = redSpread; self.blueSpread = blueSpread
    }

    /// What the model asks of a photograph that needs nothing, taken off its answer. It learnt on copies whose tone curve had
    /// been taken out, and reads a finished picture as a little bright: −0.29 EV over 1,500 held-out photographs left as they
    /// were, and −0.39 at the middle of thirteen cameras' RAWs (2026-12-22). Left in, nearly every picture would be darkened.
    static let restingEV = -0.3

    /// From the model's six numbers (the last three log variances); nil where they are not six finite ones.
    init?(model v: [Double]) {
        guard v.count == 6, v.allSatisfy(\.isFinite) else { return nil }
        self.init(exposure: v[0] - Self.restingEV, red: v[1], blue: v[2],
                  exposureSpread: exp(v[3] / 2), redSpread: exp(v[4] / 2), blueSpread: exp(v[5] / 2))
    }
}

/// How the picture's light is spread, in stops about mid grey (18 %).
struct AutoTones: Equatable, Sendable {
    /// Percentiles of the luminance: the deepest shadow that is not noise, the middle, the brightest that is not a glint.
    var low: Double, middle: Double, high: Double
    /// The share of the picture at the sensor's limit.
    var clipped: Double
    /// The mean chroma, 0 (grey) … about 0.4 (vivid).
    var chroma: Double
    var range: Double { high - low }

    /// Of linear sRGB triples, one after another.
    init?(linear p: [Float]) {
        let n = p.count / 3
        guard n > 0 else { return nil }
        var stops = [Double](), over = 0, chroma = 0.0
        stops.reserveCapacity(n)
        for i in 0..<n {
            let r = Double(p[3 * i]), g = Double(p[3 * i + 1]), b = Double(p[3 * i + 2])
            guard r.isFinite, g.isFinite, b.isFinite else { return nil }
            let y = 0.2126 * r + 0.7152 * g + 0.0722 * b
            stops.append(Foundation.log2(max(y, 1e-4) / 0.18))
            if max(r, g, b) >= 0.985 { over += 1 }
            let top = max(r, g, b, 1e-4), bottom = max(min(r, g, b), 0)
            // Of the encoded values, as the eye counts it: the linear ratio makes every shadow vivid.
            chroma += AutoTones.encoded(top) - AutoTones.encoded(bottom)
        }
        stops.sort()
        func at(_ q: Double) -> Double { stops[min(Int(q * Double(n)), n - 1)] }
        low = at(0.02); middle = at(0.5); high = at(0.99)
        clipped = Double(over) / Double(n)
        self.chroma = chroma / Double(n)
    }

    init(low: Double, middle: Double, high: Double, clipped: Double = 0, chroma: Double = 0.2) {
        self.low = low; self.middle = middle; self.high = high; self.clipped = clipped; self.chroma = chroma
    }

    static func encoded(_ v: Double) -> Double {
        let v = min(max(v, 0), 1)
        return v <= 0.0031308 ? v * 12.92 : 1.055 * pow(v, 1 / 2.4) - 0.055
    }
}

struct AutoFace: Equatable, Sendable {
    var box: AutoBox
    /// Its luminance, in stops about mid grey, at Film Exposure 0.
    var level: Double?
    /// Radians, positive where it looks to the picture's right.
    var yaw: Double?
}

/// What draws the eye, a square of numbers over the picture, the top row first, summing to 1.
struct AutoHeat: Equatable, Sendable {
    let side: Int
    let cells: [Double]

    init?(side: Int, values: [Float]) {
        guard side > 1, values.count == side * side else { return nil }
        let v = values.map { max(Double($0.isFinite ? $0 : 0), 0) }
        let sum = v.reduce(0, +)
        guard sum > 0 else { return nil }
        self.side = side
        cells = v.map { $0 / sum }
    }

    /// How much of it lies in a box, and where its middle is there.
    func inside(_ b: AutoBox) -> (mass: Double, x: Double, y: Double) {
        var m = 0.0, sx = 0.0, sy = 0.0
        let s = Double(side)
        for j in 0..<side {
            let high = min(b.maxY * s, Double(j + 1)) - max(b.y * s, Double(j))
            guard high > 0 else { continue }
            for i in 0..<side {
                let wide = min(b.maxX * s, Double(i + 1)) - max(b.x * s, Double(i))
                guard wide > 0 else { continue }
                let c = cells[j * side + i] * wide * high
                m += c
                sx += c * (Double(i) + 0.5) / s
                sy += c * (Double(j) + 0.5) / s
            }
        }
        return m > 0 ? (m, sx / m, sy / m) : (0, b.midX, b.midY)
    }
}

/// Which way the picture's edges run: how much edge there is at each turn off upright, −45…45°, clockwise positive.
///
/// Asked whether a turn levels the picture. Vision names a horizon in a wood, in a church and on a street corner too
/// (macOS 26, 2026-12-22: four of twelve pictures, and three of the four turns made it worse). A picture that a turn does
/// level has more of its edges, horizons and walls alike, upright after it.
struct AutoEdges: Equatable, Sendable {
    /// A quarter of a degree each.
    let bins: [Double]

    /// Of a picture's encoded greys, 0…1, the top row first.
    init?(grey g: [Float], width w: Int, height h: Int) {
        guard w > 2, h > 2, g.count == w * h else { return nil }
        var bins = [Double](repeating: 0, count: 360), sum = 0.0
        for y in 1..<(h - 1) {
            let above = (y - 1) * w, here = y * w, below = (y + 1) * w
            for x in 1..<(w - 1) {
                let right = g[above + x + 1] + 2 * g[here + x + 1] + g[below + x + 1]
                let left = g[above + x - 1] + 2 * g[here + x - 1] + g[below + x - 1]
                let under = g[below + x - 1] + 2 * g[below + x] + g[below + x + 1]
                let over = g[above + x - 1] + 2 * g[above + x] + g[above + x + 1]
                let dx = Double(right - left), dy = Double(under - over), size = (dx * dx + dy * dy).squareRoot()
                guard size > 0.15 else { continue }
                // An edge and its normal are a quarter turn apart, and so is a wall from a floor: all fold onto one.
                let turn = AutoEdges.folded(atan2(dy, dx) * 180 / .pi)
                bins[min(Int((turn + 45) * 4), 359)] += min(size, 1)
                sum += min(size, 1)
            }
        }
        guard sum > 0 else { return nil }
        self.bins = bins.map { $0 / sum }
    }

    private static func folded(_ d: Double) -> Double { d - 90 * ((d + 45) / 90).rounded(.down) }

    /// The share of the edges upright, within about a degree, once the picture is turned.
    func upright(after turn: Double) -> Double {
        var out = 0.0
        for (i, b) in bins.enumerated() where b > 0 {
            let off = AutoEdges.folded((Double(i) + 0.5) / 4 - 45 - turn)
            out += b * exp(-off * off / 1.28)
        }
        return out
    }
}

/// One photograph, measured.
struct AutoScene: Equatable, Sendable {
    /// Upright pixels.
    var width: Int, height: Int
    var isRAW: Bool
    var tones: AutoTones
    var correction: AutoCorrection?
    var faces: [AutoFace] = []
    var heat: AutoHeat?
    /// What draws the eye as one box, where Vision named one.
    var subject: AutoBox?
    /// The turn that levels the picture, degrees, clockwise positive (`Geometry.angle`); nil where no horizon was seen.
    var level: Double?
    /// The picture's own edges, which have to agree with it.
    var edges: AutoEdges?
    /// Vision's words for the scene and how sure it is of each.
    var words: [String: Double] = [:]
    var iso: Double?
    /// The camera's own white balance, a RAW's.
    var kelvin: Double?

    var aspect: Double { Double(width) / Double(max(height, 1)) }
    /// The faces that matter: a passer-by is not whom the light is set for.
    var mainFaces: [AutoFace] {
        let most = faces.map(\.box.area).max() ?? 0
        return faces.filter { $0.box.area >= max(0.004, most * 0.3) }
    }
}

// MARK: - exposure and white balance

struct AutoExposure: Equatable, Sendable {
    enum Reason: String, Sendable { case dark, bright, faceDark, faceBright, highlights }
    /// Film Exposure, in stops, to a tenth.
    var ev: Double
    var reason: Reason
}

struct AutoBalance: Equatable, Sendable {
    /// Stops of red and of blue against green to add.
    var red: Double, blue: Double
    enum Cast: String, Sendable { case warm, cool, green, magenta }
    var cast: Cast
}

enum AutoRules {
    /// Under these a correction is not worth a develop.
    /// Under these a suggestion is not worth its row. Of 1,500 finished photographs a quarter are asked for 0.3 EV and a third
    /// for 4°, and 95 % of the casts over 8° are still found; at 0.2 EV and 2° it was half and two thirds.
    static let leastEV = 0.3
    static let leastCast = 4.0
    /// Where a face may lie, in stops about mid grey. **Wide on purpose**: skin runs over some two and a half stops from
    /// person to person, and a rule that put every face at one level would lighten dark skin and darken light skin. A
    /// face is moved only from outside the band, and only to its edge.
    static let faceBand = -1.8...1.4

    /// How much of a correction to make when it claims this spread: all of it to 0.35 stops, none from 1.6.
    static func trust(_ spread: Double, full: Double = 0.35, none: Double = 1.6) -> Double {
        min(max((none - spread) / (none - full), 0), 1)
    }

    /// What the film holds over mid grey before its highlights go: a negative's long shoulder, a slide's short one.
    static func shoulder(slide: Bool) -> Double { slide ? 2.6 : 4.5 }

    static func exposure(_ s: AutoScene, slide: Bool = false) -> AutoExposure? {
        guard let c = s.correction else { return nil }
        var ev = c.exposure * trust(c.exposureSpread)
        var reason: AutoExposure.Reason = ev >= 0 ? .dark : .bright
        // The faces' mean level, the larger counting for more.
        let lit = s.mainFaces.compactMap { f in f.level.map { (level: $0, weight: f.box.area) } }
        let weight = lit.reduce(0) { $0 + $1.weight }
        if weight > 0 {
            let face = lit.reduce(0) { $0 + $1.level * $1.weight } / weight + ev
            if face < faceBand.lowerBound { ev += min(faceBand.lowerBound - face, 1.5); reason = .faceDark }
            if face > faceBand.upperBound { ev -= min(face - faceBand.upperBound, 1.5); reason = .faceBright }
        }
        // More light, but not past what the film holds.
        let room = max(shoulder(slide: slide) - s.tones.high, 0)
        if ev > room { ev = room; reason = .highlights }
        ev = (min(max(ev, -3), 3) * 10).rounded() / 10
        guard abs(ev) >= leastEV - 1e-9 else { return nil }
        // Where a limit turned the correction round, the word is of what is asked.
        if ev > 0, reason == .bright { reason = .dark }
        if ev < 0, reason == .dark { reason = .bright }
        return AutoExposure(ev: ev, reason: reason)
    }

    /// The angle between a grey and what a cast of these stops makes of it, in degrees.
    static func angle(red: Double, blue: Double) -> Double {
        let r = exp2(red), b = exp2(blue)
        let cosine = (r + 1 + b) / ((r * r + 1 + b * b).squareRoot() * 3.0.squareRoot())
        return acos(min(cosine, 1)) * 180 / .pi
    }

    static func balance(_ s: AutoScene) -> AutoBalance? {
        guard let c = s.correction else { return nil }
        let k = min(trust(c.redSpread, full: 0.25, none: 0.9), trust(c.blueSpread, full: 0.25, none: 0.9))
        let red = min(max(c.red * k, -1.5), 1.5), blue = min(max(c.blue * k, -1.5), 1.5)
        guard angle(red: red, blue: blue) >= leastCast else { return nil }
        // The cast is what is taken out: less red and more blue is asked of a warm picture.
        let warm = (blue - red) / 2, green = (red + blue) / 2
        let cast: AutoBalance.Cast = abs(warm) >= abs(green) ? (warm > 0 ? .warm : .cool) : (green > 0 ? .green : .magenta)
        return AutoBalance(red: red, blue: blue, cast: cast)
    }

    /// The two gains as Edit's Temperature and Tint, −100…100, for a file whose white balance is already in its pixels.
    /// Edit's gains are of encoded values (`NeutralPick.printBalance`: R × (1 + 0.18 t), G × (1 − 0.12 g), B × (1 − 0.18 t)),
    /// about a 2.2 power of the light, and the film in between adds a contrast of its own: near, not exact.
    static func printBalance(_ b: AutoBalance) -> (temperature: Double, tint: Double) {
        let r = exp2(b.red / 2.2), u = exp2(b.blue / 2.2)
        let a = (r - u) / (r + u)
        let g = 1 - 2 / (r + u)
        // (1 + a) : (1 − c) : (1 − a) = r : 1 : u, so 1 − c = 2 / (r + u).
        return (min(max(100 * a / 0.18, -100), 100).rounded(), min(max(100 * g / 0.12, -100), 100).rounded())
    }
}

// MARK: - film

/// What a stock is known for, each 0…1.
struct AutoFilm: Equatable, Sendable {
    var id: String
    var iso: Double
    /// Kind to skin; vivid colour; contrast; warm.
    var skin: Double, colour: Double, contrast: Double, warm: Double
    var tungsten = false, mono = false, slide = false

    /// The stocks Auto chooses from: a dozen that differ from each other, not the whole shelf. **A judgement**, from what
    /// the makers sell each for and photographers use it for.
    static let shelf: [AutoFilm] = [
        .init(id: "kodak_portra_400", iso: 400, skin: 1.0, colour: 0.4, contrast: 0.35, warm: 0.6),
        .init(id: "kodak_portra_160", iso: 160, skin: 1.0, colour: 0.35, contrast: 0.3, warm: 0.55),
        .init(id: "kodak_portra_800", iso: 800, skin: 0.9, colour: 0.5, contrast: 0.45, warm: 0.6),
        .init(id: "fujifilm_pro_400h", iso: 400, skin: 0.9, colour: 0.35, contrast: 0.3, warm: 0.2),
        .init(id: "kodak_ektar_100", iso: 100, skin: 0.35, colour: 0.95, contrast: 0.7, warm: 0.5),
        .init(id: "kodak_gold_200", iso: 200, skin: 0.6, colour: 0.65, contrast: 0.5, warm: 0.95),
        .init(id: "fujifilm_c200", iso: 200, skin: 0.5, colour: 0.6, contrast: 0.5, warm: 0.3),
        .init(id: "fujifilm_provia_100f", iso: 100, skin: 0.55, colour: 0.7, contrast: 0.75, warm: 0.35, slide: true),
        .init(id: "fujifilm_velvia_100", iso: 100, skin: 0.1, colour: 1.0, contrast: 0.95, warm: 0.45, slide: true),
        .init(id: "kodak_vision3_250d", iso: 250, skin: 0.8, colour: 0.45, contrast: 0.3, warm: 0.45),
        .init(id: "cinestill_800t", iso: 800, skin: 0.5, colour: 0.7, contrast: 0.5, warm: 0.2, tungsten: true),
        .init(id: "kodak_vision3_500t", iso: 500, skin: 0.7, colour: 0.5, contrast: 0.35, warm: 0.3, tungsten: true),
        .init(id: "kodak_tri_x_400", iso: 400, skin: 0.6, colour: 0, contrast: 0.8, warm: 0, mono: true),
        .init(id: "ilford_hp5_plus_400", iso: 400, skin: 0.8, colour: 0, contrast: 0.45, warm: 0, mono: true),
        .init(id: "fujifilm_neopan_acros_100_ii", iso: 100, skin: 0.6, colour: 0, contrast: 0.6, warm: 0, mono: true),
    ]
}

struct AutoFilmChoice: Equatable, Sendable {
    enum Reason: String, Sendable, CaseIterable {
        case portrait, landscape, night, tungsten, vivid, soft, wideRange, warmLight, street, monochrome
    }
    var id: String
    var reason: Reason
    var score: Double
}

extension AutoRules {
    /// Vision's words (`VNClassifyImageRequest`) each kind of scene is read from. `tools/auto_analyzer_selftest.swift`
    /// holds that Vision knows every one of them.
    enum Kind: String, CaseIterable, Sendable {
        case people, landscape, night, city, colour, glow
        var words: [String] {
            switch self {
            case .people: ["people", "adult", "child", "baby", "crowd"]
            case .landscape: ["land", "mountain", "hill", "forest", "beach", "ocean", "lake", "river", "waterfall", "desert", "canyon", "grass", "snow"]
            case .night: ["night_sky", "moon", "fireworks", "concert", "nightclub"]
            case .city: ["street", "building", "cityscape", "skyscraper", "bridge", "train", "car", "structure"]
            case .colour: ["flower", "food", "fruit", "balloon", "parade", "carnival", "foliage", "coral_reef"]
            case .glow: ["sunset_sunrise", "candle", "fire"]
            }
        }
    }

    static func kind(_ k: Kind, _ s: AutoScene) -> Double {
        var v = k.words.compactMap { s.words[$0] }.max() ?? 0
        if k == .people {
            // People with no face to be seen are a street's, not a portrait's.
            v = s.mainFaces.map(\.box.area).max().map { max(v, min(0.5 + $0 * 8, 1)) } ?? 0
        }
        return v
    }

    /// The films that suit the scene: two in colour, best first, then one black-and-white. **Colour leads whatever the scores
    /// say**: the first is what Apply All loads, and to take the colour out of a picture is the photographer's to choose.
    static func films(_ s: AutoScene, among known: (String) -> Bool = { _ in true }) -> [AutoFilmChoice] {
        let people = kind(.people, s), land = kind(.landscape, s), city = kind(.city, s), glow = kind(.glow, s)
        let bright = kind(.colour, s), night = max(kind(.night, s), (s.iso ?? 0) >= 3200 ? 0.5 : 0)
        // The light's own colour: the camera's kelvin where there is one.
        let tungsten = s.kelvin.map { min(max((4300 - $0) / 1200, 0), 1) } ?? 0
        let vivid = min(max((s.tones.chroma - 0.16) / 0.2, 0), 1), grey = min(max((0.12 - s.tones.chroma) / 0.08, 0), 1)
        let wide = min(max((s.tones.range - 6.5) / 3, 0), 1)
        let iso = s.iso ?? 400

        func rated(_ f: AutoFilm) -> AutoFilmChoice {
            var parts: [(AutoFilmChoice.Reason, Double)] = []
            // A film that is only average at what the scene asks for gains nothing by it, and a poor one loses.
            parts.append((.portrait, 1.4 * people * (f.skin - 0.5)))
            parts.append((.landscape, 1.2 * land * (1 - people) * (f.colour - 0.5) * (f.mono ? 0.3 : 1)))
            parts.append((.vivid, 0.9 * max(vivid, bright) * (1 - people * 0.6) * (f.colour - 0.45)))
            parts.append((.soft, 0.6 * (1 - vivid) * (1 - grey) * (1 - wide) * (0.5 - f.contrast) * (f.mono ? 0 : 1)))
            // Tungsten film under daylight is blue; under lamps it is what it was made for.
            parts.append((.tungsten, f.tungsten ? 1.5 * tungsten - 0.55 : -0.5 * tungsten * (f.mono ? 0 : 1)))
            parts.append((.night, 0.9 * night * (f.iso >= 500 ? 0.6 : -0.4)))
            parts.append((.wideRange, wide * (f.slide ? -1.1 : 0.35 * (1 - f.contrast))))
            parts.append((.warmLight, 0.8 * glow * (f.warm - 0.4) * (f.mono ? 0 : 1)))
            parts.append((.street, 0.5 * city * (1 - land) * (f.mono ? 0.7 : 0.4 * f.contrast)))
            parts.append((.monochrome, f.mono ? 0.9 * grey - 0.35 * max(vivid, bright, glow) : -0.5 * grey))
            // A film the camera's own speed is near: grain as the light would have asked for it.
            let far = abs(log2(min(max(iso, 50), 3200) / f.iso))
            let sum = parts.reduce(0) { $0 + $1.1 } - 0.07 * far
            let why = parts.max { $0.1 < $1.1 }!
            return AutoFilmChoice(id: f.id, reason: why.1 > 0.02 ? why.0 : (f.mono ? .monochrome : .soft), score: sum)
        }
        let all = AutoFilm.shelf.filter { known($0.id) }
        // The table's order breaks a tie, so the answer never depends on the sort.
        let order = Dictionary(uniqueKeysWithValues: AutoFilm.shelf.enumerated().map { ($1.id, $0) })
        func best(_ films: [AutoFilm]) -> [AutoFilmChoice] {
            films.map(rated).sorted { $0.score != $1.score ? $0.score > $1.score : order[$0.id]! < order[$1.id]! }
        }
        return Array(best(all.filter { !$0.mono }).prefix(2)) + best(all.filter(\.mono)).prefix(1)
    }

    static func isSlide(_ id: String) -> Bool { AutoFilm.shelf.first { $0.id == id }?.slide ?? false }
}

// MARK: - crop

struct AutoCrop: Equatable, Sendable {
    enum Reason: String, Sendable { case level, headroom, thirds, tighter, looking, centred }
    /// The rectangle before its turn, normalised to the picture, and the turn about its own middle (`Geometry`).
    var box: AutoBox
    var angle: Double
    var reason: Reason
    var score: Double
}

extension AutoRules {
    /// A tilt under this is not seen; one over that is meant.
    static let leastTilt = 0.4, mostTilt = 7.0
    /// How many times more of the edges have to be upright after a turn than before it.
    static let leastUpright = 1.05
    /// A suggestion has to beat the whole picture by this.
    static let leastGain = 0.06
    /// The least of each side a crop keeps.
    static let leastSide = 0.6

    /// Whether a rectangle turned about its middle stays in the picture (`Geometry.fits`, in the same words).
    static func fits(_ b: AutoBox, angle: Double, aspect: Double, slack: Double = 1e-9) -> Bool {
        let a = abs(angle) * .pi / 180, hw = b.width / 2 * aspect, hh = b.height / 2
        let x = hw * cos(a) + hh * sin(a), y = hw * sin(a) + hh * cos(a)
        return b.midX * aspect - x >= -slack && b.midX * aspect + x <= aspect + slack && b.midY - y >= -slack && b.midY + y <= 1 + slack
    }

    /// The share of each side a crop of the picture's own shape keeps when it is turned.
    static func kept(angle: Double, aspect: Double) -> Double {
        let a = abs(angle) * .pi / 180
        return min(aspect / (aspect * cos(a) + sin(a)), 1 / (aspect * sin(a) + cos(a)))
    }

    /// The turn that levels the picture, where it is worth making: not of a close portrait, whose tilt is the head's.
    static func levelling(_ s: AutoScene) -> Double {
        guard let a = s.level, abs(a) >= leastTilt, abs(a) <= mostTilt,
              (s.mainFaces.map(\.box.area).max() ?? 0) < 0.08 else { return 0 }
        if let e = s.edges, e.upright(after: a) < leastUpright * e.upright(after: 0) { return 0 }
        return (a * 10).rounded() / 10
    }

    /// How well a rectangle frames the scene: 0…1 or so, higher is better. The parts are what a photographer looks at.
    static func score(_ b: AutoBox, _ s: AutoScene) -> (total: Double, reason: AutoCrop.Reason)? {
        let faces = s.mainFaces
        // A face is in with air round it, or this is no crop. Where the picture itself cuts one, no more of it is cut.
        for f in s.faces where f.box.area >= 0.002 {
            let air = f.box.height * 0.25
            let need = AutoBox(x: f.box.x - f.box.width * 0.2, y: f.box.y - air, width: f.box.width * 1.4, height: f.box.height * 1.5)
            if b.x > max(need.x, 0) + 1e-9 || b.y > max(need.y, 0) + 1e-9 || b.maxX < min(need.maxX, 1) - 1e-9 || b.maxY < min(need.maxY, 1) - 1e-9 { return nil }
        }
        if let m = s.subject, m.area < 0.5, m.shared(b) < 0.92 * m.area { return nil }
        let seen = s.heat?.inside(b) ?? (mass: b.area, x: b.midX, y: b.midY)
        // Where the weight lies in the frame: the faces' middle, or what draws the eye.
        var px = (seen.x - b.x) / b.width, py = (seen.y - b.y) / b.height
        var part: [(AutoCrop.Reason, Double)] = []
        if !faces.isEmpty {
            let w = faces.reduce(0) { $0 + $1.box.area }
            px = (faces.reduce(0) { $0 + $1.box.midX * $1.box.area } / w - b.x) / b.width
            // The eyes, two fifths down a face.
            py = (faces.reduce(0) { $0 + ($1.box.y + $1.box.height * 0.4) * $1.box.area } / w - b.y) / b.height
            // The eyes a third down, or a little over it in a close one.
            part.append((.headroom, 0.30 * bump(py - 0.36, 0.13)))
            // Room on the side they look to.
            let yaw = faces.compactMap { f in f.yaw.map { $0 * f.box.area } }.reduce(0, +) / w
            let want = abs(yaw) < 0.25 ? 0.5 : (yaw > 0 ? 0.38 : 0.62)
            // One who looks at the camera may stand in the middle or on a third.
            let side = abs(yaw) < 0.25 ? max(bump(px - 0.5, 0.09), bump(px - 1 / 3.0, 0.07), bump(px - 2 / 3.0, 0.07)) : bump(px - want, 0.12)
            part.append((abs(yaw) < 0.25 ? .centred : .looking, 0.20 * side))
        } else {
            let third = max(bump(px - 1 / 3.0, 0.08), bump(px - 2 / 3.0, 0.08)) * 0.6 + max(bump(py - 1 / 3.0, 0.09), bump(py - 2 / 3.0, 0.09)) * 0.4
            let middle = bump(px - 0.5, 0.05) * 0.85
            part.append((middle > third ? .centred : .thirds, 0.32 * max(third, middle)))
        }
        // What draws the eye, kept, and gathered: more of it to each part of the frame.
        part.append((.tighter, 0.28 * min(seen.mass / b.area - 1, 1)))
        let keep = 0.9 * (seen.mass - 1)
        // What is cut away has a price of its own: pixels, and what the photographer chose to show.
        let price = 0.45 * (1 - b.area)
        // A subject against the edge, or cut by it.
        var edge = 0.0
        if let h = s.heat {
            let rim = 0.05
            let core = AutoBox(x: b.x + b.width * rim, y: b.y + b.height * rim, width: b.width * (1 - 2 * rim), height: b.height * (1 - 2 * rim))
            let onRim = (seen.mass - h.inside(core).mass) / max(seen.mass, 1e-6)
            edge = 0.5 * max(onRim - 0.12, 0)
        }
        let total = part.reduce(0) { $0 + $1.1 } + keep - price - edge
        return (total, part.max { $0.1 < $1.1 }!.0)
    }

    private static func bump(_ d: Double, _ width: Double) -> Double { exp(-(d * d) / (2 * width * width)) }

    /// The best few crops at the picture's own shape or `ratio` (width over height), best first; the levelled whole
    /// picture is one of them where the horizon asks for a turn. Empty where the picture is well as it is.
    static func crops(_ s: AutoScene, ratio: Double? = nil, most: Int = 6) -> [AutoCrop] {
        let aspect = s.aspect, turn = levelling(s)
        // The largest rectangle of the shape, in normalised sides, that holds at this turn about the middle.
        let shape = ratio ?? aspect
        var w = min(1, shape / aspect), h = min(1, aspect / shape)
        while !fits(AutoBox(x: 0.5 - w / 2, y: 0.5 - h / 2, width: w, height: h), angle: turn, aspect: aspect) { w *= 0.995; h *= 0.995 }
        let whole = AutoBox(x: 0.5 - w / 2, y: 0.5 - h / 2, width: w, height: h)
        var found: [AutoCrop] = []
        var scale = 1.0
        while min(w, h) * scale >= min(leastSide, min(w, h)) - 1e-9, scale >= leastSide {
            let cw = w * scale, ch = h * scale
            let steps = scale == 1 && ratio == nil ? 1 : 12
            for i in 0..<(steps == 1 ? 1 : steps + 1) {
                for j in 0..<(steps == 1 ? 1 : steps + 1) {
                    let fx = steps == 1 ? 0.5 : Double(i) / Double(steps), fy = steps == 1 ? 0.5 : Double(j) / Double(steps)
                    let b = steps == 1 ? whole : AutoBox(x: fx * (1 - cw), y: fy * (1 - ch), width: cw, height: ch)
                    guard fits(b, angle: turn, aspect: aspect, slack: 1e-6), let v = score(b, s) else { continue }
                    found.append(AutoCrop(box: b, angle: turn, reason: v.reason, score: v.total))
                }
            }
            scale -= 0.05
        }
        let bar: Double
        if ratio == nil {
            // Against the picture as it was taken, which nothing disqualifies.
            bar = (score(.full, s)?.total ?? -1) + leastGain
        } else {
            bar = -.infinity      // another shape was asked for: the best of it is the answer
        }
        var out: [AutoCrop] = []
        for c in found.sorted(by: { $0.score != $1.score ? $0.score > $1.score : $0.box.area > $1.box.area }) where c.score >= bar {
            if out.allSatisfy({ $0.box.overlap(c.box) < 0.82 }) { out.append(c) }
            if out.count == most { break }
        }
        // A crooked horizon is worth a turn whatever the framing is worth.
        if turn != 0, ratio == nil, !out.contains(where: { $0.box == whole }) {
            let level = AutoCrop(box: whole, angle: turn, reason: .level, score: score(whole, s)?.total ?? 0)
            out = Array(out.prefix(most - 1)) + [level]
        }
        if turn != 0 { out = out.map { c in var c = c; if c.box == whole { c.reason = .level }; return c } }
        return out
    }

    /// The crops with Vision's taste heard: `taste` −1…1 of each and of the picture as it was. It orders what the rules
    /// allowed and never brings in what they did not; a crop it likes clearly less than the picture is dropped.
    static func ranked(_ crops: [AutoCrop], taste: [Double?], whole: Double?, most: Int = 3) -> [AutoCrop] {
        guard let whole, crops.count == taste.count else { return Array(crops.prefix(most)) }
        return zip(crops, taste).compactMap { c, t -> AutoCrop? in
            guard let t else { return c }
            if t < whole - 0.15, c.reason != .level { return nil }
            var c = c
            c.score += 0.35 * min(max(t - whole, -0.3), 0.3)
            return c
        }.sorted { $0.score > $1.score }.prefix(most).map { $0 }
    }
}
