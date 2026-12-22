//  AutoDesk.swift — Auto as the develop page sees it: a photograph measured when it is asked, its suggestions, and
//  each one applied or taken back.
//
//  - **Nothing runs until it is asked**, and nothing it finds is applied until it is chosen: the suggestions are shown
//    with their reasons, and each is a tick.
//  - **Each tick is one Undo step** of the page's, named as the control's own would be; Apply All is one step together.
//  - The photograph's original is only read.
//  - What was found is kept while the app is open, for the last few photographs, and never on disk: it takes about a
//    second to find again.

import CoreGraphics
import Foundation
import Observation

@MainActor
@Observable
final class AutoDesk {
    static let shared = AutoDesk()

    /// A crop to offer, and what it leaves of the picture. (`CGImage` never changes once made.)
    struct Offer: @unchecked Sendable {
        var crop: AutoCrop
        var picture: CGImage?
    }

    /// Which picture was measured: the file, how its lens is corrected, and whose decode. Read on every pass of the page,
    /// so nothing here asks the disk (`OpenFrameSession.findSource` does).
    struct Key: Equatable, Sendable {
        var url: URL
        var lens: DecodeSettings.LensFields
        var decoder: RawDecoderChoice
        @MainActor init?(_ session: OpenFrameSession) {
            guard let url = session.frame?.developSource else { return nil }
            self.url = url
            lens = session.edit.decode.lensFields
            decoder = .current
        }
    }

    /// What was found of one photograph.
    struct Found: Sendable {
        var key: Key
        var reading: AutoAnalyzer.Reading
        var balance: Balance?
        var films: [AutoFilmChoice]
        var shape: CropAspect
        var crops: [Offer]
        struct Balance: Sendable { var cast: AutoBalance.Cast; var suggestion: AutoSuggestion }
    }
    enum State {
        case measuring
        case ready(Found)
        case failed
    }

    private(set) var states: [UUID: State] = [:]
    /// The shape crops are looked for in, for the next photograph too.
    private(set) var shape = CropAspect.original
    /// Each kind's edit as it was before its suggestion was ticked.
    @ObservationIgnored private var before: [UUID: [AutoSuggestion.Kind: FrameEdit]] = [:]
    @ObservationIgnored private var recent: [UUID] = []
    @ObservationIgnored private var asked: [UUID: Int] = [:]
    @ObservationIgnored private var count = 0
    private static let kept = 16

    /// The shapes offered: the picture's own first.
    static let shapes: [CropAspect] = [.original, .square, .r5x4, .r4x3, .r3x2, .r16x9]

    /// What was found of this photograph, while it is still of the picture the page decodes.
    func found(_ session: OpenFrameSession) -> Found? {
        guard case .ready(let f)? = states[session.frameID], f.key == Key(session) else { return nil }
        return f
    }
    func isMeasuring(_ id: UUID) -> Bool { if case .measuring? = states[id] { true } else { false } }
    func hasFailed(_ id: UUID) -> Bool { if case .failed? = states[id] { true } else { false } }

    // MARK: measuring

    func measure(_ session: OpenFrameSession) {
        guard let source = session.findSource, let key = Key(session), !isMeasuring(session.frameID) else { return }
        let id = session.frameID, shape = shape
        states[id] = .measuring
        count += 1
        let turn = count
        asked[id] = turn
        Task {
            let made: State
            do {
                made = .ready(try await CullAnalyzer.off { try Self.find(source, key, shape: shape) })
            } catch {
                Log.warn(.library, "auto: the photograph was not measured", ["error": Log.words(error)])
                made = .failed
            }
            guard asked[id] == turn else { return }
            states[id] = made
            keep(id)
            // The shape was changed meanwhile: its crops, on what is measured already.
            if self.shape != shape { look(for: self.shape, id) }
        }
    }

    private nonisolated static func find(_ source: FindSource, _ key: Key, shape: CropAspect) throws -> Found {
        let r = try AutoAnalyzer.read(source.url, isRAW: source.isRAW, decode: source.decode, decoder: source.decoder)
        var balance: Found.Balance?
        if let b = AutoRules.balance(r.scene) {
            if source.isRAW {
                balance = AutoAnalyzer.decodeBalance(b, url: source.url, decode: source.decode, decoder: source.decoder)
                    .map { .init(cast: b.cast, suggestion: .decodeBalance(temperature: $0.temperature, tint: $0.tint)) }
            } else {
                let p = AutoRules.printBalance(b)
                balance = .init(cast: b.cast, suggestion: .printBalance(temperature: p.temperature, tint: p.tint))
            }
        }
        return Found(key: key, reading: r, balance: balance, films: AutoRules.films(r.scene), shape: shape, crops: crops(r, shape))
    }

    private nonisolated static func crops(_ r: AutoAnalyzer.Reading, _ shape: CropAspect) -> [Offer] {
        AutoAnalyzer.crops(r, ratio: ratio(shape, r.scene.aspect)).map { Offer(crop: $0, picture: AutoAnalyzer.drawn($0, of: r.picture, longEdge: 320)) }
    }

    /// The shape the way the picture stands: an upright picture's 5:4 is 4:5.
    nonisolated static func standing(_ shape: CropAspect, _ aspect: Double) -> CropAspect {
        aspect < 1 && shape != .original && shape != .square ? shape.transposed : shape
    }
    private nonisolated static func ratio(_ shape: CropAspect, _ aspect: Double) -> Double? {
        shape == .original ? nil : standing(shape, aspect).ratio(sourceAspect: aspect)
    }

    func choose(_ shape: CropAspect, _ session: OpenFrameSession) {
        guard shape != self.shape else { return }
        self.shape = shape
        look(for: shape, session.frameID)
    }

    private func look(for shape: CropAspect, _ id: UUID) {
        guard case .ready(let f)? = states[id], f.shape != shape else { return }
        let turn = asked[id], reading = f.reading
        Task {
            guard let crops = try? await CullAnalyzer.off({ Self.crops(reading, shape) }),
                  asked[id] == turn, self.shape == shape, case .ready(var now)? = states[id] else { return }
            now.shape = shape
            now.crops = crops
            states[id] = .ready(now)
        }
    }

    private func keep(_ id: UUID) {
        recent.removeAll { $0 == id }
        recent.append(id)
        while recent.count > Self.kept {
            let old = recent.removeFirst()
            states[old] = nil; before[old] = nil; asked[old] = nil
        }
    }

    // MARK: the suggestions

    /// The exposure for the film that is in: a slide holds less.
    static func exposure(_ f: Found, _ e: FrameEdit) -> AutoExposure? {
        AutoRules.exposure(f.reading.scene, slide: StockCatalog.shared.isSlide(e.params.filmStock))
    }

    static func size(_ session: OpenFrameSession) -> CGSize {
        let s = session.frame?.originalSize ?? PixelSize(width: 1, height: 1)
        return CGSize(width: s.width, height: s.height)
    }

    static func refusal(_ kind: AutoSuggestion.Kind, _ session: OpenFrameSession) -> AutoSuggestion.Refusal? {
        AutoSuggestion.refusal(kind, session.edit, monochrome: StockCatalog.shared.isMonochrome(session.edit.params.filmStock))
    }

    /// The best of each kind that this edit takes, in the order they are made: the film first, since the exposure is for it.
    func best(_ f: Found, _ session: OpenFrameSession) -> [AutoSuggestion] {
        var e = session.edit, out: [AutoSuggestion] = []
        if Self.refusal(.film, session) == nil, let film = f.films.first { out.append(.film(film.id)); e.params.load(film: film.id) }
        let mono = StockCatalog.shared.isMonochrome(e.params.filmStock)
        if AutoSuggestion.refusal(.exposure, e, monochrome: mono) == nil, let x = Self.exposure(f, e) { out.append(.exposure(x.ev)) }
        if AutoSuggestion.refusal(.balance, e, monochrome: mono) == nil, let b = f.balance { out.append(b.suggestion) }
        if Self.refusal(.crop, session) == nil, let c = f.crops.first { out.append(.crop(c.crop, Self.standing(f.shape, f.reading.scene.aspect))) }
        return out
    }

    func isApplied(_ s: AutoSuggestion, _ session: OpenFrameSession) -> Bool { s.isApplied(session.edit, size: Self.size(session)) }

    /// Ticked, or the tick taken off: the control as it was before.
    func toggle(_ s: AutoSuggestion, _ session: OpenFrameSession) {
        let size = Self.size(session)
        if isApplied(s, session) {
            // A film that was in already is not Auto's to take out.
            if s.kind == .film, before[session.frameID]?[.film] == nil { return }
            let was = before[session.frameID]?[s.kind] ?? Self.rest(session.edit)
            before[session.frameID]?[s.kind] = nil
            session.change { AutoSuggestion.take(s.kind, of: was, into: &$0) }
        } else {
            note(s.kind, session)
            session.change { s.apply(to: &$0, size: size) }
        }
    }

    func applyAll(_ session: OpenFrameSession) {
        guard let f = found(session) else { return }
        let size = Self.size(session), all = best(f, session).filter { !isApplied($0, session) }
        guard !all.isEmpty else { return }
        for s in all { note(s.kind, session) }
        session.recording(.develop, HistoryLabel("Auto suggestions")) {
            session.change { e in for s in all { s.apply(to: &e, size: size) } }
        }
    }

    /// The edit a tick is to be taken back to. Another suggestion of the kind ticked over the first keeps the first's.
    private func note(_ kind: AutoSuggestion.Kind, _ session: OpenFrameSession) {
        let id = session.frameID
        if before[id]?[kind] != nil, let f = found(session), all(f, session).contains(where: { $0.kind == kind && isApplied($0, session) }) { return }
        before[id, default: [:]][kind] = session.edit
    }

    private func all(_ f: Found, _ session: OpenFrameSession) -> [AutoSuggestion] {
        var out = f.films.map { AutoSuggestion.film($0.id) } + f.crops.map { .crop($0.crop, Self.standing(f.shape, f.reading.scene.aspect)) }
        if let x = Self.exposure(f, session.edit) { out.append(.exposure(x.ev)) }
        if let b = f.balance { out.append(b.suggestion) }
        return out
    }

    /// Where a tick was made before the app was opened, there is no "before": a new photograph's settings.
    private static func rest(_ e: FrameEdit) -> FrameEdit {
        var was = FrameEdit()
        was.decode = e.decode
        was.decode.setAsShot()
        return was
    }
}
