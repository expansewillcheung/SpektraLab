//  CullFaceGroups.swift — who is who, by the system: Media Intelligence's `FaceGroupAnalyzer` (macOS 27).
//
//  It finds the faces of the pictures it is given and says which are one person; its gallery is a folder it keeps for
//  itself (`MacLibrary/FaceGroups`). It has no names, no joins and no "not this person": those are `CullPeople`'s, and
//  its answer is laid over them (`CullPeople.regroup`). Before macOS 27, or where it fails, SFace's distances decide
//  (`CullPeople.add`).
//
//  It is given JPEGs of the pictures as they were measured, upright and at `CullAnalyzer.longEdge`, not the originals:
//  what it does with a RAW is not documented, and its boxes then lie on ours.

import Foundation
import ImageIO
import UniformTypeIdentifiers
#if canImport(MediaIntelligence)
import MediaIntelligence
#endif

enum CullFaceGroups {
    static var folder: URL { ImportService.root.appending(path: "MacLibrary/FaceGroups", directoryHint: .isDirectory) }

    static var isAvailable: Bool {
        #if canImport(MediaIntelligence)
        if #available(iOS 27.0, macOS 27.0, *) { return true }
        #endif
        return false
    }

    /// Every known face in groups of one person. `faces` are ours by their file's key; `fresh` are the files measured
    /// again, whose faces the gallery must look at anew. Throws where the system cannot.
    static func groups(_ faces: [String: [CullFaceRef]], fresh: Set<String>, progress: @escaping @Sendable (Int, Int) -> Void) async throws -> [[UUID]] {
        #if canImport(MediaIntelligence)
        if #available(iOS 27.0, macOS 27.0, *) {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let analyzer = try FaceGroupAnalyzer(workingDirectory: folder)
            let keys = Dictionary(uniqueKeysWithValues: faces.keys.map { (MediaIntelligenceImageAsset.ID($0), $0) })
            var held: Set<MediaIntelligenceImageAsset.ID> = []
            for try await id in analyzer.allAssetIDs { held.insert(id) }
            let gone = held.filter { keys[$0] == nil }
            if !gone.isEmpty { try await analyzer.deleteAssets(Array(gone)) }

            let wanted = keys.filter { !held.contains($0.key) || fresh.contains($0.value) }.map(\.value).sorted()
            let scratch = FileManager.default.temporaryDirectory.appending(path: "culling-faces-\(UUID().uuidString)", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: scratch) }
            // 24 at a time: their JPEGs are ~1 MB each and go before the next are made.
            for start in stride(from: 0, to: wanted.count, by: 24) {
                try Task.checkCancellation()
                progress(start, wanted.count)
                let chunk = Array(wanted[start..<min(start + 24, wanted.count)])
                let made = await jpegs(chunk, in: scratch)
                guard !made.isEmpty else { continue }
                let assets = made.map { MediaIntelligenceImageAsset(id: MediaIntelligenceImageAsset.ID($0.key), kind: .url($0.file)) }
                for try await _ in try await analyzer.insertOrUpdateAssets(assets) {}
                for m in made { try? FileManager.default.removeItem(at: m.file) }
            }
            if await analyzer.state != .ready { try await analyzer.update() }

            var out: [[UUID]] = []
            for try await (_, found) in analyzer.allFacesByEntityID {
                var group: Set<UUID> = []
                for f in found {
                    guard let key = keys[f.assetID] else { continue }
                    let b = CullBox(x: Double(f.bounds.minX), y: Double(f.bounds.minY), width: Double(f.bounds.width), height: Double(f.bounds.height))
                    // Its boxes need not be Vision's: the nearest of ours that is mostly the same face.
                    let near = (faces[key] ?? []).map { (id: $0.id, on: $0.box.overlap(b)) }.max { $0.on < $1.on }
                    if let near, near.on > 0.25 { group.insert(near.id) }
                }
                if !group.isEmpty { out.append(Array(group)) }
            }
            return out
        }
        #endif
        throw CocoaError(.featureUnsupported)
    }

    private static func jpegs(_ keys: [String], in folder: URL) async -> [(key: String, file: URL)] {
        await withTaskGroup(of: (key: String, file: URL)?.self) { tasks in
            for key in keys {
                tasks.addTask {
                    let file = folder.appending(path: UUID().uuidString + ".jpg")
                    let made: Bool? = try? await CullAnalyzer.off {
                        let image = try CullAnalyzer.picture(URL(fileURLWithPath: key))
                        guard let to = CGImageDestinationCreateWithURL(file as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else { return false }
                        CGImageDestinationAddImage(to, image, [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary)
                        return CGImageDestinationFinalize(to)
                    }
                    return made == true ? (key, file) : nil
                }
            }
            var out: [(key: String, file: URL)] = []
            for await one in tasks { if let one { out.append(one) } }
            return out
        }
    }

    /// The system's own data about people, gone from the disk.
    static func purge() async {
        #if canImport(MediaIntelligence)
        if #available(iOS 27.0, macOS 27.0, *), FileManager.default.fileExists(atPath: folder.path) {
            do { try await FaceGroupAnalyzer.purge(workingDirectory: folder) } catch {
                Log.warn(.library, "culling: the face gallery was not purged", ["error": Log.words(error)])
            }
        }
        #endif
        try? FileManager.default.removeItem(at: folder)
    }
}
