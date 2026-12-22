//  CullFlow.swift — the arithmetic of culling by hand: where a close look stands, what "keep only this one" decides, and
//  the steps ⌘Z walks. Foundation only, so `cull_selftest` holds it on any machine.

import Foundation

/// A place in a picture, 0…1 from its top left.
struct CullPoint: Hashable, Sendable {
    var x: Double, y: Double
    static let middle = CullPoint(x: 0.5, y: 0.5)
}

/// The look at a picture's own pixels, shared by every picture on the page: the next one, and the one beside it, are
/// looked at in the same place, which is how two frames of a burst are told apart.
struct CullCloseUp: Equatable, Sendable {
    var on = false
    var centre = CullPoint.middle

    /// Where a picture `drawn` long stands in a `pane` when `centre` of it is asked for in the middle: never past its own
    /// edge, and in the middle where it is the smaller. Along one axis; the answer is its leading edge.
    static func origin(_ centre: Double, drawn: Double, pane: Double) -> Double {
        drawn <= pane ? (pane - drawn) / 2 : min(0, max(pane - drawn, pane / 2 - centre * drawn))
    }

    /// `centre` once the picture is dragged by `move`: from where it really stands, so a drag back from an edge answers
    /// at once.
    static func dragged(_ centre: Double, by move: Double, drawn: Double, pane: Double) -> Double {
        guard drawn > pane else { return centre }
        let at = min(0, max(pane - drawn, origin(centre, drawn: drawn, pane: pane) + move))
        return (pane / 2 - at) / drawn
    }

    /// The place in a picture of `aspect` (width ÷ height) fitted in the pane that `x`, `y` is over; nil beside it.
    static func place(x: Double, y: Double, aspect: Double, width: Double, height: Double) -> CullPoint? {
        guard aspect > 0, width > 0, height > 0 else { return nil }
        let w = min(width, height * aspect), h = w / aspect
        let p = CullPoint(x: (x - (width - w) / 2) / w, y: (y - (height - h) / 2) / h)
        return (0...1).contains(p.x) && (0...1).contains(p.y) ? p : nil
    }

    /// The middle of the largest face, where focus is judged; nil where there is none.
    static func face(_ boxes: [CullBox]) -> CullPoint? {
        boxes.max { $0.area < $1.area }.map { CullPoint(x: $0.x + $0.width / 2, y: $0.y + $0.height / 2) }
    }
}

enum CullFlow {
    /// *Keep only this one*: `key` picked and the others taken with it rejected, but for those the person picked
    /// themselves. Only what changes is in the answer.
    static func keepOnly(_ key: String, of group: [String], decisions: [String: CullDecision]) -> [String: CullDecision?] {
        var out: [String: CullDecision?] = [:]
        for k in group where k != key && decisions[k] == nil { out[k] = .some(.reject) }
        if decisions[key] != .pick { out[key] = .some(.pick) }
        return out
    }

    /// The first picture after `current` that is not of its group: where to go once a burst is settled.
    static func afterGroup<ID: Equatable>(_ current: ID, in order: [ID], leader: (ID) -> String?) -> ID? {
        guard let i = order.firstIndex(of: current) else { return nil }
        guard let l = leader(current) else { return i + 1 < order.count ? order[i + 1] : nil }
        return order[(i + 1)...].first { leader($0) != l }
    }

    /// What `current` is compared with: the best of the others taken with it that are shown, else the next picture shown,
    /// else the one before.
    static func rival<ID: Hashable>(of current: ID, group: [ID], in order: [ID]) -> ID? {
        let shown = Set(order)
        if let best = group.first(where: { $0 != current && shown.contains($0) }) { return best }
        guard let i = order.firstIndex(of: current) else { return nil }
        return i + 1 < order.count ? order[i + 1] : i > 0 ? order[i - 1] : nil
    }
}

/// Undo and redo of steps that are each put back by their opposite: `apply` does a step and answers with what undoes it.
struct CullSteps<Step> {
    private(set) var done: [Step] = []
    private(set) var undone: [Step] = []
    /// `undo` takes back what the person has just done.
    mutating func record(undo: Step) {
        done.append(undo)
        undone = []
        if done.count > 500 { done.removeFirst() }
    }
    mutating func undo(_ apply: (Step) -> Step) { if let s = done.popLast() { undone.append(apply(s)) } }
    mutating func redo(_ apply: (Step) -> Step) { if let s = undone.popLast() { done.append(apply(s)) } }
}
