import SwiftUI
import PrayerKit

// Mihrab's building blocks come from architecture and the book, not from interface kits: glazed
// tiles whose corners are cut so that four of them make a star, an arcade, a tiled frieze over
// every screen, and paper ruled into bands. Ornament is always hidden from VoiceOver.

// MARK: - Shapes

/// A rectangle whose four corners are bitten by an eight-pointed star. Set edge to edge, four
/// tiles leave a whole star between them.
struct TileShape: InsettableShape {
    /// Radius of the star at each corner.
    var notch: CGFloat = 12
    private var inset: CGFloat = 0

    init(notch: CGFloat = 12) { self.notch = notch }

    func inset(by amount: CGFloat) -> TileShape { var s = self; s.inset += amount; return s }

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: inset, dy: inset)
        let n = min(notch, min(r.width, r.height) / 2.4)
        guard n > 0 else { return Path(r) }
        var p = Path()
        // The star's points inside each corner, 0° to 90° in steps of 22.5°.
        func corner(_ c: CGPoint, from start: Double) -> [CGPoint] {
            // Walked backwards, so the outline keeps one direction.
            [4, 3, 2, 1, 0].map { i in
                let a = (start + Double(i) * 22.5) * .pi / 180, q = i.isMultiple(of: 2) ? n : n * 0.765
                return CGPoint(x: c.x + q * CGFloat(cos(a)), y: c.y + q * CGFloat(sin(a)))
            }
        }
        p.addLines(corner(CGPoint(x: r.minX, y: r.minY), from: 0) + corner(CGPoint(x: r.maxX, y: r.minY), from: 90)
                   + corner(CGPoint(x: r.maxX, y: r.maxY), from: 180) + corner(CGPoint(x: r.minX, y: r.maxY), from: 270))
        p.closeSubpath()
        return p
    }
}

/// A long button or label with its ends cut like a carved lintel.
struct LintelShape: InsettableShape {
    private var inset: CGFloat = 0
    func inset(by amount: CGFloat) -> LintelShape { var s = self; s.inset += amount; return s }

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: inset, dy: inset), c = min(r.height * 0.28, 12)
        var p = Path()
        p.addLines([CGPoint(x: r.minX + c, y: r.minY), CGPoint(x: r.maxX - c, y: r.minY), CGPoint(x: r.maxX, y: r.minY + c),
                    CGPoint(x: r.maxX, y: r.maxY - c), CGPoint(x: r.maxX - c, y: r.maxY), CGPoint(x: r.minX + c, y: r.maxY),
                    CGPoint(x: r.minX, y: r.maxY - c), CGPoint(x: r.minX, y: r.minY + c)])
        p.closeSubpath()
        return p
    }
}

/// Stepped merlons along the top of a wall.
struct Merlons: Shape {
    var width: CGFloat = 26

    func path(in rect: CGRect) -> Path {
        let n = max(1, Int((rect.width / width).rounded())), w = rect.width / CGFloat(n), h = rect.height
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        for i in 0..<n {
            let x = rect.minX + CGFloat(i) * w
            for (dx, dy) in [(0.12, 1.0), (0.12, 0.66), (0.26, 0.66), (0.26, 0.33), (0.4, 0.33), (0.4, 0.0), (0.6, 0.0), (0.6, 0.33), (0.74, 0.33), (0.74, 0.66), (0.88, 0.66), (0.88, 1.0)] {
                p.addLine(to: CGPoint(x: x + w * dx, y: rect.minY + h * dy))
            }
        }
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

// MARK: - Tiles

extension Pigment {
    /// The same symbol always has the same glaze, so a colour helps to find a place again.
    static func forSymbol(_ name: String) -> Pigment {
        let glazes: [Pigment] = [.cobalt, .turquoise, .red, .green, .aubergine]
        let sum = name.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF }
        return glazes[sum % glazes.count]
    }
}

/// A small glazed tile with the glyph fired into it: list rows and headings.
struct TileIcon: View {
    let systemName: String
    var pigment: Pigment?
    var size: CGFloat = 40
    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1

    var body: some View {
        let p = pigment ?? .forSymbol(systemName), side = size * min(scale, 1.7)
        ZStack {
            TileShape(notch: side * 0.2).fill(p.fill)
            TileShape(notch: side * 0.2).inset(by: 2.5).stroke(p.onFill.opacity(0.28), lineWidth: 0.8)
            IconImage(systemName: systemName, size: size * 0.5).foregroundStyle(p.onFill)
        }
        .frame(width: side, height: side)
        .accessibilityHidden(true)
    }
}

/// One place on the tile wall.
struct WallTile: Identifiable {
    let id: String
    let title: String
    let symbol: String
    let route: Route
}

/// Navigation as a tiled wall: tiles touch, and stars appear where four corners meet. With very
/// large text it becomes two columns, then one.
struct TileWall: View {
    let tiles: [WallTile]
    var open: (Route) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.horizontalSizeClass) private var sizeClass

    private static let order: [Pigment] = [.cobalt, .turquoise, .red, .green, .cobalt, .aubergine, .turquoise, .green, .saffron]

    private var columns: Int {
        if typeSize >= .accessibility3 { return 1 }
        if typeSize.isAccessibilitySize { return 2 }
        return sizeClass == .regular ? 6 : 3
    }

    var body: some View {
        let n = columns, blanks = (n - tiles.count % n) % n
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: n), spacing: 0) {
            ForEach(Array(tiles.enumerated()), id: \.element.id) { i, tile in
                // Even column counts would line the same colours up; shift each row by one.
                let pigment = Self.order[(i + (n.isMultiple(of: 3) && n > 3 ? i / n : 0)) % Self.order.count]
                Button { Haptics.tap(); open(tile.route) } label: { face(tile, pigment) }
                    .buttonStyle(PressedTileStyle())
                    .accessibilityLabel(Text(verbatim: tile.title))
            }
            ForEach(0..<blanks, id: \.self) { _ in
                blank.accessibilityHidden(true)
            }
        }
        .background(MihrabPalette.canvas)
    }

    private func face(_ tile: WallTile, _ p: Pigment) -> some View {
        VStack(spacing: 10) {
            IconImage(systemName: tile.symbol, size: 34)
            Text(verbatim: tile.title).font(.subheadline.weight(.semibold)).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(p.onFill)
        .padding(.horizontal, 14).padding(.vertical, 26)
        .frame(maxWidth: .infinity, minHeight: 128)
        .background { TileFace(pigment: p) }
        .contentShape(Rectangle())
    }

    private var blank: some View {
        StarPolygon(points: 8, innerRatio: 0.765).stroke(MihrabPalette.gold.opacity(0.7), lineWidth: 1.2)
            .frame(width: 54, height: 54)
            .frame(maxWidth: .infinity, minHeight: 128)
            .background { TileShape(notch: 34).stroke(MihrabPalette.hairline, lineWidth: 1) }
    }
}

/// The glaze of a wall tile with its share of the four corner stars.
struct TileFace: View {
    let pigment: Pigment
    var notch: CGFloat = 34

    var body: some View {
        ZStack {
            TileShape(notch: notch).fill(pigment.fill)
            TileShape(notch: notch + 7).stroke(pigment.onFill.opacity(0.3), lineWidth: 1)
            GeometryReader { geo in
                ForEach(0..<4, id: \.self) { i in
                    StarPolygon(points: 8, innerRatio: 0.765).stroke(MihrabPalette.gold, lineWidth: 1.2)
                        .frame(width: notch * 1.1, height: notch * 1.1)
                        .position(x: i % 2 == 0 ? 0 : geo.size.width, y: i < 2 ? 0 : geo.size.height)
                }
            }
        }
        .clipped()
        .accessibilityHidden(true)
    }
}

/// A tile sinks a little under the finger.
struct PressedTileStyle: ButtonStyle {
    @ReduceMotion() private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .brightness(configuration.isPressed ? -0.1 : 0)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }
}

// MARK: - Frieze and bands

/// A field of tilework in one glaze: stars, and crosses between them.
struct Tilework: View {
    let pigment: Pigment
    var cell: CGFloat = 62

    var body: some View {
        Canvas { ctx, size in
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(pigment.fill))
            let columns = Int(size.width / cell) + 2, rows = Int(size.height / cell) + 2
            func star(_ c: CGPoint, _ r: CGFloat, _ points: Int, _ inner: CGFloat) -> Path {
                StarPolygon(points: points, innerRatio: inner).path(in: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
            }
            for row in 0..<rows {
                for column in 0..<columns {
                    // Laid from the bottom, so the last course is whole.
                    let c = CGPoint(x: CGFloat(column) * cell, y: size.height - CGFloat(row) * cell)
                    ctx.stroke(star(c, cell * 0.5, 8, 0.765), with: .color(pigment.onFill.opacity(0.2)), lineWidth: 1)
                    ctx.stroke(star(c, cell * 0.28, 8, 0.765), with: .color(pigment.onFill.opacity(0.32)), lineWidth: 1)
                    let m = CGPoint(x: c.x + cell / 2, y: c.y - cell / 2)
                    ctx.fill(star(m, cell * 0.2, 4, 0.45), with: .color(pigment.onFill.opacity(0.16)))
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// A narrow course of small stars that closes a tiled field.
struct StarCourse: View {
    var ground: Color = Pigment.saffron.fill
    var stars: Color = MihrabPalette.ink
    var height: CGFloat = 10

    var body: some View {
        Canvas { ctx, size in
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(ground))
            let step = height * 1.9, r = height * 0.32
            var x = step / 2
            while x < size.width + step {
                ctx.fill(StarPolygon(points: 8, innerRatio: 0.7).path(in: CGRect(x: x - r, y: size.height / 2 - r, width: r * 2, height: r * 2)), with: .color(stars))
                x += step
            }
        }
        .frame(height: height)
        .background(ground, ignoresSafeAreaEdges: []) // only the course itself, never the bar above it
        .accessibilityHidden(true)
    }
}

/// What stands at the head of a screen: its name, large on the tiles or in the bar.
struct ScreenTitle {
    var text: Text
    var isLarge: Bool
}

/// The tiled head of a screen. It fills the area of the navigation bar and carries the name in
/// Kufi, and the page scrolls away under it.
private struct ScreenHead: View {
    let pigment: Pigment
    let title: ScreenTitle?
    @Environment(\.accessibilityReduceTransparency) private var plain
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(spacing: 0) {
            if let title {
                title.text.font(Theme.display(40, weight: .bold)).foregroundStyle(.white)
                    .lineLimit(2).minimumScaleFactor(0.6)
                    .padding(.horizontal, 20).padding(.top, 2).padding(.bottom, 14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityAddTraits(.isHeader)
            }
            StarCourse(ground: pigment == .red ? Pigment.cobalt.fill : Pigment.saffron.fill, stars: pigment == .red ? .white : MihrabPalette.ink, height: 8)
        }
        .background {
            ZStack {
                pigment.fill
                if !plain { Tilework(pigment: pigment) }
                // Shaded under the status bar and the buttons, and quieter where the name stands.
                LinearGradient(colors: [.black.opacity(0.42), .black.opacity(0.1)], startPoint: .top, endPoint: .bottom)
                if scheme == .dark { Color.black.opacity(0.18) }
            }
            .ignoresSafeArea(edges: [.top, .horizontal])
            .accessibilityHidden(true)
        }
    }
}

private struct ScreenFrieze: ViewModifier {
    let pigment: Pigment
    @Environment(\.screenTitle) private var title
    @Environment(\.verticalSizeClass) private var height

    func body(content: Content) -> some View {
        let large = title?.isLarge == true && height != .compact
        content
            .safeAreaInset(edge: .top, spacing: 0) { ScreenHead(pigment: pigment, title: large ? title : nil) }
            .toolbar {
                ToolbarItem(placement: .principal) {
                    if let title, !large {
                        title.text.font(Theme.display(21, weight: .bold)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.6)
                            .accessibilityAddTraits(.isHeader)
                    } else {
                        Text(verbatim: "").accessibilityHidden(true) // the name is on the tiles below
                    }
                }
            }
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
    }
}

extension View {
    func screenFrieze(_ pigment: Pigment) -> some View { modifier(ScreenFrieze(pigment: pigment)) }

    /// The name of a screen that has `mihrabScreen`; it comes after it. The system keeps the name
    /// too, for the Back button's menu and for VoiceOver.
    func screenTitle(_ text: Text, inline: Bool = false) -> some View {
        environment(\.screenTitle, ScreenTitle(text: text, isLarge: !inline))
            .navigationTitle(text)
            .navigationBarTitleDisplayMode(.inline)
    }
    func screenTitle(_ key: LocalizedStringKey, inline: Bool = false) -> some View { screenTitle(Text(key), inline: inline) }
    @_disfavoredOverload
    func screenTitle(_ name: String, inline: Bool = false) -> some View { screenTitle(Text(verbatim: name), inline: inline) }
}

extension View {
    /// The name of a screen that is a night sky from edge to edge, in white over it.
    func nightTitle(_ key: LocalizedStringKey) -> some View {
        navigationTitle(key)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(key).font(Theme.display(21, weight: .bold)).foregroundStyle(MihrabPalette.ivory).lineLimit(1).minimumScaleFactor(0.6)
                        .accessibilityAddTraits(.isHeader)
                }
            }
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
    }
}

private struct ScreenTitleKey: EnvironmentKey { static let defaultValue: ScreenTitle? = nil }
private struct ScreenPigmentKey: EnvironmentKey { static let defaultValue: Pigment = .cobalt }
extension EnvironmentValues {
    var screenTitle: ScreenTitle? {
        get { self[ScreenTitleKey.self] }
        set { self[ScreenTitleKey.self] = newValue }
    }
    /// The glaze of the screen, for its bands and controls.
    var screenPigment: Pigment {
        get { self[ScreenPigmentKey.self] }
        set { self[ScreenPigmentKey.self] = newValue }
    }
}

/// A band across the page that names what follows.
struct BandHeader<Title: View>: View {
    @ViewBuilder var title: Title
    @Environment(\.screenPigment) private var pigment

    var body: some View {
        HStack(spacing: 14) {
            title.font(Theme.band).foregroundStyle(pigment.text).textCase(nil).fixedSize(horizontal: false, vertical: true)
            Line().stroke(pigment.text.opacity(0.55), style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [0.1, 9]))
                .frame(height: 3).frame(minWidth: 20)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 20).padding(.top, 22).padding(.bottom, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        .listRowInsets(EdgeInsets())
    }

    private struct Line: Shape {
        func path(in r: CGRect) -> Path { var p = Path(); p.move(to: CGPoint(x: r.minX, y: r.midY)); p.addLine(to: CGPoint(x: r.maxX, y: r.midY)); return p }
    }
}

/// Labels in rows: the symbol on a tile of the screen's glaze.
struct TileLabelStyle: LabelStyle {
    @Environment(\.screenPigment) private var pigment
    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1

    func makeBody(configuration: Configuration) -> some View {
        let side = 36 * min(scale, 1.7)
        HStack(spacing: 12) {
            configuration.icon
                .font(.system(size: side * 0.42, weight: .semibold))
                .foregroundStyle(pigment.onFill)
                .frame(width: side, height: side)
                .background {
                    TileShape(notch: side * 0.2).fill(pigment.fill)
                    TileShape(notch: side * 0.2).inset(by: 2.5).stroke(pigment.onFill.opacity(0.28), lineWidth: 0.8)
                }
                .accessibilityHidden(true)
            configuration.title.font(.body.weight(.medium)).foregroundStyle(MihrabPalette.textPrimary)
        }
        .padding(.vertical, 2)
    }
}

/// The value at the end of a row in a colour that passes 4.5:1 (the system's grey does not).
struct PaperValueStyle: LabeledContentStyle {
    func makeBody(configuration: Configuration) -> some View {
        LabeledContent { configuration.content.foregroundStyle(MihrabPalette.textSecondary) } label: { configuration.label }
    }
}

/// The name of a row with its tile, for controls that do not take the list's label style.
struct RowLabel: View {
    let key: LocalizedStringKey
    let symbol: String
    init(_ key: LocalizedStringKey, _ symbol: String) { self.key = key; self.symbol = symbol }
    var body: some View { Label(key, systemImage: symbol).labelStyle(TileLabelStyle()) }
}

extension Toggle where Label == RowLabel {
    init(_ key: LocalizedStringKey, tile: String, isOn: Binding<Bool>) { self.init(isOn: isOn) { RowLabel(key, tile) } }
}

extension Picker where Label == RowLabel {
    init(_ key: LocalizedStringKey, tile: String, selection: Binding<SelectionValue>, @ViewBuilder content: () -> Content) {
        self.init(selection: selection, content: content) { RowLabel(key, tile) }
    }
}

/// A menu keeps its chosen value on one line and cuts it at the largest text sizes ("ريال سعـ…").
/// There, the picker opens a page of its own instead, and its value wraps.
private struct WrappingPickers: ViewModifier {
    @Environment(\.dynamicTypeSize) private var typeSize
    func body(content: Content) -> some View {
        if typeSize.isAccessibilitySize {
            // The second style is the value's: the system's grey is under 4.5:1.
            content.pickerStyle(.navigationLink).foregroundStyle(MihrabPalette.textPrimary, MihrabPalette.textSecondary)
        } else {
            content
        }
    }
}

extension View {
    /// For a menu picker in a list inside a `NavigationStack`.
    func wrappingPickers() -> some View { modifier(WrappingPickers()) }
}

/// A section of a list on Mihrab's paper: a named band, then ruled rows across the whole page.
struct PageSection<Content: View, Header: View, Footer: View>: View {
    private let content: Content
    private let header: Header
    private let footer: Footer

    init(@ViewBuilder content: () -> Content, @ViewBuilder header: () -> Header, @ViewBuilder footer: () -> Footer) {
        self.content = content(); self.header = header(); self.footer = footer()
    }

    var body: some View {
        Section {
            content
                .labelStyle(TileLabelStyle())
                .labeledContentStyle(PaperValueStyle())
                .listRowBackground(MihrabPalette.surface)
                .listRowSeparatorTint(MihrabPalette.hairline)
        } header: {
            if Header.self != EmptyView.self { BandHeader { header } }
        } footer: {
            footer.font(.footnote).foregroundStyle(MihrabPalette.textSecondary)
        }
    }
}

extension PageSection where Footer == EmptyView {
    init(@ViewBuilder content: () -> Content, @ViewBuilder header: () -> Header) { self.init(content: content, header: header, footer: { EmptyView() }) }
}
extension PageSection where Header == EmptyView {
    init(@ViewBuilder content: () -> Content, @ViewBuilder footer: () -> Footer) { self.init(content: content, header: { EmptyView() }, footer: footer) }
}
extension PageSection where Header == EmptyView, Footer == EmptyView {
    init(@ViewBuilder content: () -> Content) { self.init(content: content, header: { EmptyView() }, footer: { EmptyView() }) }
}
extension PageSection where Header == Text, Footer == EmptyView {
    init(_ key: LocalizedStringKey, @ViewBuilder content: () -> Content) { self.init(content: content, header: { Text(key) }, footer: { EmptyView() }) }
    @_disfavoredOverload
    init(_ title: String, @ViewBuilder content: () -> Content) { self.init(content: content, header: { Text(verbatim: title) }, footer: { EmptyView() }) }
}

// MARK: - The arcade

/// The day as an arcade: six arches, each open on the sky of its prayer. A lamp hangs in the
/// arch of the next one.
struct PrayerArcade: View {
    let moment: PrayerMoment
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    @ReduceMotion() private var reduceMotion
    @State private var glow = false

    private static let wall = Color(rgb: 0x16223F)

    private func isNext(_ p: Prayer) -> Bool { p == moment.next && moment.nextTime == moment.today.time(for: p) }

    var body: some View {
        VStack(spacing: 0) {
            Merlons().fill(Self.wall).frame(height: 15).accessibilityHidden(true)
            Group {
                if typeSize.isAccessibilitySize { list } else { arches }
            }
            .frame(maxWidth: .infinity)
            .background(Self.wall)
            StarCourse(ground: Pigment.red.fill, stars: .white)
        }
        .foregroundStyle(.white)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 2.6).repeatForever(autoreverses: true)) { glow = true }
        }
    }

    private var arches: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(Prayer.allCases) { p in
                let next = isNext(p)
                VStack(spacing: 5) {
                    window(p, next: next).padding(.horizontal, 5).padding(.bottom, 7)
                    Text(p.localizedName).font(.footnote.weight(next ? .bold : .semibold)).lineLimit(1).minimumScaleFactor(0.65)
                        .foregroundStyle(next ? MihrabPalette.goldLight : .white)
                    Text(time(p)).font(.caption.monospacedDigit().weight(next ? .bold : .regular)).lineLimit(1).minimumScaleFactor(0.6)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(next ? .isSelected : [])
            }
        }
        .padding(.horizontal, 6).padding(.top, 14).padding(.bottom, 16)
    }

    private func window(_ p: Prayer, next: Bool) -> some View {
        let sky = SkyModel.representative(p)
        return ZStack(alignment: .top) {
            MihrabArch(crown: 0.9).fill(LinearGradient(colors: [sky.zenith.color, sky.horizon.color], startPoint: .top, endPoint: .bottom))
                .saturation(next ? 1.1 : 0.85).brightness(next ? 0.02 : -0.08)
            if next {
                Circle().fill(RadialGradient(colors: [MihrabPalette.goldLight.opacity(0.9), .clear], center: .center, startRadius: 2, endRadius: 40))
                    .frame(width: 80, height: 80).offset(y: 26).opacity(glow ? 1 : 0.6)
                VStack(spacing: 0) {
                    Rectangle().fill(MihrabPalette.goldLight).frame(width: 1.2, height: 34)
                    GlyphView(.ramadan, size: 30, weight: 1.3).foregroundStyle(Color(rgb: 0xFFF1CF)).offset(y: -4)
                }
            } else {
                GlyphView(p.glyph, size: 21).foregroundStyle(.white.opacity(0.9)).frame(maxHeight: .infinity, alignment: .bottom).padding(.bottom, 9)
            }
        }
        .frame(height: 112)
        .clipShape(MihrabArch(crown: 0.9))
        .overlay(MihrabArch(crown: 0.9).stroke(next ? MihrabPalette.goldLight : .white.opacity(0.35), lineWidth: next ? 2.4 : 0.8))
        .accessibilityHidden(true)
    }

    private var list: some View {
        VStack(spacing: 0) {
            ForEach(Prayer.allCases) { p in
                let next = isNext(p)
                HStack(spacing: 14) {
                    GlyphView(p.glyph, size: 26, weight: next ? 1.3 : 1)
                    Text(p.localizedName).font(.headline)
                    Spacer(minLength: 8)
                    Text(time(p)).font(.headline.monospacedDigit())
                }
                .foregroundStyle(next ? MihrabPalette.ink : .white)
                .padding(.horizontal, 18).padding(.vertical, 12)
                .background { if next { Pigment.saffron.fill } }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(next ? .isSelected : [])
            }
        }
        .padding(.vertical, 8)
    }

    private func time(_ p: Prayer) -> String { TimeText.time(moment.today.time(for: p), zone: moment.timeZone, settings: model.settings) }
}
