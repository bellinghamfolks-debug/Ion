import SwiftUI

/// The prayer sky drawn with Canvas: gradient, atmospheric glow, stars, the sun or the moon in
/// its real phase, and a mosque skyline whose minarets cast shadows that lengthen through the
/// afternoon. Used as is by widgets, the watch and when Reduce Motion is on; the app adds a
/// Metal layer on top for moving clouds and twinkling stars.
public struct SkyCanvas: View {
    public let sky: SkyState
    public var showsSkyline = true
    public var showsBodies = true
    /// 0...1 star twinkle phase (the app animates it; widgets pass 0).
    public var twinkle: Double = 0

    public init(sky: SkyState, showsSkyline: Bool = true, showsBodies: Bool = true, twinkle: Double = 0) {
        self.sky = sky; self.showsSkyline = showsSkyline; self.showsBodies = showsBodies; self.twinkle = twinkle
    }

    @Environment(\.layoutDirection) private var layoutDirection

    public var body: some View {
        // The moon stands on the side away from where the words begin.
        let moonX: CGFloat = layoutDirection == .rightToLeft ? 0.2 : 0.8
        Canvas { ctx, size in
            SkyPainter.paint(&ctx, size: size, sky: sky, skyline: showsSkyline, bodies: showsBodies, twinkle: twinkle, moonX: moonX)
        }
        .accessibilityHidden(true)
    }
}

public enum SkyPainter {
    /// Where the sun is drawn, in points, for a given canvas size.
    public static func sunPoint(_ sky: SkyState, size: CGSize, horizonY: CGFloat) -> CGPoint {
        let x = size.width * (0.1 + 0.8 * sky.sunX)
        let y = horizonY - CGFloat(sky.sunAltitude) * horizonY * 0.78
        return CGPoint(x: x, y: y)
    }

    public static func paint(_ ctx: inout GraphicsContext, size: CGSize, sky: SkyState, skyline: Bool, bodies: Bool, twinkle: Double, moonX: CGFloat = 0.78) {
        let rect = CGRect(origin: .zero, size: size)
        let horizonY = size.height * (skyline ? 0.8 : 0.95)

        // 1. Sky gradient, with the horizon colour rising higher when the sun is low.
        let lowSun = max(0, 1 - abs(sky.sunAltitude) * 2.2)
        ctx.fill(Path(rect), with: .linearGradient(
            Gradient(stops: [
                .init(color: sky.zenith.color, location: 0),
                .init(color: sky.zenith.mix(sky.horizon, 0.35).color, location: 0.45 - 0.15 * lowSun),
                .init(color: sky.horizon.color, location: Double(horizonY / size.height)),
                .init(color: sky.horizon.scaled(0.8).color, location: 1),
            ]),
            startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))

        // 2. Stars: a fixed field (same on every launch) that fades with the dawn.
        if sky.stars > 0.01 {
            var rng = SeededRandom(seed: 0x5EED)
            let count = Int(min(160, size.width * size.height / 1400))
            for i in 0..<count {
                let x = rng.next() * size.width
                let y = rng.next() * horizonY * 0.92
                let fadeNearHorizon = 1 - Double(y / horizonY) * 0.7
                let base = rng.next()
                let tw = 0.65 + 0.35 * sin(twinkle * 2 * .pi + Double(i) * 1.7)
                let alpha = sky.stars * fadeNearHorizon * (0.35 + 0.65 * base) * tw
                let r = 0.4 + base * (base > 0.93 ? 1.3 : 0.7)
                ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                         with: .color(.white.opacity(alpha)))
                if base > 0.97 { // a few bright stars get a soft cross glint
                    var glint = Path()
                    glint.move(to: CGPoint(x: x - r * 3, y: y)); glint.addLine(to: CGPoint(x: x + r * 3, y: y))
                    glint.move(to: CGPoint(x: x, y: y - r * 3)); glint.addLine(to: CGPoint(x: x, y: y + r * 3))
                    ctx.stroke(glint, with: .color(.white.opacity(alpha * 0.5)), lineWidth: 0.5)
                }
            }
        }

        // 3. Sun halo and disk, or the moon in its phase.
        if bodies {
            let sun = sunPoint(sky, size: size, horizonY: horizonY)
            if sky.sunAltitude > -0.15 {
                let haloR = size.width * (0.35 + 0.25 * lowSun)
                ctx.fill(Path(ellipseIn: CGRect(x: sun.x - haloR, y: sun.y - haloR, width: haloR * 2, height: haloR * 2)),
                         with: .radialGradient(Gradient(colors: [sky.glow.color.opacity(0.55), sky.glow.color.opacity(0.12), .clear]),
                                               center: sun, startRadius: 0, endRadius: haloR))
                if sky.sunAltitude > -0.05 {
                    let d = max(12, size.width * 0.06)
                    var disk = ctx
                    disk.clip(to: Path(CGRect(x: 0, y: 0, width: size.width, height: horizonY)))
                    disk.fill(Path(ellipseIn: CGRect(x: sun.x - d / 2, y: sun.y - d / 2, width: d, height: d)),
                              with: .radialGradient(Gradient(colors: [.white, sky.glow.color]), center: sun, startRadius: 0, endRadius: d / 2))
                }
            } else if sky.moonVisible {
                let m = CGPoint(x: size.width * moonX, y: horizonY * 0.28)
                let d = max(14, size.width * 0.07)
                let glowR = d * 3.2
                ctx.fill(Path(ellipseIn: CGRect(x: m.x - glowR, y: m.y - glowR, width: glowR * 2, height: glowR * 2)),
                         with: .radialGradient(Gradient(colors: [Color.white.opacity(0.16 * sky.moonIllumination + 0.04), .clear]),
                                               center: m, startRadius: 0, endRadius: glowR))
                let disk = CGRect(x: m.x - d / 2, y: m.y - d / 2, width: d, height: d)
                ctx.fill(Path(ellipseIn: disk), with: .color(Color.white.opacity(0.08)))
                // Lit part: the disk minus a shifted disk (waxing moon lit on the right, as seen in the evening).
                let shift = d * CGFloat(sky.moonIllumination) * 2
                let lit = Path(ellipseIn: disk).subtracting(Path(ellipseIn: disk.offsetBy(dx: -shift, dy: 0)))
                let shape = sky.moonIllumination > 0.97 ? Path(ellipseIn: disk) : lit
                ctx.fill(shape, with: .color(Color(rgb: 0xF5F0DC)))
            }
        }

        // 4. Skyline silhouette, its shadows on the ground, and a thin glow along the horizon.
        if skyline {
            let band = CGRect(x: 0, y: horizonY - size.height * 0.34, width: size.width, height: size.height * 0.34)
            ctx.fill(Path(CGRect(x: 0, y: horizonY - 1, width: size.width, height: 2)),
                     with: .color(sky.glow.color.opacity(0.35 * (0.4 + lowSun))))
            let silhouette = sky.silhouette.color
            ctx.fill(MosqueSkyline().path(in: band), with: .color(silhouette))
            ctx.fill(Path(CGRect(x: 0, y: horizonY, width: size.width, height: size.height - horizonY)),
                     with: .linearGradient(Gradient(colors: [silhouette, sky.silhouette.scaled(0.6).color]),
                                           startPoint: CGPoint(x: 0, y: horizonY), endPoint: CGPoint(x: 0, y: size.height)))
            // Shadows: long when the sun is low, pointing away from it.
            if sky.sunAltitude > 0.02 {
                let away: CGFloat = sky.sunX < 0.5 ? 1 : -1
                let length = min(4, 0.45 / max(0.1, CGFloat(sky.sunAltitude)))
                for m in MosqueSkyline.minarets {
                    let baseX = band.minX + band.width * m.x
                    let h = band.height * m.height
                    var shadow = Path()
                    shadow.move(to: CGPoint(x: baseX - 2, y: horizonY))
                    shadow.addLine(to: CGPoint(x: baseX + 2, y: horizonY))
                    shadow.addLine(to: CGPoint(x: baseX + away * h * length * 0.55 + 2, y: min(size.height, horizonY + h * 0.18)))
                    shadow.addLine(to: CGPoint(x: baseX + away * h * length * 0.55 - 2, y: min(size.height, horizonY + h * 0.18)))
                    shadow.closeSubpath()
                    ctx.fill(shadow, with: .color(.black.opacity(0.18 * min(1, Double(length) / 2))))
                }
            }
        }
    }
}

/// A tiny deterministic generator so the star field is identical on every render.
public struct SeededRandom {
    private var state: UInt64
    public init(seed: UInt64) { state = seed &* 0x9E3779B97F4A7C15 | 1 }
    public mutating func next() -> CGFloat {
        state ^= state << 13; state ^= state >> 7; state ^= state << 17
        return CGFloat(Double(state % 1_000_000) / 1_000_000)
    }
}
