//  AutoSuggestion.swift — Auto's suggestions as changes of the edit: made, seen to be made, and taken back.
//
//  A suggestion owns the few fields its control sets and touches no other (`take`). Taking one back puts those fields
//  as they were when it was applied; a field the person has moved since is theirs, and the suggestion then no longer
//  counts as applied. No SwiftUI here: `tools/auto_analyzer_selftest.swift` compiles it.

import CoreGraphics
import Foundation

enum AutoSuggestion: Equatable, Sendable {
    case exposure(Double)
    /// The decode's, of a RAW.
    case decodeBalance(temperature: Double, tint: Double)
    /// Edit's, of any other file.
    case printBalance(temperature: Double, tint: Double)
    case film(String)
    case crop(AutoCrop, CropAspect)

    /// Which control it sets: two of one kind are never both applied.
    enum Kind: String, CaseIterable, Sendable { case exposure, balance, film, crop }
    var kind: Kind {
        switch self {
        case .exposure: .exposure
        case .decodeBalance, .printBalance: .balance
        case .film: .film
        case .crop: .crop
        }
    }

    /// Why a kind stands down on this edit; nil where it can be applied.
    enum Refusal: Sendable { case filmOff, monochrome, filmEdge, turned }
    static func refusal(_ kind: Kind, _ e: FrameEdit, monochrome: Bool) -> Refusal? {
        switch kind {
        case .exposure, .film: e.appliesFilm ? nil : .filmOff
        case .balance: e.appliesFilm && monochrome ? .monochrome : nil
        // Under a film edge the crop is kept aside; a quarter turn or a keystone is another picture than was measured.
        case .crop: e.filmEdge.effective ? .filmEdge : (e.geometry.quarterTurns != 0 || e.geometry.hasPerspective ? .turned : nil)
        }
    }

    /// The crop as the page's own: inside the picture whatever the rounding.
    static func geometry(_ c: AutoCrop, _ aspect: CropAspect, on e: FrameEdit, size: CGSize) -> Geometry {
        var g = Geometry()
        g.flipH = e.geometry.flipH; g.flipV = e.geometry.flipV
        g.aspect = aspect
        g.angle = c.angle
        g.crop = CropRect(x: c.box.x, y: c.box.y, width: c.box.width, height: c.box.height)
        g = g.fitted(in: size)
        // Its size is meant, so a later straighten keeps it; the whole picture levelled is "as large as fits".
        if c.reason != .level { g.intendedSize = CGSize(width: g.crop.width, height: g.crop.height) }
        return g
    }

    func apply(to e: inout FrameEdit, size: CGSize) {
        switch self {
        case .exposure(let ev):
            // Measured from the source's own exposure, so that is what it is added to.
            AEMethod.custom.apply(to: &e.params)
            e.params.exposureCompensationEV = ev
        case .decodeBalance(let t, let n): e.decode.setCustom(temperature: t, tint: n)
        case .printBalance(let t, let n):
            e.adjustments[.temperature] = t
            e.adjustments[.tint] = n
        case .film(let id): e.params.load(film: id)
        case .crop(let c, let aspect): e.geometry = Self.geometry(c, aspect, on: e, size: size)
        }
    }

    /// Whether the edit is as this suggestion leaves it.
    func isApplied(_ e: FrameEdit, size: CGSize) -> Bool {
        switch self {
        case .exposure(let ev): return !e.params.autoExposure && abs(e.params.exposureCompensationEV - ev) < 0.005
        case .decodeBalance(let t, let n):
            return !e.decode.readsCamera && abs(e.decode.temperature - t) < 0.5 && abs(e.decode.tint - n) < 0.5
        case .printBalance(let t, let n): return abs(e.adjustments[.temperature] - t) < 0.5 && abs(e.adjustments[.tint] - n) < 0.5
        case .film(let id): return e.params.filmStock == id
        case .crop(let c, let aspect):
            let g = Self.geometry(c, aspect, on: e, size: size), n = e.geometry
            return abs(g.angle - n.angle) < 1e-6 && abs(g.crop.x - n.crop.x) < 1e-6 && abs(g.crop.y - n.crop.y) < 1e-6
                && abs(g.crop.width - n.crop.width) < 1e-6 && abs(g.crop.height - n.crop.height) < 1e-6
        }
    }

    /// `kind`'s own fields of `was`, put into `e`.
    static func take(_ kind: Kind, of was: FrameEdit, into e: inout FrameEdit) {
        switch kind {
        case .exposure:
            e.params.autoExposure = was.params.autoExposure
            e.params.autoExposureMethod = was.params.autoExposureMethod
            e.params.exposureCompensationEV = was.params.exposureCompensationEV
        case .balance:
            let lens = e.decode.lensFields, treatment = e.decode.rawExposureTreatment
            e.decode = was.decode
            e.decode.lensFields = lens
            e.decode.rawExposureTreatment = treatment
            e.adjustments[.temperature] = was.adjustments[.temperature]
            e.adjustments[.tint] = was.adjustments[.tint]
        case .film:
            e.params.filmStock = was.params.filmStock
            e.params.printStock = was.params.printStock
            e.params.scanFilm = was.params.scanFilm
            e.params.digitalIntermediate = was.params.digitalIntermediate
        case .crop: e.geometry = was.geometry
        }
    }
}
