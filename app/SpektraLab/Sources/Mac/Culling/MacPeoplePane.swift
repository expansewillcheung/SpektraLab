//  MacPeoplePane.swift — People, a tab of the library's navigator: everybody the analysis found, by their face.
//
//  A click shows the pictures they are in (the grid's query, `MacImageQuery.person`); a second click takes that off.
//  A right click names them, makes two of them one, hides them, or opens their faces, where a wrong one is sent away
//  (*Not This Person*). Everything here is on this Mac: `CullStore`, and on macOS 27 the system's own gallery beside it.

import SwiftUI

struct MacPeoplePane: View {
    let store: any MacLibraryData
    let browser: MacLibraryBrowser

    private typealias Person = CullPeople.Person
    /// The person being named, and the text so far.
    @State private var naming: Person.ID?
    @State private var name = ""
    /// Whose faces are open.
    @State private var opened: Person.ID?
    @State private var showsHidden = false
    @State private var asksForget = false

    private var culling: MacCulling { MacCulling.shared }

    var body: some View {
        let needle = browser.rowFilter.trimmingCharacters(in: .whitespaces).lowercased()
        let people = (showsHidden ? culling.hiddenPeople : culling.shownPeople)
            .filter { needle.isEmpty || $0.name.lowercased().contains(needle) }
        ScrollView {
            VStack(alignment: .leading, spacing: MacMetric.pt(8)) {
                if let p = culling.people.people.first(where: { $0.id == opened }) {
                    facesOf(p)
                } else {
                    if people.isEmpty { empty(filtered: !needle.isEmpty) }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: MacMetric.pt(76)), spacing: MacMetric.pt(8), alignment: .top)], spacing: MacMetric.pt(10)) {
                        ForEach(people) { card($0) }
                    }
                    footer
                }
            }
            .padding(MacMetric.pt(10))
        }
        .task { await culling.load() }
        .alert(L("Name This Person"), isPresented: Binding(get: { naming != nil }, set: { if !$0 { naming = nil } })) {
            TextField(L("Name", as: "person"), text: $name)
            Button(L("Cancel"), role: .cancel) {}
            Button(L("OK")) { if let naming { culling.rename(naming, name) } }
        }
        .onChange(of: naming) { _, on in browser.typing = on != nil }
        .alert(L("Delete people data?"), isPresented: $asksForget) {
            Button(L("Cancel"), role: .cancel) {}
            Button(L("Delete"), role: .destructive) {
                Task {
                    await culling.forgetPeople()
                    if store.query.person != nil { filter(nil) }
                }
            }
        } message: {
            Text(L("Names, faces and what tells people apart are deleted from this Mac. Your pictures are not touched. Analyze again to find people again."))
        }
    }

    private func empty(filtered: Bool) -> some View {
        VStack(alignment: .leading, spacing: MacMetric.pt(8)) {
            Text(filtered ? L("Nobody by that name.") : L("Nobody yet. Analyze pictures to find the people in them; everything stays on this Mac."))
                .font(MacMetric.font(12)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
            if !filtered {
                if let run = culling.run {
                    Text(CullWords.line(run)).font(MacMetric.font(12)).monospacedDigit().foregroundStyle(Theme.secondaryText)
                } else {
                    CullButton(title: L("Cull and Find People…"), symbol: "sparkle.magnifyingglass") { culling.request = .init() }
                        .rowEnabled(store.total > 0)
                }
            }
        }
    }

    private func card(_ p: Person) -> some View {
        let on = store.query.person == p.id
        return Button { filter(on ? nil : p.id) } label: {
            VStack(spacing: MacMetric.pt(3)) {
                // The first face found stands for them: it is the one that does not change under the person.
                if let face = p.faces.lazy.compactMap({ culling.faces[$0] }).first {
                    CullFaceThumb(face: face, side: MacMetric.pt(72))
                        .overlay {
                            if on { RoundedRectangle(cornerRadius: MacMetric.pt(6), style: .continuous).strokeBorder(Theme.selectionFrame, lineWidth: 2) }
                        }
                }
                Text(culling.name(p)).font(MacMetric.font(12, p.name.isEmpty ? .regular : .medium))
                    .foregroundStyle(p.name.isEmpty ? Theme.dim : Theme.text)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                Text(culling.files(of: p).count.formatted()).font(MacMetric.font(11)).monospacedDigit().foregroundStyle(Theme.dim)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu { menu(p) }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("mac.library.person")
    }

    @ViewBuilder private func menu(_ p: Person) -> some View {
        Button { name = p.name; naming = p.id } label: { Label(p.name.isEmpty ? L("Name…") : L("Rename…"), systemImage: "character.cursor.ibeam") }
        Button { opened = p.id } label: { Label(L("Show Faces"), systemImage: "person.crop.square") }
        let others = culling.shownPeople.filter { $0.id != p.id && !$0.name.isEmpty }
        if !others.isEmpty {
            Menu {
                ForEach(others) { o in
                    Button(o.name) {
                        culling.merge(p.id, into: o.id)
                        if store.query.person == p.id { filter(o.id) }
                    }
                }
            } label: { Label(L("Same Person As"), systemImage: "person.2") }
        }
        Button { culling.hide(p.id, !p.hidden) } label: { Label(p.hidden ? L("Show in People") : L("Hide"), systemImage: p.hidden ? "eye" : "eye.slash") }
    }

    private func facesOf(_ p: Person) -> some View {
        VStack(alignment: .leading, spacing: MacMetric.pt(8)) {
            Button { opened = nil } label: {
                Label(culling.name(p), systemImage: "chevron.left").font(MacMetric.font(13, .semibold)).foregroundStyle(Theme.text)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Text(L("Right-click a face that is somebody else.")).font(MacMetric.font(11)).foregroundStyle(Theme.dim)
                .fixedSize(horizontal: false, vertical: true)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: MacMetric.pt(60)), spacing: MacMetric.pt(6))], spacing: MacMetric.pt(6)) {
                ForEach(p.faces.compactMap { culling.faces[$0] }) { f in
                    CullFaceThumb(face: f, side: MacMetric.pt(58))
                        .contextMenu {
                            Button { culling.refuse(f.id, from: p.id) } label: { Label(L("Not This Person"), systemImage: "person.fill.xmark") }
                        }
                }
            }
        }
    }

    @ViewBuilder private var footer: some View {
        if !culling.faces.isEmpty {
            VStack(alignment: .leading, spacing: MacMetric.pt(4)) {
                if !culling.hiddenPeople.isEmpty || showsHidden {
                    line(showsHidden ? L("Show People") : L("Show Hidden People")) { showsHidden.toggle() }
                }
                line(L("Delete People Data…")) { asksForget = true }.rowEnabled(!culling.isRunning)
            }
            .padding(.top, MacMetric.pt(8))
        }
    }

    private func line(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(MacMetric.font(11)).foregroundStyle(Theme.dim).frame(minHeight: MacMetric.pt(20)).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func filter(_ id: Person.ID?) {
        var q = store.query
        q.person = id
        Task { await store.apply(q) }
    }
}
