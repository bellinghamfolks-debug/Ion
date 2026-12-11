import SwiftUI

/// Bead materials, each lit like a real stone or wood: a coloured body with a darker rim,
/// a specular highlight, a bounce of light from below and (for amber) light through the bead.
enum BeadMaterial: String, CaseIterable, Identifiable {
    case amber, onyx, turquoise, pearl, olive, lapis
    var id: String { rawValue }

    var titleKey: LocalizedStringKey { LocalizedStringKey("misbaha.material.\(rawValue)") }

    var light: Color {
        switch self {
        case .amber: return Color(rgb: 0xFFD98A)
        case .onyx: return Color(rgb: 0x5A5D68)
        case .turquoise: return Color(rgb: 0x8FE6DA)
        case .pearl: return Color(rgb: 0xFFFFFF)
        case .olive: return Color(rgb: 0xD2AE84)
        case .lapis: return Color(rgb: 0x6E8CE8)
        }
    }
    var body: Color {
        switch self {
        case .amber: return Color(rgb: 0xD4861E)
        case .onyx: return Color(rgb: 0x1B1C22)
        case .turquoise: return Color(rgb: 0x23968F)
        case .pearl: return Color(rgb: 0xE6DFD0)
        case .olive: return Color(rgb: 0x8C6339)
        case .lapis: return Color(rgb: 0x203C8C)
        }
    }
    var rim: Color {
        switch self {
        case .amber: return Color(rgb: 0x6E3606)
        case .onyx: return Color(rgb: 0x050507)
        case .turquoise: return Color(rgb: 0x0C4644)
        case .pearl: return Color(rgb: 0xA89C84)
        case .olive: return Color(rgb: 0x4A311A)
        case .lapis: return Color(rgb: 0x0A1636)
        }
    }
    var specular: Double {
        switch self {
        case .onyx, .lapis: return 0.85
        case .pearl: return 0.7
        case .amber, .turquoise: return 0.75
        case .olive: return 0.35
        }
    }
    /// Light passing through the bead (amber glows from within).
    var translucency: Double {
        switch self {
        case .amber: return 0.55
        case .turquoise: return 0.2
        case .pearl: return 0.15
        default: return 0
        }
    }
}

/// The misbaha: beads on a hanging silk string, the imam bead and tassel after every round.
/// `offset` is the count; animating it slides the beads along the string.
struct MisbahaString: View, Animatable {
    var offset: Double
    var material: BeadMaterial
    var round: Int = 33

    var animatableData: Double {
        get { offset }
        set { offset = newValue }
    }

    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height
            let bead = min(w / 9.5, h * 0.34)
            let top = h * 0.18, sag = h * 0.5
            func y(_ x: CGFloat) -> CGFloat {
                let u = (x / w) * 2 - 1
                return top + sag * (1 - u * u)
            }
            // Silk thread.
            var thread = Path()
            thread.move(to: CGPoint(x: -20, y: y(-20)))
            for i in 1...60 { let x = -20 + (w + 40) * CGFloat(i) / 60; thread.addLine(to: CGPoint(x: x, y: y(x))) }
            ctx.stroke(thread, with: .color(MihrabPalette.goldDeep.opacity(0.9)), lineWidth: 1.6)
            ctx.stroke(thread, with: .color(MihrabPalette.goldLight.opacity(0.35)), lineWidth: 0.6)

            // Beads: spacing follows the curve so they touch along the slope.
            let spacing = bead * 1.02
            let first = Int(floor(offset)) - 7, last = Int(ceil(offset)) + 7
            for i in first...last {
                let x = w / 2 - CGFloat(Double(i) - offset) * spacing
                guard x > -bead, x < w + bead else { continue }
                let slope = abs(x / w * 2 - 1)
                let squeeze = 1 - slope * 0.12
                let c = CGPoint(x: x, y: y(x))
                let isImam = ((i % round) + round) % round == 0
                if isImam {
                    drawTassel(&ctx, at: c, bead: bead, swing: offset - Double(i))
                    drawBead(&ctx, center: c, size: CGSize(width: bead * 1.05, height: bead * 1.35), elongated: true)
                } else {
                    drawBead(&ctx, center: c, size: CGSize(width: bead * squeeze, height: bead * squeeze), elongated: false)
                }
            }
        }
        .accessibilityHidden(true)
    }

    private func drawBead(_ ctx: inout GraphicsContext, center c: CGPoint, size s: CGSize, elongated: Bool) {
        let rect = CGRect(x: c.x - s.width / 2, y: c.y - s.height / 2, width: s.width, height: s.height)
        let shape = elongated ? Path(roundedRect: rect, cornerRadius: s.width * 0.45) : Path(ellipseIn: rect)
        // Contact shadow
        ctx.fill(Path(ellipseIn: rect.offsetBy(dx: 0, dy: s.height * 0.42).insetBy(dx: s.width * 0.12, dy: s.height * 0.36)),
                 with: .color(.black.opacity(0.35)))
        // Body, lit from the upper left.
        let lightPoint = CGPoint(x: rect.minX + rect.width * 0.34, y: rect.minY + rect.height * 0.3)
        ctx.fill(shape, with: .radialGradient(Gradient(stops: [
            .init(color: material.light, location: 0),
            .init(color: material.body, location: 0.55),
            .init(color: material.rim, location: 1),
        ]), center: lightPoint, startRadius: 0, endRadius: max(s.width, s.height) * 0.78))
        // Light through the bead, gathering on the far side.
        if material.translucency > 0 {
            let far = CGPoint(x: rect.minX + rect.width * 0.66, y: rect.minY + rect.height * 0.72)
            ctx.fill(shape, with: .radialGradient(Gradient(colors: [material.light.opacity(material.translucency), .clear]),
                                                  center: far, startRadius: 0, endRadius: s.width * 0.42))
        }
        // Bounce light from below
        ctx.fill(Path(ellipseIn: CGRect(x: rect.minX + s.width * 0.28, y: rect.maxY - s.height * 0.2, width: s.width * 0.44, height: s.height * 0.1)),
                 with: .color(.white.opacity(0.08)))
        // Specular highlight and its soft halo
        let hl = CGRect(x: rect.minX + s.width * 0.22, y: rect.minY + s.height * 0.14, width: s.width * 0.26, height: s.height * 0.18)
        ctx.fill(Path(ellipseIn: hl.insetBy(dx: -s.width * 0.08, dy: -s.height * 0.06)), with: .color(.white.opacity(material.specular * 0.18)))
        ctx.fill(Path(ellipseIn: hl), with: .color(.white.opacity(material.specular)))
        // Drill hole hint where the thread enters
        ctx.fill(Path(ellipseIn: CGRect(x: rect.minX - 1, y: c.y - 1.2, width: 2.4, height: 2.4)), with: .color(material.rim.opacity(0.9)))
    }

    private func drawTassel(_ ctx: inout GraphicsContext, at c: CGPoint, bead: CGFloat, swing: Double) {
        let sway = CGFloat(sin(swing * 1.3)) * bead * 0.25
        let length = bead * 2.4
        // Gold cap
        let cap = CGRect(x: c.x - bead * 0.28, y: c.y + bead * 0.62, width: bead * 0.56, height: bead * 0.34)
        // Threads
        var threads = Path()
        for k in -6...6 {
            let startX = c.x + CGFloat(k) * bead * 0.03
            threads.move(to: CGPoint(x: startX, y: cap.maxY))
            threads.addQuadCurve(to: CGPoint(x: startX + CGFloat(k) * bead * 0.05 + sway, y: cap.maxY + length),
                                 control: CGPoint(x: startX + sway * 0.4, y: cap.maxY + length * 0.5))
        }
        ctx.stroke(threads, with: .linearGradient(Gradient(colors: [MihrabPalette.goldLight, MihrabPalette.gold, MihrabPalette.goldDeep.opacity(0.6)]),
                                                  startPoint: CGPoint(x: c.x, y: cap.maxY), endPoint: CGPoint(x: c.x, y: cap.maxY + length)),
                   lineWidth: 1.1)
        ctx.fill(Path(roundedRect: cap, cornerRadius: bead * 0.12), with: .linearGradient(
            Gradient(colors: [MihrabPalette.goldLight, MihrabPalette.gold, MihrabPalette.goldDeep]),
            startPoint: CGPoint(x: cap.minX, y: cap.minY), endPoint: CGPoint(x: cap.maxX, y: cap.maxY)))
        ctx.fill(StarPolygon(points: 8, innerRatio: 0.6).path(in: CGRect(x: c.x - bead * 0.13, y: cap.midY - bead * 0.13, width: bead * 0.26, height: bead * 0.26)),
                 with: .color(MihrabPalette.goldDeep))
    }
}

/// The counter ring: one bead of light per count of the round (up to 100), lit in gold as you go.
struct CounterRing: View, Animatable {
    var lit: Double
    var total: Int

    var animatableData: Double {
        get { lit }
        set { lit = newValue }
    }

    var body: some View {
        Canvas { ctx, size in
            let n = max(1, min(total, 100))
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let r = min(size.width, size.height) / 2 - 10
            let dot = max(3, min(9, 2 * .pi * r / CGFloat(n) * 0.42))
            // Engraved ring
            ctx.stroke(Path(ellipseIn: CGRect(x: c.x - r - dot, y: c.y - r - dot, width: (r + dot) * 2, height: (r + dot) * 2)),
                       with: .color(MihrabPalette.gold.opacity(0.35)), lineWidth: 0.8)
            ctx.stroke(Path(ellipseIn: CGRect(x: c.x - r + dot, y: c.y - r + dot, width: (r - dot) * 2, height: (r - dot) * 2)),
                       with: .color(MihrabPalette.gold.opacity(0.2)), lineWidth: 0.6)
            let litCount = lit
            for i in 0..<n {
                let a = Double(i) / Double(n) * 2 * .pi - .pi / 2
                let p = CGPoint(x: c.x + r * CGFloat(cos(a)), y: c.y + r * CGFloat(sin(a)))
                let amount = min(1, max(0, litCount - Double(i)))
                let rect = CGRect(x: p.x - dot / 2, y: p.y - dot / 2, width: dot, height: dot)
                ctx.fill(Path(ellipseIn: rect), with: .color(MihrabPalette.gold.opacity(0.16)))
                if amount > 0 {
                    let glow = rect.insetBy(dx: -dot * 0.9, dy: -dot * 0.9)
                    ctx.fill(Path(ellipseIn: glow), with: .radialGradient(Gradient(colors: [MihrabPalette.goldLight.opacity(0.45 * amount), .clear]),
                                                                          center: p, startRadius: 0, endRadius: dot * 1.4))
                    ctx.fill(Path(ellipseIn: rect), with: .radialGradient(Gradient(colors: [.white, MihrabPalette.goldLight, MihrabPalette.gold]),
                                                                          center: CGPoint(x: p.x - dot * 0.15, y: p.y - dot * 0.15),
                                                                          startRadius: 0, endRadius: dot * 0.7))
                }
            }
            // Khatam at the top marks the start of the round.
            let star = StarPolygon(points: 8, innerRatio: 0.7).path(in: CGRect(x: c.x - dot * 1.7, y: c.y - r - dot * 1.7, width: dot * 3.4, height: dot * 3.4))
            ctx.fill(star, with: .color(MihrabPalette.goldLight))
        }
        .accessibilityHidden(true)
    }
}

/// A brief burst of small gold stars when a round or goal completes.
struct CompletionBurst: View {
    let trigger: Int
    @State private var start: Date?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(paused: start == nil)) { tl in
            Canvas { ctx, size in
                guard let start else { return }
                let t = tl.date.timeIntervalSince(start)
                guard t < 1.1 else { return }
                let c = CGPoint(x: size.width / 2, y: size.height / 2)
                var rng = SeededRandom(seed: UInt64(trigger) &+ 77)
                for _ in 0..<28 {
                    let a = Double(rng.next()) * 2 * .pi
                    let speed = 90 + Double(rng.next()) * 110
                    let d = speed * t * (1 - t * 0.35)
                    let p = CGPoint(x: c.x + CGFloat(cos(a) * d), y: c.y + CGFloat(sin(a) * d))
                    let s = CGFloat(4 + rng.next() * 6) * CGFloat(1 - t / 1.1)
                    ctx.fill(StarPolygon(points: 4, innerRatio: 0.4).path(in: CGRect(x: p.x - s, y: p.y - s, width: s * 2, height: s * 2)),
                             with: .color(MihrabPalette.goldLight.opacity(1 - t / 1.1)))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: trigger) { _, _ in
            guard !reduceMotion else { return }
            start = Date()
            Task { try? await Task.sleep(for: .seconds(1.2)); start = nil }
        }
    }
}
