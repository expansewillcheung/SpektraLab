//  CullPicture.swift — the culling page's picture: fitted, or its own pixels one to one of the screen's.
//
//  Focus is judged at 100 %, and until 2026-12-22 the page showed the fitted preview alone. A click goes to 100 % where it
//  was clicked, a drag moves it, a click goes back. What is drawn is the camera's own full-size JPEG where the RAW carries
//  one (`CullAnalyzer.whole`), and else the file decoded: a look at the sharpness, not at the develop.

import SwiftUI

/// Whole pictures, the last few: a 45 MP one is 180 MB, so they are few and are let go of with the page.
@MainActor
final class CullWholePictures {
    static let shared = CullWholePictures()
    private var kept: [(path: String, image: UIImage)] = []
    private var loading: [String: Task<UIImage?, Never>] = [:]
    /// Two beside each other, and the one before and after.
    static let limit = 4

    func known(_ url: URL) -> UIImage? { kept.first { $0.path == url.path }?.image }

    func picture(_ url: URL) async -> UIImage? {
        let path = url.path
        if let i = kept.firstIndex(where: { $0.path == path }) {
            let hit = kept.remove(at: i)
            kept.append(hit)
            return hit.image
        }
        if let under = loading[path] { return await under.value }
        let task = Task { () -> UIImage? in
            guard let cg = try? await CullAnalyzer.off({ try CullAnalyzer.whole(url) }) else { return nil }
            // Cut as the fitted picture is, so a place in one is that place in the other.
            let reading: CameraCrop.Reading?
            if let known = MacCameraCrops.shared.known(url) { reading = known } else { reading = await MacCameraCrops.shared.read(url) }
            return MacCameraCrops.cut(UIImage(cgImage: cg), reading)
        }
        loading[path] = task
        let made = await task.value
        loading[path] = nil
        if let made {
            kept.append((path, made))
            if kept.count > Self.limit { kept.removeFirst(kept.count - Self.limit) }
        }
        return made
    }

    func empty() { kept = [] }
}

struct CullPicture: View {
    let image: MacImage
    @Binding var close: CullCloseUp
    /// The picture that comes next, read ahead while the look is close.
    var next: URL? = nil
    @Environment(\.displayScale) private var scale
    @State private var whole: UIImage?
    @State private var failed = false
    /// Where the look stood when the drag began.
    @State private var dragged: CullPoint?

    /// The screen's pixels to a point of this page: scaled Catalyst draws a point at 77 % (`DevelopCanvas.pixelsPerPoint`).
    private var perPoint: CGFloat { max(UIDevice.current.userInterfaceIdiom == .pad ? scale * 0.77 : scale, 0.1) }

    var body: some View {
        GeometryReader { geo in
            let pane = geo.size
            let whole = self.whole ?? CullWholePictures.shared.known(image.url)
            ZStack(alignment: .topLeading) {
                if close.on, let whole {
                    let drawn = CGSize(width: whole.size.width / perPoint, height: whole.size.height / perPoint)
                    let x: CGFloat = CullCloseUp.origin(close.centre.x, drawn: drawn.width, pane: pane.width)
                    let y: CGFloat = CullCloseUp.origin(close.centre.y, drawn: drawn.height, pane: pane.height)
                    Image(uiImage: whole).resizable().interpolation(.none)
                        .frame(width: drawn.width, height: drawn.height)
                        .offset(x: x, y: y)
                } else {
                    MacFileThumb(url: image.url, box: CGSize(width: max(pane.width, 1), height: max(pane.height, 1)))
                }
            }
            .frame(width: pane.width, height: pane.height, alignment: .topLeading)
            .clipped()
            .overlay(alignment: .topTrailing) {
                if close.on, whole == nil {
                    Group {
                        if failed { Text(L("This picture could not be read at full size")).font(MacMetric.font(12)).foregroundStyle(Theme.text) }
                        else { ProgressView().tint(Theme.text) }
                    }
                    .padding(MacMetric.pt(8)).background(Theme.panel, in: Capsule()).padding(MacMetric.pt(8))
                }
            }
            .contentShape(Rectangle())
            .onTapGesture(coordinateSpace: .local) { p in
                if close.on { close.on = false; return }
                let aspect = MacThumbAspects.shared.seen[image.url] ?? pane.width / max(pane.height, 1)
                guard let at = CullCloseUp.place(x: p.x, y: p.y, aspect: aspect, width: pane.width, height: pane.height) else { return }
                close = CullCloseUp(on: true, centre: at)
            }
            .gesture(DragGesture(minimumDistance: 4).onChanged { v in
                guard close.on, let whole else { return }
                let from = dragged ?? close.centre
                dragged = from
                let w = whole.size.width / perPoint, h = whole.size.height / perPoint
                let x = CullCloseUp.dragged(from.x, by: v.translation.width, drawn: w, pane: pane.width)
                let y = CullCloseUp.dragged(from.y, by: v.translation.height, drawn: h, pane: pane.height)
                close.centre = CullPoint(x: x, y: y)
            }.onEnded { _ in dragged = nil })
        }
        .task(id: close.on) {
            guard close.on else { return }
            if whole == nil {
                if CullWholePictures.shared.known(image.url) == nil {
                    // An arrow held down goes by without a decode for each picture.
                    try? await Task.sleep(for: .milliseconds(80))
                    guard !Task.isCancelled else { return }
                }
                let made = await CullWholePictures.shared.picture(image.url)
                guard !Task.isCancelled else { return }
                whole = made
                failed = made == nil
            }
            if let next { _ = await CullWholePictures.shared.picture(next) }
        }
        .accessibilityLabel(image.fileName)
    }
}
