import SwiftUI

/// The opening moment, about 1.6 seconds: on a night sky the mihrab arch is drawn in gold, the
/// eight-pointed star turns into place, light sweeps across the gold, and the arch opens onto
/// the app. With Reduce Motion it is a short cross-fade. Tapping skips it.
struct LaunchSequence: View {
    var onFinish: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drawArch: CGFloat = 0
    @State private var starTurn: Double = -45
    @State private var starScale: CGFloat = 0.4
    @State private var crescent = false
    @State private var sheen: Double = 0
    @State private var opening = false
    @State private var finished = false

    var body: some View {
        ZStack {
            SkyCanvas(sky: SkyModel.representative(.isha), showsSkyline: false)
                .overlay(GeometricPattern(cell: 52, lineWidth: 0.6, color: MihrabPalette.gold, opacity: 0.08))
                .ignoresSafeArea()

            ZStack {
                MihrabArch(crown: 0.62)
                    .trim(from: 0, to: drawArch)
                    .stroke(MihrabPalette.goldLeaf, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
                    .frame(width: 170, height: 230)
                MihrabArch(crown: 0.62)
                    .trim(from: 0, to: drawArch)
                    .stroke(MihrabPalette.gold.opacity(0.6), lineWidth: 1.2)
                    .frame(width: 140, height: 205)
                    .offset(y: 12)
                ZStack {
                    StarPolygon(points: 8, innerRatio: 0.765).fill(MihrabPalette.goldLeaf)
                    StarPolygon(points: 8, innerRatio: 0.765).fill(MihrabPalette.night).padding(12)
                    StarPolygon(points: 8, innerRatio: 0.765).fill(MihrabPalette.goldLeaf).padding(22)
                }
                .frame(width: 74, height: 74)
                .rotationEffect(.degrees(starTurn))
                .scaleEffect(starScale)
                .opacity(drawArch > 0.3 ? 1 : 0)
                .offset(y: 30)
                Crescent()
                    .fill(MihrabPalette.goldLeaf)
                    .frame(width: 22, height: 22)
                    .offset(y: -142)
                    .opacity(crescent ? 1 : 0)
                    .scaleEffect(crescent ? 1 : 0.6)
            }
            .colorEffect(ShaderLibrary.goldSheen(.float2(CGSize(width: 220, height: 320)), .float(sheen)))
            .frame(width: 220, height: 320)
            .scaleEffect(opening ? 5 : 1)
            .opacity(opening ? 0 : 1)

            Text("app.name")
                .font(FontRegistry.calligraphy(size: 30))
                .foregroundStyle(MihrabPalette.goldLight)
                .offset(y: 190)
                .opacity(crescent && !opening ? 1 : 0)
        }
        .opacity(finished ? 0 : 1)
        .contentShape(Rectangle())
        .onTapGesture { finish() }
        .accessibilityElement()
        .accessibilityLabel(Text("app.name"))
        .task { await run() }
    }

    private func run() async {
        if reduceMotion {
            drawArch = 1; starTurn = 0; starScale = 1; crescent = true
            try? await Task.sleep(for: .milliseconds(350))
            finish()
            return
        }
        withAnimation(.easeInOut(duration: 0.75)) { drawArch = 1 }
        withAnimation(.spring(response: 0.7, dampingFraction: 0.7).delay(0.25)) { starTurn = 0; starScale = 1 }
        withAnimation(.easeOut(duration: 0.35).delay(0.6)) { crescent = true }
        withAnimation(.easeInOut(duration: 0.7).delay(0.7)) { sheen = 1 }
        try? await Task.sleep(for: .milliseconds(1250))
        finish()
    }

    private func finish() {
        guard !finished else { return }
        if reduceMotion {
            withAnimation(.easeOut(duration: 0.25)) { finished = true }
        } else {
            withAnimation(.easeIn(duration: 0.45)) { opening = true }
            withAnimation(.easeOut(duration: 0.4).delay(0.2)) { finished = true }
        }
        Task {
            try? await Task.sleep(for: .milliseconds(reduceMotion ? 260 : 620))
            onFinish()
        }
    }
}
