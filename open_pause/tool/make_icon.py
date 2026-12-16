"""Generates the Open Pause app icon (Android adaptive + legacy, iOS) with Pillow + numpy.

Concept "Pause ring": two soft pause bars inside a countdown ring whose arc fades in toward
a bright head and stays open - a timed pause before you continue. Lavender on black, like the app.

Run from the open_pause folder:   python tool/make_icon.py      (needs: pip install pillow numpy)
"""
import json
import math
import os

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RES = os.path.join(ROOT, "android", "app", "src", "main", "res")
IOS = os.path.join(ROOT, "ios", "Runner", "Assets.xcassets", "AppIcon.appiconset")
OUT = os.path.join(ROOT, "assets", "icon")

N, SS = 1024, 2
S = N * SS

# App palette (lib/core/theme/palette.dart): black, lavender accent 0xFFCFCBF2, off-white 0xFFF6F5FD.
# CY/VI/MA are the gradient stops light -> mid -> deep, all in the same lavender family.
CY = np.array([246, 245, 253]) / 255
VI = np.array([207, 203, 242]) / 255
MA = np.array([146, 136, 222]) / 255
WH = np.array([1, 1, 1.0])

_ys, _xs = np.mgrid[0:S, 0:S].astype(np.float32)
X = (_xs + .5) / SS - N / 2
Y = (_ys + .5) / SS - N / 2


def grad(t, stops):
    t = np.clip(t, 0, 1)
    pos = np.linspace(0, 1, len(stops))
    return np.stack([np.interp(t, pos, [c[i] for c in stops]) for i in range(3)], -1).astype(np.float32)


def background():
    r = np.sqrt(X ** 2 + Y ** 2) / (N * .75)
    base = np.array([0, 0, 0]) / 255          # app background is pure black
    lift = np.array([24, 22, 40]) / 255       # faint lavender lift behind the artwork
    t = np.clip(1 - r, 0, 1)[..., None] ** 1.6
    return (base + (lift - base) * t).astype(np.float32)


def blur(m, r):
    return np.asarray(m.filter(ImageFilter.GaussianBlur(r * SS)), np.float32) / 255


def arr(m):
    return np.asarray(m, np.float32) / 255


def screen(a, b):
    return 1 - (1 - np.clip(a, 0, 1)) * (1 - np.clip(b, 0, 1))


def add_layer(img, color, m, glow_r=(), glow_k=(), k=1.0):
    col = color if np.ndim(color) == 3 else np.broadcast_to(np.asarray(color, np.float32), (S, S, 3))
    for r, g in zip(glow_r, glow_k):
        img = screen(img, col * blur(m, r * k)[..., None] * g)
    return screen(img, col * arr(m)[..., None])


def artwork(k=1.0, with_bg=True):
    """Return float RGB (S x S x 3). k scales the artwork around the centre."""
    img = background() if with_bg else np.zeros((S, S, 3), np.float32)
    Xk, Yk = X / k, Y / k

    def px(v):          # design units -> pixel coordinate
        return (v * k + N / 2) * SS

    def ln(v):          # design length -> pixels
        return v * k * SS

    def mask(fn):
        m = Image.new("L", (S, S), 0)
        fn(ImageDraw.Draw(m))
        return m

    # --- countdown ring: faint full track + a progress arc that brightens toward its head
    R, W, sweep = 332, 58, 292
    outer = R + W / 2
    box = [px(-outer), px(-outer), px(outer), px(outer)]

    track = mask(lambda d: d.ellipse(box, outline=255, width=int(ln(W))))
    img = add_layer(img, VI * .14, track)

    arc = mask(lambda d: d.arc(box, -90, -90 + sweep, fill=255, width=int(ln(W))))
    d = ImageDraw.Draw(arc)
    for ang in (-90, -90 + sweep):
        cx_, cy_ = R * math.cos(math.radians(ang)), R * math.sin(math.radians(ang))
        d.ellipse([px(cx_ - W / 2), px(cy_ - W / 2), px(cx_ + W / 2), px(cy_ + W / 2)], fill=255)

    theta = (np.degrees(np.arctan2(Yk, Xk)) + 90) % 360          # 0 at 12 o'clock, clockwise
    # In the open gap, take the colour of the nearer arc end so the gradient never wraps.
    t = np.where(theta <= sweep, theta / sweep, np.where(theta > sweep + (360 - sweep) / 2, 0.0, 1.0))
    ring_col = grad(t, [np.array([128, 116, 214]) / 255, VI, CY]) * (.62 + .38 * t)[..., None]
    img = add_layer(img, ring_col, arc, (12, 40), (.42, .24), k)

    # bright head of the arc
    hx, hy = R * math.cos(math.radians(-90 + sweep)), R * math.sin(math.radians(-90 + sweep))
    head = mask(lambda d: d.ellipse([px(hx - W * .34), px(hy - W * .34), px(hx + W * .34), px(hy + W * .34)], fill=255))
    img = add_layer(img, WH, head, (8, 26), (.9, .5), k)

    # --- pause bars: soft glass, off-white at the top easing into lavender
    bw, bh, gap = 92, 292, 104
    for sgn in (-1, 1):
        x0 = sgn * (gap / 2 + bw / 2)
        m = mask(lambda d: d.rounded_rectangle(
            [px(x0 - bw / 2), px(-bh / 2), px(x0 + bw / 2), px(bh / 2)], radius=ln(bw / 2), fill=255))
        col = grad((Yk + bh / 2) / bh, [CY, VI, np.array([176, 168, 236]) / 255])
        col = col * (.9 + .1 * np.clip(1 - (Xk - (x0 - bw / 2)) / bw, 0, 1))[..., None]
        img = add_layer(img, col, m, (16, 52), (.5, .28), k)
        hl = mask(lambda d: d.rounded_rectangle(
            [px(x0 - bw / 2 + 15), px(-bh / 2 + 28), px(x0 - bw / 2 + 29), px(bh / 2 - 70)],
            radius=ln(7), fill=255))
        img = screen(img, WH * blur(hl, 2.5 * k)[..., None] * .5)
    return img


def to_img(a, size):
    im = Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8))
    return im.resize((size, size), Image.LANCZOS)


def rounded(img, frac=0.22):
    s = img.size[0]
    m = Image.new("L", (s * 4, s * 4), 0)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, s * 4 - 1, s * 4 - 1], radius=s * 4 * frac, fill=255)
    m = m.resize((s, s), Image.LANCZOS)
    out = img.convert("RGBA")
    out.putalpha(m)
    return out


def light_to_rgba(rgb_img):
    """Light-on-black render -> RGBA with alpha = brightness (composites back over dark)."""
    a = np.asarray(rgb_img, np.float32) / 255
    alpha = a.max(-1)
    col = np.where(alpha[..., None] > 1e-4, a / np.maximum(alpha[..., None], 1e-4), 0)
    return Image.fromarray(np.dstack([(col * 255).astype(np.uint8), (alpha * 255).astype(np.uint8)]), "RGBA")


def mono_from(rgb_img):
    a = np.asarray(rgb_img, np.float32) / 255
    v = np.clip((a.max(-1) - .15) / .25, 0, 1)
    out = np.dstack([np.full(v.shape, 255, np.uint8)] * 3 + [(v * 255).astype(np.uint8)])
    return Image.fromarray(out, "RGBA")


def main():
    os.makedirs(OUT, exist_ok=True)
    ADAPT = .84   # keeps the ring inside the 66dp safe zone of the 108dp adaptive canvas

    full = artwork(1.0)
    fg_rgb = artwork(ADAPT, with_bg=False)
    bg_rgb = background()

    to_img(full, 1024).save(os.path.join(OUT, "icon_1024.png"))
    to_img(full, 512).save(os.path.join(OUT, "play_store_512.png"))
    big_fg = to_img(fg_rgb, 1024)
    light_to_rgba(big_fg).save(os.path.join(OUT, "icon_foreground.png"))
    big_full = to_img(full, 1024)

    legacy = {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}
    adaptive = {"mdpi": 108, "hdpi": 162, "xhdpi": 216, "xxhdpi": 324, "xxxhdpi": 432}
    for dens, px_ in legacy.items():
        d = os.path.join(RES, f"mipmap-{dens}")
        os.makedirs(d, exist_ok=True)
        rounded(big_full.resize((px_ * 2, px_ * 2), Image.LANCZOS)).resize(
            (px_, px_), Image.LANCZOS).save(os.path.join(d, "ic_launcher.png"))
    for dens, px_ in adaptive.items():
        d = os.path.join(RES, f"mipmap-{dens}")
        fg = big_fg.resize((px_, px_), Image.LANCZOS)
        light_to_rgba(fg).save(os.path.join(d, "ic_launcher_foreground.png"))
        mono_from(fg).save(os.path.join(d, "ic_launcher_monochrome.png"))
        to_img(bg_rgb, px_).save(os.path.join(d, "ic_launcher_background.png"))

    any26 = os.path.join(RES, "mipmap-anydpi-v26")
    os.makedirs(any26, exist_ok=True)
    with open(os.path.join(any26, "ic_launcher.xml"), "w", encoding="utf-8") as f:
        f.write('<?xml version="1.0" encoding="utf-8"?>\n'
                '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
                '    <background android:drawable="@mipmap/ic_launcher_background"/>\n'
                '    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>\n'
                '    <monochrome android:drawable="@mipmap/ic_launcher_monochrome"/>\n'
                '</adaptive-icon>\n')
    old = os.path.join(RES, "values", "ic_launcher_background.xml")
    if os.path.exists(old):
        os.remove(old)

    # iOS: full-bleed square, no alpha (the OS applies the corner mask).
    with open(os.path.join(IOS, "Contents.json"), encoding="utf-8") as f:
        contents = json.load(f)
    for im in contents["images"]:
        w = float(im["size"].split("x")[0])
        px_ = int(round(w * int(im["scale"].rstrip("x"))))
        big_full.resize((px_, px_), Image.LANCZOS).convert("RGB").save(os.path.join(IOS, im["filename"]))
    print("done")


if __name__ == "__main__":
    main()
