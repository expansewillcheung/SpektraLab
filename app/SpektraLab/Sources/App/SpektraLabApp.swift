//  SpektraLabApp.swift — the Mac app's entry point and menu commands.
//  `AppServices` owns the library, scheduler and engine host; the target links the engine when
//  `SPK_ENGINE` is set by gen_project.py after tools/build_engine_mac.sh.

import SwiftUI
import AppKit

/// The executable's entry: an agent's client (`SpektraLab cli …`, `SpektraLab mcp`; ARCHITECTURE.md
/// §7.16), else the app. Decided from the first argument before anything of AppKit's is touched: a client
/// is a short conversation with the running app over its socket (`AgentClient`), never a second app — a
/// catalog's database is the running app's helper's alone.
@main
enum SpektraLabMain {
    @MainActor static func main() {
        let arguments = CommandLine.arguments
        if arguments.count > 1, arguments[1] == "cli" || arguments[1] == "mcp" {
            exit(AgentClient.run(Array(arguments.dropFirst())))
        }
        // `--snapshot <dir>`: draw every page to a PNG and leave, with no window of the app's made (tools/snapshot.sh).
        if let request = SnapshotRequest(arguments: arguments) {
            NSApplication.shared.setActivationPolicy(.accessory)
            SnapshotHarness.run(request)
            exit(0)
        }
        // A path among the arguments is an option's, not a document: AppKit would ask the app to open it, and SwiftUI
        // then makes no window (the checks that take files, 2026-12-23).
        UserDefaults.standard.register(defaults: ["NSTreatUnknownArgumentsAsOpen": "NO"])
        SpektraLabApp.main()
    }
}

struct SpektraLabApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model = AppServices.launch()

    var body: some Scene {
        // One window, and the app ends with it.
        Window("SpektraLab", id: "main") {
            RootView().appEnvironment(model)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1440, height: 900)
        // the operating system's menu bar: the app's places and their keys (AppMenuCommands.swift).
        .commands {
            AppMenuCommands(model: model)
            // The develop page's Undo and Redo in the Edit menu (DevelopMenuCommands.swift).
            DevelopMenuCommands(model: model)
            // The Mac's Edit menu: ⌘C and ⌘V are Copy and Paste Settings where no field has the keys
            // (MacEditCommands.swift).
            MacEditCommands()
            // The Image menu: New, Clone and Delete Variant (Mac/LibraryUI/MacVariantActions.swift).
            MacImageMenu(model: model)
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationWillFinishLaunching(_ notification: Notification) {
        NSWindow.allowsAutomaticWindowTabbing = false
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // The pages' keys, and the menu that lists them (Mac/MacShortcuts.swift).
        MacKeyMonitor.start()
        MacShortcutMenu.shared.start()
        MacWindowCapture.startIfAsked()      // `--capture-window <dir>` (Sources/Mac)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }
}
