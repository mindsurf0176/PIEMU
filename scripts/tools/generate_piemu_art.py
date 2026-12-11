#!/usr/bin/env python3
"""Generate PIEMU's original Tactile Handheld vector skins and app icon."""

import json
from pathlib import Path

from PIL import Image, ImageDraw
from reportlab.lib.colors import HexColor
from reportlab.pdfgen import canvas


APP = Path(__file__).resolve().parents[2] / "App"
DIRECTIONS = ("up", "down", "left", "right")

# Tactile Handheld palette (matches Theme.swift dark hardware tokens)
INK = "#0B0D12"
DECK = "#141821"
SURFACE = "#1C2230"
CAP = "#232B3D"
CAP_HI = "#323D54"
RIM = "#3D4B66"
RIM_FLEX = "#7E94B8"
COBALT = "#4D8BFF"
AMBER = "#FBBF24"
EMERALD = "#34D399"
SLATE_WHITE = "#F3F6FA"
MUTED = "#8A99B3"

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
    mask.roundRect(4, 4, width - 8, height - 8, 26)
    openings = []
    for scr in screens:
        x, y, w, h = scr["outputFrame"].values()
        opening = (x, height - y - h, w, h)
        mask.rect(*opening)
        openings.append((x, y, w, h))
    d.pdf.saveState()
    d.pdf.clipPath(mask, stroke=0, fill=0, fillMode=0)

    # Outer chassis shell + inner matte deck
    d.rounded(4, 4, width - 8, height - 8, 26, INK, "#2A3448", line_width=1.0)
    d.rounded(10, 10, width - 20, height - 20, 21, DECK, "#20293A", line_width=0.8)

    # Subtle recessed display glass bezels
    for x, y, w, h in openings:
        d.rounded(x - 7, y - 7, w + 14, h + 14, 9, "#06080C", "#2C384F", line_width=1.0)
        d.rounded(x - 3, y - 3, w + 6, h + 6, 5, "#040609", "#1B2332", line_width=0.6)

    # Subtle speaker grille dots flanking the top screen when room allows
    tx, ty, tw, th = openings[0]
    if tx > 24:
        for side_x in (tx - 15, tx + tw + 15):
            for dy in (-14, -7, 0, 7, 14):
                d.circle(side_x, ty + th / 2 + dy, 1.35, fill="#2A3448")

    # Precision hardware fold LED pill between top & bottom screens
    mid_y = (openings[0][1] + openings[0][3] + openings[1][1]) / 2
    d.rounded(width / 2 - 18, mid_y - 1.5, 36, 3.0, 1.5, COBALT, alpha=0.85)
    d.circle(width / 2 + 26, mid_y, 2.0, fill=AMBER, alpha=0.85)

    d.pdf.restoreState()
    d.save()


CONTROL_LABELS = {
    "a": "A", "b": "B", "x": "X", "y": "Y",
    "l": "L", "r": "R", "zl": "ZL", "zr": "ZR",
    "select": "SELECT", "start": "START",
}
ACTION_ICONS = {
    "menu": [[(20, 17), (36, 17)], [(20, 22), (36, 22)], [(20, 27), (36, 27)]],
    "quicksave": [[(28, 13.5), (28, 24)], [(24, 20), (28, 24), (32, 20)],
                  [(21, 25), (21, 30), (35, 30), (35, 25)]],
    "quickload": [[(28, 24.5), (28, 14)], [(24, 18), (28, 14), (32, 18)],
                  [(21, 25), (21, 30), (35, 30), (35, 25)]],
    "fastforward": [[(19.5, 15.5), (27, 22), (19.5, 28.5)], [(28.5, 15.5), (36, 22), (28.5, 28.5)]],
}


def draw_controls(folder, flex):
    base_fill = "#18202E" if flex else CAP
    well_fill = "#0D1119" if flex else "#0F141E"
    alpha = 0.56 if flex else 1.0
    rim = RIM_FLEX if flex else RIM

    for name in (*CONTROL_LABELS, *ACTION_ICONS):
        face = name in FACE_RINGS
        width = 44 if face else 56
        d = Drawing(folder / f"{name}.pdf", width, 44)

        if face:
            # Sculpted circular tactile button: shadow well -> raised cap -> subtle accent ring
            d.circle(22, 22.8, 20.0, fill="#05070A", alpha=alpha * 0.75)
            d.circle(22, 22.0, 19.6, fill=base_fill, stroke=rim, alpha=alpha,
                     stroke_alpha=0.75 if flex else 0.9, line_width=1.0)
            d.circle(22, 21.4, 17.0, fill=CAP_HI if not flex else "#253147", alpha=alpha * 0.45)
            d.circle(22, 22.0, 16.0, fill=None, stroke=FACE_RINGS[name],
                     stroke_alpha=0.82 if flex else 0.92, line_width=1.35)
        else:
            # Pill / shoulder tactile key with recessed well and crisp specular border
            d.rounded(2, 3.0, width - 4, 39.2, 11, "#05070A", alpha=alpha * 0.65)
            d.rounded(2, 2.0, width - 4, 39.2, 11, base_fill, rim, alpha=alpha,
                      stroke_alpha=0.72 if flex else 0.9, line_width=0.95)
            d.rounded(3.5, 3.2, width - 7, 16, 8, CAP_HI, alpha=alpha * 0.22)

        if name in CONTROL_LABELS:
            label = CONTROL_LABELS[name]
            size = 14 if face else (12.5 if len(label) <= 2 else 7.8)
            d.pdf.setFont("Helvetica-Bold", size)
            d.pdf.setFillColor(HexColor(SLATE_WHITE), alpha=0.96)
            d.pdf.drawCentredString(width / 2, 22 - size * 0.35, label)
        else:
            icon_color = AMBER if name == "fastforward" else (COBALT if name == "menu" else SLATE_WHITE)
            for points in ACTION_ICONS[name]:
                d.line(points, icon_color, 1.85, alpha=0.96)
        d.save()

    # Tactile D-Pad: recessed dish + sculpted cross + concave center dimple + crisp directional chevrons
    d = Drawing(folder / "dpad.pdf", 84, 84)
    d.circle(42, 42, 40, fill=well_fill, stroke=rim, alpha=alpha * 0.85,
             stroke_alpha=0.55 if flex else 0.75, line_width=0.9)
    cross_pts = [
        (30, 8), (54, 8), (54, 30), (76, 30), (76, 54), (54, 54),
        (54, 76), (30, 76), (30, 54), (8, 54), (8, 30), (30, 30),
    ]
    d.line([(x, y + 1.2) for x, y in cross_pts], "#05070A", width=0.5, close=True, fill=True, alpha=alpha * 0.6)
    d.line(cross_pts, base_fill, width=1.0, close=True, fill=True, alpha=alpha, stroke_color=rim)
    # Center concave pivot dish
    d.circle(42, 42, 7.5, fill=well_fill, stroke=CAP_HI, alpha=alpha * 0.9, stroke_alpha=0.55, line_width=0.7)
    for points in [[(38, 20.5), (42, 16), (46, 20.5)], [(38, 63.5), (42, 68), (46, 63.5)],
                   [(20.5, 38), (16, 42), (20.5, 46)], [(63.5, 38), (68, 42), (63.5, 46)]]:
        d.line(points, SLATE_WHITE, width=1.7, alpha=0.92)
    d.save()

    # Sculpted Circle Pad & C-Stick with concentric grip rings
    for name, size, cap, accent in [("circle", 64, 38, COBALT), ("cstick", 48, 26, AMBER)]:
        c = size / 2
        d = Drawing(folder / f"{name}-well.pdf", size, size)
        d.circle(c, c, c - 2, fill=well_fill, stroke=rim, alpha=alpha * 0.85,
                 stroke_alpha=0.6 if flex else 0.85, line_width=1.0)
        d.circle(c, c, c - 7, fill=None, stroke=CAP_HI, stroke_alpha=0.35, line_width=0.7)
        d.save()

        cc = cap / 2
        d = Drawing(folder / f"{name}-cap.pdf", cap, cap)
        d.circle(cc, cc + 0.8, cc - 1.8, fill="#05070A", alpha=alpha * 0.65)
        d.circle(cc, cc, cc - 2.0, fill=base_fill, stroke=rim, alpha=alpha,
                 stroke_alpha=0.85, line_width=1.0)
        d.circle(cc, cc, cc - 5.2, fill=CAP_HI, alpha=alpha * 0.42)
        d.circle(cc, cc, cc - 7.0, fill=None, stroke=accent,
                 stroke_alpha=0.88 if flex else 0.95, line_width=1.35)
        d.save()


def screen(x, y, width, touch):
    height = width * (3 / 4 if touch else 3 / 5)
    return {
        "inputFrame": frame(0, 240 if touch else 0, 320 if touch else 400, 240),
        "outputFrame": frame(x - width / 2, y, width, height),
        "isTouchScreen": touch,
    }


# Mapping sizes mirror available screen proportions for each device family.
# Tuned for crisp, larger screens on modern edge-to-edge iPhones (e.g., iPhone 16 Pro).
PORTRAIT = {
    ("iphone", "standard"): (375, 667, 316, 224, 20, 400, 620),
    ("iphone", "edgeToEdge"): (393, 852, 362, 256, 64, 502, 756),
    ("ipad", "standard"): (768, 1024, 536, 384, 50, 694, 946),
}
LANDSCAPE = {
    ("iphone", "standard"): (667, 375, 254, 170, 14, 44, 308),
    ("iphone", "edgeToEdge"): (852, 393, 286, 172, 18, 44, 328),
    ("ipad", "standard"): (1024, 768, 548, 424, 24, 227, 692),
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

    def button(name, x, y, w=56, h=44):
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
        button(name, x, control_y + 22, 52)
    item(left, row, 84 * scale, 84 * scale, dict(zip(DIRECTIONS, DIRECTIONS)), "dpad")
    for name, dx, dy in [("x", 0, -1), ("b", 0, 1), ("y", -1, 0), ("a", 1, 0)]:
        button(name, right + dx * 44 * scale, row + dy * 44 * scale, 44 * scale, 44 * scale)
    stick("circle", left + (24 if portrait else 0), stick_y, 64 * scale, 38 * scale, "leftThumbstick")
    stick("cstick", right - (55 * scale if portrait else 0), stick_y, 48 * scale, 26 * scale, "rightThumbstick")

    shortcuts = ("select", "quickload", "menu", "quicksave", "fastforward", "start")
    shortcut_width = 48 if width < 400 else 56
    for index, name in enumerate(shortcuts):
        x = width / 2 + (index - 2.5) * (shortcut_width + 6)
        button(name, x, shortcut_y + 22, shortcut_width)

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
    # The fold and negative spaces are shared with PIEMULogoMark.
    upper = [(14, 23), (86, 15), (80, 47), (20, 47)]
    upper_window = [(25, 31), (75, 25), (72, 38), (28, 38)]
    lower = [(20, 53), (80, 53), (86, 77), (14, 85)]
    lower_window = [(28, 62), (73, 62), (75, 70), (25, 75)]
    size = 2048
    image = Image.new("RGB", (size, size), INK)
    halo = Image.radial_gradient("L").resize((size, size), Image.Resampling.BICUBIC)
    image.paste("#1B2740", (0, 0, size, size), halo.point(lambda value: max(0, 235 - value)))

    for outer, inner, color in [(upper, upper_window, COBALT), (lower, lower_window, "#1E63F5")]:
        mask = Image.new("L", image.size)
        draw = ImageDraw.Draw(mask)
        draw.polygon([(x * size / 100, y * size / 100) for x, y in outer], fill=255)
        draw.polygon([(x * size / 100, y * size / 100) for x, y in inner], fill=0)
        image.paste(color, (0, 0, size, size), mask)

    # Subtle warm amber hardware LED dot at the fold right
    draw_rgb = ImageDraw.Draw(image)
    dot_r = int(size * 0.017)
    dot_x, dot_y = int(size * 0.83), int(size * 0.50)
    draw_rgb.ellipse((dot_x - dot_r, dot_y - dot_r, dot_x + dot_r, dot_y + dot_r), fill=AMBER)

    path = APP / "Resources/Assets.xcassets/AppIcon.appiconset/icon-1024.png"
    image.resize((1024, 1024), Image.Resampling.LANCZOS).save(path, optimize=True)


if __name__ == "__main__":
    generate_skin("piemu-classic", "PIEMU 클래식", flex=False)
    generate_skin("piemu-minimal-flex", "PIEMU 미니멀 플렉스", flex=True)
    generate_icon()
    print("Generated PIEMU skins and app icon.")
