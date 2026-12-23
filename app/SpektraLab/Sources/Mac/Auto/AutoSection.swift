//  AutoSection.swift — Auto, at the head of Develop › Film & Paper: what the photograph seems to ask for.
//
//      › Auto                                   [ ✦ Suggest ]
//        ☑ Exposure            +0.7 EV   It is darker than most prints
//        ☐ White Balance       4850 K +6 Takes out a warm cast
//        Film     ◉ Portra 400  Kind to skin
//                 ○ Pro 400H    …
//        Crop     [ As Shot ⌄ ]
//                 ▭ ▭ ▭   (each crop as it would be; a press applies it, another takes it back)
//        Apply All
//
//  A suggestion is a tick on one of the page's own controls (`AutoSuggestion`): once made, its slider, its film card or
//  Crop is where it is adjusted, and Undo takes it back as any step. Where nothing is worth changing the row says so.
//  Content, not a floating control: the column's opaque grounds (`LiquidGlass.swift`).

import SwiftUI

struct AutoSection: View {
    let session: OpenFrameSession
    private var desk: AutoDesk { .shared }
    private var prefs: DevelopPanelPrefs { .shared }

    /// A pair's or a double's photographs are each their own; the whole has no one picture to read.
    static func shows(_ session: OpenFrameSession) -> Bool { session.layerPiece.isSingle && session.frame?.developSource != nil }

    var body: some View {
        let measuring = desk.isMeasuring(session.frameID), found = desk.found(session)
        VStack(spacing: 0) {
            ColumnSectionHeader(title: L("Auto"), folded: prefs.autoCollapsed, id: "auto",
                                toggleFold: { prefs.autoCollapsed.toggle() }) {
                if measuring { ProgressView().controlSize(.small) }
                Button { prefs.autoCollapsed = false; desk.measure(session) } label: {
                    Label(found == nil ? L("Suggest") : L("Suggest Again"), systemImage: "wand.and.stars")
                        .font(Theme.Font.ui(11.5, .medium)).lineLimit(1)
                        .foregroundStyle(Theme.text)
                        .padding(.horizontal, 9).frame(height: 22)
                        .background(Theme.card, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(PressStyle())
                .rowEnabled(!measuring)
                .help(L("Read this photograph on this Mac and suggest an exposure, a white balance, a film and a crop"))
                .accessibilityIdentifier("v5.auto.suggest")
            }
            if !prefs.autoCollapsed {
                if let found { suggestions(found) }
                else { line(state(measuring)) .padding(.bottom, 8) }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("v5.auto")
    }

    private func state(_ measuring: Bool) -> String {
        if measuring { return L("Reading the photograph…") }
        if desk.hasFailed(session.frameID) { return L("This photograph could not be read") }
        return L("Suggests an exposure, a white balance, a film and a crop. Nothing changes until you choose.")
    }

    private func line(_ text: String) -> some View {
        Text(text).font(Theme.Font.ui(12)).foregroundStyle(Theme.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, FoldHeader<EmptyView, EmptyView>.titleInset).padding(.trailing, 16)
    }

    // MARK: the suggestions

    @ViewBuilder private func suggestions(_ f: AutoDesk.Found) -> some View {
        VStack(spacing: 2) {
            exposure(f)
            balance(f)
            films(f)
            crops(f)
            applyAll(f)
        }
        .padding(.bottom, 10)
    }

    @ViewBuilder private func exposure(_ f: AutoDesk.Found) -> some View {
        if let no = refusal(.exposure) { quiet(L("Exposure"), no) }
        else if let x = AutoDesk.exposure(f, session.edit) {
            tick(.exposure(x.ev), L("Exposure"), value: Fmt.signed(x.ev) + " EV", why: Self.words(x.reason))
        } else { quiet(L("Exposure"), f.reading.scene.correction == nil ? L("Not measured") : L("Good as it is")) }
    }

    @ViewBuilder private func balance(_ f: AutoDesk.Found) -> some View {
        if let no = refusal(.balance) { quiet(L("White Balance"), no) }
        else if let b = f.balance {
            tick(b.suggestion, L("White Balance"), value: Self.value(b.suggestion), why: Self.words(b.cast))
        } else { quiet(L("White Balance"), f.reading.scene.correction == nil ? L("Not measured") : L("Good as it is")) }
    }

    @ViewBuilder private func films(_ f: AutoDesk.Found) -> some View {
        if let no = refusal(.film) { quiet(L("Film"), no) }
        else {
            ForEach(Array(f.films.enumerated()), id: \.element.id) { i, choice in
                tick(.film(choice.id), i == 0 ? L("Film") : "", value: StockCatalog.shared.stock(choice.id)?.shortName ?? choice.id,
                     why: Self.words(choice.reason), radio: true)
            }
        }
    }

    @ViewBuilder private func crops(_ f: AutoDesk.Found) -> some View {
        if let no = refusal(.crop) { quiet(L("Crop"), no) }
        else {
            HStack(spacing: 6) {
                Text(L("Crop")).font(Theme.Font.ui(12, .medium)).foregroundStyle(Theme.secondaryText)
                Spacer(minLength: 0)
                Menu {
                    ForEach(AutoDesk.shapes) { s in
                        Button { desk.choose(s, session) } label: {
                            if desk.shape == s { Label(name(s, f), systemImage: "checkmark") } else { Text(name(s, f)) }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(name(desk.shape, f))
                        Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .semibold))
                    }
                    .font(Theme.Font.ui(11.5, .medium)).foregroundStyle(Theme.text)
                    .padding(.horizontal, 9).frame(height: 22).background(Theme.card, in: Capsule())
                }
                .accessibilityLabel(L("Crop shape"))
                .accessibilityIdentifier("v5.auto.shape")
            }
            .padding(.leading, FoldHeader<EmptyView, EmptyView>.titleInset).padding(.trailing, 16)
            .frame(height: 28)
            if f.crops.isEmpty { line(L("The framing is good as it is")) }
            else {
                HStack(alignment: .top, spacing: 8) {
                    ForEach(Array(f.crops.enumerated()), id: \.offset) { _, c in crop(c, f) }
                    // Fewer than three: the same width each, so a picture never swells to fill the row.
                    ForEach(f.crops.count..<max(3, f.crops.count), id: \.self) { _ in Color.clear.frame(maxWidth: .infinity, maxHeight: 1) }
                }
                .padding(.leading, FoldHeader<EmptyView, EmptyView>.titleInset).padding(.trailing, 16)
            }
        }
    }

    private func crop(_ c: AutoDesk.Offer, _ f: AutoDesk.Found) -> some View {
        let s = AutoSuggestion.crop(c.crop, AutoDesk.standing(f.shape, f.reading.scene.aspect)), on = desk.isApplied(s, session)
        return Button { desk.toggle(s, session) } label: {
            VStack(spacing: 4) {
                Group {
                    if let p = c.picture { Image(decorative: p, scale: 1).resizable().aspectRatio(contentMode: .fit) }
                    else { Theme.card.aspectRatio(1.5, contentMode: .fit) }
                }
                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(on ? Theme.accent : Theme.rule, lineWidth: on ? 2 : 0.5) }
                Text(Self.words(c.crop)).font(Theme.Font.ui(11)).foregroundStyle(on ? Theme.text : Theme.secondaryText)
                    .lineLimit(2).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel("\(L("Crop")), \(Self.words(c.crop))")
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    @ViewBuilder private func applyAll(_ f: AutoDesk.Found) -> some View {
        let best = desk.best(f, session)
        CapsuleButton(title: L("Apply All"), primary: false, height: 28, enabled: best.contains { !desk.isApplied($0, session) }) {
            desk.applyAll(session)
        }
        .padding(.leading, FoldHeader<EmptyView, EmptyView>.titleInset).padding(.trailing, 16).padding(.top, 8)
        .help(L("The first of each kind, as one step of Undo"))
        .accessibilityIdentifier("v5.auto.apply-all")
        line(L("Each one moves the page’s own control: adjust it there, or press it again to take it back."))
            .padding(.top, 6)
    }

    // MARK: a row

    private func tick(_ s: AutoSuggestion, _ title: String, value: String, why: String, radio: Bool = false) -> some View {
        let on = desk.isApplied(s, session)
        return Button { desk.toggle(s, session) } label: {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(title).font(Theme.Font.ui(12, .medium)).foregroundStyle(Theme.secondaryText).lineLimit(1)
                    .frame(width: 78, alignment: .leading)
                Image(systemName: on ? (radio ? "largecircle.fill.circle" : "checkmark.square.fill") : (radio ? "circle" : "square"))
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(on ? Theme.accent : Theme.dim)
                VStack(alignment: .leading, spacing: 1) {
                    Text(value).font(Theme.Font.ui(12, .medium)).foregroundStyle(Theme.text).monospacedDigit()
                    Text(why).font(Theme.Font.ui(11)).foregroundStyle(Theme.secondaryText).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(.leading, FoldHeader<EmptyView, EmptyView>.titleInset).padding(.trailing, 16).padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle(scale: 1))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([title, value, why].filter { !$0.isEmpty }.joined(separator: ", "))
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("v5.auto." + s.kind.rawValue)
    }

    private func quiet(_ title: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(title).font(Theme.Font.ui(12, .medium)).foregroundStyle(Theme.secondaryText).frame(width: 78, alignment: .leading)
            Text(text).font(Theme.Font.ui(12)).foregroundStyle(Theme.secondaryText).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.leading, FoldHeader<EmptyView, EmptyView>.titleInset).padding(.trailing, 16).padding(.vertical, 4)
    }

    // MARK: words

    private func name(_ s: CropAspect, _ f: AutoDesk.Found) -> String { AutoDesk.standing(s, f.reading.scene.aspect).uprightLabel }

    private func refusal(_ k: AutoSuggestion.Kind) -> String? {
        AutoDesk.refusal(k, session).map {
            switch $0 {
            case .filmOff: L("Off with film emulation off")
            case .monochrome: L("Not for a black-and-white film")
            case .filmEdge: L("Not with a film edge on")
            case .turned: L("Not on a turned or keystoned picture")
            }
        }
    }

    private static func value(_ s: AutoSuggestion) -> String {
        // In steps: sums of strings are slow for the compiler.
        func tint(_ n: Double) -> String { "\(L("Tint", as: "the colour shift")) \(Fmt.signed(n, decimals: 0))" }
        switch s {
        case .decodeBalance(let t, let n): return "\(Int(t)) K, \(tint(n))"
        case .printBalance(let t, let n): return "\(L("Temperature")) \(Fmt.signed(t, decimals: 0)), \(tint(n))"
        default: return ""
        }
    }

    private static func words(_ r: AutoExposure.Reason) -> String {
        switch r {
        case .dark: L("Darker than most finished photographs")
        case .bright: L("Brighter than most finished photographs")
        case .faceDark: L("The face is in the dark")
        case .faceBright: L("The face is too bright")
        case .highlights: L("Up to where the film’s highlights hold")
        }
    }
    private static func words(_ c: AutoBalance.Cast) -> String {
        switch c {
        case .warm: L("Takes out a warm cast")
        case .cool: L("Takes out a cool cast")
        case .green: L("Takes out a green cast")
        case .magenta: L("Takes out a magenta cast")
        }
    }
    private static func words(_ r: AutoFilmChoice.Reason) -> String {
        switch r {
        case .portrait: L("Kind to skin")
        case .landscape: L("For a landscape")
        case .night: L("Fast, for the night")
        case .tungsten: L("Made for lamplight")
        case .vivid: L("For its colours")
        case .soft: L("Soft and even")
        case .wideRange: L("Holds a wide range of light")
        case .warmLight: L("Keeps the warm light")
        case .street: L("For the street")
        case .monochrome: L("In black and white")
        }
    }
    private static func words(_ c: AutoCrop) -> String {
        let why = switch c.reason {
        case .level: L("Levelled")
        case .headroom: L("Eyes a third down")
        case .thirds: L("On a third")
        case .tighter: L("Closer")
        case .looking: L("Room to look into")
        case .centred: L("Centred")
        }
        return c.angle == 0 ? why : "\(why) \(Fmt.signed(c.angle))°"
    }
}

private extension CropAspect {
    /// The shape as it stands: a portrait's 4:5, not the picker's one name for both.
    var uprightLabel: String {
        switch self {
        case .r2x3: "2:3"
        case .r3x4: "3:4"
        case .r9x16: "9:16"
        case .r4x5: "4:5"
        default: label
        }
    }
}
