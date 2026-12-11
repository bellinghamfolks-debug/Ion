import SwiftUI

// Islamic geometric ornaments drawn as vector shapes, so they stay sharp at every size
// on every display and need no image assets. All of them are decorative: views that use
// them hide them from VoiceOver.

/// An n-pointed star polygon. With 8 points and innerRatio ≈ 0.54 it is the khatam,
/// the eight-pointed star of Islamic tilework.
public struct StarPolygon: Shape {
    public var points: Int = 8
    public var innerRatio: CGFloat = 0.54
    public var rotation: Angle = .zero

    public init(points: Int = 8, innerRatio: CGFloat = 0.54, rotation: Angle = .zero) {
        self.points = points; self.innerRatio = innerRatio; self.rotation = rotation
    }

    public func path(in rect: CGRect) -> Path {
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let r = min(rect.width, rect.height) / 2
        var path = Path()
        let n = max(3, points) * 2
        for i in 0..<n {
            let a = Double(i) / Double(n) * 2 * .pi - .pi / 2 + rotation.radians
            let rr = i.isMultiple(of: 2) ? r : r * innerRatio
            let p = CGPoint(x: c.x + rr * CGFloat(cos(a)), y: c.y + rr * CGFloat(sin(a)))
            if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
        }
        path.closeSubpath()
        return path
    }
}

/// Rub el Hizb: two overlapping squares, the mark of a quarter hizb in the mushaf.
public struct RubElHizb: Shape {
    public init() {}
    public func path(in rect: CGRect) -> Path {
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let s = min(rect.width, rect.height) / 2 * 0.72
        var path = Path()
        for k in 0..<2 {
            let base = Double(k) * .pi / 4
            for i in 0..<4 {
                let a = base + Double(i) * .pi / 2 - .pi / 4
                let p = CGPoint(x: c.x + s * sqrt(2) * CGFloat(cos(a)), y: c.y + s * sqrt(2) * CGFloat(sin(a)))
                if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
            }
            path.closeSubpath()
        }
        return path
    }
}

/// A pointed (four-centred) arch, the outline of a mihrab niche.
public struct MihrabArch: Shape {
    /// Height of the arch's curved crown as a fraction of the width.
    public var crown: CGFloat = 0.62
    public init(crown: CGFloat = 0.62) { self.crown = crown }

    public func path(in rect: CGRect) -> Path {
        let w = rect.width
        let springY = rect.minY + min(rect.height, w * crown)
        let apex = CGPoint(x: rect.midX, y: rect.minY)
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: springY))
        p.addCurve(to: apex,
                   control1: CGPoint(x: rect.minX, y: springY - (springY - rect.minY) * 0.62),
                   control2: CGPoint(x: rect.midX - w * 0.16, y: rect.minY + (springY - rect.minY) * 0.18))
        p.addCurve(to: CGPoint(x: rect.maxX, y: springY),
                   control1: CGPoint(x: rect.midX + w * 0.16, y: rect.minY + (springY - rect.minY) * 0.18),
                   control2: CGPoint(x: rect.maxX, y: springY - (springY - rect.minY) * 0.62))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

/// The frame of a surah title: a long cartouche with pointed, lobed ends.
public struct Cartouche: Shape {
    public var inset: CGFloat = 0
    public init(inset: CGFloat = 0) { self.inset = inset }

    public func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: inset, dy: inset)
        let h = r.height, mid = r.midY
        let tip = h * 0.55
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: mid))
        p.addCurve(to: CGPoint(x: r.minX + tip, y: r.minY),
                   control1: CGPoint(x: r.minX + tip * 0.35, y: mid - h * 0.05),
                   control2: CGPoint(x: r.minX + tip * 0.45, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - tip, y: r.minY))
        p.addCurve(to: CGPoint(x: r.maxX, y: mid),
                   control1: CGPoint(x: r.maxX - tip * 0.45, y: r.minY),
                   control2: CGPoint(x: r.maxX - tip * 0.35, y: mid - h * 0.05))
        p.addCurve(to: CGPoint(x: r.maxX - tip, y: r.maxY),
                   control1: CGPoint(x: r.maxX - tip * 0.35, y: mid + h * 0.05),
                   control2: CGPoint(x: r.maxX - tip * 0.45, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX + tip, y: r.maxY))
        p.addCurve(to: CGPoint(x: r.minX, y: mid),
                   control1: CGPoint(x: r.minX + tip * 0.45, y: r.maxY),
                   control2: CGPoint(x: r.minX + tip * 0.35, y: mid + h * 0.05))
        p.closeSubpath()
        return p
    }
}

/// A crescent moon. `phase` 0 ... 1 sets how thick it is.
public struct Crescent: Shape {
    public var thickness: CGFloat = 0.42
    public init(thickness: CGFloat = 0.42) { self.thickness = thickness }

    public func path(in rect: CGRect) -> Path {
        let d = min(rect.width, rect.height)
        let outer = CGRect(x: rect.midX - d / 2, y: rect.midY - d / 2, width: d, height: d)
        let shift = d * thickness
        let inner = outer.offsetBy(dx: shift, dy: -shift * 0.35).insetBy(dx: d * 0.04, dy: d * 0.04)
        return Path(ellipseIn: outer).subtracting(Path(ellipseIn: inner))
    }
}

/// A mosque skyline: domes and minarets with crescent finials. Used at the foot of the sky.
public struct MosqueSkyline: Shape {
    public init() {}

    public func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height, base = rect.maxY
        var p = Path()
        func x(_ f: CGFloat) -> CGFloat { rect.minX + w * f }
        func y(_ f: CGFloat) -> CGFloat { base - h * f }

        func dome(center: CGFloat, width: CGFloat, drum: CGFloat, height: CGFloat, finial: Bool) {
            let l = x(center - width / 2), r = x(center + width / 2)
            let top = y(drum + height)
            var d = Path()
            d.move(to: CGPoint(x: l, y: base))
            d.addLine(to: CGPoint(x: l, y: y(drum)))
            d.addCurve(to: CGPoint(x: x(center), y: top),
                       control1: CGPoint(x: l - w * width * 0.06, y: y(drum + height * 0.75)),
                       control2: CGPoint(x: x(center) - w * width * 0.18, y: top))
            d.addCurve(to: CGPoint(x: r, y: y(drum)),
                       control1: CGPoint(x: x(center) + w * width * 0.18, y: top),
                       control2: CGPoint(x: r + w * width * 0.06, y: y(drum + height * 0.75)))
            d.addLine(to: CGPoint(x: r, y: base))
            d.closeSubpath()
            p.addPath(d)
            if finial {
                let fw = max(1, w * 0.004)
                p.addRect(CGRect(x: x(center) - fw / 2, y: top - h * 0.08, width: fw, height: h * 0.08))
                let cr = h * 0.035
                p.addPath(Crescent(thickness: 0.35).path(in: CGRect(x: x(center) - cr, y: top - h * 0.08 - cr * 2.2, width: cr * 2, height: cr * 2)))
            }
        }

        func minaret(at center: CGFloat, height: CGFloat, width: CGFloat) {
            let half = w * width / 2
            let cx = x(center)
            p.addRect(CGRect(x: cx - half, y: y(height), width: half * 2, height: h * height))
            // Balconies
            for level in [0.55, 0.8] as [CGFloat] {
                p.addRect(CGRect(x: cx - half * 1.7, y: y(height * level), width: half * 3.4, height: h * 0.025))
            }
            // Pointed cap
            var cap = Path()
            cap.move(to: CGPoint(x: cx - half * 1.15, y: y(height)))
            cap.addQuadCurve(to: CGPoint(x: cx, y: y(height + 0.16)), control: CGPoint(x: cx - half * 1.1, y: y(height + 0.07)))
            cap.addQuadCurve(to: CGPoint(x: cx + half * 1.15, y: y(height)), control: CGPoint(x: cx + half * 1.1, y: y(height + 0.07)))
            cap.closeSubpath()
            p.addPath(cap)
            let cr = h * 0.022
            p.addPath(Crescent(thickness: 0.35).path(in: CGRect(x: cx - cr, y: y(height + 0.16) - cr * 2.4, width: cr * 2, height: cr * 2)))
        }

        // Ground and low walls
        p.addRect(CGRect(x: rect.minX, y: y(0.08), width: w, height: h * 0.08))
        p.addRect(CGRect(x: x(0.18), y: y(0.2), width: w * 0.64, height: h * 0.2))
        // Side domes, then the main dome between two minarets
        dome(center: 0.33, width: 0.11, drum: 0.2, height: 0.12, finial: true)
        dome(center: 0.67, width: 0.11, drum: 0.2, height: 0.12, finial: true)
        dome(center: 0.5, width: 0.2, drum: 0.27, height: 0.24, finial: true)
        minaret(at: 0.22, height: 0.62, width: 0.018)
        minaret(at: 0.78, height: 0.62, width: 0.018)
        // Distant minarets for depth
        minaret(at: 0.06, height: 0.36, width: 0.011)
        minaret(at: 0.94, height: 0.36, width: 0.011)
        return p
    }

    /// Minaret positions (fraction of width) and heights, to cast their shadows.
    public static let minarets: [(x: CGFloat, height: CGFloat)] = [(0.22, 0.62), (0.78, 0.62), (0.06, 0.36), (0.94, 0.36)]
}

/// A tessellated eight-fold star-and-cross pattern (the classic girih of Islamic tiling).
public struct GeometricPattern: View {
    public var cell: CGFloat = 44
    public var lineWidth: CGFloat = 0.8
    public var color: Color = MihrabPalette.gold
    public var opacity: Double = 0.18

    public init(cell: CGFloat = 44, lineWidth: CGFloat = 0.8, color: Color = MihrabPalette.gold, opacity: Double = 0.18) {
        self.cell = cell; self.lineWidth = lineWidth; self.color = color; self.opacity = opacity
    }

    public var body: some View {
        Canvas(rendersAsynchronously: true) { ctx, size in
            let cols = Int(ceil(size.width / cell)) + 1
            let rows = Int(ceil(size.height / cell)) + 1
            var lines = Path()
            for row in 0...rows {
                for col in 0...cols {
                    let c = CGPoint(x: CGFloat(col) * cell, y: CGFloat(row) * cell)
                    // Eight-pointed star at each node.
                    let star = StarPolygon(points: 8, innerRatio: 0.58)
                        .path(in: CGRect(x: c.x - cell * 0.42, y: c.y - cell * 0.42, width: cell * 0.84, height: cell * 0.84))
                    lines.addPath(star)
                    // Interlace bands joining neighbouring stars form the crosses between them.
                    let k = cell * 0.5
                    lines.move(to: CGPoint(x: c.x + cell * 0.155, y: c.y - cell * 0.155))
                    lines.addLine(to: CGPoint(x: c.x + k - cell * 0.155, y: c.y - k + cell * 0.155))
                    lines.move(to: CGPoint(x: c.x + cell * 0.155, y: c.y + cell * 0.155))
                    lines.addLine(to: CGPoint(x: c.x + k - cell * 0.155, y: c.y + k - cell * 0.155))
                    // Small rosette at the centre of each tile.
                    let rc = CGPoint(x: c.x + k, y: c.y + k)
                    lines.addPath(RubElHizb().path(in: CGRect(x: rc.x - cell * 0.16, y: rc.y - cell * 0.16, width: cell * 0.32, height: cell * 0.32)))
                }
            }
            ctx.stroke(lines, with: .color(color.opacity(opacity)), lineWidth: lineWidth)
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

/// A gold border band of lozenges and dots, like the margins of an illuminated page.
public struct OrnamentBand: View {
    public var color: Color = MihrabPalette.gold
    public var height: CGFloat = 10

    public init(color: Color = MihrabPalette.gold, height: CGFloat = 10) { self.color = color; self.height = height }

    public var body: some View {
        Canvas { ctx, size in
            let step = height * 1.6
            let mid = size.height / 2
            var line = Path()
            line.move(to: CGPoint(x: 0, y: mid - height * 0.5)); line.addLine(to: CGPoint(x: size.width, y: mid - height * 0.5))
            line.move(to: CGPoint(x: 0, y: mid + height * 0.5)); line.addLine(to: CGPoint(x: size.width, y: mid + height * 0.5))
            ctx.stroke(line, with: .color(color.opacity(0.7)), lineWidth: 0.6)
            var x = step / 2
            var shapes = Path()
            var dots = Path()
            while x < size.width {
                var d = Path()
                d.move(to: CGPoint(x: x, y: mid - height * 0.36))
                d.addLine(to: CGPoint(x: x + height * 0.36, y: mid))
                d.addLine(to: CGPoint(x: x, y: mid + height * 0.36))
                d.addLine(to: CGPoint(x: x - height * 0.36, y: mid))
                d.closeSubpath()
                shapes.addPath(d)
                dots.addEllipse(in: CGRect(x: x + step / 2 - 1, y: mid - 1, width: 2, height: 2))
                x += step
            }
            ctx.fill(shapes, with: .color(color.opacity(0.85)))
            ctx.fill(dots, with: .color(color.opacity(0.6)))
        }
        .frame(height: height + 2)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

/// The verse-end marker: an eight-petalled rosette framing the ayah number.
public struct AyahRosette: View {
    public let number: Int
    public var size: CGFloat = 30
    public var tint: Color = MihrabPalette.goldDeep
    public var arabicDigits = true

    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1

    public init(number: Int, size: CGFloat = 30, tint: Color = MihrabPalette.goldDeep, arabicDigits: Bool = true) {
        self.number = number; self.size = size; self.tint = tint; self.arabicDigits = arabicDigits
    }

    private var label: String {
        let s = String(number)
        guard arabicDigits else { return s }
        let digits: [Character] = ["٠", "١", "٢", "٣", "٤", "٥", "٦", "٧", "٨", "٩"]
        return String(s.compactMap { $0.wholeNumberValue.map { digits[$0] } })
    }

    public var body: some View {
        let size = self.size * min(max(scale, 1), 1.8)
        return ZStack {
            StarPolygon(points: 8, innerRatio: 0.78).fill(tint.opacity(0.12))
            StarPolygon(points: 8, innerRatio: 0.78).stroke(tint, lineWidth: max(0.8, size * 0.035))
            Circle().stroke(tint.opacity(0.8), lineWidth: max(0.6, size * 0.025)).padding(size * 0.17)
            Text(label)
                .font(.system(size: size * (number > 99 ? 0.3 : 0.36), weight: .semibold, design: .serif))
                .foregroundStyle(tint)
                .minimumScaleFactor(0.5)
                .padding(size * 0.2)
        }
        .frame(width: size, height: size)
    }
}
