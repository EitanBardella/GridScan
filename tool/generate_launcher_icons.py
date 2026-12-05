"""Genera los íconos Android de GridScan (cubo isométrico con núcleo hexagonal).

Misma geometría que `lib/presentation/widgets/gridscan_logo.dart`.
Uso (requiere Pillow):  python tool/generate_launcher_icons.py
"""

import math
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
RES = ROOT / "android" / "app" / "src" / "main" / "res"

NAVY = (0x0A, 0x14, 0x26, 255)
TOP = (0x8A, 0xB4, 0xD8, 255)
LEFT = (0x4E, 0x7F, 0xA8, 255)
RIGHT = (0x2C, 0x52, 0x78, 255)
WHITE = (255, 255, 255, 255)

SS = 4  # supersampling para bordes suaves

# Tamaños: legacy 48 dp, adaptativo 108 dp.
DENSITIES = {"mdpi": 1, "hdpi": 1.5, "xhdpi": 2, "xxhdpi": 3, "xxxhdpi": 4}

# Proporciones (relativas al lado del lienzo) compartidas con el widget.
CORE_RATIO = 0.36  # radio del núcleo hexagonal respecto al del cubo


def hexagon(cx, cy, r):
    """Hexágono con vértice arriba (orden: arriba, sup-der, inf-der, abajo, inf-izq, sup-izq)."""
    pts = []
    for k in range(6):
        a = math.radians(-90 + 60 * k)
        pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    return pts


def draw_cube(draw, size, cube_r, colors=(TOP, LEFT, RIGHT), core=NAVY):
    c = size / 2
    t, ur, lr, b, ll, ul = hexagon(c, c, cube_r)
    center = (c, c)
    draw.polygon([t, ur, center, ul], fill=colors[0])
    draw.polygon([ul, center, b, ll], fill=colors[1])
    draw.polygon([center, ur, lr, b], fill=colors[2])
    draw.polygon(hexagon(c, c, cube_r * CORE_RATIO), fill=core)


def render(px, *, background, cube_scale, radius_scale=0.0, mono=False):
    big = px * SS
    im = Image.new("RGBA", (big, big), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    if background:
        d.rounded_rectangle([0, 0, big - 1, big - 1], radius=big * radius_scale, fill=NAVY)
    if mono:
        # Silueta para íconos temáticos (Android 13+): núcleo transparente.
        draw_cube(d, big, big * cube_scale, colors=(WHITE, WHITE, WHITE), core=(0, 0, 0, 0))
    else:
        draw_cube(d, big, big * cube_scale)
    return im.resize((px, px), Image.LANCZOS)


def main():
    for name, k in DENSITIES.items():
        folder = RES / f"mipmap-{name}"
        folder.mkdir(parents=True, exist_ok=True)
        legacy = round(48 * k)
        adaptive = round(108 * k)
        # Legacy: fondo redondeado + cubo grande.
        render(legacy, background=True, cube_scale=0.34, radius_scale=0.22).save(folder / "ic_launcher.png")
        # Redondo (launchers que lo piden): círculo navy.
        rnd = render(legacy, background=False, cube_scale=0.32)
        mask = Image.new("L", (legacy * SS, legacy * SS), 0)
        ImageDraw.Draw(mask).ellipse([0, 0, legacy * SS - 1, legacy * SS - 1], fill=255)
        bg = Image.new("RGBA", rnd.size, NAVY)
        bg.putalpha(mask.resize(rnd.size, Image.LANCZOS))
        bg.alpha_composite(rnd)
        bg.save(folder / "ic_launcher_round.png")
        # Adaptativo: el cubo cabe en la zona segura (66/108 dp).
        render(adaptive, background=False, cube_scale=0.25).save(folder / "ic_launcher_foreground.png")
        render(adaptive, background=False, cube_scale=0.25, mono=True).save(folder / "ic_launcher_monochrome.png")

    anydpi = RES / "mipmap-anydpi-v26"
    anydpi.mkdir(exist_ok=True)
    xml = """<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/ic_launcher_background" />
    <foreground android:drawable="@mipmap/ic_launcher_foreground" />
    <monochrome android:drawable="@mipmap/ic_launcher_monochrome" />
</adaptive-icon>
"""
    (anydpi / "ic_launcher.xml").write_text(xml, encoding="utf-8")
    (anydpi / "ic_launcher_round.xml").write_text(xml, encoding="utf-8")
    (RES / "values" / "ic_launcher_background.xml").write_text(
        '<?xml version="1.0" encoding="utf-8"?>\n<resources>\n'
        '    <color name="ic_launcher_background">#0A1426</color>\n</resources>\n',
        encoding="utf-8",
    )
    # Vista previa de alta resolución (Play Store / documentación).
    preview = ROOT / "tool" / "gridscan_logo_512.png"
    render(512, background=True, cube_scale=0.34, radius_scale=0.22).save(preview)
    print("Íconos generados en", RES)


if __name__ == "__main__":
    main()
