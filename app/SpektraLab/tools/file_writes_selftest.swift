//  file_writes_selftest.swift — an export's file written beside the engine (`Sources/Engine/FileWrites.swift`): the
//  caller goes on at once, one write at a time and in order, `room` waits for them, an outcome is taken once, and what
//  is held is said while it is held.
import Foundation

@main struct FileWritesSelftest {
    nonisolated(unsafe) static var count = 0
    nonisolated(unsafe) static var failed = 0
    static func hold(_ ok: Bool, _ what: String) { if ok { count += 1 } else { failed += 1; print("FAIL: \(what)") } }

    final class Seen: @unchecked Sendable {
        private let lock = NSLock()
        private var order: [Int] = [], now = 0, most = 0
        func begin() { lock.lock(); now += 1; most = max(most, now); lock.unlock() }
        func end(_ i: Int) { lock.lock(); now -= 1; order.append(i); lock.unlock() }
        var read: (order: [Int], most: Int) { lock.lock(); defer { lock.unlock() }; return (order, most) }
    }

    static func main() async {
        let writes = FileWrites<Int>(), gate = DispatchSemaphore(value: 0), a = UUID()
        writes.write(a, bytes: 100, beside: true) { gate.wait(); return 1 }
        hold(writes.held == 200, "a write holds its picture and its encoder's (\(writes.held))")
        // Taken before it is written: the taker waits, and gets it.
        let taken = Task { await writes.take(a) }
        try? await Task.sleep(nanoseconds: 50_000_000)
        gate.signal()
        let first = await taken.value, again = await writes.take(a)
        hold(first == 1, "the outcome comes when the file is written")
        hold(again == nil, "an outcome is taken once")
        hold(writes.held == 0, "nothing is held once it is written")
        let never = await writes.take(UUID())
        hold(never == nil, "a job that handed nothing over has no outcome, and is not waited for")

        let seen = Seen(), ids = (0..<6).map { _ in UUID() }
        for (i, id) in ids.enumerated() {
            writes.write(id, bytes: 1, beside: i != 3) { seen.begin(); usleep(5_000); seen.end(i); return i }
            if i == 3 { hold(seen.read.order == [0, 1, 2, 3], "in line: written before the caller goes on, after those before it") }
        }
        writes.room()
        hold(seen.read.order == Array(0..<6), "in the order given (\(seen.read.order))")
        hold(seen.read.most == 1, "one at a time (\(seen.read.most))")
        var all: [Int?] = []
        for id in ids { all.append(await writes.take(id)) }
        hold(all == (0..<6).map { Optional($0) }, "each job its own outcome")

        let lost = UUID()
        writes.ended(lost, -1)
        let said = await writes.take(lost)
        hold(said == -1, "a job that never reached its write says what became of it")

        let mb: UInt64 = 1 << 20
        hold(!FileWrites<Int>.fits(360 * mb, available: 8192 * mb) && !FileWrites<Int>.fits(360 * mb, available: 5000 * mb), "in line, whatever the room: beside was not measured faster")
        print("file writes: \(count) passed, \(failed) failed, 0 skipped")
        if failed > 0 { exit(1) }
    }
}
