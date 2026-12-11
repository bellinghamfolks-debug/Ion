import SwiftUI
import PrayerKit

/// Mihrab's own icon set: drawn on a 24-unit grid with one stroke weight, round caps and the
/// same proportions, so every icon reads as part of one family. Vector paths stay sharp at any
/// size and need no assets. The prayer icons describe the sky that defines each prayer
/// (Asr shows a gnomon and its long shadow, Maghrib the setting sun).
public enum MihrabGlyph: String, CaseIterable, Sendable {
    // Prayers and times of the night
    case fajr, sunrise, dhuhr, asr, maghrib, isha, imsak, midnight, lastThird
    // Tabs
    case home, prayer, quran, worship, more
    // Features
    case qibla, ramadan, calendar, zakat, tasbeeh, adhkar, duas, khatma, stats, location
    case assistant, settings, announcement, bookmark, sources, download, adhan, trackers, kaaba

    /// Strokes (outlines) and fills (solid parts), in a 24×24 box.
    func paths() -> (stroke: Path, fill: Path) {
        var s = Path(), f = Path()
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
        func line(_ a: CGPoint, _ b: CGPoint) { s.move(to: a); s.addLine(to: b) }
        func circle(_ c: CGPoint, _ r: CGFloat, fill: Bool = false) {
            let e = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
            if fill { f.addPath(e) } else { s.addPath(e) }
        }
        func arc(_ c: CGPoint, _ r: CGFloat, _ a0: Double, _ a1: Double) {
            var p = Path()
            p.addArc(center: c, radius: r, startAngle: .degrees(a0), endAngle: .degrees(a1), clockwise: false)
            s.addPath(p)
        }
        func rays(_ c: CGPoint, inner: CGFloat, outer: CGFloat, from a0: Double, to a1: Double, count: Int) {
            for i in 0..<count {
                let a = (a0 + (a1 - a0) * Double(i) / Double(max(1, count - 1))) * .pi / 180
                line(pt(c.x + inner * CGFloat(cos(a)), c.y + inner * CGFloat(sin(a))), pt(c.x + outer * CGFloat(cos(a)), c.y + outer * CGFloat(sin(a))))
            }
        }
        func star(_ c: CGPoint, _ r: CGFloat) {
            f.addPath(StarPolygon(points: 4, innerRatio: 0.38).path(in: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)))
        }
        func crescent(_ c: CGPoint, _ r: CGFloat, fill: Bool = false) {
            let p = Crescent(thickness: 0.42).path(in: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
            if fill { f.addPath(p) } else { s.addPath(p) }
        }
        func horizon(_ y: CGFloat = 18.5) { line(pt(3, y), pt(21, y)) }
        func arch(_ r: CGRect) { s.addPath(MihrabArch(crown: 0.7).path(in: r)) }

        switch self {
        case .fajr:
            horizon()
            arc(pt(12, 18.5), 4, 180, 360)
            line(pt(6, 21.5), pt(18, 21.5))
            star(pt(17.5, 6.5), 2.2); circle(pt(7, 8), 0.9, fill: true)
        case .sunrise:
            horizon()
            arc(pt(12, 18.5), 5, 180, 360)
            rays(pt(12, 18.5), inner: 7, outer: 9.5, from: 200, to: 340, count: 5)
        case .dhuhr:
            circle(pt(12, 11), 4.2)
            rays(pt(12, 11), inner: 6.4, outer: 8.6, from: 0, to: 315, count: 8)
        case .asr:
            horizon()
            circle(pt(17.5, 6.5), 2.6)
            line(pt(10, 18.5), pt(10, 9))           // gnomon
            s.addPath(Path { p in p.move(to: pt(10, 18.5)); p.addLine(to: pt(2.5, 18.5)) })
            f.addRect(CGRect(x: 3, y: 19.3, width: 7, height: 1.4)) // its long shadow
        case .maghrib:
            horizon(15.5)
            arc(pt(12, 15.5), 5, 180, 360)
            line(pt(6, 18.5), pt(18, 18.5)); line(pt(9, 21.3), pt(15, 21.3))
        case .isha:
            crescent(pt(10.5, 12.5), 7)
            star(pt(18.5, 6), 2.4); star(pt(17.5, 15.5), 1.5)
        case .imsak:
            horizon()
            crescent(pt(9, 10), 4.6)
            circle(pt(16.5, 7), 0.9, fill: true); circle(pt(18.5, 12), 0.7, fill: true)
        case .midnight:
            circle(pt(12, 12), 8)
            var half = Path()
            half.addArc(center: pt(12, 12), radius: 8, startAngle: .degrees(-90), endAngle: .degrees(90), clockwise: false)
            half.closeSubpath()
            f.addPath(half)
        case .lastThird:
            crescent(pt(9.5, 13), 6.5)
            star(pt(17, 5), 1.8); star(pt(20, 10), 1.4); star(pt(17.5, 15), 1.8)
        case .home:
            // A mihrab niche with the eight-pointed star inside.
            arch(CGRect(x: 4.5, y: 2.5, width: 15, height: 19))
            line(pt(3, 21.5), pt(21, 21.5))
            f.addPath(StarPolygon(points: 8, innerRatio: 0.62).path(in: CGRect(x: 8.6, y: 11.2, width: 6.8, height: 6.8)))
        case .prayer:
            // A minaret with two balconies and a crescent finial.
            s.addRoundedRect(in: CGRect(x: 10, y: 8, width: 4, height: 13.5), cornerSize: CGSize(width: 0.6, height: 0.6))
            line(pt(8, 12), pt(16, 12)); line(pt(8.5, 16.5), pt(15.5, 16.5))
            s.move(to: pt(9.6, 8)); s.addQuadCurve(to: pt(12, 4), control: pt(9.8, 5.4)); s.addQuadCurve(to: pt(14.4, 8), control: pt(14.2, 5.4))
            crescent(pt(12, 2.2), 1.4, fill: true)
            line(pt(4, 21.5), pt(20, 21.5))
        case .quran:
            // An open mushaf on a rahl (folding stand).
            s.move(to: pt(12, 7)); s.addQuadCurve(to: pt(3, 6), control: pt(7, 4.5)); s.addLine(to: pt(3, 14))
            s.addQuadCurve(to: pt(12, 15), control: pt(7, 12.5)); s.closeSubpath()
            s.move(to: pt(12, 7)); s.addQuadCurve(to: pt(21, 6), control: pt(17, 4.5)); s.addLine(to: pt(21, 14))
            s.addQuadCurve(to: pt(12, 15), control: pt(17, 12.5)); s.closeSubpath()
            line(pt(7, 21.5), pt(17, 15.5)); line(pt(17, 21.5), pt(7, 15.5))
        case .worship:
            // A prayer rug: border, the niche at its head and the fringe at its foot.
            s.addRoundedRect(in: CGRect(x: 5, y: 2.5, width: 14, height: 17), cornerSize: CGSize(width: 1.2, height: 1.2))
            s.addPath(MihrabArch(crown: 0.8).path(in: CGRect(x: 8, y: 5, width: 8, height: 10)))
            line(pt(8, 15), pt(16, 15))
            for x in stride(from: 6.5, through: 17.5, by: 2.2) { line(pt(CGFloat(x), 19.5), pt(CGFloat(x), 22)) }
        case .tasbeeh:
            // Prayer beads in a ring with a tassel.
            for i in 0..<11 {
                let a = Double(i) / 11 * 2 * .pi - .pi / 2 + 0.3
                circle(pt(12 + 6.5 * CGFloat(cos(a)), 10 + 6.5 * CGFloat(sin(a))), 1.25, fill: true)
            }
            line(pt(12, 16.5), pt(12, 19))
            f.addPath(StarPolygon(points: 4, innerRatio: 0.45).path(in: CGRect(x: 10.4, y: 18.6, width: 3.2, height: 3.8)))
        case .more:
            s.addPath(RubElHizb().path(in: CGRect(x: 2.5, y: 2.5, width: 19, height: 19)))
            circle(pt(12, 12), 2.2)
        case .qibla:
            circle(pt(12, 12), 9)
            var needle = Path()
            needle.move(to: pt(12, 4.5)); needle.addLine(to: pt(14.2, 12)); needle.addLine(to: pt(12, 19.5)); needle.addLine(to: pt(9.8, 12)); needle.closeSubpath()
            s.addPath(needle)
            var north = Path()
            north.move(to: pt(12, 4.5)); north.addLine(to: pt(14.2, 12)); north.addLine(to: pt(9.8, 12)); north.closeSubpath()
            f.addPath(north)
        case .kaaba:
            // The Kaaba in three-quarter view with its gold band.
            var top = Path()
            top.move(to: pt(4, 7.5)); top.addLine(to: pt(12, 4)); top.addLine(to: pt(20, 7.5)); top.addLine(to: pt(12, 11)); top.closeSubpath()
            s.addPath(top)
            line(pt(4, 7.5), pt(4, 17)); line(pt(20, 7.5), pt(20, 17)); line(pt(12, 11), pt(12, 21))
            line(pt(4, 17), pt(12, 21)); line(pt(20, 17), pt(12, 21))
            var band = Path()
            band.move(to: pt(4, 10)); band.addLine(to: pt(12, 13.6)); band.addLine(to: pt(20, 10))
            band.addLine(to: pt(20, 11.6)); band.addLine(to: pt(12, 15.2)); band.addLine(to: pt(4, 11.6)); band.closeSubpath()
            f.addPath(band)
        case .ramadan:
            // A fanous lantern.
            line(pt(12, 1.8), pt(12, 3.5)); circle(pt(12, 2.2), 0.01)
            s.move(to: pt(8.5, 7)); s.addQuadCurve(to: pt(15.5, 7), control: pt(12, 2.5))
            s.addRoundedRect(in: CGRect(x: 7.5, y: 7, width: 9, height: 1.6), cornerSize: CGSize(width: 0.5, height: 0.5))
            s.move(to: pt(8.3, 8.6)); s.addLine(to: pt(7.4, 16)); s.addLine(to: pt(12, 20)); s.addLine(to: pt(16.6, 16)); s.addLine(to: pt(15.7, 8.6))
            line(pt(12, 8.6), pt(12, 20))
            f.addPath(StarPolygon(points: 4, innerRatio: 0.45).path(in: CGRect(x: 10.6, y: 11.5, width: 2.8, height: 3.6)))
            line(pt(10.5, 20.8), pt(13.5, 20.8))
        case .calendar:
            s.addRoundedRect(in: CGRect(x: 3.5, y: 5, width: 17, height: 15.5), cornerSize: CGSize(width: 2.5, height: 2.5))
            line(pt(3.5, 9.5), pt(20.5, 9.5)); line(pt(8, 3), pt(8, 6.5)); line(pt(16, 3), pt(16, 6.5))
            crescent(pt(12, 15), 3.4, fill: true)
        case .zakat:
            // Three stacked coins with a star.
            for (i, y) in [17.5, 14, 10.5].enumerated() {
                s.addEllipse(in: CGRect(x: 4 + CGFloat(i) * 0.5, y: y - 2.2, width: 13, height: 4.4))
            }
            f.addPath(StarPolygon(points: 8, innerRatio: 0.55).path(in: CGRect(x: 15, y: 2.5, width: 6.5, height: 6.5)))
        case .adhkar:
            // Words rising from an open hand: a line of beads above a palm.
            s.move(to: pt(4, 14)); s.addQuadCurve(to: pt(12, 20.5), control: pt(4.5, 20.5)); s.addQuadCurve(to: pt(20, 14), control: pt(19.5, 20.5))
            for i in 0..<5 { circle(pt(6 + CGFloat(i) * 3, 9 - (i == 2 ? 2 : (i == 1 || i == 3 ? 1 : 0))), 1.1, fill: true) }
        case .duas:
            // Two raised palms.
            s.move(to: pt(10.5, 20.5)); s.addLine(to: pt(10.5, 13)); s.addQuadCurve(to: pt(5, 5), control: pt(5, 11)); s.addQuadCurve(to: pt(8, 4.5), control: pt(6, 3.5))
            s.addQuadCurve(to: pt(11, 12), control: pt(9.5, 6))
            s.move(to: pt(13.5, 20.5)); s.addLine(to: pt(13.5, 13)); s.addQuadCurve(to: pt(19, 5), control: pt(19, 11)); s.addQuadCurve(to: pt(16, 4.5), control: pt(18, 3.5))
            s.addQuadCurve(to: pt(13, 12), control: pt(14.5, 6))
        case .khatma:
            s.move(to: pt(12, 7)); s.addQuadCurve(to: pt(3, 6), control: pt(7, 4.5)); s.addLine(to: pt(3, 17))
            s.addQuadCurve(to: pt(12, 18.5), control: pt(7, 15.5)); s.closeSubpath()
            s.move(to: pt(12, 7)); s.addQuadCurve(to: pt(21, 6), control: pt(17, 4.5)); s.addLine(to: pt(21, 17))
            s.addQuadCurve(to: pt(12, 18.5), control: pt(17, 15.5)); s.closeSubpath()
            s.move(to: pt(14.5, 12)); s.addLine(to: pt(16.3, 14)); s.addLine(to: pt(19.5, 9.5))
        case .stats:
            line(pt(3, 21), pt(21, 21))
            s.addRoundedRect(in: CGRect(x: 4.5, y: 13, width: 3.6, height: 8), cornerSize: CGSize(width: 0.8, height: 0.8))
            s.addRoundedRect(in: CGRect(x: 10.2, y: 9, width: 3.6, height: 12), cornerSize: CGSize(width: 0.8, height: 0.8))
            s.addRoundedRect(in: CGRect(x: 15.9, y: 11, width: 3.6, height: 10), cornerSize: CGSize(width: 0.8, height: 0.8))
            star(pt(12, 4.2), 2.2)
        case .location:
            s.move(to: pt(12, 21.5)); s.addLine(to: pt(6, 12))
            s.addPath(MihrabArch(crown: 0.9).path(in: CGRect(x: 6, y: 2.5, width: 12, height: 9.5)))
            s.move(to: pt(18, 12)); s.addLine(to: pt(12, 21.5))
            circle(pt(12, 9.5), 1.6, fill: true)
        case .assistant:
            s.addRoundedRect(in: CGRect(x: 3, y: 4, width: 18, height: 13), cornerSize: CGSize(width: 4, height: 4))
            s.move(to: pt(8, 17)); s.addLine(to: pt(7, 21)); s.addLine(to: pt(12, 17))
            f.addPath(StarPolygon(points: 8, innerRatio: 0.5).path(in: CGRect(x: 8.5, y: 7, width: 7, height: 7)))
        case .settings:
            s.addPath(StarPolygon(points: 8, innerRatio: 0.78).path(in: CGRect(x: 2.5, y: 2.5, width: 19, height: 19)))
            circle(pt(12, 12), 3.3)
        case .announcement:
            // An unrolled scroll.
            s.addRoundedRect(in: CGRect(x: 5, y: 5, width: 14, height: 14), cornerSize: CGSize(width: 1, height: 1))
            s.addEllipse(in: CGRect(x: 3.5, y: 3.5, width: 3, height: 3)); s.addEllipse(in: CGRect(x: 17.5, y: 17.5, width: 3, height: 3))
            line(pt(8, 9.5), pt(16, 9.5)); line(pt(8, 12.5), pt(16, 12.5)); line(pt(8, 15.5), pt(13, 15.5))
        case .bookmark:
            s.move(to: pt(6.5, 2.5)); s.addLine(to: pt(17.5, 2.5)); s.addLine(to: pt(17.5, 21.5)); s.addLine(to: pt(12, 17))
            s.addLine(to: pt(6.5, 21.5)); s.closeSubpath()
            f.addPath(StarPolygon(points: 8, innerRatio: 0.55).path(in: CGRect(x: 9, y: 6, width: 6, height: 6)))
        case .sources:
            s.addRoundedRect(in: CGRect(x: 4.5, y: 2.5, width: 15, height: 19), cornerSize: CGSize(width: 1.5, height: 1.5))
            line(pt(8, 2.5), pt(8, 21.5))
            f.addPath(StarPolygon(points: 8, innerRatio: 0.55).path(in: CGRect(x: 10.5, y: 8, width: 6, height: 6)))
        case .download:
            arch(CGRect(x: 4, y: 3, width: 16, height: 18.5))
            line(pt(12, 7.5), pt(12, 16)); s.move(to: pt(8.8, 13)); s.addLine(to: pt(12, 16.3)); s.addLine(to: pt(15.2, 13))
        case .adhan:
            s.addRoundedRect(in: CGRect(x: 6, y: 9, width: 3.6, height: 12.5), cornerSize: CGSize(width: 0.6, height: 0.6))
            s.move(to: pt(5.6, 9)); s.addQuadCurve(to: pt(7.8, 4.5), control: pt(5.8, 6)); s.addQuadCurve(to: pt(10, 9), control: pt(9.8, 6))
            line(pt(4.5, 13), pt(11, 13))
            arc(pt(11, 9.5), 4, -40, 40); arc(pt(11, 9.5), 7.5, -40, 40)
        case .trackers:
            s.addRoundedRect(in: CGRect(x: 3.5, y: 3.5, width: 17, height: 17), cornerSize: CGSize(width: 4, height: 4))
            s.move(to: pt(7.5, 12.5)); s.addLine(to: pt(10.8, 15.8)); s.addLine(to: pt(16.8, 8.5))
        }
        return (s, f)
    }

    /// Accessibility label key for icons that stand alone (most icons sit next to text and are hidden).
    public var isPrayer: Bool { [.fajr, .sunrise, .dhuhr, .asr, .maghrib, .isha].contains(self) }
}

/// Draws a glyph at any size. `weight` scales the stroke (1 = regular).
public struct GlyphView: View {
    public let glyph: MihrabGlyph
    public var size: CGFloat = 24
    public var weight: CGFloat = 1

    public init(_ glyph: MihrabGlyph, size: CGFloat = 24, weight: CGFloat = 1) {
        self.glyph = glyph; self.size = size; self.weight = weight
    }

    public var body: some View {
        GlyphShape(glyph: glyph, part: .stroke)
            .stroke(style: StrokeStyle(lineWidth: max(1, size / 24 * 1.6 * weight), lineCap: .round, lineJoin: .round))
            .overlay(GlyphShape(glyph: glyph, part: .fill).fill())
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// One part of a glyph scaled into the given rectangle.
public struct GlyphShape: Shape {
    public enum Part: Sendable { case stroke, fill }
    public let glyph: MihrabGlyph
    public let part: Part

    public init(glyph: MihrabGlyph, part: Part) { self.glyph = glyph; self.part = part }

    public func path(in rect: CGRect) -> Path {
        let p = glyph.paths()
        let k = min(rect.width, rect.height) / 24
        let t = CGAffineTransform(translationX: rect.midX - 12 * k, y: rect.midY - 12 * k).scaledBy(x: k, y: k)
        return (part == .stroke ? p.stroke : p.fill).applying(t)
    }
}

#if os(iOS)
public extension MihrabGlyph {
    /// A template image of the glyph, for places that only accept images (the tab bar).
    @MainActor
    func templateImage(size: CGFloat = 25) -> UIImage {
        let renderer = ImageRenderer(content: GlyphView(self, size: size, weight: 1.05).foregroundStyle(.black).padding(0.5))
        renderer.scale = 3
        let image = renderer.uiImage ?? UIImage()
        return image.withRenderingMode(.alwaysTemplate)
    }
}
#endif

public extension Prayer {
    /// The glyph that shows this prayer's sky.
    var glyph: MihrabGlyph {
        switch self {
        case .fajr: return .fajr
        case .sunrise: return .sunrise
        case .dhuhr: return .dhuhr
        case .asr: return .asr
        case .maghrib: return .maghrib
        case .isha: return .isha
        }
    }
}
