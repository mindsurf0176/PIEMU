#!/usr/bin/env python3
"""Generate PIEMU's original art with Pillow and ReportLab."""

import json
from pathlib import Path

from PIL import Image, ImageDraw
from reportlab.lib.colors import HexColor
from reportlab.pdfgen import canvas


APP = Path(__file__).resolve().parents[2] / "App"
DIRECTIONS = ("up", "down", "left", "right")
INK, PANEL, COBALT, AMBER = "#0F141D", "#171F2C", "#6290FF", "#F5A623"


def frame(x, y, width, height):
    return dict(x=x, y=y, width=width, height=height)


class Drawing:
    """Draw in the same top-left coordinate system as the skin JSON."""

    def __init__(self, path, width, height):
        self.pdf = canvas.Canvas(str(path), pagesize=(width, height), invariant=True)
        self.pdf.setTitle(path.stem)
        self.pdf.setAuthor("PIEMU")
        self.height = height

    def rounded(self, x, y, width, height, radius, fill, stroke, alpha=1):
        self.pdf.setFillColor(HexColor(fill), alpha=alpha)
        self.pdf.setStrokeColor(HexColor(stroke), alpha=min(1, alpha + 0.2))
        self.pdf.setLineWidth(0.9)
        self.pdf.roundRect(x, self.height - y - height, width, height, radius, fill=1, stroke=1)

    def line(self, points, color, width=1.5, close=False, fill=False, alpha=1):
        path = self.pdf.beginPath()
        x, y = points[0]
        path.moveTo(x, self.height - y)
        for x, y in points[1:]:
            path.lineTo(x, self.height - y)
        if close:
            path.close()
        self.pdf.setStrokeColor(HexColor(color), alpha=alpha)
        self.pdf.setFillColor(HexColor(color), alpha=alpha)
        self.pdf.setLineCap(1)
        self.pdf.setLineJoin(1)
        self.pdf.setLineWidth(width)
        self.pdf.drawPath(path, fill=fill, stroke=not fill)

    def save(self):
        self.pdf.showPage()
        self.pdf.save()


def draw_bezel(path, width, height, screens):
    d = Drawing(path, width, height)
    mask = d.pdf.beginPath()
    mask.roundRect(5, 5, width - 10, height - 10, 25)
    openings = []
    for screen in screens:
        x, y, w, h = screen["outputFrame"].values()
        opening = (x, height - y - h, w, h)
        mask.rect(*opening)
        openings.append(opening)
    d.pdf.saveState()
    d.pdf.clipPath(mask, stroke=0, fill=0, fillMode=0)
    d.rounded(5, 5, width - 10, height - 10, 25, INK, "#3A4A62")
    d.rounded(11, 11, width - 22, height - 22, 20, PANEL, "#243249")
    for x, y, w, h in openings:
        d.rounded(x - 7, height - y - h - 7, w + 14, h + 14, 7, "#090E17", "#374965")
    y = (screens[0]["outputFrame"]["y"] + screens[0]["outputFrame"]["height"]
         + screens[1]["outputFrame"]["y"]) / 2
    d.line([(width / 2 - 13, y), (width / 2 + 13, y)], COBALT, 1.6)
    d.pdf.restoreState()
    d.save()


CONTROL_LABELS = {
    "a": "A", "b": "B", "x": "X", "y": "Y",
    "l": "L", "r": "R", "zl": "ZL", "zr": "ZR",
    "select": "SELECT", "start": "START",
}
ACTION_ICONS = {
    "menu": [[(20, 17), (36, 17)], [(20, 22), (36, 22)], [(20, 27), (36, 27)]],
    "quicksave": [[(28, 14), (28, 24)], [(24, 20), (28, 24), (32, 20)],
                  [(21, 25), (21, 30), (35, 30), (35, 25)]],
    "quickload": [[(28, 25), (28, 15)], [(24, 19), (28, 15), (32, 19)],
                  [(21, 25), (21, 30), (35, 30), (35, 25)]],
    "fastforward": [[(19, 15), (27, 22), (19, 29)], [(29, 15), (37, 22), (29, 29)]],
}


def draw_controls(folder, flex):
    fill = "#202C40" if flex else "#24334A"
    alpha = 0.66 if flex else 1
    rim = "#6D84A6" if flex else "#485D7B"
    white = "#F4F6FA"
    for name in (*CONTROL_LABELS, *ACTION_ICONS):
        face = name in ("a", "b", "x", "y")
        width = 44 if face else 56
        d = Drawing(folder / f"{name}.pdf", width, 44)
        d.rounded(2, 2, width - 4, 40, 20 if face else 10, fill, rim, alpha)
        if name in CONTROL_LABELS:
            label = CONTROL_LABELS[name]
            size = 14 if len(label) < 3 else 8
            d.pdf.setFont("Helvetica-Bold", size)
            d.pdf.setFillColor(HexColor(white), alpha=1)
            d.pdf.drawCentredString(width / 2, 22 - size * 0.35, label)
        else:
            for points in ACTION_ICONS[name]:
                d.line(points, AMBER if name == "fastforward" else white, 1.8)
        d.save()

    d = Drawing(folder / "dpad.pdf", 84, 84)
    d.rounded(2, 2, 80, 80, 40, INK, rim, alpha)
    d.line([(30, 8), (54, 8), (54, 30), (76, 30), (76, 54), (54, 54),
            (54, 76), (30, 76), (30, 54), (8, 54), (8, 30), (30, 30)],
           fill, close=True, fill=True, alpha=alpha)
    for points in [[(38, 21), (42, 17), (46, 21)], [(38, 63), (42, 67), (46, 63)],
                   [(21, 38), (17, 42), (21, 46)], [(63, 38), (67, 42), (63, 46)]]:
        d.line(points, white)
    d.save()

    for name, size, cap in [("circle", 64, 38), ("cstick", 48, 26)]:
        d = Drawing(folder / f"{name}-well.pdf", size, size)
        d.rounded(2, 2, size - 4, size - 4, size / 2 - 2, INK, rim, alpha)
        d.save()
        d = Drawing(folder / f"{name}-cap.pdf", cap, cap)
        d.rounded(2, 2, cap - 4, cap - 4, cap / 2 - 2, fill, rim, alpha)
        d.line([(cap * 0.38, cap / 2), (cap * 0.62, cap / 2)],
               COBALT if name == "circle" else AMBER, 1.7)
        d.save()


def screen(x, y, width, touch):
    height = width * (3 / 4 if touch else 3 / 5)
    return {
        "inputFrame": frame(0, 240 if touch else 0, 320 if touch else 400, 240),
        "outputFrame": frame(x - width / 2, y, width, height),
        "isTouchScreen": touch,
    }


# Mapping sizes mirror the available screen proportions for each device family.
# Each layout gives screen widths, top inset, control row and shortcut row.
PORTRAIT = {
    ("iphone", "standard"): (375, 667, 315, 224, 24, 401, 618),
    ("iphone", "edgeToEdge"): (393, 852, 350, 252, 72, 501, 752),
    ("ipad", "standard"): (768, 1024, 520, 380, 54, 692, 945),
}
LANDSCAPE = {
    ("iphone", "standard"): (667, 375, 250, 168, 15, 44, 308),
    ("iphone", "edgeToEdge"): (852, 393, 275, 168, 20, 44, 327),
    ("ipad", "standard"): (1024, 768, 540, 424, 25, 227, 692),
}


def representation(folder, device, style, orientation, flex):
    portrait = orientation == "portrait"
    dimensions = PORTRAIT if portrait else LANDSCAPE
    width, height, top_width, bottom_width, top_y, control_y, shortcut_y = dimensions[device, style]
    top = screen(width / 2, top_y, top_width, False)
    bottom_y = top_y + top["outputFrame"]["height"] + (0 if flex else 14)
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
        row = control_y + (122 if device == "ipad" else 111)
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
    image.paste(PANEL, (0, 0, size, size), halo.point(lambda value: 255 - value))

    for outer, inner, color in [(upper, upper_window, COBALT), (lower, lower_window, "#3B6EF5")]:
        mask = Image.new("L", image.size)
        draw = ImageDraw.Draw(mask)
        draw.polygon([(x * size / 100, y * size / 100) for x, y in outer], fill=255)
        draw.polygon([(x * size / 100, y * size / 100) for x, y in inner], fill=0)
        image.paste(color, (0, 0, size, size), mask)

    path = APP / "Resources/Assets.xcassets/AppIcon.appiconset/icon-1024.png"
    image.resize((1024, 1024), Image.Resampling.LANCZOS).save(path, optimize=True)


if __name__ == "__main__":
    generate_skin("piemu-classic", "PIEMU 클래식", flex=False)
    generate_skin("piemu-minimal-flex", "PIEMU 미니멀 FLEX", flex=True)
    generate_icon()
