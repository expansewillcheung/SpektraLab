//  LookTrail.swift — which picture was in front before this one: whose settings *Apply Previous Settings* gives.

import Foundation

struct LookTrail<ID: Equatable>: Equatable {
    private(set) var current: ID?
    private(set) var previous: ID?

    /// `id` came to the front of the develop page. The same one again (the library and back) is no step.
    mutating func opened(_ id: ID) {
        guard id != current else { return }
        previous = current
        current = id
    }
}
