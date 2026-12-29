import Foundation
import SwiftUI
import PrayerKit

/// The sky at a moment of the day, derived from the real prayer times at the user's location.
///
/// Keyframes are pinned to the day's actual times (Fajr, sunrise, Dhuhr, Asr, Maghrib, Isha)
/// and the colours are blended between them, so the sky changes continuously and arrives at
/// sunset exactly when Maghrib does, wherever the user is.
public struct SkyState: Equatable, Sendable {
    public var zenith: RGB
    public var horizon: RGB
    /// Halo colour around the sun (or the moon at night).
    public var glow: RGB
    /// 0 (none) ... 1 (full night sky).
    public var stars: Double
    /// 0 ... 1 amount of high cloud.
    public var clouds: Double
    /// Sun position: x from 0 (sunrise side) to 1 (sunset side), altitude -1 ... 1.
    public var sunX: Double
    public var sunAltitude: Double
    /// Moon illumination 0 (new) ... 1 (full), from the Hijri day.
    public var moonIllumination: Double
    public var moonVisible: Bool
    /// The prayer period this sky belongs to, for labels and accents.
    public var period: Prayer?

    /// Text drawn over this sky: white or ink, whichever needs less of a veil behind it.
    /// White is kept when they are close, as at sunset.
    public var foreground: Color { prefersLightContent ? .white : MihrabPalette.ink }

    public var prefersLightContent: Bool {
        let heights = stride(from: 0.0, through: 1.0, by: 0.1)
        return heights.reduce(0) { $0 + veil(at: $1, light: true).opacity } <= heights.reduce(0) { $0 + veil(at: $1, light: false).opacity } + 0.5
    }

    /// The colour of the sky at a height (0 top, 1 bottom), as `SkyPainter` draws it, with some of
    /// the halo and cloud that may drift over it.
    func colour(at y: Double) -> RGB {
        let lowSun = max(0, 1 - abs(sunAltitude) * 2.2), middle = 0.45 - 0.15 * lowSun, end = 0.8
        let mid = zenith.mix(horizon, 0.35)
        let plain = y < middle ? zenith.mix(mid, y / middle) : mid.mix(horizon, min(1, (y - middle) / (end - middle)))
        return sunAltitude > -0.15 ? plain.mix(glow, 0.12) : plain
    }

    /// What lies between the sky and the words on it: the sky's own colour, deeper under white and
    /// paler under ink, no stronger at each height than 4.5:1 needs (with a little to spare).
    func veil(at y: Double, light: Bool) -> (colour: RGB, opacity: Double) {
        let ground = colour(at: y)
        let tone = light ? ground.scaled(0.22) : ground.mix(RGB(1, 1, 1), 0.9)
        var opacity = 0.0
        while opacity < 0.9, Self.contrast(ground.mix(tone, opacity), light: light) < 4.7 { opacity += 0.02 }
        return (tone, opacity)
    }

    static func contrast(_ ground: RGB, light: Bool) -> Double {
        let words = light ? 1.0 : RGB(0.063, 0.082, 0.122).luminance // MihrabPalette.ink
        let l = ground.luminance
        return (max(l, words) + 0.05) / (min(l, words) + 0.05)
    }

    public var veil: LinearGradient { veil(light: prefersLightContent) }

    public func veil(light: Bool) -> LinearGradient {
        LinearGradient(stops: stride(from: 0.0, through: 1.0, by: 0.1).map { y in
            let v = veil(at: y, light: light)
            return Gradient.Stop(color: v.colour.color.opacity(v.opacity), location: y)
        }, startPoint: .top, endPoint: .bottom)
    }

    /// The skyline silhouette: the horizon colour pressed into shadow.
    public var silhouette: RGB { horizon.mix(zenith, 0.5).scaled(stars > 0.5 ? 0.35 : 0.42) }
}

public enum SkyModel {
    struct Key {
        let time: Date
        let zenith: RGB, horizon: RGB, glow: RGB
        let stars: Double, clouds: Double
    }

    // Palettes for each part of the day.
    static let night = (z: RGB(0.016, 0.027, 0.086), h: RGB(0.07, 0.09, 0.22), g: RGB(0.55, 0.60, 0.80))
    static let predawn = (z: RGB(0.05, 0.07, 0.20), h: RGB(0.33, 0.27, 0.46), g: RGB(0.88, 0.58, 0.58))
    static let dawn = (z: RGB(0.17, 0.26, 0.52), h: RGB(0.98, 0.66, 0.46), g: RGB(1.0, 0.76, 0.52))
    static let sunrise = (z: RGB(0.29, 0.47, 0.75), h: RGB(1.0, 0.81, 0.60), g: RGB(1.0, 0.86, 0.62))
    static let morning = (z: RGB(0.22, 0.51, 0.86), h: RGB(0.71, 0.86, 0.96), g: RGB(1.0, 0.97, 0.86))
    static let noon = (z: RGB(0.13, 0.45, 0.88), h: RGB(0.63, 0.84, 0.98), g: RGB(1.0, 1.0, 0.93))
    static let afternoon = (z: RGB(0.21, 0.46, 0.80), h: RGB(0.93, 0.85, 0.66), g: RGB(1.0, 0.88, 0.62))
    static let golden = (z: RGB(0.29, 0.40, 0.67), h: RGB(1.0, 0.71, 0.40), g: RGB(1.0, 0.74, 0.40))
    static let sunset = (z: RGB(0.23, 0.20, 0.47), h: RGB(0.98, 0.45, 0.29), g: RGB(1.0, 0.54, 0.30))
    static let dusk = (z: RGB(0.09, 0.09, 0.29), h: RGB(0.52, 0.24, 0.45), g: RGB(0.80, 0.42, 0.48))

    /// The sky for `now`, given today's times and tomorrow's Fajr.
    public static func state(at now: Date, times: PrayerTimes, hijriDay: Int = 14, period: Prayer? = nil) -> SkyState {
        let m: TimeInterval = 60
        let keys: [Key] = [
            Key(time: times.fajr.addingTimeInterval(-90 * m), zenith: night.z, horizon: night.h, glow: night.g, stars: 1, clouds: 0.15),
            Key(time: times.fajr, zenith: predawn.z, horizon: predawn.h, glow: predawn.g, stars: 0.85, clouds: 0.2),
            Key(time: times.sunrise.addingTimeInterval(-15 * m), zenith: dawn.z, horizon: dawn.h, glow: dawn.g, stars: 0.25, clouds: 0.3),
            Key(time: times.sunrise, zenith: sunrise.z, horizon: sunrise.h, glow: sunrise.g, stars: 0, clouds: 0.35),
            Key(time: times.sunrise.addingTimeInterval(75 * m), zenith: morning.z, horizon: morning.h, glow: morning.g, stars: 0, clouds: 0.4),
            Key(time: times.dhuhr, zenith: noon.z, horizon: noon.h, glow: noon.g, stars: 0, clouds: 0.45),
            Key(time: times.asr, zenith: afternoon.z, horizon: afternoon.h, glow: afternoon.g, stars: 0, clouds: 0.4),
            Key(time: times.maghrib.addingTimeInterval(-40 * m), zenith: golden.z, horizon: golden.h, glow: golden.g, stars: 0, clouds: 0.35),
            Key(time: times.maghrib, zenith: sunset.z, horizon: sunset.h, glow: sunset.g, stars: 0.05, clouds: 0.35),
            Key(time: times.maghrib.addingTimeInterval(25 * m), zenith: dusk.z, horizon: dusk.h, glow: dusk.g, stars: 0.45, clouds: 0.25),
            Key(time: max(times.isha, times.maghrib.addingTimeInterval(35 * m)), zenith: night.z.mix(dusk.z, 0.2),
                horizon: night.h.mix(dusk.h, 0.25), glow: night.g, stars: 0.95, clouds: 0.18),
            Key(time: times.nextFajr.addingTimeInterval(-90 * m), zenith: night.z, horizon: night.h, glow: night.g, stars: 1, clouds: 0.15),
        ].sorted { $0.time < $1.time }

        var zenith = keys[0].zenith, horizon = keys[0].horizon, glow = keys[0].glow
        var stars = keys[0].stars, clouds = keys[0].clouds
        if now >= keys[keys.count - 1].time {
            let k = keys[keys.count - 1]
            zenith = k.zenith; horizon = k.horizon; glow = k.glow; stars = k.stars; clouds = k.clouds
        } else if now > keys[0].time {
            for i in 0..<(keys.count - 1) where now >= keys[i].time && now < keys[i + 1].time {
                let a = keys[i], b = keys[i + 1]
                let span = b.time.timeIntervalSince(a.time)
                let raw = span > 0 ? now.timeIntervalSince(a.time) / span : 0
                let t = raw * raw * (3 - 2 * raw) // smoothstep: no visible steps at keyframes
                zenith = a.zenith.mix(b.zenith, t); horizon = a.horizon.mix(b.horizon, t); glow = a.glow.mix(b.glow, t)
                stars = a.stars + (b.stars - a.stars) * t; clouds = a.clouds + (b.clouds - a.clouds) * t
                break
            }
        }

        let day = times.maghrib.timeIntervalSince(times.sunrise)
        let p = day > 0 ? now.timeIntervalSince(times.sunrise) / day : 0.5
        let altitude = (p >= -0.08 && p <= 1.08) ? sin(Double.pi * min(max(p, -0.08), 1.08)) : -1
        // The moon's lit fraction from the Hijri day (a lunar month is about 29.53 days).
        let illumination = (1 - cos(2 * Double.pi * Double(hijriDay) / 29.53)) / 2
        return SkyState(zenith: zenith, horizon: horizon, glow: glow, stars: stars, clouds: clouds,
                        sunX: min(max(p, 0), 1), sunAltitude: altitude, moonIllumination: illumination,
                        moonVisible: stars > 0.4 && illumination > 0.04, period: period)
    }

    /// A representative sky for a prayer when exact times are not available (previews, placeholders).
    public static func representative(_ prayer: Prayer?) -> SkyState {
        let c: (z: RGB, h: RGB, g: RGB)
        var stars = 0.0, x = 0.5, alt = 0.9
        switch prayer {
        case .fajr?: c = (predawn.z.mix(dawn.z, 0.5), predawn.h.mix(dawn.h, 0.5), dawn.g); stars = 0.5; x = 0; alt = -0.1
        case .sunrise?: c = sunrise; x = 0.05; alt = 0.15
        case .dhuhr?: c = noon; x = 0.5; alt = 1
        case .asr?: c = afternoon; x = 0.72; alt = 0.7
        case .maghrib?: c = sunset; x = 1; alt = 0.02; stars = 0.05
        case .isha?, nil: c = night; stars = 1; alt = -1
        }
        return SkyState(zenith: c.z, horizon: c.h, glow: c.g, stars: stars, clouds: 0.3, sunX: x, sunAltitude: alt,
                        moonIllumination: 0.6, moonVisible: stars > 0.4, period: prayer)
    }
}
