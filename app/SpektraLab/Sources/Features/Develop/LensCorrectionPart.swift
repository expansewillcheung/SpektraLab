//  LensCorrectionPart.swift — 编辑 › 镜头's first part, Capture One's 镜头校正 (2.4.0, the panel's stage; the drawings
//  are PRD/lens-correction-2026-11-13/c1-lens-panel.png and c1-profile-popup.png).
//
//      配置文件   [ Manufacturer Profile          ⌃⌄ ]
//                 ☑ 隐藏畸变区域
//      畸变       ───────────────●──   100
//      光衰减     ●─────────────────     0      (greyed: not live in this build)
//      Corrected by macOS's profile of this lens.
//
//  - **A RAW photograph only.** A JPEG or HEIC, a half-frame pair, a double exposure and a frame whose original is
//    away show the heading and one line saying why; nothing else (a pair's and a double's photographs are each
//    corrected as their own, by their own edits).
//  - **What is in effect** is the session's resolution (`OpenFrameSession.lensResolution`, `LensResolver`): who
//    corrects, with which lens, which controls are live (`adjustsDistortion`, `adjustsHideDistortedAreas`,
//    `adjustsLightFalloff`) and why — said in the line in this page's words, never `why.text` raw. **While it has not
//    settled the last settled answer stays** (`shown`): forgetting the kept answers after a lens install, or a
//    resolution measured for the first time, never blinks the popup to another name and back.
//  - **The popup** (`LensProfilePopUp`) is a real menu, built when it opens: Manufacturer Profile; the lenses the
//    database recommends for this photograph; one row per maker, whose lenses are read only when the row is opened;
//    Add .lcp File… and None. Every choice is one `session.change`, so Undo walks it.
//  - **畸变 and 光衰减** are the one slider, a drag one Undo step (`began(.shoot)` … `ended()`, as the section's other
//    sliders). No 色像差, 衍射校正 or 锐度衰减 rows: nothing true stands behind them (decided 2026-11-13).

import SwiftUI
import AppKit

// MARK: - the part

struct LensCorrectionPart: View {
    let session: OpenFrameSession
    @Environment(AppRouter.self) private var router

    /// The last settled answer of this frame: what the part shows while a new one is being made.
    @State private var shown: LensResolution?
    /// The frame and the choice `shown` is of (`shownKey`).
    @State private var shownFor: String?
    /// Automatic's answer for this photograph whatever is chosen (the popup's Manufacturer Profile: offered where it is
    /// macOS's or the file's own).
    @State private var automatic: LensResolution?
    @State private var automaticFor: String?
    /// The photograph's camera and lens as its EXIF names them (the popup's default for this camera).
    @State private var camera: LensDatabase.Frame?

    private var edit: FrameEdit { session.edit }
    private var decode: DecodeSettings { edit.decode }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            LensPartHeading(title: L("Lens Correction"))
            if let reason = standDown {
                LensPartLine(text: reason)
            } else {
                controls
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("adjust.lens.correction")
        .onAppear { LensLibrary.shared.warm() }
        .onChange(of: session.lensResolution, initial: true) { _, now in keep(now) }
        .task(id: automaticKey) { await resolveAutomatic() }
    }

    /// Why the part stands down, or nil for a RAW photograph that is here.
    private var standDown: String? {
        guard let frame = session.frame else { return L("No photograph is open") }
        if frame.isPair { return L("Each photograph of a pair is corrected by its own edit") }
        if frame.isDouble { return L("Each photograph of a double exposure is corrected by its own edit") }
        if !frame.developsFromRAW { return L("Lens correction is for RAW files") }
        if frame.developSource == nil || session.lensResolution == nil { return L("The original file is not on this Mac") }
        return nil
    }

    /// What the part shows: the session's answer once it has settled; until then the last settled one of this frame,
    /// with the decode's own amounts (a slider moved meanwhile shows where it is).
    private var resolution: LensResolution? {
        guard let now = session.lensResolution else { return nil }
        guard !now.settled, now.on, shownFor == shownKey, let shown else { return now }
        return LensResolution(base: shown.base, decode: decode)
    }

    /// The frame and its choice: an answer kept for automatic is never shown for a chosen lens, nor the reverse.
    private var shownKey: String { session.frameID.uuidString + "|" + (decode.lensProfile?.key ?? "auto") }

    private func keep(_ now: LensResolution?) {
        guard let now, now.settled, now.on else { return }
        shown = now
        shownFor = shownKey
    }

    @ViewBuilder private var controls: some View {
        let r = resolution
        HStack(alignment: .center, spacing: 8) {
            Text(L("Profile", as: "a lens"))
                .font(Theme.Font.ui(13.5, .semibold)).foregroundStyle(Theme.text)
                .lineLimit(1).minimumScaleFactor(0.7)
                .frame(width: 92, alignment: .trailing)
            LensProfilePopUp(state: menuState(r), act: act)
                .frame(maxWidth: .infinity)
        }
        HStack(spacing: 8) {
            Color.clear.frame(width: 92, height: 1)
            Button {
                session.change { $0.decode.lensHideDistortedAreas.toggle() }
            } label: {
                HStack(spacing: 8) {
                    TickBox(on: decode.lensHideDistortedAreas, side: 16)
                    Text(L("Hide Distorted Areas")).font(Theme.Font.ui(13, .medium)).foregroundStyle(Theme.text)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("Hide Distorted Areas"))
            .accessibilityValue(decode.lensHideDistortedAreas ? L("On") : L("Off"))
            .accessibilityIdentifier("adjust.lens.hide")
            .rowEnabled(r?.adjustsHideDistortedAreas == true)
            Spacer(minLength: 0)
        }
        ValueSlider(title: L("Distortion", as: "a lens"),
                    value: Binding(get: { decode.lensDistortion }, set: { session.setLensDistortion($0) }),
                    range: DecodeSettings.lensAmountRange, rest: DecodeSettings.defaultLensDistortion,
                    text: { String(format: "%.0f", $0) }, detentAtRest: true,
                    onEditingChanged: session.editing(.shoot))
            .rowEnabled(r?.adjustsDistortion == true)
            .accessibilityIdentifier("adjust.lens.distortion")
        ValueSlider(title: L("Light Falloff"),
                    value: Binding(get: { decode.lensLightFalloff }, set: { session.setLensLightFalloff($0) }),
                    range: DecodeSettings.lensAmountRange, rest: DecodeSettings.defaultLensLightFalloff,
                    text: { String(format: "%.0f", $0) }, detentAtRest: true, showsRest: false,
                    onEditingChanged: session.editing(.shoot))
            .rowEnabled(r?.adjustsLightFalloff == true)
            .accessibilityIdentifier("adjust.lens.falloff")
        HStack(spacing: 8) {
            Color.clear.frame(width: 92, height: 1)
            Button {
                session.change { $0.decode.lensChromaticAberration.toggle() }
            } label: {
                HStack(spacing: 8) {
                    TickBox(on: decode.lensChromaticAberration, side: 16)
                    Text(L("Chromatic Aberration")).font(Theme.Font.ui(13, .medium)).foregroundStyle(Theme.text)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("Chromatic Aberration"))
            .accessibilityValue(decode.lensChromaticAberration ? L("On") : L("Off"))
            .accessibilityIdentifier("adjust.lens.ca")
            .rowEnabled(r?.adjustsChromaticAberration == true)
            Spacer(minLength: 0)
        }
        LensPartLine(text: r.map { LensWords.line($0) + LensWords.aberration($0) } ?? "")
            .accessibilityIdentifier("adjust.lens.why")
    }

    // MARK: the popup's state and acts

    private func menuState(_ r: LensResolution?) -> LensProfilePopUp.State {
        let auto = automatic?.settled == true ? automatic : nil
        let manufacturer = auto.map { [.coreImage, .embedded].contains($0.base.corrector) }
        let databaseEmpty = LensLibrary.shared.isEmpty || LensLibrary.shared.database == nil
        return LensProfilePopUp.State(
            face: r.map { LensWords.face($0, pick: decode.lensProfile) } ?? "",
            on: decode.lensCorrection,
            manufacturerTicked: decode.lensCorrection && decode.lensProfile == nil
                && (r.map { [.coreImage, .embedded].contains($0.base.corrector) } ?? false),
            manufacturer: manufacturer,
            inEffect: r?.corrector == .database ? r?.lens?.key : nil,
            recommended: session.recommendedLenses.map(\.lens),
            makers: LensLibrary.shared.makers,
            databaseEmpty: databaseEmpty,
            revision: LensLibrary.shared.revision,
            camera: camera.flatMap(Self.cameraName),
            perLens: !(camera?.lens.isEmpty ?? true),
            cameraDefault: camera.flatMap { LensDefaults.entry($0)?.pick.name },
            canMakeDefault: decode.lensCorrection && r?.corrector == .database && r?.lens != nil
                && camera.flatMap { LensDefaults.lookup($0)?.key } != r?.lens?.key)
    }

    private func act(_ a: LensProfilePopUp.Act) {
        switch a {
        case .manufacturer:
            guard !(decode.lensCorrection && decode.lensProfile == nil) else { return }
            session.change { $0.decode.lensCorrection = true; $0.decode.lensProfile = nil }
        case .lens(let lens):
            let pick = DecodeSettings.LensPick(key: lens.key, name: lens.name)
            guard !(decode.lensCorrection && decode.lensProfile == pick) else { return }
            session.change { $0.decode.lensCorrection = true; $0.decode.lensProfile = pick }
        case .none:
            guard decode.lensCorrection else { return }
            session.setLensCorrection(false)
        case .add:
            Task { @MainActor in
                guard let file = await MacOpenPanel.chooseLensProfile() else { return }
                await addProfile(file)
            }
        case .makeDefault:
            guard let camera, let lens = resolution?.lens else { return }
            LensLibrary.shared.setDefault(DecodeSettings.LensPick(key: lens.key, name: lens.name), for: camera)
        case .removeDefault:
            guard let camera else { return }
            LensLibrary.shared.setDefault(nil, for: camera)
        case .openSettings:
            guard router.cover == nil else { return }
            router.dismissAllSheets()
            SettingsRequest.next = .previewSize
            router.show(.settings)
        }
    }

    /// Add .lcp File…: into the same database, then chosen for this photograph.
    func addProfile(_ file: URL) async {
        guard let lens = await LensLibrary.shared.add(file: file) else { return }
        session.change { $0.decode.lensCorrection = true; $0.decode.lensProfile = DecodeSettings.LensPick(key: lens.key, name: lens.name) }
    }

    /// "TG-7", "OM-1 · OLYMPUS M.7-14mm F2.8": what a default is made for, as the popup's subtitle says it.
    static func cameraName(_ f: LensDatabase.Frame) -> String? {
        guard LensDefaults.key(f) != nil else { return nil }
        return f.lens.isEmpty ? f.model : f.model + " · " + f.lens
    }

    // MARK: automatic, whatever is chosen

    private var automaticKey: String {
        guard let frame = session.frame, frame.developsFromRAW, !frame.isComposite, let url = frame.developSource else { return "" }
        return url.path + "|\(LensLibrary.shared.revision)" + RawDecoderChoice.forFile(url).keyWord
    }

    private func resolveAutomatic() async {
        let key = automaticKey
        guard !key.isEmpty, let url = session.frame?.developSource else { automatic = nil; return }
        if automaticFor != key { automatic = nil }
        var d = decode
        d.lensCorrection = true
        d.lensProfile = nil
        let (made, facts) = await Task.detached(priority: .utility) { (await LensResolver.resolve(url, decode: d), LensResolver.facts(url)) }.value
        guard !Task.isCancelled else { return }
        automatic = made
        camera = facts
        automaticFor = key
    }
}

/// A part's heading inside the section (`LensEdgePanels`' `PartHeading`, which is private there).
struct LensPartHeading: View {
    let title: String
    var body: some View {
        Text(title).font(Theme.Font.ui(12.5, .semibold)).foregroundStyle(Theme.text)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The part's quiet line: who corrects and why. It wraps rather than end in "…".
struct LensPartLine: View {
    let text: String
    var body: some View {
        Text(text).font(Theme.Font.ui(11.5, .medium)).foregroundStyle(Theme.dim)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - the words

/// The part's words for a resolution, in this page's language (`LensResolution.Why` is English, for the log).
enum LensWords {
    /// What the popup's face says is in effect.
    static func face(_ r: LensResolution, pick: DecodeSettings.LensPick?) -> String {
        guard r.on else { return L("None", as: "a lens profile") }
        if let pick { return pick.name }
        switch r.base.corrector {
        case .coreImage, .embedded: return L("Manufacturer Profile")
        case .database: return r.lens?.name ?? L("Manufacturer Profile")
        case .nobody: return L("No Profile Found")
        }
    }

    /// Who corrects, and why: one line.
    static func line(_ r: LensResolution) -> String {
        let name = r.lens?.name ?? ""
        switch r.why {
        case .off: return L("Lens correction is off.")
        case .notRAW: return L("Lens correction is for RAW files")
        case .alreadyCorrected: return L("Not corrected: this file's lens is corrected already.")
        case .coreImage: return L("Corrected by macOS's profile of this lens.")
        case .coreImageUnresolved: return L("Corrected by macOS where it has a profile of this lens.")
        case .coreImageChangesNothing: return L("Not corrected: macOS's profile of this lens changes nothing, and no other profile matches it.")
        case .embedded: return L("Corrected from the lens parameters in the file.")
        case .exif: return L("Corrected with \(name) from the lens library.")
        case .chosen: return L("Corrected with \(name).")
        case .chosenMissing: return L("Not corrected: the chosen lens is not in the lens library.")
        case .noProfile: return L("Not corrected: no profile of this lens on this Mac.")
        case .profileWithoutDistortion: return L("Not corrected: the profile has no distortion model.")
        case .cameraDefault: return L("Corrected with \(name), this camera's default.")
        case .camera: return L("Corrected with \(name) from the lens library, profiled on this camera.")
        case .libRawNoCoreImage: return L("Not corrected: macOS's correction does not apply to LibRaw's decode, and no other profile matches this lens.")
        case .microscope: return L("Not corrected: the file's lens parameters in Microscope mode are not verified.")
        }
    }

    /// What 色差 does for this frame, where the switch alone would not say it (" " and a sentence, or ""): nothing where
    /// macOS corrects, nothing where the profile carries no aberration the app applies.
    static func aberration(_ r: LensResolution) -> String {
        guard r.on, !r.adjustsChromaticAberration else { return "" }
        switch r.corrector {
        case .coreImage: return " " + L("The app adds no chromatic aberration correction to macOS's.")
        case .embedded, .database: return " " + L("This profile corrects no chromatic aberration here.")
        case .nobody: return ""
        }
    }
}

// MARK: - the popup

/// 配置文件's popup: Capture One's, as a real menu (an `NSMenu`; SwiftUI's `Menu` has no lazy submenus). The whole menu is
/// made when it opens, from `state` as it is then, and a maker's lenses only when its row is opened
/// (`NSMenuDelegate.menuNeedsUpdate`), so 2,139 lenses cost nothing until one maker's are asked for. `LensMenuTimes`
/// keeps how long each took.
struct LensProfilePopUp: View {
    struct State {
        var face: String
        var on: Bool
        var manufacturerTicked: Bool
        /// Whether this photograph has a manufacturer's profile (macOS's or the file's own); nil: not known yet.
        var manufacturer: Bool?
        /// The database lens in effect.
        var inEffect: String?
        var recommended: [LensDatabase.Lens]
        var makers: [String]
        var databaseEmpty: Bool
        var revision: Int
        /// The photograph's camera (and lens) as a default is made for it; nil where its EXIF names no camera.
        var camera: String? = nil
        /// Whether a default is made per lens (the EXIF names one) or per camera.
        var perLens = false
        /// The default set for it, by name; nil where none is.
        var cameraDefault: String? = nil
        /// Whether the lens in effect is a database lens that is not already the default.
        var canMakeDefault = false
    }
    enum Act { case manufacturer, lens(LensDatabase.Lens), none, add, openSettings, makeDefault, removeDefault }

    let state: State
    let act: (Act) -> Void

    @SwiftUI.State private var place = WindowPlace()
    @SwiftUI.State private var coordinator = Coordinator()

    var body: some View {
        let _ = coordinator.take(state, act)
        Button { coordinator.open(under: place) } label: { LensProfileFace(text: state.face).contentShape(Rectangle()) }
            .buttonStyle(.plain)
            .windowPlace(place)
            .accessibilityLabel(L("Profile", as: "a lens"))
            .accessibilityValue(state.face)
            .accessibilityIdentifier("adjust.lens.profile")
            .onAppear { Self.lastCoordinator = coordinator }
    }

    /// The popup on the page now (a check reads its menu, as a click opens it).
    @MainActor static weak var lastCoordinator: Coordinator?

    /// A row that does what it says.
    final class Row: NSMenuItem {
        private var act: () -> Void = {}
        convenience init(_ title: String, ticked: Bool = false, enabled: Bool = true, note: String? = nil, id: String? = nil,
                         _ perform: @escaping () -> Void = {}) {
            self.init(title: title, action: #selector(chosen), keyEquivalent: "")
            act = perform
            target = self
            state = ticked ? .on : .off
            isEnabled = enabled
            if let note {
                if #available(macOS 14.4, *) { subtitle = note } else { self.title = title + " — " + note }
            }
            if let id { identifier = NSUserInterfaceItemIdentifier(id) }
        }
        @objc private func chosen() { act() }
    }

    @MainActor
    final class Coordinator: NSObject, NSMenuDelegate {
        private(set) var state: State?
        private var act: (Act) -> Void = { _ in }
        /// The makers' submenus of the menu that is open, not yet read.
        private var unread: Set<ObjectIdentifier> = []

        func take(_ state: State, _ act: @escaping (Act) -> Void) { self.state = state; self.act = act }

        /// The menu under the popup's face, as wide as it at the least.
        func open(under place: WindowPlace) {
            guard let window = place.window, let content = window.contentView else { return }
            let menu = self.menu()
            menu.minimumWidth = place.frame.width
            // The face's bottom left: the window's place (y down) to the screen's (y up).
            let y = place.frame.maxY + 4
            let inContent = NSPoint(x: place.frame.minX, y: content.isFlipped ? y : content.bounds.height - y)
            let at = window.convertPoint(toScreen: content.convert(inContent, to: nil))
            // After the click that asked for it: a menu holds the main thread while it is open. By the run loop, not the
            // main queue: a menu open in a block of the queue would hold back the queue, and a maker's lenses with it.
            RunLoop.main.perform {
                MainActor.assumeIsolated { _ = menu.popUp(positioning: nil, at: at, in: nil) }
            }
        }

        /// The menu as it opens, from the state as it is now.
        func menu() -> NSMenu {
            let started = DispatchTime.now().uptimeNanoseconds
            defer { LensMenuTimes.record("menu", since: started) }
            let menu = NSMenu()
            menu.autoenablesItems = false
            unread = []
            guard let s = state else { return menu }
            let act = self.act
            // Manufacturer Profile: automatic. Ticked where macOS or the file corrects; greyed with a note where this
            // photograph has neither.
            let none = s.manufacturer == false && !s.manufacturerTicked
            menu.addItem(Row(L("Manufacturer Profile"), ticked: s.manufacturerTicked, enabled: !none,
                             note: none ? L("This photograph has none") : nil, id: "lens.menu.manufacturer") { act(.manufacturer) })
            menu.addItem(.separator())
            // What the database recommends for this photograph.
            if s.databaseEmpty {
                menu.addItem(Row(L("Install Lens Profiles in Settings…")) { act(.openSettings) })
            } else if s.recommended.isEmpty {
                menu.addItem(Row(L("No lens profile matches this photograph"), enabled: false))
            } else {
                for lens in s.recommended {
                    menu.addItem(Row(lens.name, ticked: s.on && s.inEffect == lens.key) { act(.lens(lens)) })
                }
            }
            menu.addItem(.separator())
            // One row a maker; its lenses read when it is opened.
            for maker in s.makers {
                let row = NSMenuItem(title: maker, action: nil, keyEquivalent: "")
                let lenses = NSMenu(title: maker)
                lenses.autoenablesItems = false
                lenses.delegate = self
                row.submenu = lenses
                unread.insert(ObjectIdentifier(lenses))
                menu.addItem(row)
            }
            if !s.makers.isEmpty { menu.addItem(.separator()) }
            // This camera's default (`LensDefaults`): the lens in effect made automatic's first answer for every photograph
            // of the camera (and lens), or the default there is taken away.
            if let camera = s.camera, s.canMakeDefault || s.cameraDefault != nil {
                if s.canMakeDefault {
                    menu.addItem(Row(s.perLens ? L("Make Default for This Camera and Lens") : L("Make Default for This Camera"),
                                     note: camera, id: "lens.menu.makeDefault") { act(.makeDefault) })
                }
                if let current = s.cameraDefault {
                    menu.addItem(Row(L("Remove This Camera's Default"), note: camera + " · " + current, id: "lens.menu.removeDefault") { act(.removeDefault) })
                }
                menu.addItem(.separator())
            }
            menu.addItem(Row(L("Add .lcp File…")) { act(.add) })
            menu.addItem(Row(L("None", as: "a lens profile"), ticked: !s.on) { act(.none) })
            return menu
        }

        /// A maker's row opened: its lenses, read now, once a menu.
        func menuNeedsUpdate(_ menu: NSMenu) {
            guard unread.remove(ObjectIdentifier(menu)) != nil else { return }
            let asked = DispatchTime.now().uptimeNanoseconds
            let maker = menu.title
            Task { @MainActor in await fill(menu, maker: maker, asked: asked) }
        }

        private func fill(_ menu: NSMenu, maker: String, asked: UInt64) async {
            let lenses = await LensLibrary.shared.lenses(maker: maker)
            guard let s = state else { return }
            let act = self.act
            menu.removeAllItems()
            for lens in lenses {
                menu.addItem(Row(lens.name, ticked: s.on && s.inEffect == lens.key, enabled: lens.rectilinear,
                                 note: lens.rectilinear ? nil : L("Fisheye: not applied")) { act(.lens(lens)) })
            }
            LensMenuTimes.record("maker " + maker, since: asked)
        }
    }
}

/// The popup's face: what is in effect, and the up-down chevron, on the card colour (the drawing's).
struct LensProfileFace: View {
    let text: String
    var body: some View {
        HStack(spacing: 6) {
            Text(text).font(Theme.Font.ui(13, .medium)).foregroundStyle(Theme.text)
                .lineLimit(2).minimumScaleFactor(0.8)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.up.chevron.down").font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.dim)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .frame(minHeight: 26)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
    }
}

/// How long the popup took to make: the whole menu as it opens, and each maker's lenses (milliseconds, the last of each).
@MainActor
enum LensMenuTimes {
    private(set) static var last: [String: Double] = [:]
    static func record(_ what: String, since started: UInt64) {
        last[what] = Double(DispatchTime.now().uptimeNanoseconds - started) / 1e6
    }
    static func clear() { last = [:] }
}
