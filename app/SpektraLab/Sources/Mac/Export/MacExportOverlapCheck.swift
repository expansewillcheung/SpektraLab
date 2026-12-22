//  MacExportOverlapCheck.swift — a debug build's proof that a batch whose files are written beside the next render
//  (`FileWrites`) writes the same files as one that writes each before the next begins, and what it saves.
//
//      CFFIXED_USER_HOME=<scratch>/home SpektraLab --library real --import <RAWs> --export-overlap-check <dir>
//
//  Every picture of the library, at full size, as JPEG and as 16-bit TIFF, by the app's one export service: once to warm
//  up, then in line, beside, beside, in line (interleaved: a Mac drifts, AGENTS.md "Measure, then claim").
//
//  - **The files are the same**, byte for byte, by name, across the runs. This is what fails the check.
//  - A batch stopped while a file is written keeps only what was finished, and leaves nothing under way.
//  - The seconds of each run are printed and in `<dir>/report.json`; they are read, never graded: a hosted Mac is
//    virtual and says little of a real one's.
//
//  Not in a release build. Run by tools/export_overlap_check.sh.

#if DEBUG
import CryptoKit
import Foundation

@MainActor
enum MacExportOverlapCheck {
    private struct Ran { var seconds = 0.0, files: [String: String] = [:], problems: [String] = [] }

    static func startIfAsked(model: AppServices, arguments: [String] = CommandLine.arguments) {
        guard let i = MacCheckFolder.index(of: "--export-overlap-check", in: arguments) else { return }
        setvbuf(stdout, nil, _IOLBF, 0)
        let out = URL(fileURLWithPath: arguments[i + 1])
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            var failures: [String] = [], report: [String: Any] = [:]
            func check(_ ok: Bool, _ what: String) {
                print("export-overlap-check: \(ok ? "ok" : "FAIL") \(what)")
                if !ok { failures.append(what) }
            }
            let pictures = arguments.firstIndex(of: "--export-overlap-pictures").flatMap { $0 + 1 < arguments.count ? Int(arguments[$0 + 1]) : nil } ?? 1
            for _ in 0..<600 where model.library.frames.filter({ $0.picture.fileURL != nil }).count < pictures { try? await Task.sleep(for: .milliseconds(100)) }
            let frames = model.library.frames.filter { $0.picture.fileURL != nil }.sorted { $0.fileName < $1.fileName }.map(\.id)
            check(frames.count == pictures && model.exporter.wroteFiles, "the engine writes files, and \(pictures) pictures are here (\(frames.count))")
            defer { EngineHost.writesBeside = nil }
            for format in [ExportRecipe.Format.jpeg, .tiff] where failures.isEmpty {
                let recipe = ExportRecipe(format: format, size: .full, colour: .displayP3, destination: .share)
                _ = await batch(model, frames, recipe, beside: false)
                var runs: [(beside: Bool, ran: Ran)] = []
                for beside in [false, true, true, false] { runs.append((beside, await batch(model, frames, recipe, beside: beside))) }
                let first = runs[0].ran
                check(first.files.count == frames.count, "\(format.rawValue): in line, every picture has its file (\(first.files.count); \(first.problems))")
                for (k, r) in runs.enumerated().dropFirst() {
                    check(r.ran.files == first.files, "\(format.rawValue): run \(k + 1), \(r.beside ? "beside" : "in line"), wrote the same bytes (\(r.ran.files.filter { first.files[$0.key] != $0.value }.keys.sorted()) differ; \(r.ran.problems))")
                }
                func mean(_ beside: Bool) -> Double { let v = runs.filter { $0.beside == beside }.map(\.ran.seconds); return v.reduce(0, +) / Double(v.count) }
                let line = String(format: "%@, %d pictures: in line %.2f s, beside %.2f s (runs: %@)", format.rawValue, frames.count, mean(false), mean(true),
                                  runs.map { String(format: "%@ %.2f", $0.beside ? "beside" : "in line", $0.ran.seconds) }.joined(separator: ", "))
                print("export-overlap-check: \(line)")
                report[format.rawValue] = ["in_line_s": mean(false), "beside_s": mean(true), "runs": runs.map { ["beside": $0.beside, "s": $0.ran.seconds] as [String: Any] }]
            }
            if failures.isEmpty, frames.count >= 2 { await stopped(model, frames, check) }
            report["failures"] = failures
            try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
            if let data = try? JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys]) { try? data.write(to: out.appending(path: "report.json")) }
            print("export-overlap-check: \(failures.isEmpty ? "PASS" : "FAIL (\(failures.count))")")
            await model.macLibrary.host.shutdown()
            exit(failures.isEmpty ? 0 : 1)
        }
    }

    private static func batch(_ model: AppServices, _ frames: [UUID], _ recipe: ExportRecipe, beside: Bool) async -> Ran {
        EngineHost.writesBeside = beside
        let clock = ContinuousClock(), t0 = clock.now
        model.exporter.start(frames, recipe: recipe)
        while model.exporter.isExporting { try? await Task.sleep(for: .milliseconds(5)) }
        let took = clock.now - t0
        var ran = Ran()
        ran.seconds = Double(took.components.seconds) + Double(took.components.attoseconds) / 1e18
        for item in model.exporter.batch?.items ?? [] {
            guard item.state == .done, let url = item.file, let data = try? Data(contentsOf: url, options: .mappedIfSafe) else {
                ran.problems.append("\(item.fileName): \(item.state)")
                continue
            }
            ran.files[item.fileName] = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        }
        model.exporter.clear()
        try? await Task.sleep(for: .milliseconds(500))
        return ran
    }

    /// Stop while the first picture's file is being written beside the second's render.
    private static func stopped(_ model: AppServices, _ frames: [UUID], _ check: (Bool, String) -> Void) async {
        EngineHost.writesBeside = true
        let exporter = model.exporter
        exporter.start(frames, recipe: ExportRecipe(format: .tiff, size: .full, colour: .displayP3, destination: .share))
        let folder = exporter.batch?.folder
        var both = false
        for _ in 0..<60_000 where exporter.isExporting && !both {
            both = exporter.batch.map { b in b.index == 1 && !b.items[0].state.isEnded } ?? false
            if !both { try? await Task.sleep(for: .milliseconds(2)) }
        }
        exporter.stop()
        let ended = exporter.batch?.items.allSatisfy(\.state.isEnded) ?? false
        check(both, "a picture's file is written while the next one's turn has come")
        check(ended && !exporter.isExporting, "stopped, nothing of the batch is under way")
        // The writer and the engine's job end in their own time; no file of either may be left.
        for _ in 0..<600 where !model.scheduler.snapshots.allSatisfy(\.state.isEnded) || model.darkroom.writingBytes > 0 { try? await Task.sleep(for: .milliseconds(100)) }
        try? await Task.sleep(for: .milliseconds(300))
        let left = folder.flatMap { try? FileManager.default.contentsOfDirectory(atPath: $0.path) } ?? []
        let kept = exporter.batch?.files.count ?? 0
        check(left.count == kept, "no file of a stopped picture is left (\(left))")
        exporter.clear()
    }
}

private extension JobSnapshot.State {
    var isEnded: Bool { switch self { case .queued, .waiting, .running: false; default: true } }
}

private extension ExportService.Item.State {
    var isEnded: Bool { switch self { case .waiting, .running: false; default: true } }
}
#endif
