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

def icon(path: str, size: int = 1024) -> None:
    """Mihrab's icon: a gold mihrab arch with the eight-pointed star, under a twilight sky
    with a faint girih pattern. Drawn at 4x and downsampled for smooth edges."""
    from PIL import Image, ImageChops, ImageDraw, ImageFilter

    S = size * 4

    def lerp(a, b, t):
        return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))

    # Sky: night lapis at the top to a deeper blue, with a warm glow rising from below.
    sky = Image.new("RGB", (S, S))
    top, mid, low = (7, 11, 30), (20, 36, 92), (44, 52, 118)
    px = ImageDraw.Draw(sky)
    for y in range(S):
        t = y / (S - 1)
        c = lerp(top, mid, t / 0.65) if t < 0.65 else lerp(mid, low, (t - 0.65) / 0.35)
        px.line([(0, y), (S, y)], fill=c)
    glow = Image.new("L", (S, S), 0)
    ImageDraw.Draw(glow).ellipse([S * 0.05, S * 0.62, S * 0.95, S * 1.35], fill=255)
    glow = glow.filter(ImageFilter.GaussianBlur(S * 0.09))
    warm = Image.new("RGB", (S, S), (236, 150, 84))
    sky = Image.composite(warm, sky, glow.point(lambda v: int(v * 0.5)))

    def star_points(cx, cy, r, inner, n=8, rot=-math.pi / 2):
        pts = []
        for i in range(n * 2):
            a = rot + i * math.pi / n
            rr = r if i % 2 == 0 else r * inner
            pts.append((cx + rr * math.cos(a), cy + rr * math.sin(a)))
        return pts

    # Faint girih: eight-pointed stars on a grid.
    pattern = Image.new("L", (S, S), 0)
    pd = ImageDraw.Draw(pattern)
    cell = S / 6
    for gy in range(-1, 8):
        for gx in range(-1, 8):
            pts = star_points(gx * cell, gy * cell, cell * 0.42, 0.58)
            pd.line(pts + [pts[0]], fill=255, width=int(S * 0.0025))
    gold = (214, 178, 110)
    sky = Image.composite(Image.new("RGB", (S, S), gold), sky, pattern.point(lambda v: int(v * 0.10)))

    # A few stars.
    import random
    rnd = random.Random(7)
    sd = ImageDraw.Draw(sky)
    for _ in range(46):
        x, y = rnd.random() * S, rnd.random() * S * 0.55
        r = S * (0.0012 + rnd.random() * 0.0022)
        sd.ellipse([x - r, y - r, x + r, y + r], fill=(255, 255, 255))

    # Gold leaf: a diagonal gradient used through masks.
    leaf = Image.new("RGB", (S, S))
    ld = ImageDraw.Draw(leaf)
    stops = [(0.0, (246, 226, 172)), (0.35, (214, 176, 104)), (0.6, (150, 110, 46)), (0.8, (214, 176, 104)), (1.0, (246, 226, 172))]
    for i in range(S * 2):
        t = i / (S * 2 - 1)
        for k in range(len(stops) - 1):
            if stops[k][0] <= t <= stops[k + 1][0]:
                c = lerp(stops[k][1], stops[k + 1][1], (t - stops[k][0]) / (stops[k + 1][0] - stops[k][0]))
                break
        ld.line([(i, 0), (i - S, S)], fill=c, width=2)

    def arch(cx, base, w, h, crown):
        """Pointed arch outline as a polygon (four-centred approximation by Bezier sampling)."""
        left, right = cx - w / 2, cx + w / 2
        spring = base - h + w * crown
        apex = (cx, base - h)
        def bez(p0, p1, p2, p3, n=60):
            out = []
            for i in range(n + 1):
                t = i / n
                x = (1 - t) ** 3 * p0[0] + 3 * (1 - t) ** 2 * t * p1[0] + 3 * (1 - t) * t ** 2 * p2[0] + t ** 3 * p3[0]
                y = (1 - t) ** 3 * p0[1] + 3 * (1 - t) ** 2 * t * p1[1] + 3 * (1 - t) * t ** 2 * p2[1] + t ** 3 * p3[1]
                out.append((x, y))
            return out
        rise = spring - apex[1]
        pts = [(left, base), (left, spring)]
        pts += bez((left, spring), (left, spring - rise * 0.62), (cx - w * 0.16, apex[1] + rise * 0.18), apex)
        pts += bez(apex, (cx + w * 0.16, apex[1] + rise * 0.18), (right, spring - rise * 0.62), (right, spring))
        pts += [(right, base)]
        return pts

    mask = Image.new("L", (S, S), 0)
    md = ImageDraw.Draw(mask)
    outer = arch(S / 2, S * 0.86, S * 0.56, S * 0.66, 0.62)
    inner = arch(S / 2, S * 0.86, S * 0.47, S * 0.585, 0.62)
    md.polygon(outer, fill=255)
    md.polygon(inner, fill=0)
    inner2 = arch(S / 2, S * 0.86, S * 0.43, S * 0.55, 0.62)
    md.line(inner2, fill=255, width=int(S * 0.006))
    # Threshold step
    md.rectangle([S * 0.17, S * 0.86, S * 0.83, S * 0.875], fill=255)
    # The eight-pointed star in the niche, with an open centre.
    star = star_points(S / 2, S * 0.56, S * 0.155, 0.765)
    md.polygon(star, fill=255)
    md.polygon(star_points(S / 2, S * 0.56, S * 0.115, 0.765), fill=0)
    md.polygon(star_points(S / 2, S * 0.56, S * 0.07, 0.765), fill=255)
        # Crescent finial above the apex.
    cx, cy, r = S / 2, S * 0.135, S * 0.045
    md.ellipse([cx - r, cy - r, cx + r, cy + r], fill=255)
    md.ellipse([cx - r + r * 0.55, cy - r - r * 0.2, cx + r + r * 0.55, cy + r - r * 0.2], fill=0)
    md.rectangle([cx - S * 0.004, cy + r * 0.9, cx + S * 0.004, S * 0.2], fill=255)

    # Soft glow under the gold so it reads as lit metal.
    halo = mask.filter(ImageFilter.GaussianBlur(S * 0.02)).point(lambda v: int(v * 0.55))
    img = Image.composite(Image.new("RGB", (S, S), (240, 196, 120)), sky, halo)
    img = Image.composite(leaf, img, mask)
    img = img.resize((size, size), Image.LANCZOS)
    img.save(path)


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
        icon(os.path.join(iconset, "AppIcon.png"))
        platform = "ios" if target == "Mihrab" else "watchos"
        with open(os.path.join(iconset, "Contents.json"), "w") as f:
            json.dump({"images": [{"filename": "AppIcon.png", "idiom": "universal", "platform": platform, "size": "1024x1024"}],
                       "info": {"author": "xcode", "version": 1}}, f, indent=2)
        color_set(os.path.join(cat, "AccentColor.colorset"), (142, 107, 46), (226, 194, 127))
        color_set(os.path.join(cat, "LaunchBackground.colorset"), (10, 14, 26), (10, 14, 26))
        color_set(os.path.join(cat, "Gold.colorset"), (201, 164, 92), (226, 194, 127))
    print("Assets written.")

if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else ".")
