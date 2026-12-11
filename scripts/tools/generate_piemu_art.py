#!/usr/bin/env python3
"""Generate PIEMU 2.0 Anodized Unibody & Phantom Glass vector skins and app icon."""

import json
from pathlib import Path

from PIL import Image, ImageDraw
from reportlab.lib.colors import HexColor
from reportlab.pdfgen import canvas


APP = Path(__file__).resolve().parents[2] / "App"
DIRECTIONS = ("up", "down", "left", "right")

# PIEMU 2.0 Hardware Palette (Anodized Obsidian Titanium + Electric Cobalt + Amber LED)
INK = "#080A0F"
DECK = "#121620"
SURFACE = "#1A202E"
CAP = "#21293B"
CAP_HI = "#33405C"
RIM = "#3D4C69"
RIM_FLEX = "#8EA8CF"
COBALT = "#4E8BFF"
AMBER = "#FBBF24"
EMERALD = "#34D399"
SLATE_WHITE = "#F5F8FC"

FACE_RINGS = {
    "a": COBALT,
    "b": AMBER,
    "x": EMERALD,
    "y": "#CBD5E1",
}


def frame(x, y, width, height):
    return dict(x=x, y=y, width=width, height=height)


class Drawing:
    """Draw in the same top-left coordinate system as the skin JSON."""

    def __init__(self, path, width, height):
        self.pdf = canvas.Canvas(str(path), pagesize=(width, height), invariant=True)
        self.pdf.setTitle(path.stem)
        self.pdf.setAuthor("PIEMU")
        self.height = height

    def rounded(self, x, y, width, height, radius, fill, stroke=None, alpha=1.0,
                stroke_alpha=None, line_width=0.9):
        has_fill = fill is not None
        has_stroke = stroke is not None
        if has_fill:
            self.pdf.setFillColor(HexColor(fill), alpha=alpha)
        if has_stroke:
            sa = min(1.0, alpha + 0.2) if stroke_alpha is None else stroke_alpha
            self.pdf.setStrokeColor(HexColor(stroke), alpha=sa)
            self.pdf.setLineWidth(line_width)
        self.pdf.roundRect(x, self.height - y - height, width, height, radius,
                           fill=1 if has_fill else 0, stroke=1 if has_stroke else 0)

    def circle(self, cx, cy, r, fill=None, stroke=None, alpha=1.0, stroke_alpha=None, line_width=0.9):
        has_fill = fill is not None
        has_stroke = stroke is not None
        if has_fill:
            self.pdf.setFillColor(HexColor(fill), alpha=alpha)
        if has_stroke:
            sa = min(1.0, alpha + 0.2) if stroke_alpha is None else stroke_alpha
            self.pdf.setStrokeColor(HexColor(stroke), alpha=sa)
            self.pdf.setLineWidth(line_width)
        self.pdf.circle(cx, self.height - cy, r, fill=1 if has_fill else 0, stroke=1 if has_stroke else 0)

    def line(self, points, color, width=1.6, close=False, fill=False, alpha=1.0, stroke_color=None):
        path = self.pdf.beginPath()
        x, y = points[0]
        path.moveTo(x, self.height - y)
        for x, y in points[1:]:
            path.lineTo(x, self.height - y)
        if close:
            path.close()
        self.pdf.setStrokeColor(HexColor(stroke_color or color), alpha=alpha)
        self.pdf.setFillColor(HexColor(color), alpha=alpha)
        self.pdf.setLineCap(1)
        self.pdf.setLineJoin(1)
        self.pdf.setLineWidth(width)
        self.pdf.drawPath(path, fill=1 if fill else 0, stroke=1 if (not fill or stroke_color) else 0)

    def save(self):
        self.pdf.showPage()
        self.pdf.save()


def draw_bezel(path, width, height, screens):
    d = Drawing(path, width, height)
    mask = d.pdf.beginPath()
    mask.roundRect(4, 4, width - 8, height - 8, 28)
    openings = []
    for scr in screens:
        x, y, w, h = scr["outputFrame"].values()
        opening = (x, height - y - h, w, h)
        mask.rect(*opening)
        openings.append((x, y, w, h))
    d.pdf.saveState()
    d.pdf.clipPath(mask, stroke=0, fill=0, fillMode=0)

    # Anodized titanium-obsidian outer unibody + chamfered matte deck
    d.rounded(4, 4, width - 8, height - 8, 28, INK, "#35435E", line_width=1.05)
    d.rounded(9, 9, width - 18, height - 18, 23, DECK, "#232D42", line_width=0.85)
    # Subtle upper metallic specular highlight line
    d.line([(28, 10.5), (width - 28, 10.5)], "#5A719C", width=0.8, alpha=0.45)

    # Precision recessed display bays with crisp chamfered glass rims
    for x, y, w, h in openings:
        d.rounded(x - 7, y - 7, w + 14, h + 14, 10, "#05070B", "#313F59", line_width=1.0)
        d.rounded(x - 3, y - 3, w + 6, h + 6, 5.5, "#030408", "#1B2436", line_width=0.6)

    # Micro-machined stereo speaker dots flanking the upper screen when wide enough
    tx, ty, tw, th = openings[0]
    if tx > 24:
        for side_x in (tx - 15, tx + tw + 15):
            for dy in (-14, -7, 0, 7, 14):
                d.circle(side_x, ty + th / 2 + dy, 1.3, fill="#2F3B52")

    # Signature fold bar + cobalt status line + amber power LED
    mid_y = (openings[0][1] + openings[0][3] + openings[1][1]) / 2
    d.rounded(width / 2 - 20, mid_y - 1.4, 40, 2.8, 1.4, COBALT, alpha=0.90)
    d.circle(width / 2 + 28, mid_y, 2.1, fill=AMBER, alpha=0.92)

    d.pdf.restoreState()
    d.save()


CONTROL_LABELS = {
    "a": "A", "b": "B", "x": "X", "y": "Y",
    "l": "L", "r": "R", "zl": "ZL", "zr": "ZR",
    "select": "SELECT", "start": "START",
}
SHORTCUT_NAMES = ("select", "quickload", "menu", "quicksave", "fastforward", "start")
ACTION_ICONS = {
    "menu": [[(21, 11), (35, 11)], [(21, 15), (35, 15)], [(21, 19), (35, 19)]],
    "quicksave": [[(28, 7.5), (28, 17)], [(24.5, 13.5), (28, 17), (31.5, 13.5)],
                  [(21.5, 18), (21.5, 22), (34.5, 22), (34.5, 18)]],
    "quickload": [[(28, 17.5), (28, 8)], [(24.5, 11.5), (28, 8), (31.5, 11.5)],
                  [(21.5, 18), (21.5, 22), (34.5, 22), (34.5, 18)]],
    "fastforward": [[(20, 9.5), (27, 15), (20, 20.5)], [(28.5, 9.5), (35.5, 15), (28.5, 20.5)]],
}


def draw_controls(folder, flex):
    # Phantom Glass (flex) uses ultra-clean low-opacity glass so gameplay stays unobstructed;
    # Anodized Unibody (classic) uses sculpted metallic-domed tactile caps.
    base_fill = "#121824" if flex else CAP
    well_fill = "#090D14" if flex else "#0D121C"
    alpha = 0.30 if flex else 1.0
    rim = RIM_FLEX if flex else RIM
    stroke_a = 0.72 if flex else 0.92

    for name in (*CONTROL_LABELS, *ACTION_ICONS):
        face = name in FACE_RINGS
        shortcut = name in SHORTCUT_NAMES
        width = 44 if face else 56
        height = 44 if face else (30 if shortcut else 40)
        d = Drawing(folder / f"{name}.pdf", width, height)

        if face:
            if not flex:
                d.circle(22, 23.0, 20.2, fill="#04060A", alpha=0.80)
            d.circle(22, 22.0, 19.6, fill=base_fill, stroke=rim, alpha=alpha,
                     stroke_alpha=stroke_a, line_width=0.95)
            if not flex:
                d.circle(22, 21.1, 16.8, fill=CAP_HI, alpha=0.45)
            d.circle(22, 22.0, 16.2, fill=None, stroke=FACE_RINGS[name],
                     stroke_alpha=0.88 if flex else 0.96, line_width=1.35)
        elif shortcut:
            # Sleek precision utility capsule
            r = (height - 4) / 2
            if not flex:
                d.rounded(2, 3.0, width - 4, height - 4, r, "#04060A", alpha=0.65)
            d.rounded(2, 2.0, width - 4, height - 4, r, base_fill, rim, alpha=alpha,
                      stroke_alpha=stroke_a, line_width=0.9)
            if not flex:
                d.rounded(4, 3.2, width - 8, 9.5, r * 0.65, CAP_HI, alpha=0.26)
        else:
            # Sculpted shoulder triggers (L / R / ZL / ZR)
            if not flex:
                d.rounded(2, 3.0, width - 4, height - 4, 12, "#04060A", alpha=0.70)
            d.rounded(2, 2.0, width - 4, height - 4, 12, base_fill, rim, alpha=alpha,
                      stroke_alpha=stroke_a, line_width=0.95)
            if not flex:
                d.rounded(3.5, 3.2, width - 7, 13, 8, CAP_HI, alpha=0.25)

        if name in CONTROL_LABELS:
            label = CONTROL_LABELS[name]
            size = 14 if face else (12.0 if len(label) <= 2 else 7.4)
            d.pdf.setFont("Helvetica-Bold", size)
            d.pdf.setFillColor(HexColor(SLATE_WHITE), alpha=0.96)
            d.pdf.drawCentredString(width / 2, height / 2 - size * 0.35, label)
        else:
            icon_color = AMBER if name == "fastforward" else (COBALT if name == "menu" else SLATE_WHITE)
            for points in ACTION_ICONS[name]:
                d.line(points, icon_color, 1.8, alpha=0.96)
        d.save()

    # Sculpted D-Pad: recessed dish + precision cross + concave center dimple + crisp chevrons
    d = Drawing(folder / "dpad.pdf", 84, 84)
    d.circle(42, 42, 40, fill=well_fill, stroke=rim, alpha=alpha * 0.80,
             stroke_alpha=0.50 if flex else 0.78, line_width=0.85)
    cross_pts = [
        (30, 8), (54, 8), (54, 30), (76, 30), (76, 54), (54, 54),
        (54, 76), (30, 76), (30, 54), (8, 54), (8, 30), (30, 30),
    ]
    if not flex:
        d.line([(x, y + 1.3) for x, y in cross_pts], "#04060A", width=0.5, close=True, fill=True, alpha=0.65)
    d.line(cross_pts, base_fill, width=1.0, close=True, fill=True, alpha=alpha * (1.25 if flex else 1.0),
           stroke_color=rim)
    d.circle(42, 42, 7.2, fill=well_fill, stroke=CAP_HI, alpha=alpha * 0.9, stroke_alpha=0.55, line_width=0.7)
    for points in [[(38, 20.5), (42, 16), (46, 20.5)], [(38, 63.5), (42, 68), (46, 63.5)],
                   [(20.5, 38), (16, 42), (20.5, 46)], [(63.5, 38), (68, 42), (63.5, 46)]]:
        d.line(points, SLATE_WHITE, width=1.7, alpha=0.94)
    d.save()

    # Knurled Circle Pad & C-Stick with concentric grip rings
    for name, size, cap, accent in [("circle", 64, 38, COBALT), ("cstick", 48, 26, AMBER)]:
        c = size / 2
        d = Drawing(folder / f"{name}-well.pdf", size, size)
        d.circle(c, c, c - 2, fill=well_fill, stroke=rim, alpha=alpha * 0.80,
                 stroke_alpha=0.58 if flex else 0.85, line_width=0.95)
        d.circle(c, c, c - 7.5, fill=None, stroke=CAP_HI, stroke_alpha=0.32, line_width=0.65)
        d.save()

        cc = cap / 2
        d = Drawing(folder / f"{name}-cap.pdf", cap, cap)
        if not flex:
            d.circle(cc, cc + 0.9, cc - 1.8, fill="#04060A", alpha=0.70)
        d.circle(cc, cc, cc - 2.0, fill=base_fill, stroke=rim, alpha=min(1.0, alpha * (1.45 if flex else 1.0)),
                 stroke_alpha=0.86, line_width=1.0)
        if not flex:
            d.circle(cc, cc, cc - 4.8, fill=CAP_HI, alpha=0.42)
        d.circle(cc, cc, cc - 6.6, fill=None, stroke=accent,
                 stroke_alpha=0.90 if flex else 0.96, line_width=1.35)
        d.circle(cc, cc, cc - 10.0, fill=None, stroke=SLATE_WHITE,
                 stroke_alpha=0.22, line_width=0.55)
        d.save()


def screen(x, y, width, touch):
    height = width * (3 / 4 if touch else 3 / 5)
    return {
        "inputFrame": frame(0, 240 if touch else 0, 320 if touch else 400, 240),
        "outputFrame": frame(x - width / 2, y, width, height),
        "isTouchScreen": touch,
    }


PORTRAIT = {
    ("iphone", "standard"): (375, 667, 316, 224, 20, 400, 626),
    ("iphone", "edgeToEdge"): (393, 852, 362, 256, 64, 502, 766),
    ("ipad", "standard"): (768, 1024, 536, 384, 50, 694, 954),
}
LANDSCAPE = {
    ("iphone", "standard"): (667, 375, 254, 170, 14, 44, 320),
    ("iphone", "edgeToEdge"): (852, 393, 286, 172, 18, 44, 340),
    ("ipad", "standard"): (1024, 768, 548, 424, 24, 227, 704),
}


def representation(folder, device, style, orientation, flex):
    portrait = orientation == "portrait"
    dimensions = PORTRAIT if portrait else LANDSCAPE
    width, height, top_width, bottom_width, top_y, control_y, shortcut_y = dimensions[device, style]
    top = screen(width / 2, top_y, top_width, False)
    bottom_y = top_y + top["outputFrame"]["height"] + (4 if flex else 14)
    bottom = screen(width / 2, bottom_y, bottom_width, True)
    screens = [top, bottom]
    items = []

    def item(x, y, w, h, inputs, asset, thumbstick=None):
        entry = {"frame": frame(x - w / 2, y - h / 2, w, h),
                 "inputs": inputs, "asset": {"normal": f"{asset}.pdf"}}
        if thumbstick:
            entry["thumbstick"] = thumbstick
        items.append(entry)

    def button(name, x, y, w=56, h=40):
        item(x, y, w, h, [name], name)

    def stick(name, x, y, size, cap, input_prefix):
        inputs = {direction: input_prefix + direction.title() for direction in DIRECTIONS}
        knob = {"name": f"{name}-cap.pdf", "width": cap, "height": cap}
        item(x, y, size, size, inputs, f"{name}-well", knob)

    scale = 1.16 if device == "ipad" else 1
    if portrait:
        left = 114 if device == "ipad" else 72
        row = control_y + (122 if device == "ipad" else 110)
        stick_y = row + (86 if height > 700 else 74)
    else:
        left = 128 if device == "ipad" else (132 if style == "edgeToEdge" else 92)
        row = control_y + 120 * scale
        stick_y = row + 97 * scale
    right = width - left

    for name, x in [("l", left - 27), ("zl", left + 29), ("r", right + 27), ("zr", right - 29)]:
        button(name, x, control_y + 20, 52, 40)
    item(left, row, 84 * scale, 84 * scale, dict(zip(DIRECTIONS, DIRECTIONS)), "dpad")
    for name, dx, dy in [("x", 0, -1), ("b", 0, 1), ("y", -1, 0), ("a", 1, 0)]:
        button(name, right + dx * 44 * scale, row + dy * 44 * scale, 44 * scale, 44 * scale)
    stick("circle", left + (24 if portrait else 0), stick_y, 64 * scale, 38 * scale, "leftThumbstick")
    stick("cstick", right - (55 * scale if portrait else 0), stick_y, 48 * scale, 26 * scale, "rightThumbstick")

    shortcut_width = 48 if width < 400 else 56
    for index, name in enumerate(SHORTCUT_NAMES):
        x = width / 2 + (index - 2.5) * (shortcut_width + 6)
        button(name, x, shortcut_y + 15, shortcut_width, 30)

    rep = {"items": items, "mappingSize": {"width": width, "height": height},
           "screens": screens, "translucent": flex}
    if not flex:
        name = f"{device}-{style}-{orientation}.pdf"
        draw_bezel(folder / name, width, height, screens)
        rep["assets"] = {"normal": name}
    return rep


def generate_skin(identifier, name, flex):
    folder = APP / "Skins" / identifier
    folder.mkdir(parents=True, exist_ok=True)
    draw_controls(folder, flex)
    info = {"identifier": identifier, "name": name, "representations": {}}
    for device, style in PORTRAIT:
        info["representations"].setdefault(device, {})[style] = {
            direction: representation(folder, device, style, direction, flex)
            for direction in ("portrait", "landscape")
        }
    (folder / "info.json").write_text(json.dumps(info, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")


def generate_icon():
    upper = [(14, 23), (86, 15), (80, 47), (20, 47)]
    upper_window = [(25, 31), (75, 25), (72, 38), (28, 38)]
    lower = [(20, 53), (80, 53), (86, 77), (14, 85)]
    lower_window = [(28, 62), (73, 62), (75, 70), (25, 75)]
    size = 2048
    image = Image.new("RGB", (size, size), INK)
    halo = Image.radial_gradient("L").resize((size, size), Image.Resampling.BICUBIC)
    image.paste("#1D2D4F", (0, 0, size, size), halo.point(lambda value: max(0, 238 - value)))

    for outer, inner, color in [(upper, upper_window, COBALT), (lower, lower_window, "#1F64F6")]:
        mask = Image.new("L", image.size)
        draw = ImageDraw.Draw(mask)
        draw.polygon([(x * size / 100, y * size / 100) for x, y in outer], fill=255)
        draw.polygon([(x * size / 100, y * size / 100) for x, y in inner], fill=0)
        image.paste(color, (0, 0, size, size), mask)

    draw_rgb = ImageDraw.Draw(image)
    dot_r = int(size * 0.018)
    dot_x, dot_y = int(size * 0.83), int(size * 0.50)
    draw_rgb.ellipse((dot_x - dot_r, dot_y - dot_r, dot_x + dot_r, dot_y + dot_r), fill=AMBER)

    path = APP / "Resources/Assets.xcassets/AppIcon.appiconset/icon-1024.png"
    image.resize((1024, 1024), Image.Resampling.LANCZOS).save(path, optimize=True)


if __name__ == "__main__":
    generate_skin("piemu-classic", "PIEMU 클래식", flex=False)
    generate_skin("piemu-minimal-flex", "PIEMU 미니멀 플렉스", flex=True)
    generate_icon()
    print("Generated PIEMU 2.0 skins and app icon.")
