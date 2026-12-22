//  Raw9Verdicts.swift — which files Apple's RAW 9 does not support, remembered (2026-12-22).
//
//  RAW 9 is opted into file by file: `CIRAWFilter.supportedDecoderVersions` lists it or not, and a camera it does not
//  support is decoded by the version Core Image opens the file with, under that version's keys (`RawDecoderChoice.forFile`).
//  A key is made for every frame of a library, at any rate, so it cannot open the file to ask; it reads this.
//  (`CIRAWFilter.supportedCameraModels` is not used: its list omits cameras whose files do support RAW 9.)
//
//  - **By the file as it is**: its path, its size and its modification time. A file replaced or edited is asked again.
//  - **Only "not supported" is kept on disk** (`LensProfiles/raw9-verdicts.json`), so a relaunch does not name such a file
//    RAW 9 and then not. A supported file is the default answer, kept for the session so it is asked once.
//  - **Of one system**: another macOS's verdicts are dropped. macOS also downloads support for cameras between versions
//    (seen on macOS 27.4, 2026-12-22), so a kept "no" stands for the keys but is asked again once a launch, at the file's
//    first request (`known`), and at any decode (`RawExposure.filter`); a "supported" takes it off.
//
//  Foundation only: `tools/raw9_verdicts_selftest.swift` compiles it.

import Foundation

enum Raw9Verdicts {
    private struct Verdict: Codable, Equatable {
        enum CodingKeys: String, CodingKey { case size = "size", modified = "modified", supported = "supported" }
        var size: Int64
        /// Milliseconds since 1970.
        var modified: Int64
        var supported: Bool
        func isOf(_ other: (size: Int64, modified: Int64)) -> Bool { size == other.size && modified == other.modified }
    }
    private struct Store: Codable {
        enum CodingKeys: String, CodingKey { case system = "system", files = "files" }
        var system: String
        var files: [String: Verdict]
    }
    private struct State {
        var file: URL?
        var files: [String: Verdict] = [:]
        /// The files asked since launch: a "no" read from disk is not one.
        var asked: Set<String> = []
        var writing = false
    }

    /// The system the verdicts are of; a self-test sets its own.
    nonisolated(unsafe) static var system = ProcessInfo.processInfo.operatingSystemVersionString
    private static let state = Locked(State())
    private static let writer = DispatchQueue(label: "com.spektralab.mac.raw9", qos: .utility)

    private static func stamp(_ path: String) -> (size: Int64, modified: Int64)? {
        var st = stat()
        guard stat(path, &st) == 0 else { return nil }
        return (Int64(st.st_size), Int64(st.st_mtimespec.tv_sec) * 1000 + Int64(st.st_mtimespec.tv_nsec) / 1_000_000)
    }

    /// Reads the kept verdicts of this system from `file` (nil: none kept, nothing written).
    static func load(from file: URL?) {
        var files: [String: Verdict] = [:]
        if let file, let data = try? Data(contentsOf: file), let kept = try? JSONDecoder().decode(Store.self, from: data),
           kept.system == system { files = kept.files }
        state.withLock { $0.file = file; $0.files = files; $0.asked = [] }
    }

    /// RAW 9 does not support this file as it is now. A file that cannot be read now (its disk away) keeps its last
    /// verdict, so its keys do not move while it is away. The disk is asked only of a file with a "no".
    static func lacks(_ url: URL) -> Bool {
        let path = url.standardizedFileURL.path
        guard let v = state.withLock({ $0.files[path] }), !v.supported else { return false }
        guard let now = stamp(path) else { return true }
        return v.isOf(now)
    }

    /// The file as it is now has been asked since launch, or cannot be read to be asked.
    static func known(_ url: URL) -> Bool {
        let path = url.standardizedFileURL.path
        guard let now = stamp(path) else { return true }
        return state.withLock { s in s.asked.contains(path) && s.files[path]?.isOf(now) == true }
    }

    /// Keeps what the file said; true where that is news.
    @discardableResult
    static func record(_ url: URL, supported: Bool) -> Bool {
        let path = url.standardizedFileURL.path
        guard let now = stamp(path) else { return false }
        let v = Verdict(size: now.size, modified: now.modified, supported: supported)
        let (changed, write) = state.withLock { s -> (Bool, Bool) in
            s.asked.insert(path)
            let was = s.files[path]
            guard was != v else { return (false, false) }
            s.files[path] = v
            // The file on disk holds the "no"s alone.
            guard s.file != nil, !s.writing, !supported || was?.supported == false else { return (true, false) }
            s.writing = true
            return (true, true)
        }
        // An import tells a card's worth of files at once: written once, a second later.
        if write { writer.asyncAfter(deadline: .now() + 1) { flush() } }
        return changed
    }

    /// Writes the "no"s now.
    static func flush() {
        let (file, files) = state.withLock { s -> (URL?, [String: Verdict]) in
            s.writing = false
            return (s.file, s.files.filter { !$0.value.supported })
        }
        guard let file else { return }
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? enc.encode(Store(system: system, files: files)) else { return }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: file, options: .atomic)
    }
}
