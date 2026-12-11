#!/usr/bin/env python3
"""Generate PIEMU's modern minimal OLED ergonomic vector skins and monochrome app icon."""

import json
from pathlib import Path

from PIL import Image, ImageDraw
from reportlab.lib.colors import HexColor
from reportlab.pdfgen import canvas


APP = Path(__file__).resolve().parents[2] / "App"
DIRECTIONS = ("up", "down", "left", "right")

# Modern Minimal OLED Hardware Palette (pure black + matte charcoal + crisp off-white)
OLED_BLACK = "#000000"
SCREEN_RIM = "#26262C"
WELL = "#101014"
CAP = "#1B1B21"
CAP_INNER = "#24242C"
RIM = "#32323C"
RIM_FLEX = "#FFFFFF"
LABEL_WHITE = "#F5F5F7"
LABEL_MUTED = "#B0B0B8"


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
                stroke_alpha=None, line_width=0.8):
        has_fill = fill is not None
        has_stroke = stroke is not None
        if has_fill:
            self.pdf.setFillColor(HexColor(fill), alpha=alpha)
        if has_stroke:
            sa = min(1.0, alpha + 0.15) if stroke_alpha is None else stroke_alpha
            self.pdf.setStrokeColor(HexColor(stroke), alpha=sa)
            self.pdf.setLineWidth(line_width)
        self.pdf.roundRect(x, self.height - y - height, width, height, radius,
                           fill=1 if has_fill else 0, stroke=1 if has_stroke else 0)

    def circle(self, cx, cy, r, fill=None, stroke=None, alpha=1.0, stroke_alpha=None, line_width=0.8):
        has_fill = fill is not None
        has_stroke = stroke is not None
        if has_fill:
            self.pdf.setFillColor(HexColor(fill), alpha=alpha)
        if has_stroke:
            sa = min(1.0, alpha + 0.15) if stroke_alpha is None else stroke_alpha
            self.pdf.setStrokeColor(HexColor(stroke), alpha=sa)
            self.pdf.setLineWidth(line_width)
        self.pdf.circle(cx, self.height - cy, r, fill=1 if has_fill else 0, stroke=1 if has_stroke else 0)

    def line(self, points, color, width=1.5, close=False, fill=False, alpha=1.0, stroke_color=None):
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
    """Pure OLED black canvas with ultra-crisp 0.75pt hairline framing around screens."""
    d = Drawing(path, width, height)
    mask = d.pdf.beginPath()
    mask.rect(0, 0, width, height)
    openings = []
    for scr in screens:
        x, y, w, h = scr["outputFrame"].values()
        mask.rect(x, height - y - h, w, h)
        openings.append((x, y, w, h))
    d.pdf.saveState()
    d.pdf.clipPath(mask, stroke=0, fill=0, fillMode=0)

    # Pure matte OLED black fills seamlessly to the edge of the phone display
    d.pdf.setFillColor(HexColor(OLED_BLACK), alpha=1.0)
    d.pdf.rect(0, 0, width, height, fill=1, stroke=0)

    # Razor-thin precision hairline around each display opening
    for x, y, w, h in openings:
        d.rounded(x - 1.5, y - 1.5, w + 3.0, h + 3.0, 4.0, None, SCREEN_RIM,
                  stroke_alpha=0.85, line_width=0.75)

    d.pdf.restoreState()
    d.save()


CONTROL_LABELS = {
    "a": "A", "b": "B", "x": "X", "y": "Y",
    "l": "L", "r": "R", "zl": "ZL", "zr": "ZR",
    "select": "SELECT", "start": "START",
}
FACE_NAMES = ("a", "b", "x", "y")
SHOULDER_NAMES = ("l", "r", "zl", "zr")
SHORTCUT_NAMES = ("select", "quicksave", "quickload", "fastforward", "menu", "start")
ACTION_ICONS = {
    "menu": [[(20, 10.5), (32, 10.5)], [(20, 14), (32, 14)], [(20, 17.5), (32, 17.5)]],
    "quicksave": [[(26, 7.5), (26, 16)], [(22.8, 12.8), (26, 16), (29.2, 12.8)],
                  [(20.5, 17), (20.5, 20.5), (31.5, 20.5), (31.5, 17)]],
    "quickload": [[(26, 16.5), (26, 8)], [(22.8, 11.2), (26, 8), (29.2, 11.2)],
                  [(20.5, 17), (20.5, 20.5), (31.5, 20.5), (31.5, 17)]],
    "fastforward": [[(18.5, 9.2), (25.5, 14), (18.5, 18.8)], [(26.5, 9.2), (33.5, 14), (26.5, 18.8)]],
}


def draw_controls(folder, flex):
    base_fill = "#18181D" if flex else CAP
    well_fill = "#0D0D11" if flex else WELL
    alpha = 0.28 if flex else 1.0
    rim = RIM_FLEX if flex else RIM
    stroke_a = 0.36 if flex else 0.90

    for name in (*CONTROL_LABELS, *ACTION_ICONS):
        face = name in FACE_NAMES
        shortcut = name in SHORTCUT_NAMES
        shoulder = name in SHOULDER_NAMES
        if face:
            width, height = 46, 46
        elif shortcut:
            width, height = 52, 28
        else:
            width, height = 48, 36
        d = Drawing(folder / f"{name}.pdf", width, height)

        if face:
            d.circle(width / 2, height / 2, 21.0, fill=base_fill, stroke=rim,
                     alpha=alpha, stroke_alpha=stroke_a, line_width=0.9)
            if not flex:
                d.circle(width / 2, height / 2, 18.0, fill=CAP_INNER, alpha=0.55)
        elif shortcut:
            r = (height - 3) / 2
            d.rounded(1.5, 1.5, width - 3, height - 3, r, base_fill, rim,
                      alpha=alpha, stroke_alpha=stroke_a, line_width=0.8)
        elif shoulder:
            d.rounded(1.5, 1.5, width - 3, height - 3, 11, base_fill, rim,
                      alpha=alpha, stroke_alpha=stroke_a, line_width=0.85)

        if name in CONTROL_LABELS:
            label = CONTROL_LABELS[name]
            size = 14.5 if face else (11.5 if len(label) <= 2 else 7.0)
            d.pdf.setFont("Helvetica-Bold", size)
            d.pdf.setFillColor(HexColor(LABEL_WHITE if face else LABEL_MUTED), alpha=0.94 if face else 0.88)
            d.pdf.drawCentredString(width / 2, height / 2 - size * 0.35, label)
        else:
            filled = name == "fastforward"
            for points in ACTION_ICONS[name]:
                d.line(points, LABEL_WHITE, 1.1 if filled else 1.55,
                       close=filled, fill=filled, alpha=0.92,
                       stroke_color=LABEL_WHITE if filled else None)
        d.save()

    # Precision flat minimal D-Pad
    d = Drawing(folder / "dpad.pdf", 84, 84)
    d.circle(42, 42, 40, fill=well_fill, stroke=rim, alpha=alpha * 0.72,
             stroke_alpha=0.22 if flex else 0.55, line_width=0.8)
    cross_pts = [
        (30, 8), (54, 8), (54, 30), (76, 30), (76, 54), (54, 54),
        (54, 76), (30, 76), (30, 54), (8, 54), (8, 30), (30, 30),
    ]
    d.line(cross_pts, base_fill, width=0.9, close=True, fill=True,
           alpha=min(1.0, alpha * (1.25 if flex else 1.0)), stroke_color=rim)
    d.circle(42, 42, 6.2, fill=well_fill, stroke=rim, alpha=alpha * 0.85, stroke_alpha=0.35, line_width=0.6)
    for points in [[(38.5, 20.5), (42, 16.5), (45.5, 20.5)], [(38.5, 63.5), (42, 67.5), (45.5, 63.5)],
                   [(20.5, 38.5), (16.5, 42), (20.5, 45.5)], [(63.5, 38.5), (67.5, 42), (63.5, 45.5)]]:
        d.line(points, LABEL_WHITE, width=1.45, alpha=0.82)
    d.save()

    # Smooth matte Circle Pad & C-Stick
    for name, size, cap in [("circle", 74, 44), ("cstick", 46, 26)]:
        c = size / 2
        d = Drawing(folder / f"{name}-well.pdf", size, size)
        d.circle(c, c, c - 2, fill=well_fill, stroke=rim, alpha=alpha * 0.78,
                 stroke_alpha=0.32 if flex else 0.75, line_width=0.9)
        d.save()

        cc = cap / 2
        d = Drawing(folder / f"{name}-cap.pdf", cap, cap)
        d.circle(cc, cc, cc - 1.5, fill=CAP_INNER if not flex else base_fill, stroke=rim,
                 alpha=min(1.0, alpha * (1.45 if flex else 1.0)), stroke_alpha=0.55 if flex else 0.92, line_width=0.95)
        d.circle(cc, cc, cc - 6.0, fill=None, stroke=LABEL_WHITE,
                 stroke_alpha=0.16, line_width=0.6)
        d.save()


def screen_rect(x, y, width, touch):
    height = width * (3 / 4 if touch else 3 / 5)
    return {
        "inputFrame": frame(0, 240 if touch else 0, 320 if touch else 400, 240),
        "outputFrame": frame(x, y, width, height),
        "isTouchScreen": touch,
    }


def build_portrait(folder, device, style, flex):
    if (device, style) == ("iphone", "edgeToEdge"):
        width, height = 393, 852
        top_w, top_y = 385, 60
        bot_w, gap = 264, 10
        stick_pos = (78, 578)
        dpad_pos = (78, 690)
        abxy_center = (304, 608)
        abxy_step, abxy_size = 48, 46
        cstick_pos = (206, 696)
        shortcut_y = 796
        stick_size, stick_cap = 78, 46
        dpad_size = 90
        cstick_size, cstick_cap = 48, 26
        shoulder_w, shoulder_h = 50, 48
    elif (device, style) == ("iphone", "standard"):
        width, height = 375, 667
        top_w, top_y = 340, 14
        bot_w, gap = 228, 8
        stick_pos = (70, 448)
        dpad_pos = (70, 542)
        abxy_center = (296, 474)
        abxy_step, abxy_size = 43, 42
        cstick_pos = (198, 550)
        shortcut_y = 630
        stick_size, stick_cap = 70, 40
        dpad_size = 80
        cstick_size, cstick_cap = 44, 24
        shoulder_w, shoulder_h = 50, 40
    else:  # ipad standard
        width, height = 768, 1024
        top_w, top_y = 600, 36
        bot_w, gap = 416, 14
        stick_pos = (114, 766)
        dpad_pos = (114, 876)
        abxy_center = (644, 790)
        abxy_step, abxy_size = 52, 50
        cstick_pos = (516, 882)
        shortcut_y = 974
        stick_size, stick_cap = 88, 52
        dpad_size = 96
        cstick_size, cstick_cap = 54, 30
        shoulder_w, shoulder_h = 68, 52

    top = screen_rect((width - top_w) / 2, top_y, top_w, False)
    bot_y = top_y + top["outputFrame"]["height"] + gap
    bottom = screen_rect((width - bot_w) / 2, bot_y, bot_w, True)
    screens = [top, bottom]
    items = []

    def item(x, y, w, h, inputs, asset, thumbstick=None):
        entry = {"frame": frame(x - w / 2, y - h / 2, w, h),
                 "inputs": inputs, "asset": {"normal": f"{asset}.pdf"}}
        if thumbstick:
            entry["thumbstick"] = thumbstick
        items.append(entry)

    def button(name, x, y, w, h):
        item(x, y, w, h, [name], name)

    def stick(name, x, y, size, cap, input_prefix):
        inputs = {direction: input_prefix + direction.title() for direction in DIRECTIONS}
        knob = {"name": f"{name}-cap.pdf", "width": cap, "height": cap}
        item(x, y, size, size, inputs, f"{name}-well", knob)

    # Ergonomic shoulder tabs tucked cleanly into the empty left/right margins beside the bottom screen
    bot_mid_y = bot_y + bottom["outputFrame"]["height"] / 2
    left_margin_x = (width - bot_w) / 4
    right_margin_x = width - left_margin_x
    tab_offset = min(54 if width >= 700 else 44, bottom["outputFrame"]["height"] * 0.24)
    button("l", left_margin_x, bot_mid_y - tab_offset, shoulder_w, shoulder_h)
    button("zl", left_margin_x, bot_mid_y + tab_offset, shoulder_w, shoulder_h)
    button("r", right_margin_x, bot_mid_y - tab_offset, shoulder_w, shoulder_h)
    button("zr", right_margin_x, bot_mid_y + tab_offset, shoulder_w, shoulder_h)

    # Left thumb: Circle Pad ON TOP, D-Pad BELOW (true 3DS ergonomics)
    stick("circle", stick_pos[0], stick_pos[1], stick_size, stick_cap, "leftThumbstick")
    item(dpad_pos[0], dpad_pos[1], dpad_size, dpad_size, dict(zip(DIRECTIONS, DIRECTIONS)), "dpad")

    # Right thumb: ABXY diamond at natural thumb height, C-Stick tucked cleanly below-left
    cx, cy = abxy_center
    for name, dx, dy in [("x", 0, -1), ("b", 0, 1), ("y", -1, 0), ("a", 1, 0)]:
        button(name, cx + dx * abxy_step, cy + dy * abxy_step, abxy_size, abxy_size)
    stick("cstick", cstick_pos[0], cstick_pos[1], cstick_size, cstick_cap, "rightThumbstick")

    # Bottom slim utility bar
    sw = 52 if width < 400 else 68
    sh = 30 if width >= 390 else 28
    for idx, name in enumerate(SHORTCUT_NAMES):
        x = width / 2 + (idx - 2.5) * (sw + 6)
        button(name, x, shortcut_y, sw, sh)

    rep = {"items": items, "mappingSize": {"width": width, "height": height},
           "screens": screens, "translucent": flex}
    if not flex:
        bezel = f"{device}-{style}-portrait.pdf"
        draw_bezel(folder / bezel, width, height, screens)
        rep["assets"] = {"normal": bezel}
    return rep


def build_landscape(folder, device, style, flex):
    """Side-by-side asymmetric dual-screen landscape for massively larger gameplay area."""
    if (device, style) == ("iphone", "edgeToEdge"):
        width, height = 852, 393
        # Symmetric 158pt control wings around center dual-screen canvas (x=158..694)
        top_x, top_y, top_w = 158, 42, 356
        bot_x, bot_y, bot_w = 524, 84, 170
        left_x, right_x = 84, 768
        shoulder_y = 50
        stick_pos = (left_x, 162)
        dpad_pos = (left_x, 274)
        abxy_center = (right_x, 180)
        abxy_step, abxy_size = 44, 42
        cstick_pos = (right_x, 294)
        shortcut_y = 338
        stick_size, stick_cap = 74, 44
        dpad_size = 84
        cstick_size, cstick_cap = 46, 26
        shoulder_w, shoulder_h = 52, 34
    elif (device, style) == ("iphone", "standard"):
        width, height = 667, 375
        # Symmetric 136pt control wings around center dual-screen canvas (x=136..531)
        top_x, top_y, top_w = 136, 54, 260
        bot_x, bot_y, bot_w = 404, 86, 127
        left_x, right_x = 68, 599
        shoulder_y = 44
        stick_pos = (left_x, 150)
        dpad_pos = (left_x, 256)
        abxy_center = (right_x, 168)
        abxy_step, abxy_size = 40, 38
        cstick_pos = (right_x, 274)
        shortcut_y = 332
        stick_size, stick_cap = 66, 38
        dpad_size = 76
        cstick_size, cstick_cap = 42, 22
        shoulder_w, shoulder_h = 46, 32
    else:  # ipad standard
        width, height = 1024, 768
        # Symmetric 176pt control wings around center dual-screen canvas (x=176..848)
        top_x, top_y, top_w = 176, 174, 446
        bot_x, bot_y, bot_w = 634, 228, 214
        left_x, right_x = 88, 936
        shoulder_y = 152
        stick_pos = (left_x, 330)
        dpad_pos = (left_x, 466)
        abxy_center = (right_x, 356)
        abxy_step, abxy_size = 48, 46
        cstick_pos = (right_x, 488)
        shortcut_y = 696
        stick_size, stick_cap = 84, 50
        dpad_size = 94
        cstick_size, cstick_cap = 52, 28
        shoulder_w, shoulder_h = 60, 42

    top = screen_rect(top_x, top_y, top_w, False)
    bottom = screen_rect(bot_x, bot_y, bot_w, True)
    screens = [top, bottom]
    items = []

    def item(x, y, w, h, inputs, asset, thumbstick=None):
        entry = {"frame": frame(x - w / 2, y - h / 2, w, h),
                 "inputs": inputs, "asset": {"normal": f"{asset}.pdf"}}
        if thumbstick:
            entry["thumbstick"] = thumbstick
        items.append(entry)

    def button(name, x, y, w, h):
        item(x, y, w, h, [name], name)

    def stick(name, x, y, size, cap, input_prefix):
        inputs = {direction: input_prefix + direction.title() for direction in DIRECTIONS}
        knob = {"name": f"{name}-cap.pdf", "width": cap, "height": cap}
        item(x, y, size, size, inputs, f"{name}-well", knob)

    # Top shoulder pairs on left and right edges
    gap_s = shoulder_w + 8
    button("l", left_x - gap_s / 2, shoulder_y, shoulder_w, shoulder_h)
    button("zl", left_x + gap_s / 2, shoulder_y, shoulder_w, shoulder_h)
    button("zr", right_x - gap_s / 2, shoulder_y, shoulder_w, shoulder_h)
    button("r", right_x + gap_s / 2, shoulder_y, shoulder_w, shoulder_h)

    stick("circle", stick_pos[0], stick_pos[1], stick_size, stick_cap, "leftThumbstick")
    item(dpad_pos[0], dpad_pos[1], dpad_size, dpad_size, dict(zip(DIRECTIONS, DIRECTIONS)), "dpad")

    cx, cy = abxy_center
    for name, dx, dy in [("x", 0, -1), ("b", 0, 1), ("y", -1, 0), ("a", 1, 0)]:
        button(name, cx + dx * abxy_step, cy + dy * abxy_step, abxy_size, abxy_size)
    stick("cstick", cstick_pos[0], cstick_pos[1], cstick_size, cstick_cap, "rightThumbstick")

    sw = 52 if width < 700 else (56 if width < 900 else 68)
    sh = 30 if width >= 700 else 28
    for idx, name in enumerate(SHORTCUT_NAMES):
        x = width / 2 + (idx - 2.5) * (sw + 6)
        button(name, x, shortcut_y, sw, sh)

    rep = {"items": items, "mappingSize": {"width": width, "height": height},
           "screens": screens, "translucent": flex}
    if not flex:
        bezel = f"{device}-{style}-landscape.pdf"
        draw_bezel(folder / bezel, width, height, screens)
        rep["assets"] = {"normal": bezel}
    return rep


def generate_skin(identifier, name, flex):
    folder = APP / "Skins" / identifier
    folder.mkdir(parents=True, exist_ok=True)
    draw_controls(folder, flex)
    info = {"identifier": identifier, "name": name, "representations": {}}
    for device, style in [("iphone", "standard"), ("iphone", "edgeToEdge"), ("ipad", "standard")]:
        info["representations"].setdefault(device, {})[style] = {
            "portrait": build_portrait(folder, device, style, flex),
            "landscape": build_landscape(folder, device, style, flex),
        }
    (folder / "info.json").write_text(json.dumps(info, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")


def generate_icon():
    """Minimal monochrome architectural app icon (obsidian + crisp alabaster fold mark)."""
    upper = [(14, 23), (86, 15), (80, 47), (20, 47)]
    upper_window = [(25, 31), (75, 25), (72, 38), (28, 38)]
    lower = [(20, 53), (80, 53), (86, 77), (14, 85)]
    lower_window = [(28, 62), (73, 62), (75, 70), (25, 75)]
    size = 2048
    image = Image.new("RGB", (size, size), "#09090B")
    halo = Image.radial_gradient("L").resize((size, size), Image.Resampling.BICUBIC)
    image.paste("#1A1A20", (0, 0, size, size), halo.point(lambda value: max(0, 220 - value)))

    for outer, inner, color in [(upper, upper_window, "#F5F5F7"), (lower, lower_window, "#A1A1AA")]:
        mask = Image.new("L", image.size)
        draw = ImageDraw.Draw(mask)
        draw.polygon([(x * size / 100, y * size / 100) for x, y in outer], fill=255)
        draw.polygon([(x * size / 100, y * size / 100) for x, y in inner], fill=0)
        image.paste(color, (0, 0, size, size), mask)

    path = APP / "Resources/Assets.xcassets/AppIcon.appiconset/icon-1024.png"
    image.resize((1024, 1024), Image.Resampling.LANCZOS).save(path, optimize=True)


if __name__ == "__main__":
    generate_skin("piemu-classic", "PIEMU 클래식", flex=False)
    generate_skin("piemu-minimal-flex", "PIEMU 미니멀 플렉스", flex=True)
    generate_icon()
    print("Generated PIEMU minimal ergonomic skins and app icon.")
