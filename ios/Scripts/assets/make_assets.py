#!/usr/bin/env python3
"""Generates the app's original assets: the notification chime, the app icon
and the asset catalog colors. Everything here is drawn or synthesized by this
script, so there is no third-party license to track.
Usage: python3 Scripts/assets/make_assets.py <ios-dir>
"""
import json, math, os, struct, sys, wave

def chime(path: str, seconds: float = 7.0, rate: int = 44100) -> None:
    # Three soft bell strikes (a gentle rising third and fifth) with exponential decay.
    # iOS plays notification sounds only if they are shorter than 30 seconds.
    strikes = [(0.0, 523.25), (0.55, 659.25), (1.1, 783.99), (2.6, 523.25)]
    n = int(seconds * rate)
    samples = [0.0] * n
    for start, f in strikes:
        s0 = int(start * rate)
        for i in range(s0, n):
            t = (i - s0) / rate
            env = math.exp(-t * 1.4) * min(1.0, t * 200)
            # Bell partials (inharmonic) give a soft mallet tone.
            v = (math.sin(2 * math.pi * f * t)
                 + 0.35 * math.sin(2 * math.pi * f * 2.0 * t) * math.exp(-t * 2.5)
                 + 0.18 * math.sin(2 * math.pi * f * 2.76 * t) * math.exp(-t * 4.0))
            samples[i] += v * env
    peak = max(abs(x) for x in samples) or 1.0
    fade = int(0.4 * rate)
    with wave.open(path, "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(rate)
        frames = bytearray()
        for i, x in enumerate(samples):
            g = 1.0 if i < n - fade else (n - i) / fade
            frames += struct.pack("<h", int(x / peak * 0.7 * g * 32767))
        w.writeframes(bytes(frames))

INKS = {
    "light": dict(ground="#1D4B8F", line="#4A74B4", frame="#F6F1E4", band="#B03A2A", niche="#17747C", rib="#3E9298", star="#DA9A33", lamp="#F0B54A", glass="#FFF3D0", chain="#F6F1E4"),
    "dark": dict(ground="#0E1C30", line="#274468", frame="#DCD3BE", band="#8E3224", niche="#0F4B52", rib="#27707A", star="#DA9A33", lamp="#EDB04A", glass="#FFF0C4", chain="#DCD3BE"),
    # iOS tints this one with the person's own colour, so only the lightness counts.
    "tinted": dict(ground="#101010", line="#2C2C2C", frame="#F2F2F2", band="#5A5A5A", niche="#1E1E1E", rib="#3C3C3C", star="#A8A8A8", lamp="#FFFFFF", glass="#C8C8C8", chain="#D0D0D0"),
}


def icon(path: str, look: str = "light", size: int = 1024) -> None:
    """The mihrab as a glazed tile: a niche framed by bands, a lamp hanging from its point, and a
    star in each spandrel. Flat glazes only."""
    from PIL import Image, ImageDraw

    k = 4
    c = INKS[look]
    im = Image.new("RGB", (size * k, size * k), c["ground"])
    d = ImageDraw.Draw(im)
    u = size * k / 1024

    def pts(p): return [(x * u, y * u) for x, y in p]
    def fill(p, colour): d.polygon(pts(p), fill=colour)
    def star(x, y, r, inner=0.765, n=8, turn=0.0):
        return [(x + (r if i % 2 == 0 else r * inner) * math.cos(math.pi * i / n + turn), y + (r if i % 2 == 0 else r * inner) * math.sin(math.pi * i / n + turn)) for i in range(2 * n)]
    def line(p, colour, w): d.line(pts(p + p[:2]), fill=colour, width=int(w * u), joint="curve")

    def arch(half, top, spring, bottom=1100):
        """A keel arch: straight sides, a round haunch, then a slope to the point."""
        def bez(a, b, e, f, n=60):
            return [((1-t)**3*a[0]+3*(1-t)**2*t*b[0]+3*(1-t)*t*t*e[0]+t**3*f[0], (1-t)**3*a[1]+3*(1-t)**2*t*b[1]+3*(1-t)*t*t*e[1]+t**3*f[1]) for t in [i/n for i in range(n+1)]]
        rise = spring - top
        right = bez((half, spring), (half, spring - rise * 0.52), (half * 0.62, spring - rise * 0.66), (0, top))
        return [(512 - x, y) for x, y in [(half, bottom)] + right] + [(512 + x, y) for x, y in reversed([(half, bottom)] + right)]

    # Tilework of the wall, quiet.
    for x in (0, 1024):
        for y in (0, 512, 1024):
            line(star(x, y, 210), c["line"], 6)
    for x in (172, 852):
        fill(star(x, 176, 92), c["star"])
        fill(star(x, 176, 50), c["ground"])
        fill(star(x, 176, 24), c["star"])
    fill(arch(376, 92, 560), c["frame"])
    fill(arch(326, 168, 578), c["band"])
    fill(arch(268, 256, 600), c["frame"])
    fill(arch(244, 292, 608), c["niche"])
    # Ribs of the half dome behind the lamp.
    for r in (0.72, 0.44):
        p = arch(244 * r, 292 + 330 * (1 - r) * 0.55, 640)
        d.line(pts(p), fill=c["rib"], width=int(7 * u), joint="curve")
    # The lamp: chain, flared neck, round body, foot.
    d.line(pts([(512, 292), (512, 460)]), fill=c["chain"], width=int(10 * u))
    body = []
    for t in range(0, 601):
        s = t / 600
        w = 74 - 40 * math.sin(math.pi * min(1, s / 0.36) / 2) if s < 0.36 else (34 + 86 * math.sin(math.pi * (s - 0.36) / 0.56) if s < 0.90 else 43.6 + 20.4 * (s - 0.90) / 0.10)
        body.append((w * 1.22, 452 + 366 * s))
    fill([(512 - w, y) for w, y in body] + [(512 + w, y) for w, y in reversed(body)], c["lamp"])
    fill(star(512, 687, 68), c["glass"])
    im = im.resize((size, size), Image.LANCZOS)
    im.save(path)


def color_set(path: str, light: tuple, dark: tuple) -> None:
    os.makedirs(path, exist_ok=True)
    def comp(rgb, appearance=None):
        c = {"color": {"color-space": "srgb", "components": {
            "red": f"{rgb[0] / 255:.3f}", "green": f"{rgb[1] / 255:.3f}", "blue": f"{rgb[2] / 255:.3f}", "alpha": "1.000"}},
            "idiom": "universal"}
        if appearance:
            c["appearances"] = [{"appearance": "luminosity", "value": appearance}]
        return c
    with open(os.path.join(path, "Contents.json"), "w") as f:
        json.dump({"colors": [comp(light), comp(dark, "dark")], "info": {"author": "xcode", "version": 1}}, f, indent=2)

def main(root: str) -> None:
    res = os.path.join(root, "Mihrab", "Resources")
    os.makedirs(os.path.join(res, "Sounds"), exist_ok=True)
    chime(os.path.join(res, "Sounds", "mihrab_chime.wav"))
    for target in ("Mihrab", "MihrabWatch"):
        cat = os.path.join(root, target, "Assets.xcassets")
        os.makedirs(cat, exist_ok=True)
        with open(os.path.join(cat, "Contents.json"), "w") as f:
            json.dump({"info": {"author": "xcode", "version": 1}}, f, indent=2)
        iconset = os.path.join(cat, "AppIcon.appiconset")
        os.makedirs(iconset, exist_ok=True)
        # iOS shows the dark and the tinted icon when the person chose them for the Home Screen.
        looks = ["light", "dark", "tinted"] if target == "Mihrab" else ["light"]
        names = {"light": "AppIcon.png", "dark": "AppIcon-dark.png", "tinted": "AppIcon-tinted.png"}
        for look in looks:
            icon(os.path.join(iconset, names[look]), look)
        platform = "ios" if target == "Mihrab" else "watchos"
        with open(os.path.join(iconset, "Contents.json"), "w") as f:
            images = [{"filename": names[l], "idiom": "universal", "platform": platform, "size": "1024x1024"}
                      | ({} if l == "light" else {"appearances": [{"appearance": "luminosity", "value": l}]}) for l in looks]
            json.dump({"images": images, "info": {"author": "xcode", "version": 1}}, f, indent=2)
        color_set(os.path.join(cat, "AccentColor.colorset"), (142, 107, 46), (226, 194, 127))
        color_set(os.path.join(cat, "LaunchBackground.colorset"), (10, 14, 26), (10, 14, 26))
        color_set(os.path.join(cat, "Gold.colorset"), (201, 164, 92), (226, 194, 127))
    print("Assets written.")

if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else ".")
