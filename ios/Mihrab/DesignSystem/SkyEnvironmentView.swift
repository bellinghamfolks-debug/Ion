import SwiftUI
import PrayerKit

/// The animated prayer environment: the Canvas sky for the current moment (from the real prayer
/// times) with the Metal layer on top for drifting clouds, sun shafts and evening motes, and
/// gently twinkling stars at night.
///
/// Frame rate is capped at 30 fps: the sky changes slowly, so more frames would only spend
/// battery. With Reduce Motion the same sky is drawn once, still.
struct SkyEnvironmentView: View {
    let sky: SkyState
    var showsSkyline = true
    var animated = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var start = Date()

    var body: some View {
        let still = reduceMotion || !animated || scenePhase != .active
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: still)) { timeline in
            let t = still ? 0 : timeline.date.timeIntervalSince(start)
            GeometryReader { geo in
                let size = geo.size
                let horizon = showsSkyline ? 0.8 : 0.95
                let sunPoint = SkyPainter.sunPoint(sky, size: size, horizonY: size.height * horizon)
                let sunLow = sky.sunAltitude > -0.1 ? max(0, 1 - abs(sky.sunAltitude) * 2.2) : 0
                let dust: Double = (sky.period == .asr || sky.period == .maghrib) ? 0.9 : (sunLow > 0.4 ? 0.4 : 0)
                SkyCanvas(sky: sky, showsSkyline: showsSkyline, twinkle: t / 6)
                    .colorEffect(ShaderLibrary.mihrabSky(
                        .float2(size),
                        .float(t),
                        .color(sky.glow.color),
                        .float2(CGPoint(x: sunPoint.x / max(size.width, 1), y: sunPoint.y / max(size.height, 1))),
                        .float(sunLow),
                        .float(sky.clouds),
                        .float(still ? 0 : dust),
                        .float(horizon)
                    ))
            }
        }
        .accessibilityHidden(true)
    }
}

extension AppModel {
    /// The sky right now at the user's location, or a representative one without a location.
    var currentSky: SkyState {
        guard let moment else { return SkyModel.representative(nil) }
        return SkyModel.state(at: now, times: moment.today, hijriDay: moment.hijri.day, period: moment.current)
    }
}
