import SwiftUI
import PrayerKit

/// The Qibla compass: a gold bezel with a fixed lubber mark, an enamel dial engraved with
/// degrees and cardinal letters that turns with the phone, the Kaaba on the rim at the Qibla
/// bearing with a gold needle pointing to it, and a glass dome whose reflection shifts as
/// the phone turns. Aligned within the tolerance, the bezel lights and the needle glows.
struct QiblaCompass: View {
    /// Continuous (unwrapped) heading in degrees, so turning past north never spins the dial back.
    let heading: Double
    let target: Double
    let aligned: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        GeometryReader { geo in
            let d = min(geo.size.width, geo.size.height)
            ZStack {
                // Cast shadow and the gold bezel.
                Circle().fill(.black.opacity(0.35)).blur(radius: 18).offset(y: 12).padding(10)
                Circle().fill(MihrabPalette.goldLeafAngular)
                Circle().strokeBorder(MihrabPalette.goldDeep.opacity(0.8), lineWidth: 1).padding(d * 0.045)
                BezelTicks().stroke(MihrabPalette.goldDeep.opacity(0.75), lineWidth: 1).padding(d * 0.012)

                // The turning dial.
                dial(d: d)
                    .padding(d * 0.06)
                    .rotationEffect(.degrees(-heading))
                    .animation(reduceMotion ? nil : .interpolatingSpring(stiffness: 70, damping: 14), value: heading)

                // Glass dome: a soft reflection that slides as the phone turns.
                Circle()
                    .fill(LinearGradient(colors: [.white.opacity(0.22), .white.opacity(0.02), .clear],
                                         startPoint: .topLeading, endPoint: .center))
                    .padding(d * 0.06)
                    .offset(x: CGFloat(sin(heading * .pi / 180)) * 4, y: CGFloat(cos(heading * .pi / 180)) * 2)
                    .blendMode(.screen)
                    .allowsHitTesting(false)
                Ellipse()
                    .fill(.white.opacity(0.16))
                    .frame(width: d * 0.38, height: d * 0.12)
                    .rotationEffect(.degrees(-28))
                    .offset(x: -d * 0.16, y: -d * 0.28)
                    .blur(radius: 2)

                // Alignment light on the bezel.
                Circle()
                    .strokeBorder(MihrabPalette.goldLight, lineWidth: aligned ? 6 : 0)
                    .shadow(color: MihrabPalette.goldLight.opacity(aligned ? 0.9 : 0), radius: aligned ? 18 : 0)
                    .padding(d * 0.035)
                    .opacity(aligned ? 1 : 0)
                    .animation(.easeInOut(duration: 0.35), value: aligned)

                // Fixed lubber mark: the direction the phone points.
                LubberMark()
                    .fill(aligned ? AnyShapeStyle(MihrabPalette.goldLight) : AnyShapeStyle(MihrabPalette.iznikRed))
                    .frame(width: d * 0.07, height: d * 0.09)
                    .shadow(color: .black.opacity(0.4), radius: 2, y: 1)
                    .offset(y: -d * 0.5 + d * 0.02)
            }
            .frame(width: d, height: d)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }

    private func dial(d: CGFloat) -> some View {
        let face = d * 0.88
        return ZStack {
            // Enamel face with a girih under the glaze.
            Circle().fill(RadialGradient(colors: [Color(rgb: 0x23408F), MihrabPalette.lapisDeep, MihrabPalette.night],
                                         center: .center, startRadius: 0, endRadius: face / 2))
            GeometricPattern(cell: face / 7, lineWidth: 0.6, color: MihrabPalette.goldLight, opacity: contrast == .increased ? 0.08 : 0.14)
                .clipShape(Circle())
            DialTicks()
                .stroke(MihrabPalette.goldLight.opacity(0.85), lineWidth: 1)
                .padding(face * 0.02)
            DialTicks(major: true)
                .stroke(MihrabPalette.goldLight, lineWidth: 1.8)
                .padding(face * 0.02)
            // Degree numbers every 30°.
            ForEach(0..<12, id: \.self) { i in
                if i % 3 != 0 {
                    Text(verbatim: "\(i * 30)")
                        .font(.system(size: face * 0.038, weight: .medium, design: .serif))
                        .foregroundStyle(MihrabPalette.goldLight.opacity(0.8))
                        .offset(y: -face * 0.37)
                        .rotationEffect(.degrees(Double(i) * 30))
                }
            }
            // Cardinal points.
            ForEach(Array(["N", "E", "S", "W"].enumerated()), id: \.offset) { idx, letter in
                Text(LocalizedStringKey("compass.\(letter)"))
                    .font(.system(size: face * 0.075, weight: .bold, design: .serif))
                    .foregroundStyle(idx == 0 ? MihrabPalette.iznikRed.blended(with: .white, by: 0.25) : MihrabPalette.ivory)
                    .offset(y: -face * 0.355)
                    .rotationEffect(.degrees(Double(idx) * 90))
            }
            // The Qibla arc on the rim and the Kaaba at the bearing.
            Circle()
                .trim(from: 0, to: 6.0 / 360.0)
                .stroke(MihrabPalette.goldLight, style: StrokeStyle(lineWidth: face * 0.035, lineCap: .round))
                .rotationEffect(.degrees(target - 90 - 3))
                .padding(face * 0.035)
            GlyphView(.kaaba, size: face * 0.1, weight: 1.3)
                .foregroundStyle(MihrabPalette.goldLight)
                .rotationEffect(.degrees(-target)) // keep the Kaaba upright relative to the dial
                .offset(y: -face * 0.27)
                .rotationEffect(.degrees(target))
            // Gold needle to the Qibla.
            QiblaNeedle()
                .fill(LinearGradient(colors: [MihrabPalette.goldLight, MihrabPalette.gold, MihrabPalette.goldDeep],
                                     startPoint: .top, endPoint: .bottom))
                .overlay(QiblaNeedle().stroke(MihrabPalette.goldDeep, lineWidth: 0.6))
                .frame(width: face * 0.09, height: face * 0.46)
                .offset(y: -face * 0.08)
                .shadow(color: MihrabPalette.goldLight.opacity(aligned ? 0.9 : 0.2), radius: aligned ? 10 : 3)
                .rotationEffect(.degrees(target))
            // Hub rosette
            ZStack {
                StarPolygon(points: 8, innerRatio: 0.72).fill(MihrabPalette.goldLeaf)
                Circle().fill(MihrabPalette.lapisDeep).padding(face * 0.022)
                Circle().fill(MihrabPalette.goldLight).padding(face * 0.036)
            }
            .frame(width: face * 0.12, height: face * 0.12)
        }
        .frame(width: face, height: face)
    }
}

private struct DialTicks: Shape {
    var major = false
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let r = min(rect.width, rect.height) / 2
        for i in stride(from: 0, to: 360, by: 2) {
            let isMajor = i % 10 == 0
            guard isMajor == major else { continue }
            let len = major ? r * (i % 30 == 0 ? 0.09 : 0.06) : r * 0.035
            let a = Double(i) * .pi / 180 - .pi / 2
            p.move(to: CGPoint(x: c.x + r * CGFloat(cos(a)), y: c.y + r * CGFloat(sin(a))))
            p.addLine(to: CGPoint(x: c.x + (r - len) * CGFloat(cos(a)), y: c.y + (r - len) * CGFloat(sin(a))))
        }
        return p
    }
}

private struct BezelTicks: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let r = min(rect.width, rect.height) / 2
        for i in 0..<72 {
            let a = Double(i) * 5 * .pi / 180
            let len = r * (i % 2 == 0 ? 0.03 : 0.018)
            p.move(to: CGPoint(x: c.x + r * CGFloat(cos(a)), y: c.y + r * CGFloat(sin(a))))
            p.addLine(to: CGPoint(x: c.x + (r - len) * CGFloat(cos(a)), y: c.y + (r - len) * CGFloat(sin(a))))
        }
        return p
    }
}

/// A slender spear needle with a diamond tip and a counterweight tail.
private struct QiblaNeedle: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height, x = rect.midX
        var p = Path()
        p.move(to: CGPoint(x: x, y: rect.minY))
        p.addLine(to: CGPoint(x: x + w * 0.5, y: rect.minY + h * 0.18))
        p.addLine(to: CGPoint(x: x + w * 0.16, y: rect.minY + h * 0.24))
        p.addLine(to: CGPoint(x: x + w * 0.22, y: rect.minY + h * 0.86))
        p.addQuadCurve(to: CGPoint(x: x - w * 0.22, y: rect.minY + h * 0.86), control: CGPoint(x: x, y: rect.maxY))
        p.addLine(to: CGPoint(x: x - w * 0.16, y: rect.minY + h * 0.24))
        p.addLine(to: CGPoint(x: x - w * 0.5, y: rect.minY + h * 0.18))
        p.closeSubpath()
        return p
    }
}

private struct LubberMark: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.midX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.2))
        p.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.minY + rect.height * 0.2), control: CGPoint(x: rect.midX, y: rect.minY - rect.height * 0.15))
        p.closeSubpath()
        return p
    }
}

extension Color {
    /// Mixes toward another colour (used for a lighter Iznik red on the dark dial).
    func blended(with other: Color, by amount: Double) -> Color {
        let a = UIColor(self), b = UIColor(other)
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        a.getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        b.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        let t = CGFloat(amount)
        return Color(.sRGB, red: Double(r1 + (r2 - r1) * t), green: Double(g1 + (g2 - g1) * t), blue: Double(b1 + (b2 - b1) * t), opacity: Double(a1))
    }
}
