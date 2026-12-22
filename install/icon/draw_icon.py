"""Draws the DodatekEZD app icon and builds the files used by the installers.

Usage (needs Pillow; macOS for the .icns file):
    python3 install/icon/draw_icon.py

Writes next to this script:
    DodatekEZD.png   512x512, used by setup_linux.sh
    DodatekEZD.icns  all macOS sizes, used by setup_macos.sh
"""
import os
import shutil
import subprocess
import tempfile

from PIL import Image, ImageChops, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
S = 4                 # supersampling factor
N = 1024 * S          # canvas size; all coordinates below are on a 1024 grid


def p(v):
    return int(round(v * S))


def mask():
    return Image.new("L", (N, N), 0)


def vgrad(top, bottom, y0, y1):
    """Vertical RGBA gradient over the whole canvas, from y0 to y1."""
    col = Image.new("RGBA", (1, N))
    for y in range(N):
        t = min(max((y / S - y0) / (y1 - y0), 0), 1)
        col.putpixel((0, y), tuple(int(a + (b - a) * t) for a, b in zip(top, bottom)))
    return col.resize((N, N))


def fill(base, m, src):
    """Paint src (an image or an RGBA colour) through mask m."""
    if isinstance(src, tuple):
        src = Image.new("RGBA", (N, N), src)
    lay = src.copy()
    lay.putalpha(ImageChops.multiply(lay.getchannel("A"), m))
    base.alpha_composite(lay)


def shadow(base, m, dy, blur, alpha):
    sh = m.point(lambda v: v * alpha // 255)
    sh = ImageChops.offset(sh, 0, p(dy)).filter(ImageFilter.GaussianBlur(p(blur)))
    lay = Image.new("RGBA", (N, N), (0, 0, 0, 255))
    lay.putalpha(sh)
    base.alpha_composite(lay)


def draw():
    img = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    red = vgrad((226, 42, 44, 255), (170, 14, 24, 255), 380, 650)
    gray = vgrad((78, 82, 94, 255), (44, 46, 56, 255), 380, 650)

    # Light rounded-square background (macOS icon grid: 824 px tile, 100 px margin)
    x0, y0, x1, y1, r = 100, 100, 924, 924, 186
    bg = mask()
    ImageDraw.Draw(bg).rounded_rectangle((p(x0), p(y0), p(x1), p(y1)), p(r), fill=255)
    shadow(img, bg, 10, 14, 90)
    fill(img, bg, vgrad((255, 255, 255, 255), (222, 223, 228, 255), y0, y1))
    rim = mask()
    d = ImageDraw.Draw(rim)
    d.rounded_rectangle((p(x0), p(y0), p(x1), p(y1)), p(r), fill=255)
    d.rounded_rectangle((p(x0 + 3), p(y0 + 3), p(x1 - 3), p(y1 - 3)), p(r - 3), fill=0)
    fill(img, rim, (190, 192, 200, 160))

    # Geometric letters E Z D
    h, t, gap = 250, 64, 28
    we, wz, wd = 168, 190, 204
    total = we + wz + wd + 2 * gap
    lx = 512 - total / 2
    ty = 512 - h / 2
    rr = p(12)

    e = mask()
    d = ImageDraw.Draw(e)
    x = lx
    d.rounded_rectangle((p(x), p(ty), p(x + t), p(ty + h)), rr, fill=255)
    d.rounded_rectangle((p(x), p(ty), p(x + we), p(ty + t)), rr, fill=255)
    d.rounded_rectangle((p(x), p(ty + h / 2 - t / 2), p(x + we - 30), p(ty + h / 2 + t / 2)), rr, fill=255)
    d.rounded_rectangle((p(x), p(ty + h - t), p(x + we), p(ty + h)), rr, fill=255)

    z = mask()
    d = ImageDraw.Draw(z)
    x = lx + we + gap
    d.rounded_rectangle((p(x), p(ty), p(x + wz), p(ty + t)), rr, fill=255)
    d.rounded_rectangle((p(x), p(ty + h - t), p(x + wz), p(ty + h)), rr, fill=255)
    dx = t * 1.3
    k = dx / (h - 2 * t)  # slope of the diagonal, so it joins the bars without notches
    d.polygon([(p(x + wz - dx - k * t / 2), p(ty + t / 2)), (p(x + wz), p(ty + t / 2)), (p(x + wz), p(ty + t)),
               (p(x + dx), p(ty + h - t)), (p(x + dx + k * t / 2), p(ty + h - t / 2)),
               (p(x), p(ty + h - t / 2)), (p(x), p(ty + h - t)), (p(x + wz - dx), p(ty + t))], fill=255)

    dd = mask()
    d = ImageDraw.Draw(dd)
    x = lx + we + gap + wz + gap
    ro = 112
    right = (False, True, True, False)
    d.rounded_rectangle((p(x), p(ty), p(x + wd), p(ty + h)), p(ro), fill=255, corners=right)
    d.rounded_rectangle((p(x + t), p(ty + t), p(x + wd - t), p(ty + h - t)), p(ro - t), fill=0, corners=right)

    for m, colour in ((e, gray), (z, red), (dd, gray)):
        shadow(img, m, 6, 8, 50)
        fill(img, m, colour)

    return img.resize((1024, 1024), Image.LANCZOS)


def main():
    icon = draw()
    icon.resize((512, 512), Image.LANCZOS).save(os.path.join(HERE, "DodatekEZD.png"))
    print("✓ DodatekEZD.png")
    if not shutil.which("iconutil"):
        print("⚠  iconutil not found (macOS only) – DodatekEZD.icns not rebuilt.")
        return
    with tempfile.TemporaryDirectory() as tmp:
        iconset = os.path.join(tmp, "DodatekEZD.iconset")
        os.mkdir(iconset)
        for size in (16, 32, 128, 256, 512):
            icon.resize((size, size), Image.LANCZOS).save(os.path.join(iconset, f"icon_{size}x{size}.png"))
            icon.resize((size * 2, size * 2), Image.LANCZOS).save(os.path.join(iconset, f"icon_{size}x{size}@2x.png"))
        subprocess.run(["iconutil", "-c", "icns", iconset, "-o", os.path.join(HERE, "DodatekEZD.icns")], check=True)
    print("✓ DodatekEZD.icns")


if __name__ == "__main__":
    main()
