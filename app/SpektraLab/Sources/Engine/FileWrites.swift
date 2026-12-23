//  FileWrites.swift — an export's file, encoded and written beside the engine instead of on its queue.
//
//  Until 2026-12-22 `EngineHost.deliver` encoded and wrote on the engine's queue, so in a batch the next picture's
//  decode waited for the last one's encoder (a CPU's work, while the GPU stood idle), and so did an edit made on the
//  develop page during an export. Now the picture is made on that queue and its file here.
//
//  - **One at a time, in the order given.** At most one finished picture waits for its file: the engine's queue takes
//    `room` before it makes the next one, which is no longer than it used to wait for the same encoder.
//  - **Beside only where the Mac has the memory for it** (`fits`); elsewhere the file is written before the job ends,
//    as before. The pixels are the same either way: they are made before anything here begins.
//  - **What it holds is said** (`held`), so the scheduler plans the next render round it (`MemoryReading.holding`).
//
//  An outcome is taken once (`take`), which waits for the file; nil for a job that never handed one over. Any thread.
//  No dependencies, so `tools/file_writes_selftest.swift` compiles it alone.

import Foundation

final class FileWrites<Outcome: Sendable>: @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.spektralab.export.write", qos: .userInitiated)
    private let lock = NSLock()
    private var outcomes: [UUID: Outcome] = [:]
    /// Handed over and not written yet, with the bytes each holds.
    private var writing: [UUID: UInt64] = [:]
    private var takers: [UUID: CheckedContinuation<Outcome?, Never>] = [:]

    /// Whether a picture of `bytes` may be written while the next is rendered, with `available` bytes to be had on the
    /// host: room for the next render (a 45 MP RAW's is 3.4 GB, `CostModel`) after this picture and its encoder.
    /// **Never, for now**: measured on hosted Macs (2026-12-22, `--export-overlap-check`), four pictures took 28.3 s in line
    /// and 31.6 beside (JPEG, macOS 27), 35.9 and 33.7 (TIFF), 66.1 and 61.0 (JPEG, Intel), within the runs' own spread.
    /// The room it asked for was 4 GB and four times the picture.
    static func fits(_ bytes: UInt64, available: UInt64) -> Bool { false }

    /// Waits until nothing is being written.
    func room() { queue.sync {} }

    /// Runs `body`, the job's encode and write, and keeps what it answers for `take`: beside the caller, or before this
    /// returns. `bytes` is the picture it holds.
    func write(_ id: UUID, bytes: UInt64, beside: Bool, _ body: @escaping () -> Outcome) {
        lock.lock(); writing[id] = bytes; lock.unlock()
        let run = { [self] in ended(id, autoreleasepool(invoking: body)) }
        if beside { queue.async(execute: run) } else { queue.sync(execute: run) }
    }

    /// The job never reached its write: this is what became of it.
    func ended(_ id: UUID, _ outcome: Outcome) {
        lock.lock()
        writing[id] = nil
        let taker = takers.removeValue(forKey: id)
        if taker == nil { outcomes[id] = outcome }
        lock.unlock()
        taker?.resume(returning: outcome)
    }

    /// What became of the job's file, once, when it is written.
    func take(_ id: UUID) async -> Outcome? {
        await withCheckedContinuation { c in
            lock.lock()
            if writing[id] != nil { takers[id] = c; lock.unlock(); return }
            let made = outcomes.removeValue(forKey: id)
            lock.unlock()
            c.resume(returning: made)
        }
    }

    /// What the files being written take: each picture, and as much again for its encoder, which no reading of the
    /// host shows when a write has just begun. 0 when nothing is written.
    var held: UInt64 { lock.lock(); defer { lock.unlock() }; return writing.values.reduce(0) { $0 + 2 * $1 } }
}
