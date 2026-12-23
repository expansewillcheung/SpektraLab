//  InterfaceScale.swift — Settings › Appearance's 80, 100, 120 and 150 % interface sizes.
//
//  A page lays out in 1/f of the window's room and draws at f, with displayScale raised by f so
//  pictures request enough pixels. Text, controls, filmstrips and split handles scale together.
//  Mac-point pages and scene-point pages have separate base factors; PAGES.md describes both.
//  The Light Table keeps the window's own points so Actual Size remains a physical measurement.
//  The choice is stored under ui.scale and applied immediately.

import SwiftUI
import AppKit

enum InterfaceScale: Int, CaseIterable, Identifiable {
    case p80 = 80, p100 = 100, p120 = 120, p150 = 150

    static let key = "ui.scale"
    static let standard: InterfaceScale = .p100
    var id: Int { rawValue }

    /// "100 %", in the app's language's way of writing a percentage.
    var title: String { (Double(rawValue) / 100).formatted(.percent.locale(Language.shared.current.locale)) }

    /// The kept choice (a value from elsewhere reads as 100 %).
    static func stored(_ defaults: UserDefaults = .standard) -> InterfaceScale {
        InterfaceScale(rawValue: defaults.integer(forKey: key)) ?? standard
    }

    /// What a page is drawn in: Mac points (the Mac library, Settings, Import, Export: `MacMetric`) or the
    /// drawings' points (the develop page, the crop page, the film-edge flow).
    enum Page { case macPoints, padPoints }

    /// The chosen scale times the page's base factor: window points a point of the page. The Develop layout
    /// targets 0.9625 at 100 %.
    @MainActor func factor(_ page: Page) -> CGFloat {
        let choice = CGFloat(rawValue) / 100
        switch page {
        case .macPoints: return choice * 10 / 9
        case .padPoints: return choice * Self.padTarget / MacMetric.scale
        }
    }

    /// Mac points a drawing's point stands at on the Mac at 100 %: the first develop page's 0.77 × 100/80.
    static let padTarget: CGFloat = 0.77 * 100 / 80

    /// Mac points a drawing's point stands at in a sheet, whatever the interface scale (`sheetScaled`). A sheet's own
    /// page is laid out in these, as the develop page's is; one drawn by `MacMetric` is in Mac points and needs none.
    static let sheet: CGFloat = 0.77

    /// The factor the kept choice gives `page`, for code outside a view (`MacWindow`, `followsWindow`).
    @MainActor static func current(_ page: Page) -> CGFloat { stored().factor(page) }
}

private struct InterfaceFactorKey: EnvironmentKey {
    static let defaultValue: CGFloat = 1
}

extension EnvironmentValues {
    /// The factor the page around this view is drawn at (`interfaceScaled`): window points per page point.
    /// A view that measures in the window's points (`.global`) and pads in its own divides by it.
    var interfaceFactor: CGFloat {
        get { self[InterfaceFactorKey.self] }
        set { self[InterfaceFactorKey.self] = newValue }
    }
}

extension View {
    /// A page tree drawn at the kept interface scale (`InterfaceScale`): laid out in `1/f` of its room and
    /// drawn `f` times larger, crisp.
    func interfaceScaled(_ page: InterfaceScale.Page) -> some View {
        modifier(InterfaceScaled(page: page))
    }
}

private struct InterfaceScaled: ViewModifier {
    let page: InterfaceScale.Page
    @AppStorage(InterfaceScale.key) private var raw = InterfaceScale.standard.rawValue
    @Environment(\.displayScale) private var displayScale
    @Environment(\.interfaceFactor) private var outer

    func body(content: Content) -> some View {
        let f = (InterfaceScale(rawValue: raw) ?? .standard).factor(page)
        // Each page tree is scaled once, at its host's root: a page, a cover. A cover may inherit the
        // presenting page's environment, its raised `displayScale` with it, so the screen's own is that
        // over the factor it was raised by.
        let screen = displayScale / max(outer, 0.01)
        // One shape at every factor, 1 included, so a change of scale keeps every view's state.
        GeometryReader { geo in
            content
                .environment(\.interfaceFactor, f)
                .environment(\.displayScale, screen * f)
                .frame(width: geo.size.width / f, height: geo.size.height / f)
                .scaleEffect(f, anchor: .topLeading)
        }
    }
}

// MARK: - sheets

/// How tall a sheet of the app's is, in the drawings' points. A Mac's sheet is as large as its content says, so each
/// says so; all are as wide as the form sheet they were drawn in.
enum SheetSize: Hashable {
    case medium, large
    case fraction(CGFloat)
    case height(CGFloat)

    /// The Mac's page sheet as it was before this app was native: 478 by 524 Mac points.
    static let width: CGFloat = 621
    static let most: CGFloat = 681

    var points: CGSize {
        let h: CGFloat = switch self {
        case .medium: Theme.Metric.designHeight / 2
        case .large: Self.most
        case .fraction(let f): Theme.Metric.designHeight * f
        case .height(let own): own
        }
        return CGSize(width: Self.width, height: min(max(h, 120), Self.most))
    }
    /// The tallest of those a sheet offers: what it opens at.
    static func tallest(_ sizes: Set<SheetSize>) -> SheetSize { sizes.max { $0.points.height < $1.points.height } ?? .large }
}

extension View {
    /// A sheet's page of the app's, at its size and drawn at a sheet's scale.
    func sheetSized(_ size: SheetSize = .large) -> some View {
        frame(width: size.points.width, height: size.points.height, alignment: .top).sheetScaled()
    }

    /// Content laid out in the drawings' points at its own size, drawn at a sheet's scale (`InterfaceScale.sheet`).
    func sheetScaled() -> some View { modifier(SheetScaled()) }
}

private struct SheetScaled: ViewModifier {
    @Environment(\.displayScale) private var displayScale
    @Environment(\.interfaceFactor) private var outer

    func body(content: Content) -> some View {
        let f = InterfaceScale.sheet
        // As `InterfaceScaled`: the presenting page's raised scale may come with its environment.
        ScaledRoom(factor: f) {
            content
                .environment(\.interfaceFactor, f)
                .environment(\.displayScale, displayScale / max(outer, 0.01) * f)
                .scaleEffect(f, anchor: .topLeading)
        }
    }
}

/// Gives its one view `1 / factor` of the room and takes `factor` of what the view takes.
private struct ScaledRoom: Layout {
    let factor: CGFloat

    private func inner(_ p: ProposedViewSize) -> ProposedViewSize {
        ProposedViewSize(width: p.width.map { $0 / factor }, height: p.height.map { $0 / factor })
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let s = subviews.first?.sizeThatFits(inner(proposal)) ?? .zero
        return CGSize(width: s.width * factor, height: s.height * factor)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, anchor: .topLeading,
                              proposal: ProposedViewSize(width: bounds.width / factor, height: bounds.height / factor))
    }
}
