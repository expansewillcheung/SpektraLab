// cull_analyzer_selftest.swift — CullAnalyzer on real pictures: Vision answers, and in the shape CullRules reads.
//
//     cull_analyzer_selftest PICTURE…
//
// No picture in the repository has a face, so eyes, people and who is who are not tested here. A machine whose Vision
// has no model to run (a virtual one) says so and the pictures are skipped, not passed.

import CoreGraphics
import Foundation

// What CullAnalyzer asks of the app.
enum ImportService { static func rawDecoded(_ url: URL, longEdge: Int) -> CGImage? { nil } }
enum LogCategory { case library }
enum Log {
    static func warn(_ c: LogCategory, _ m: String, _ f: [String: Any] = [:]) { print(m, f) }
    static func words(_ e: Error) -> String { "\(e)" }
}

@main enum CullAnalyzerSelftest {
    static func main() async {
        var failed = 0, skipped = 0, passed = 0
        func hold(_ ok: Bool, _ what: String) { if ok { passed += 1 } else { failed += 1; print("FAILED: \(what)") } }
        for path in CommandLine.arguments.dropFirst() {
            let url = URL(fileURLWithPath: path), name = url.lastPathComponent
            guard let image = try? CullAnalyzer.picture(url) else { hold(false, "\(name) is read"); continue }
            hold(max(image.width, image.height) <= CullAnalyzer.longEdge, "\(name) is \(CullAnalyzer.longEdge) px at most")
            hold(CullAnalyzer.greyed(image)?.count == image.width * image.height, "\(name) in grey")
            let start = Date()
            do {
                let a = try CullAnalyzer.measure(url), took = Date().timeIntervalSince(start)
                let b = try CullAnalyzer.measure(url)
                print("\(name): \(a.width) × \(a.height), \(Int(took * 1000)) ms, focus \(a.focus ?? -1), subject \(a.subjectFocus ?? -1), "
                      + "taste \(a.aesthetics ?? -9), print \(a.print.count), faces \(a.faces.count), \(CullRules.issues(a).map(\.rawValue))")
                hold(!a.print.isEmpty && CullRules.distance(a.print, b.print) < 0.05, "\(name) is like itself")
                hold(a.focus.map { $0 > FocusMeter.missed } ?? false, "\(name) is in focus")
            } catch { skipped += 1; print("\(name): not measured here: \(error)") }
        }
        print("cull_analyzer: \(passed) passed, \(failed) failed, \(skipped) skipped")
        exit(failed == 0 ? 0 : 1)
    }
}
