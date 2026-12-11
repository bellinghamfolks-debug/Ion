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
    from PIL import Image, ImageDraw
    img = Image.new("RGB", (size, size))
    top, bottom = (11, 61, 46), (6, 33, 26)
    d = ImageDraw.Draw(img)
    for y in range(size):
        k = y / (size - 1)
        d.line([(0, y), (size, y)], fill=tuple(int(top[c] * (1 - k) + bottom[c] * k) for c in range(3)))
    gold = (214, 177, 98)
    # A mihrab arch: pointed arch outline with a crescent above it.
    cx, base, w, h = size // 2, int(size * 0.80), int(size * 0.46), int(size * 0.50)
    stroke = int(size * 0.045)
    left, right = cx - w // 2, cx + w // 2
    spring = base - int(h * 0.55)
    d.line([(left, base), (left, spring)], fill=gold, width=stroke)
    d.line([(right, base), (right, spring)], fill=gold, width=stroke)
    apex = (cx, base - h)
    pts_l, pts_r = [], []
    for i in range(41):
        t = i / 40
        # Quadratic curve from spring point to the apex gives a pointed arch.
        ctrl_l = (left, spring - int(h * 0.35))
        x = (1 - t) ** 2 * left + 2 * (1 - t) * t * ctrl_l[0] + t ** 2 * apex[0]
        y = (1 - t) ** 2 * spring + 2 * (1 - t) * t * ctrl_l[1] + t ** 2 * apex[1]
        pts_l.append((x, y)); pts_r.append((2 * cx - x, y))
    d.line(pts_l, fill=gold, width=stroke, joint="curve")
    d.line(pts_r, fill=gold, width=stroke, joint="curve")
    d.line([(left - stroke, base), (right + stroke, base)], fill=gold, width=stroke)
    # Round every joint so the outline has no notches.
    half = stroke / 2
    for (x, y) in pts_l + pts_r + [(left, spring), (right, spring)]:
        d.ellipse([x - half, y - half, x + half, y + half], fill=gold)
    r = int(size * 0.075)
    cy = int(size * 0.17)
    d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=gold)
    off = int(r * 0.45)
    mid = tuple(int(top[c] * 0.9 + bottom[c] * 0.1) for c in range(3))
    d.ellipse([cx - r + off, cy - r - int(off * 0.3), cx + r + off, cy + r - int(off * 0.3)], fill=mid)
    img.save(path, "PNG")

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
        color_set(os.path.join(cat, "AccentColor.colorset"), (15, 107, 79), (64, 184, 141))
        color_set(os.path.join(cat, "LaunchBackground.colorset"), (246, 243, 236), (10, 22, 18))
        color_set(os.path.join(cat, "Gold.colorset"), (168, 128, 50), (214, 177, 98))
    print("Assets written.")

if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else ".")
