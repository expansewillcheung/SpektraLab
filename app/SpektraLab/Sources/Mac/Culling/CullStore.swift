//  CullStore.swift — what culling keeps: `MacLibrary/culling.sqlite`, by the system's SQLite, as the edit history is
//  (`SQLiteEditHistoryStore`).
//
//      measure(key PRIMARY KEY, size, mtime, version, taken, camera, data JSON, print BLOB, vectors BLOB)
//      mark(key PRIMARY KEY, data JSON)          -- the last verdict (`MacCulling.Mark`)
//      decision(key PRIMARY KEY, value)          -- the person's own pick or reject
//      applied(key PRIMARY KEY, label)           -- the colour label Apply gave, so that it may change its own and no other
//      face(id PRIMARY KEY, key, x, y, w, h)     -- where each face is
//      kept(name PRIMARY KEY, data)              -- `people`
//
//  `key` is `CatalogSourcesStore.key(path)`, the join every other part of the app has with a file. A file whose size or
//  date changed is measured again. The numbers are blobs and not JSON: 768 floats of print are 3 KB so, 9 KB as text.
//  A deleted file (or a deleted database) loses only suggestions, names of people and decisions; no picture is here.

import Foundation
import SQLite3

/// Where one face is.
struct CullFaceRef: Hashable, Sendable, Identifiable {
    let id: UUID
    let key: String
    let box: CullBox
}

actor CullStore {
    struct Stamp: Equatable, Sendable {
        var size: Int
        var mtime: Double
        init?(_ url: URL) {
            guard let v = try? FileManager.default.attributesOfItem(atPath: url.path),
                  let size = v[.size] as? Int, let date = v[.modificationDate] as? Date else { return nil }
            self.size = size; mtime = date.timeIntervalSince1970
        }
        init(size: Int, mtime: Double) { self.size = size; self.mtime = mtime }
    }
    struct Kept: Sendable {
        var marks: [String: MacCulling.Mark] = [:]
        var decisions: [String: CullDecision] = [:]
        var applied: [String: Int] = [:]
        var faces: [CullFaceRef] = []
        var people = CullPeople()
    }
    struct Failure: Error { let why: String }

    static let schema: Int32 = 1
    static var file: URL { ImportService.root.appending(path: "MacLibrary/culling.sqlite") }

    let url: URL
    private var handle: OpaquePointer?
    init(url: URL = CullStore.file) { self.url = url }
    deinit { if let handle { sqlite3_close_v2(handle) } }

    // MARK: the file

    private func database() throws -> OpaquePointer {
        if let handle { return handle }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        var opened: OpaquePointer?
        guard sqlite3_open_v2(url.path, &opened, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_NOMUTEX, nil) == SQLITE_OK, let db = opened else {
            let why = opened.map { String(cString: sqlite3_errmsg($0)) } ?? "cannot open"
            sqlite3_close_v2(opened)
            throw Failure(why: why)
        }
        do {
            sqlite3_busy_timeout(db, 2000)
            var found: Int32 = 0
            try Self.rows(db, "PRAGMA user_version") { found = sqlite3_column_int($0, 0) }
            // A newer build's file is left as it is.
            guard found <= Self.schema else { throw Failure(why: "made by a newer version (\(found))") }
            try Self.run(db, "PRAGMA journal_mode = WAL")
            try Self.run(db, "PRAGMA synchronous = NORMAL")
            for table in ["measure(key TEXT PRIMARY KEY NOT NULL, size INTEGER, mtime REAL, version INTEGER, taken REAL, camera TEXT, data BLOB, print BLOB, vectors BLOB)",
                          "mark(key TEXT PRIMARY KEY NOT NULL, data BLOB)", "decision(key TEXT PRIMARY KEY NOT NULL, value TEXT)",
                          "applied(key TEXT PRIMARY KEY NOT NULL, label INTEGER)",
                          "face(id TEXT PRIMARY KEY NOT NULL, key TEXT, x REAL, y REAL, w REAL, h REAL)",
                          "kept(name TEXT PRIMARY KEY NOT NULL, data BLOB)"] {
                try Self.run(db, "CREATE TABLE IF NOT EXISTS " + table)
            }
            try Self.run(db, "CREATE INDEX IF NOT EXISTS face_key ON face(key)")
            try Self.run(db, "PRAGMA user_version = \(Self.schema)")
        } catch {
            sqlite3_close_v2(db)
            throw error
        }
        handle = db
        return db
    }

    private enum Value {
        case text(String?), real(Double?), int(Int), blob(Data?)
    }

    private static func rows(_ db: OpaquePointer, _ sql: String, _ values: [Value] = [], each: (OpaquePointer) throws -> Void) throws {
        var made: OpaquePointer?
        defer { sqlite3_finalize(made) }
        guard sqlite3_prepare_v2(db, sql, -1, &made, nil) == SQLITE_OK, let s = made else { throw Failure(why: String(cString: sqlite3_errmsg(db))) }
        // SQLite copies what it is given: the Swift value does not outlive the call.
        let copied = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        for (i, v) in values.enumerated() {
            let n = Int32(i + 1)
            switch v {
            case .text(let t?): sqlite3_bind_text(s, n, t, -1, copied)
            case .real(let r?): sqlite3_bind_double(s, n, r)
            case .int(let k): sqlite3_bind_int64(s, n, Int64(k))
            case .blob(let d?): _ = d.withUnsafeBytes { sqlite3_bind_blob(s, n, $0.baseAddress, Int32($0.count), copied) }
            default: sqlite3_bind_null(s, n)
            }
        }
        while true {
            switch sqlite3_step(s) {
            case SQLITE_ROW: try each(s)
            case SQLITE_DONE: return
            default: throw Failure(why: String(cString: sqlite3_errmsg(db)))
            }
        }
    }

    private static func run(_ db: OpaquePointer, _ sql: String, _ values: [Value] = []) throws { try rows(db, sql, values) { _ in } }

    private func transaction(_ body: (OpaquePointer) throws -> Void) throws {
        let db = try database()
        try Self.run(db, "BEGIN IMMEDIATE")
        do { try body(db); try Self.run(db, "COMMIT") } catch { try? Self.run(db, "ROLLBACK"); throw error }
    }

    private static func text(_ s: OpaquePointer, _ i: Int32) -> String? { sqlite3_column_text(s, i).map { String(cString: $0) } }
    private static func blob(_ s: OpaquePointer, _ i: Int32) -> Data {
        guard let p = sqlite3_column_blob(s, i) else { return Data() }
        return Data(bytes: p, count: Int(sqlite3_column_bytes(s, i)))
    }
    private static func bytes(_ v: [Float]) -> Data { v.withUnsafeBytes { Data($0) } }
    private static func floats(_ d: Data) -> [Float] {
        // A blob need not lie on a float's boundary.
        var out = [Float](repeating: 0, count: d.count / MemoryLayout<Float>.stride)
        _ = out.withUnsafeMutableBytes { d.copyBytes(to: $0) }
        return out
    }

    // MARK: reading

    /// What the window shows, all of it: a mark is ~150 bytes and a face ~100.
    func load() throws -> Kept {
        let db = try database(), json = JSONDecoder()
        var out = Kept()
        try Self.rows(db, "SELECT key, data FROM mark") { s in
            if let k = Self.text(s, 0), let m = try? json.decode(MacCulling.Mark.self, from: Self.blob(s, 1)) { out.marks[k] = m }
        }
        try Self.rows(db, "SELECT key, value FROM decision") { s in
            if let k = Self.text(s, 0), let d = Self.text(s, 1).flatMap(CullDecision.init(rawValue:)) { out.decisions[k] = d }
        }
        try Self.rows(db, "SELECT key, label FROM applied") { s in
            if let k = Self.text(s, 0) { out.applied[k] = Int(sqlite3_column_int(s, 1)) }
        }
        try Self.rows(db, "SELECT id, key, x, y, w, h FROM face") { s in
            guard let id = Self.text(s, 0).flatMap(UUID.init(uuidString:)), let k = Self.text(s, 1) else { return }
            out.faces.append(CullFaceRef(id: id, key: k, box: CullBox(x: sqlite3_column_double(s, 2), y: sqlite3_column_double(s, 3),
                                                                     width: sqlite3_column_double(s, 4), height: sqlite3_column_double(s, 5))))
        }
        try Self.rows(db, "SELECT data FROM kept WHERE name = 'people'") { s in
            // Names someone typed are not to be written over because they could not be read.
            out.people = try json.decode(CullPeople.self, from: Self.blob(s, 0))
        }
        return out
    }

    /// Of `files`, those with no measure of the file as it is now.
    func unmeasured(_ files: [String: Stamp]) throws -> Set<String> {
        let db = try database()
        var out = Set(files.keys)
        for (key, now) in files {
            try Self.rows(db, "SELECT size, mtime, version FROM measure WHERE key = ?", [.text(key)]) { s in
                let then = Stamp(size: Int(sqlite3_column_int64(s, 0)), mtime: sqlite3_column_double(s, 1))
                if then == now, Int(sqlite3_column_int(s, 2)) == CullMeasure.version { out.remove(key) }
            }
        }
        return out
    }

    /// The measured of `keys`, as `CullRules.judge` takes them.
    func shots(_ keys: [String]) throws -> [CullRules.Shot] {
        let db = try database()
        var out: [CullRules.Shot] = []
        for key in keys {
            try Self.rows(db, "SELECT taken, camera, data, print FROM measure WHERE key = ?", [.text(key)]) { s in
                guard var m = try? JSONDecoder().decode(CullMeasure.self, from: Self.blob(s, 2)) else { return }
                m.print = Self.floats(Self.blob(s, 3))
                let time = sqlite3_column_type(s, 0) == SQLITE_NULL ? nil : Date(timeIntervalSince1970: sqlite3_column_double(s, 0))
                out.append(CullRules.Shot(key: key, time: time, camera: Self.text(s, 1), measure: m))
            }
        }
        return out
    }

    /// Every face's vector that has one, of all files or of `key`.
    func vectors(of key: String? = nil) throws -> [UUID: [Float]] {
        let db = try database()
        var out: [UUID: [Float]] = [:]
        let sql = "SELECT data, vectors FROM measure WHERE length(vectors) > 0" + (key == nil ? "" : " AND key = ?")
        try Self.rows(db, sql, key.map { [.text($0)] } ?? []) { s in
            guard let m = try? JSONDecoder().decode(CullMeasure.self, from: Self.blob(s, 0)) else { return }
            let all = Self.floats(Self.blob(s, 1)), with = m.faces.filter { $0.embedding != nil }
            guard !with.isEmpty, all.count % with.count == 0 else { return }
            let n = all.count / with.count
            for (i, f) in with.enumerated() { out[f.id] = Array(all[(i * n)..<((i + 1) * n)]) }
        }
        return out
    }

    // MARK: writing

    func put(_ m: CullMeasure, key: String, stamp: Stamp, taken: Date?, camera: String?) throws {
        // The numbers go in their blobs; a face that has a vector keeps an empty one as its mark.
        var plain = m
        plain.print = []
        for i in plain.faces.indices where plain.faces[i].embedding != nil { plain.faces[i].embedding = [] }
        let data = try JSONEncoder().encode(plain)
        try transaction { db in
            try Self.run(db, "INSERT OR REPLACE INTO measure VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?)",
                         [.text(key), .int(stamp.size), .real(stamp.mtime), .int(CullMeasure.version), .real(taken?.timeIntervalSince1970), .text(camera),
                          .blob(data), .blob(Self.bytes(m.print)), .blob(Self.bytes(m.faces.compactMap(\.embedding).flatMap { $0 }))])
            try Self.run(db, "DELETE FROM face WHERE key = ?", [.text(key)])
            for f in m.faces {
                try Self.run(db, "INSERT OR REPLACE INTO face VALUES(?, ?, ?, ?, ?, ?)",
                             [.text(f.id.uuidString), .text(key), .real(f.box.x), .real(f.box.y), .real(f.box.width), .real(f.box.height)])
            }
        }
    }

    func put(marks: [String: MacCulling.Mark]) throws {
        let json = JSONEncoder()
        try transaction { db in
            for (k, m) in marks { try Self.run(db, "INSERT OR REPLACE INTO mark VALUES(?, ?)", [.text(k), .blob(try json.encode(m))]) }
        }
    }

    func put(decision: CullDecision?, for keys: [String]) throws {
        try transaction { db in
            for k in keys {
                if let decision { try Self.run(db, "INSERT OR REPLACE INTO decision VALUES(?, ?)", [.text(k), .text(decision.rawValue)]) }
                else { try Self.run(db, "DELETE FROM decision WHERE key = ?", [.text(k)]) }
            }
        }
    }

    func put(applied: [String: Int]) throws {
        try transaction { db in
            for (k, l) in applied { try Self.run(db, "INSERT OR REPLACE INTO applied VALUES(?, ?)", [.text(k), .int(l)]) }
        }
    }

    func put(people: CullPeople) throws {
        let data = try JSONEncoder().encode(people)
        try Self.run(try database(), "INSERT OR REPLACE INTO kept VALUES('people', ?)", [.blob(data)])
    }

    /// Names, faces and their vectors, gone; the measures stay as verdicts' grounds but count as old, so the next
    /// analysis finds the faces again.
    func forgetPeople() throws {
        try transaction { db in
            try Self.run(db, "DELETE FROM kept WHERE name = 'people'")
            try Self.run(db, "DELETE FROM face")
            try Self.run(db, "UPDATE measure SET vectors = NULL, version = 0")
        }
        // What was deleted is taken out of the file and not only unlinked in it.
        try Self.run(try database(), "VACUUM")
        try Self.run(try database(), "PRAGMA wal_checkpoint(TRUNCATE)")
    }
}
