#!/usr/bin/env python3
"""Cross-check of the PrayerKit algorithm (line-for-line Python port of
PrayerCalculator.swift) against the independent `astral` library.

Checks: sunrise, sunset, solar noon, and dawn/dusk at the Fajr/Isha depression
angles for several cities and seasons. Asr has no independent reference in
astral, so it is checked against the shadow-length definition directly.

Run:  python3 -m pip install astral && python3 verify_prayer_algorithm.py
"""
import datetime as dt
import math
import sys

from astral import Observer
from astral import sun as asun


def dsin(d): return math.sin(math.radians(d))
def dcos(d): return math.cos(math.radians(d))
def dtan(d): return math.tan(math.radians(d))
def darcsin(x): return math.degrees(math.asin(x))
def darccos(x): return math.degrees(math.acos(x))
def darctan2(y, x): return math.degrees(math.atan2(y, x))
def darccot(x): return math.degrees(math.atan(1 / x))
def fix(a, b):
    r = a - b * math.floor(a / b)
    return r + b if r < 0 else r


def julian(y, m, d):
    if m <= 2:
        y -= 1
        m += 12
    a = math.floor(y / 100)
    b = 2 - a + math.floor(a / 4)
    return math.floor(365.25 * (y + 4716)) + math.floor(30.6001 * (m + 1)) + d + b - 1524.5


def sun_position(jd):
    d = jd - 2451545.0
    g = fix(357.529 + 0.98560028 * d, 360)
    q = fix(280.459 + 0.98564736 * d, 360)
    l = fix(q + 1.915 * dsin(g) + 0.020 * dsin(2 * g), 360)
    e = 23.439 - 0.00000036 * d
    ra = darctan2(dcos(e) * dsin(l), dcos(l)) / 15
    eqt = q / 15 - fix(ra, 24)
    decl = darcsin(dsin(e) * dsin(l))
    return decl, eqt


def compute(date, lat, lng, fajr_angle, isha_angle, asr_factor=1):
    jdate = julian(date.year, date.month, date.day) - lng / (15 * 24)

    def mid_day(t):
        return fix(12 - sun_position(jdate + t)[1], 24)

    def sun_angle_time(angle, t, ccw):
        decl = sun_position(jdate + t)[0]
        noon = mid_day(t)
        c = (-dsin(angle) - dsin(decl) * dsin(lat)) / (dcos(decl) * dcos(lat))
        if c < -1 or c > 1:
            return float("nan")
        h = darccos(c) / 15
        return noon - h if ccw else noon + h

    def asr_time(factor, t):
        decl = sun_position(jdate + t)[0]
        angle = -darccot(factor + dtan(abs(lat - decl)))
        return sun_angle_time(angle, t, False)

    fajr, sunrise, dhuhr, asr, sunset, isha = 5.0, 6.0, 12.0, 13.0, 18.0, 18.0
    def portion(h, fallback):
        return (fallback if math.isnan(h) else h) / 24

    for _ in range(2):
        fajr = sun_angle_time(fajr_angle, portion(fajr, 5), True)
        sunrise = sun_angle_time(0.833, portion(sunrise, 6), True)
        dhuhr = mid_day(portion(dhuhr, 12))
        asr = asr_time(asr_factor, portion(asr, 13))
        sunset = sun_angle_time(0.833, portion(sunset, 18), False)
        isha = sun_angle_time(isha_angle, portion(isha, 18), False)

    base = dt.datetime(date.year, date.month, date.day, tzinfo=dt.timezone.utc)
    to_dt = lambda h: None if math.isnan(h) else base + dt.timedelta(hours=h - lng / 15)
    return {k: to_dt(v) for k, v in dict(fajr=fajr, sunrise=sunrise, dhuhr=dhuhr, asr=asr, sunset=sunset, isha=isha).items()}


CITIES = [
    ("Makkah", 21.4225, 39.8262),
    ("Riyadh", 24.7136, 46.6753),
    ("Jizan", 16.8892, 42.5511),
    ("Cairo", 30.0444, 31.2357),
    ("London", 51.5072, -0.1276),
    ("Jakarta", -6.2088, 106.8456),
    ("New York", 40.7128, -74.0060),
]
DATES = [dt.date(2026, 3, 20), dt.date(2026, 6, 21), dt.date(2026, 12, 21), dt.date(2027, 2, 10)]
TOLERANCE_MIN = 1.5


def minutes(a, b):
    # astral reports events on the UTC calendar day, while PrayerKit reports the
    # local civil day, so the same event can be exactly one day apart.
    diff = abs((a - b).total_seconds()) / 60 % 1440
    return min(diff, 1440 - diff)


def main():
    worst = 0.0
    failures = 0
    for name, lat, lng in CITIES:
        obs = Observer(latitude=lat, longitude=lng)
        for d in DATES:
            ours = compute(d, lat, lng, 18.0, 17.0)
            ref = {
                "sunrise": asun.sunrise(obs, d),
                "sunset": asun.sunset(obs, d),
                "dhuhr": asun.noon(obs, d),
            }
            for key, depression, fn in (("fajr", 18.0, asun.dawn), ("isha", 17.0, asun.dusk)):
                try:
                    ref[key] = fn(obs, d, depression=depression)
                except ValueError:
                    # Twilight never ends (high-latitude summer): both must agree on that.
                    if ours[key] is not None:
                        failures += 1
                        print(f"FAIL {name} {d} {key}: astral has no {key}, ours {ours[key]}")
                    continue
            for key, r in ref.items():
                if ours[key] is None:
                    failures += 1
                    print(f"FAIL {name} {d} {key}: ours undefined, ref {r}")
                    continue
                diff = minutes(ours[key], r)
                worst = max(worst, diff)
                if diff > TOLERANCE_MIN:
                    failures += 1
                    print(f"FAIL {name} {d} {key}: ours {ours[key]:%H:%M:%S} ref {r:%H:%M:%S} diff {diff:.2f} min")
            # Asr definition check: at Asr, shadow = factor * length + noon shadow.
            decl = sun_position(julian(d.year, d.month, d.day))[0]
            alt = asun.elevation(obs, ours["asr"])
            expected = math.degrees(math.atan(1 / (1 + math.tan(math.radians(abs(lat - decl))))))
            asr_diff = abs(alt - expected)
            if asr_diff > 0.35:  # degrees; about one minute of time
                failures += 1
                print(f"FAIL {name} {d} asr altitude {alt:.3f} expected {expected:.3f}")
    print(f"Checked {len(CITIES) * len(DATES)} city-days; worst difference {worst:.2f} min; failures {failures}")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
