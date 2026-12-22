// raw9_verdicts_selftest.swift — which files Apple's RAW 9 does not support, remembered (Sources/Engine/Raw9Verdicts.swift):
// by the file as it is, only the "no"s kept across a relaunch, dropped on another macOS, kept for a file whose disk is
// away, and taken off when the file later says yes.

import Foundation

/// The app's lock (`Engine/LensCorrection.swift`), as `Raw9Verdicts` uses it.
final class Locked<Value>: @unchecked Sendable {
    private var value: Value
    private let lock = NSLock()
    init(_ value: Value) { self.value = value }
    func withLock<T>(_ body: (inout Value) throws -> T) rethrows -> T { lock.lock(); defer { lock.unlock() }; return try body(&value) }
}

@main enum Raw9VerdictsSelftest {
    static var count = 0
    static func hold(_ ok: Bool, _ what: String) {
        guard ok else { print("FAIL: \(what)"); exit(1) }
        count += 1
    }

    static func main() {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent("raw9-verdicts-\(getpid())")
        try? fm.removeItem(at: dir)
        try! fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }
        let store = dir.appendingPathComponent("raw9-verdicts.json")
        Raw9Verdicts.system = "27.0"
        Raw9Verdicts.load(from: store)

        let no = dir.appendingPathComponent("a.ORF"), yes = dir.appendingPathComponent("b.NEF")
        fm.createFile(atPath: no.path, contents: Data(repeating: 1, count: 100))
        fm.createFile(atPath: yes.path, contents: Data(repeating: 2, count: 100))
        hold(!Raw9Verdicts.known(no) && !Raw9Verdicts.lacks(no), "a file never asked has no verdict")
        hold(Raw9Verdicts.record(no, supported: false) && Raw9Verdicts.record(yes, supported: true), "both answers are news")
        hold(!Raw9Verdicts.record(no, supported: false), "the same answer again is not")
        hold(Raw9Verdicts.lacks(no) && Raw9Verdicts.known(yes) && !Raw9Verdicts.lacks(yes), "a no and a yes are kept apart")

        Raw9Verdicts.flush()
        Raw9Verdicts.load(from: store)
        hold(Raw9Verdicts.lacks(no), "a no is kept across a relaunch")
        hold(!Raw9Verdicts.known(no), "and asked again once: macOS adds cameras between versions")
        hold(!Raw9Verdicts.record(no, supported: false) && Raw9Verdicts.known(no), "the same no is no news, and not asked twice")
        hold(!Raw9Verdicts.known(yes) && !Raw9Verdicts.lacks(yes), "a yes is asked again, and is RAW 9's meanwhile")

        // Its disk away: the last verdict stands, and nothing is asked.
        let held = dir.appendingPathComponent("held")
        try! fm.moveItem(at: no, to: held)
        hold(Raw9Verdicts.lacks(no) && Raw9Verdicts.known(no), "a file that is away keeps its verdict")
        try! fm.moveItem(at: held, to: no)
        hold(Raw9Verdicts.lacks(no), "and has it when it is back")

        // A camera an update brought to RAW 9.
        hold(Raw9Verdicts.record(no, supported: true) && !Raw9Verdicts.lacks(no), "a yes takes the no off")
        Raw9Verdicts.flush()
        Raw9Verdicts.load(from: store)
        hold(!Raw9Verdicts.lacks(no), "and off the disk")

        // Edited: another file, asked again.
        Raw9Verdicts.record(no, supported: false)
        let h = try! FileHandle(forWritingTo: no)
        h.seekToEndOfFile(); h.write(Data([9])); h.closeFile()
        hold(!Raw9Verdicts.known(no) && !Raw9Verdicts.lacks(no), "an edited file is asked again")

        // Another macOS.
        Raw9Verdicts.record(no, supported: false)
        Raw9Verdicts.flush()
        Raw9Verdicts.system = "27.1"
        Raw9Verdicts.load(from: store)
        hold(!Raw9Verdicts.lacks(no), "another system's verdicts are dropped")
        print("raw9 verdicts checks: \(count) passed")
    }
}
