#!/usr/bin/env python3
"""Generate studio-grade monochrome GitHub & landing-page visuals for PIEMU.

Renders directly from PIEMU's real 3DS skin coordinates (App/Skins/piemu-classic/info.json),
real handheld controller geometry (HandheldEmulationScreen.swift), real app icon, and
verified arm64 non-JIT interpreter benchmarks. Zero third-party IP or copyrighted game art.
"""

from __future__ import annotations

import json
import math
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parents[2]
APP = ROOT / "App"
OUT = ROOT / "docs" / "images"

# Palette — strictly faithful to PIEMU's monochrome OLED hardware design system
BG = (9, 9, 11)
SURFACE = (18, 18, 22)
RAISED = (26, 26, 32)
CARD = (20, 20, 25)
BORDER = (44, 44, 52)
BORDER_SUBTLE = (30, 30, 38)
FG = (245, 245, 247)
FG_DIM = (182, 182, 192)
MUTED = (128, 128, 140)
TITANIUM = (72, 72, 82)
TITANIUM_HI = (138, 138, 150)
OLED_BLACK = (0, 0, 0)
CAP = (27, 27, 33)
CAP_INNER = (36, 36, 44)
WELL = (16, 16, 20)
RIM = (54, 54, 64)


def load_font(size: int, weight: str = "regular", mono: bool = False) -> ImageFont.FreeTypeFont:
    if mono:
        path = "/System/Library/Fonts/SFNSMono.ttf"
        font = ImageFont.truetype(path, size)
        try:
            axes = {"regular": "Regular", "medium": "Medium", "semibold": "Semibold", "bold": "Bold"}
            font.set_variation_by_name(axes.get(weight, "Regular"))
        except Exception:
            pass
        return font

    # HelveticaNeue.ttc indices on macOS: 0=Regular, 1=Bold, 10=Medium, 11=CondensedBold
    hn = Path("/System/Library/Fonts/HelveticaNeue.ttc")
    sf = Path("/System/Library/Fonts/SFNS.ttf")
    if sf.exists():
        font = ImageFont.truetype(str(sf), size)
        try:
            axes = {
                "regular": "Regular",
                "medium": "Medium",
                "semibold": "Semibold",
                "bold": "Bold",
                "heavy": "Heavy",
            }
            font.set_variation_by_name(axes.get(weight, "Regular"))
            return font
        except Exception:
            pass
    idx = {"regular": 0, "medium": 10, "semibold": 1, "bold": 1, "heavy": 1}.get(weight, 0)
    return ImageFont.truetype(str(hn), size, index=idx)


def draw_studio_backdrop(w: int, h: int, glow_center: tuple[float, float], glow_radius: float) -> Image.Image:
    img = Image.new("RGBA", (w, h), (*BG, 255))

    # Subtle radial studio spotlight
    gx, gy = glow_center
    grad = Image.new("L", (w // 4, h // 4), 0)
    px = grad.load()
    sw, sh = grad.size
    sgx, sgy, sr = gx / 4.0, gy / 4.0, glow_radius / 4.0
    for y in range(sh):
        dy2 = (y - sgy) ** 2
        for x in range(sw):
            d = math.sqrt((x - sgx) ** 2 + dy2)
            v = max(0.0, 1.0 - d / sr)
            px[x, y] = int((v ** 2.1) * 44)
    grad = grad.resize((w, h), Image.Resampling.BICUBIC)
    glow = Image.new("RGBA", (w, h), (160, 165, 190, 255))
    glow.putalpha(grad)
    img = Image.alpha_composite(img, glow)

    # Subtle architectural hairline grid
    overlay = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(overlay)
    step = 80
    for x in range(step, w, step):
        d.line([(x, 0), (x, h)], fill=(255, 255, 255, 7), width=1)
    for y in range(step, h, step):
        d.line([(0, y), (w, y)], fill=(255, 255, 255, 7), width=1)
    return Image.alpha_composite(img, overlay)


def draw_rounded_icon(icon_path: Path, size: int) -> Image.Image:
    icon = Image.open(icon_path).convert("RGBA").resize((size, size), Image.Resampling.LANCZOS)
    mask = Image.new("L", (size, size), 0)
    md = ImageDraw.Draw(mask)
    md.rounded_rectangle([0, 0, size - 1, size - 1], radius=int(size * 0.225), fill=255)
    out = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    out.paste(icon, (0, 0), mask)
    d = ImageDraw.Draw(out)
    d.rounded_rectangle([1, 1, size - 2, size - 2], radius=int(size * 0.225),
                        outline=(255, 255, 255, 42), width=2)
    return out


def draw_pill(d: ImageDraw.ImageDraw, x: int, y: int, text: str, font: ImageFont.FreeTypeFont,
              fill=(24, 24, 30, 255), outline=(56, 56, 68, 255), fg=FG,
              pad_x: int = 20, pad_y: int = 10, height: int | None = None) -> int:
    bbox = d.textbbox((0, 0), text, font=font)
    tw, th = bbox[2] - bbox[0], bbox[3] - bbox[1]
    w = tw + pad_x * 2
    h = height if height is not None else (th + pad_y * 2)
    d.rounded_rectangle([x, y, x + w, y + h], radius=h // 2, fill=fill, outline=outline, width=2)
    d.text((x + (w - tw) / 2 - bbox[0], y + (h - th) / 2 - bbox[1]), text, font=font, fill=fg)
    return w


def draw_abstract_viewport(d: ImageDraw.ImageDraw, rect: tuple[float, float, float, float],
                           style: str = "3ds_top", show_hud: bool = True) -> None:
    """Clean original geometric retro-hardware viewport art (zero third-party IP)."""
    x0, y0, x1, y1 = rect
    w, h = x1 - x0, y1 - y0
    if style == "3ds_top":
        # Deep indigo-obsidian twilight wireframe horizon (clean architectural 3D demo look)
        steps = 24
        for i in range(steps):
            t = i / steps
            r = int(12 + 18 * (1 - t))
            g = int(16 + 24 * (1 - t))
            b = int(30 + 48 * (1 - t))
            yy0 = y0 + h * (i / steps)
            yy1 = y0 + h * ((i + 1) / steps)
            d.rectangle([x0, yy0, x1, yy1], fill=(r, g, b, 255))
        hy = y0 + h * 0.58
        # Sun disc
        sr = h * 0.17
        d.ellipse([x0 + w * 0.5 - sr, hy - sr * 1.15, x0 + w * 0.5 + sr, hy + sr * 0.85],
                  fill=(235, 238, 248, 230))
        # Distant monochrome ridge silhouette
        ridge = [
            (x0, hy), (x0 + w * 0.14, hy - h * 0.15), (x0 + w * 0.28, hy - h * 0.05),
            (x0 + w * 0.43, hy - h * 0.21), (x0 + w * 0.58, hy - h * 0.08),
            (x0 + w * 0.74, hy - h * 0.18), (x0 + w * 0.89, hy - h * 0.06), (x1, hy),
        ]
        d.polygon(ridge, fill=(18, 22, 34, 255))
        d.line(ridge, fill=(130, 145, 180, 160), width=2)
        # Perspective grid floor (strictly clipped to [x0, x1] x [hy, y1])
        d.rectangle([x0, hy, x1, y1], fill=(11, 13, 20, 255))
        d.line([(x0, hy), (x1, hy)], fill=(170, 185, 220, 170), width=2)
        for i in range(1, 6):
            t = (i / 6) ** 1.65
            gy = hy + (y1 - hy) * t
            d.line([(x0, gy), (x1, gy)], fill=(120, 140, 185, int(40 + 70 * t)), width=1)
        vx = x0 + w * 0.5
        for k in range(-5, 6):
            sx = vx + k * (w * 0.03)
            bx = vx + k * (w * 0.145)
            by = y1
            if bx < x0:
                t_clip = (x0 - sx) / (bx - sx)
                bx, by = x0, hy + (y1 - hy) * t_clip
            elif bx > x1:
                t_clip = (x1 - sx) / (bx - sx)
                bx, by = x1, hy + (y1 - hy) * t_clip
            d.line([(sx, hy), (bx, by)], fill=(120, 140, 185, 78), width=1)
        if show_hud:
            hud_f = load_font(max(9, int(h * 0.08)), weight="semibold", mono=True)
            d.text((x0 + w * 0.04, y0 + h * 0.05), "60 FPS  2x", font=hud_f, fill=(235, 238, 248, 205))
    elif style == "3ds_bot":
        # Clean monochrome tactical radar / map touch screen
        d.rectangle([x0, y0, x1, y1], fill=(13, 15, 20, 255))
        cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
        for frac in (0.18, 0.34, 0.48):
            rx = min(w, h) * frac
            d.ellipse([cx - rx, cy - rx, cx + rx, cy + rx], outline=(90, 105, 135, 95), width=1)
        d.line([(x0 + w * 0.1, cy), (x1 - w * 0.1, cy)], fill=(80, 95, 120, 75), width=1)
        d.line([(cx, y0 + h * 0.1), (cx, y1 - h * 0.1)], fill=(80, 95, 120, 75), width=1)
        d.ellipse([cx - 5, cy - 5, cx + 5, cy + 5], fill=(245, 245, 247, 230))
        d.ellipse([cx + w * 0.14 - 4, cy - h * 0.15 - 4, cx + w * 0.14 + 4, cy - h * 0.15 + 4],
                  fill=(165, 185, 220, 210))
        if show_hud:
            hud_f = load_font(max(8, int(h * 0.085)), weight="medium", mono=True)
            d.text((x0 + w * 0.06, y0 + h * 0.07), "TOUCH MAP", font=hud_f, fill=(140, 150, 170, 195))
    elif style == "gba":
        # Crisp retro pixel-art isometric platform / LCD vibe (original monochrome-sage palette)
        d.rectangle([x0, y0, x1, y1], fill=(18, 24, 22, 255))
        bands = [(26, 36, 32), (34, 48, 42), (46, 66, 56), (22, 30, 27)]
        bh = h * 0.62 / len(bands)
        for i, col in enumerate(bands):
            d.rectangle([x0, y0 + i * bh, x1, y0 + (i + 1) * bh], fill=(*col, 255))
        blk = max(6, int(w / 24))
        floor_y = y0 + h * 0.68
        d.rectangle([x0, floor_y, x1, y1], fill=(15, 20, 18, 255))
        for i in range(0, int(w / blk) + 1):
            bx = x0 + i * blk
            col = (58, 82, 70, 255) if i % 2 == 0 else (44, 64, 54, 255)
            d.rectangle([bx, floor_y, min(x1, bx + blk - 1), floor_y + blk], fill=col)
        px = x0 + w * 0.72
        py = y0 + h * 0.22
        d.rectangle([px, py, px + blk * 2, py + blk * 2], fill=(228, 236, 230, 235))
        d.rectangle([x0 + w * 0.38, floor_y - blk * 2.5, x0 + w * 0.58, floor_y - blk * 1.8],
                    fill=(170, 195, 182, 220))
        d.rectangle([x0 + w * 0.24, floor_y - blk * 1.4, x0 + w * 0.24 + blk * 1.2, floor_y - 2],
                    fill=(245, 245, 247, 255))
        for gx in range(int(x0), int(x1), max(4, int(w / 48))):
            d.line([(gx, y0), (gx, y1)], fill=(0, 0, 0, 38), width=1)
        for gy in range(int(y0), int(y1), max(4, int(h / 32))):
            d.line([(x0, gy), (x1, gy)], fill=(0, 0, 0, 38), width=1)
        if show_hud:
            hud_f = load_font(max(9, int(h * 0.08)), weight="semibold", mono=True)
            d.text((x0 + w * 0.04, y0 + h * 0.06), "GBA  59.7 FPS", font=hud_f, fill=(228, 236, 230, 210))

    d.rectangle([x0, y0, x1, y1], outline=(255, 255, 255, 36), width=1)


def draw_action_icon(d: ImageDraw.ImageDraw, kind: str, cx: float, cy: float, scale: float,
                     color=FG) -> None:
    s = scale
    lw = max(2, int(round(1.8 * s)))
    if kind == "quicksave":
        d.line([(cx, cy - 6.5 * s), (cx, cy + 2.0 * s)], fill=color, width=lw)
        d.line([(cx - 3.6 * s, cy - 1.3 * s), (cx, cy + 2.2 * s), (cx + 3.6 * s, cy - 1.3 * s)],
               fill=color, width=lw, joint="curve")
        d.line([(cx - 6.0 * s, cy + 2.8 * s), (cx - 6.0 * s, cy + 6.3 * s),
                (cx + 6.0 * s, cy + 6.3 * s), (cx + 6.0 * s, cy + 2.8 * s)],
               fill=color, width=lw, joint="curve")
    elif kind == "quickload":
        d.line([(cx, cy + 2.2 * s), (cx, cy - 6.3 * s)], fill=color, width=lw)
        d.line([(cx - 3.6 * s, cy - 2.8 * s), (cx, cy - 6.3 * s), (cx + 3.6 * s, cy - 2.8 * s)],
               fill=color, width=lw, joint="curve")
        d.line([(cx - 6.0 * s, cy + 2.8 * s), (cx - 6.0 * s, cy + 6.3 * s),
                (cx + 6.0 * s, cy + 6.3 * s), (cx + 6.0 * s, cy + 2.8 * s)],
               fill=color, width=lw, joint="curve")
    elif kind == "fastforward":
        t1 = [(cx - 7.4 * s, cy - 4.7 * s), (cx - 0.5 * s, cy), (cx - 7.4 * s, cy + 4.7 * s)]
        t2 = [(cx + 0.5 * s, cy - 4.7 * s), (cx + 7.4 * s, cy), (cx + 0.5 * s, cy + 4.7 * s)]
        d.polygon(t1, fill=color)
        d.polygon(t2, fill=color)
    elif kind == "menu":
        for dy in (-4.0, 0.0, 4.0):
            d.line([(cx - 6.2 * s, cy + dy * s), (cx + 6.2 * s, cy + dy * s)], fill=color, width=lw)


def draw_dpad(d: ImageDraw.ImageDraw, rect: tuple[float, float, float, float], with_well: bool = True) -> None:
    x0, y0, x1, y1 = rect
    w, h = x1 - x0, y1 - y0
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    if with_well:
        d.ellipse([x0 + 1, y0 + 1, x1 - 1, y1 - 1], fill=(*WELL, 235), outline=(*RIM, 180), width=2)
    t = w / 3.0
    r = max(3, int(t * 0.16))
    d.rounded_rectangle([x0 + t, y0 + w * 0.06, x1 - t, y1 - w * 0.06],
                        radius=r, fill=(*CAP, 255), outline=(*RIM, 220), width=2)
    d.rounded_rectangle([x0 + w * 0.06, y0 + t, x1 - w * 0.06, y1 - t],
                        radius=r, fill=(*CAP, 255), outline=(*RIM, 220), width=2)
    # Clean seamless center cover
    d.rectangle([x0 + t + 2, y0 + t + 2, x1 - t - 2, y1 - t - 2], fill=(*CAP, 255))
    cr = t * 0.21
    d.ellipse([cx - cr, cy - cr, cx + cr, cy + cr], fill=(*WELL, 255), outline=(*RIM, 150), width=1)
    # Direction chevrons
    s = t * 0.15
    dist = t * 1.05
    cw = max(2, int(w * 0.02))
    col = (245, 245, 247, 170)
    d.line([(cx - s, cy - dist + s), (cx, cy - dist), (cx + s, cy - dist + s)], fill=col, width=cw)
    d.line([(cx - s, cy + dist - s), (cx, cy + dist), (cx + s, cy + dist - s)], fill=col, width=cw)
    d.line([(cx - dist + s, cy - s), (cx - dist, cy), (cx - dist + s, cy + s)], fill=col, width=cw)
    d.line([(cx + dist - s, cy - s), (cx + dist, cy), (cx + dist - s, cy + s)], fill=col, width=cw)


def render_iphone_shell(screen_img: Image.Image, landscape: bool = False) -> Image.Image:
    """Wrap an exact screen canvas inside a Titanium iPhone 16 Pro hardware frame with shadow."""
    sw, sh = screen_img.size
    bezel = int(min(sw, sh) * 0.044)
    corner = int(min(sw, sh) * 0.155)
    pad = 48
    fw, fh = sw + bezel * 2, sh + bezel * 2
    out = Image.new("RGBA", (fw + pad * 2, fh + pad * 2), (0, 0, 0, 0))

    # Soft realistic studio drop shadow
    shadow = Image.new("RGBA", out.size, (0, 0, 0, 0))
    sd = ImageDraw.Draw(shadow)
    sd.rounded_rectangle([pad, pad + 18, pad + fw, pad + fh + 18], radius=corner + bezel,
                         fill=(0, 0, 0, 175))
    shadow = shadow.filter(ImageFilter.GaussianBlur(24))
    out = Image.alpha_composite(out, shadow)

    # Titanium outer chassis
    frame = Image.new("RGBA", out.size, (0, 0, 0, 0))
    fd = ImageDraw.Draw(frame)
    fd.rounded_rectangle([pad, pad, pad + fw, pad + fh], radius=corner + bezel,
                         fill=(18, 18, 22, 255), outline=(*TITANIUM, 255), width=4)
    fd.rounded_rectangle([pad + 3, pad + 3, pad + fw - 3, pad + fh - 3], radius=corner + bezel - 3,
                         outline=(*TITANIUM_HI, 130), width=2)
    fd.rounded_rectangle([pad + bezel - 2, pad + bezel - 2, pad + fw - bezel + 2, pad + fh - bezel + 2],
                         radius=corner + 2, fill=(0, 0, 0, 255))

    # Clip screen into rounded display opening
    mask = Image.new("L", (sw, sh), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, sw - 1, sh - 1], radius=corner, fill=255)
    frame.paste(screen_img, (pad + bezel, pad + bezel), mask)

    # Dynamic Island + Home Indicator
    if not landscape:
        iw, ih = int(sw * 0.30), int(sw * 0.082)
        ix = pad + bezel + (sw - iw) // 2
        iy = pad + bezel + int(sw * 0.030)
        fd.rounded_rectangle([ix, iy, ix + iw, iy + ih], radius=ih // 2, fill=(0, 0, 0, 255),
                             outline=(36, 36, 44, 150), width=1)
        hw = int(sw * 0.35)
        hy = pad + bezel + sh - int(sw * 0.028)
        fd.rounded_rectangle([pad + bezel + (sw - hw) // 2, hy - 3, pad + bezel + (sw + hw) // 2, hy + 3],
                             radius=3, fill=(255, 255, 255, 115))
    else:
        iw, ih = int(sh * 0.082), int(sh * 0.30)
        ix = pad + bezel + int(sh * 0.030)
        iy = pad + bezel + (sh - ih) // 2
        fd.rounded_rectangle([ix, iy, ix + iw, iy + ih], radius=iw // 2, fill=(0, 0, 0, 255),
                             outline=(36, 36, 44, 150), width=1)
        hw = int(sw * 0.24)
        hy = pad + bezel + sh - int(sh * 0.028)
        fd.rounded_rectangle([pad + bezel + (sw - hw) // 2, hy - 3, pad + bezel + (sw + hw) // 2, hy + 3],
                             radius=3, fill=(255, 255, 255, 115))

    return Image.alpha_composite(out, frame)


def render_3ds_screen(orient: str = "portrait", scale: float = 1.6) -> Image.Image:
    """Render actual 3DS OLED screen directly from App/Skins/piemu-classic/info.json."""
    info = json.loads((APP / "Skins/piemu-classic/info.json").read_text())
    rep = info["representations"]["iphone"]["edgeToEdge"][orient]
    mw, mh = rep["mappingSize"]["width"], rep["mappingSize"]["height"]
    W, H = int(round(mw * scale)), int(round(mh * scale))
    img = Image.new("RGBA", (W, H), (*OLED_BLACK, 255))
    d = ImageDraw.Draw(img, "RGBA")

    for idx, scr in enumerate(rep["screens"]):
        f = scr["outputFrame"]
        rect = (f["x"] * scale, f["y"] * scale, (f["x"] + f["width"]) * scale, (f["y"] + f["height"]) * scale)
        draw_abstract_viewport(d, rect, "3ds_top" if idx == 0 else "3ds_bot")

    for it in rep["items"]:
        f = it["frame"]
        x0, y0 = f["x"] * scale, f["y"] * scale
        w, h = f["width"] * scale, f["height"] * scale
        x1, y1 = x0 + w, y0 + h
        cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
        asset = Path(it["asset"]["normal"]).stem

        if asset == "dpad":
            draw_dpad(d, (x0, y0, x1, y1), with_well=True)
        elif asset in ("circle-well", "cstick-well"):
            d.ellipse([x0, y0, x1, y1], fill=(*WELL, 255), outline=(*RIM, 220), width=2)
            kn = it["thumbstick"]
            kw, kh = kn["width"] * scale, kn["height"] * scale
            d.ellipse([cx - kw / 2, cy - kh / 2, cx + kw / 2, cy + kh / 2],
                      fill=(*CAP_INNER, 255), outline=(*RIM, 240), width=2)
            inset = kw * 0.14
            d.ellipse([cx - kw / 2 + inset, cy - kh / 2 + inset, cx + kw / 2 - inset, cy + kh / 2 - inset],
                      outline=(255, 255, 255, 42), width=1)
        elif asset in ("a", "b", "x", "y"):
            d.ellipse([x0, y0, x1, y1], fill=(*CAP, 255), outline=(*RIM, 230), width=2)
            d.ellipse([x0 + 4, y0 + 4, x1 - 4, y1 - 4], fill=(*CAP_INNER, 180))
            font = load_font(max(12, int(h * 0.36)), weight="bold")
            lbl = asset.upper()
            bb = d.textbbox((0, 0), lbl, font=font)
            d.text((cx - (bb[2] - bb[0]) / 2 - bb[0], cy - (bb[3] - bb[1]) / 2 - bb[1]),
                   lbl, font=font, fill=FG)
        elif asset in ("quicksave", "quickload", "fastforward", "menu"):
            d.rounded_rectangle([x0, y0, x1, y1], radius=h / 2, fill=(*CAP, 255), outline=(*RIM, 220), width=2)
            draw_action_icon(d, asset, cx, cy, scale=scale * 0.95)
        else:
            rad = h / 2 if asset in ("select", "start") else min(h / 2, 11 * scale)
            d.rounded_rectangle([x0, y0, x1, y1], radius=rad, fill=(*CAP, 255), outline=(*RIM, 220), width=2)
            lbl = asset.upper()
            fsize = max(8, int(h * (0.28 if len(lbl) > 2 else 0.34)))
            font = load_font(fsize, weight="bold")
            bb = d.textbbox((0, 0), lbl, font=font)
            d.text((cx - (bb[2] - bb[0]) / 2 - bb[0], cy - (bb[3] - bb[1]) / 2 - bb[1]),
                   lbl, font=font, fill=FG_DIM)
    return img


def render_gba_portrait(scale: float = 1.6) -> Image.Image:
    """Render exact HandheldEmulationScreen GBA portrait layout."""
    mw, mh = 393.0, 852.0
    safe_top, safe_bot = 59.0, 34.0
    safe_h = mh - safe_top - safe_bot
    W, H = int(round(mw * scale)), int(round(mh * scale))
    img = Image.new("RGBA", (W, H), (*OLED_BLACK, 255))
    d = ImageDraw.Draw(img, "RGBA")

    # Exact screen coordinates from HandheldEmulationScreen.swift
    scr_h = min((mw - 12) / 1.5, safe_h * 0.40)
    scr_w = scr_h * 1.5
    sx0 = (mw - scr_w) / 2
    sy0 = safe_top + 10
    draw_abstract_viewport(d, (sx0 * scale, sy0 * scale, (sx0 + scr_w) * scale, (sy0 + scr_h) * scale), "gba")

    screen_bottom = safe_top + 10 + min(mw / 1.42, safe_h * 0.40)
    util_y = (mh - safe_bot) - 36
    deck_top = screen_bottom + 62
    start_select_y = util_y - 48
    thumb_y = (deck_top + start_select_y) / 2
    dpad_size = min(146.0, mw * 0.37)

    # L / R shoulders
    sw, sh = 94.0, 40.0
    sy = screen_bottom + 14
    for lbl, rx in [("L", 18.0), ("R", mw - sw - 18.0)]:
        r = (rx * scale, sy * scale, (rx + sw) * scale, (sy + sh) * scale)
        d.rounded_rectangle(r, radius=13 * scale, fill=(*CAP, 255), outline=(*RIM, 220), width=2)
        font = load_font(int(13 * scale), weight="semibold", mono=True)
        bb = d.textbbox((0, 0), lbl, font=font)
        d.text(((r[0] + r[2]) / 2 - (bb[2] - bb[0]) / 2 - bb[0],
                (r[1] + r[3]) / 2 - (bb[3] - bb[1]) / 2 - bb[1]), lbl, font=font, fill=FG)

    # D-Pad (146pt)
    dx0, dy0 = 24.0, thumb_y - dpad_size / 2
    draw_dpad(d, (dx0 * scale, dy0 * scale, (dx0 + dpad_size) * scale, (dy0 + dpad_size) * scale), with_well=False)

    # 66pt 25-degree A / B
    bs = 66.0
    cx = mw - 88.0
    for lbl, bx, by in [("B", cx - 37, thumb_y + 17), ("A", cx + 35, thumb_y - 17)]:
        r = ((bx - bs / 2) * scale, (by - bs / 2) * scale, (bx + bs / 2) * scale, (by + bs / 2) * scale)
        d.ellipse(r, fill=(*CAP, 255), outline=(*RIM, 230), width=2)
        d.ellipse([r[0] + 4, r[1] + 4, r[2] - 4, r[3] - 4], fill=(*CAP_INNER, 160))
        font = load_font(int(18 * scale), weight="bold", mono=True)
        bb = d.textbbox((0, 0), lbl, font=font)
        d.text(((r[0] + r[2]) / 2 - (bb[2] - bb[0]) / 2 - bb[0],
                (r[1] + r[3]) / 2 - (bb[3] - bb[1]) / 2 - bb[1]), lbl, font=font, fill=FG)

    # SELECT / START pills
    ssw, ssh, ssgap = 78.0, 32.0, 18.0
    for lbl, rx in [("SELECT", mw / 2 - ssgap / 2 - ssw), ("START", mw / 2 + ssgap / 2)]:
        r = (rx * scale, start_select_y * scale, (rx + ssw) * scale, (start_select_y + ssh) * scale)
        d.rounded_rectangle(r, radius=ssh * scale / 2, fill=(*CAP, 255), outline=(*RIM, 220), width=2)
        font = load_font(int(9.5 * scale), weight="semibold", mono=True)
        bb = d.textbbox((0, 0), lbl, font=font)
        d.text(((r[0] + r[2]) / 2 - (bb[2] - bb[0]) / 2 - bb[0],
                (r[1] + r[3]) / 2 - (bb[3] - bb[1]) / 2 - bb[1]), lbl, font=font, fill=FG_DIM)

    # 4-icon utility strip (Save · Load · Fast-Forward · Menu)
    utils = ["quicksave", "quickload", "fastforward", "menu"]
    uw, uh, ugap = 64.0, 31.0, 10.0
    tot = uw * len(utils) + ugap * (len(utils) - 1)
    ux = (mw - tot) / 2
    for i, kind in enumerate(utils):
        rx = ux + i * (uw + ugap)
        r = (rx * scale, util_y * scale, (rx + uw) * scale, (util_y + uh) * scale)
        d.rounded_rectangle(r, radius=uh * scale / 2, fill=(*CAP, 255), outline=(*RIM, 220), width=2)
        draw_action_icon(d, kind, (r[0] + r[2]) / 2, (r[1] + r[3]) / 2, scale=scale)
    return img


def render_library_screen(scale: float = 1.6) -> Image.Image:
    """Render PIEMU's monochrome minimal single-screen Library UI."""
    mw, mh = 393.0, 852.0
    W, H = int(round(mw * scale)), int(round(mh * scale))
    img = Image.new("RGBA", (W, H), (*BG, 255))
    d = ImageDraw.Draw(img, "RGBA")

    px = int(22 * scale)
    y = int(76 * scale)
    # Top header
    title_f = load_font(int(26 * scale), weight="bold")
    sub_f = load_font(int(10 * scale), weight="medium", mono=True)
    d.text((px, y), "PIEMU", font=title_f, fill=FG)
    d.text((px, y + int(32 * scale)), "4 GAMES  ·  ALL SYSTEMS", font=sub_f, fill=MUTED)

    # Top-right circular + and sliders buttons (vector icons)
    btn_s = int(34 * scale)
    for idx in range(2):
        bx = W - px - btn_s * (2 - idx) - int(10 * scale) * (1 - idx)
        by = y + int(4 * scale)
        cx, cy = bx + btn_s / 2, by + btn_s / 2
        d.ellipse([bx, by, bx + btn_s, by + btn_s], fill=(*RAISED, 255), outline=(*BORDER, 255), width=2)
        if idx == 0:
            arm = btn_s * 0.22
            d.line([(cx - arm, cy), (cx + arm, cy)], fill=FG, width=2)
            d.line([(cx, cy - arm), (cx, cy + arm)], fill=FG, width=2)
        else:
            # Crisp 3-slider settings icon
            arm = btn_s * 0.22
            for row_i, dy in enumerate((-arm * 0.65, 0, arm * 0.65)):
                d.line([(cx - arm, cy + dy), (cx + arm, cy + dy)], fill=FG, width=2)
                kx = cx + (arm * 0.35 if row_i != 1 else -arm * 0.35)
                d.ellipse([kx - 2.5, cy + dy - 2.5, kx + 2.5, cy + dy + 2.5], fill=FG)

    # Filter pills
    fy = y + int(62 * scale)
    fx = px
    pf = load_font(int(11 * scale), weight="semibold", mono=True)
    for i, label in enumerate(["ALL", "3DS", "DS", "GBA", "GBC"]):
        active = i == 0
        w = draw_pill(
            d, fx, fy, label, pf,
            fill=(*FG, 255) if active else (*SURFACE, 255),
            outline=(*FG, 255) if active else (*BORDER, 255),
            fg=BG if active else FG_DIM,
            pad_x=int(13 * scale), height=int(28 * scale),
        )
        fx += w + int(8 * scale)

    # 2x2 Editorial Cartridge Grid (original demo titles only)
    cards = [
        ("3DS", "ANARCH", "3D · 60 FPS", "3ds_top"),
        ("DS", "MONOLITH", "DUAL · FREEBIOS", "3ds_bot"),
        ("GBA", "SOLAR DRIFT", "CART · 32-BIT", "gba"),
        ("GBC", "STARFIELD", "CART · 8-BIT", "mono"),
    ]
    gy = fy + int(46 * scale)
    gap = int(14 * scale)
    cw = (W - px * 2 - gap) // 2
    ch = int(cw * 1.18)

    for idx, (sys_tag, name, meta, art) in enumerate(cards):
        col = idx % 2
        row = idx // 2
        cx0 = px + col * (cw + gap)
        cy0 = gy + row * (ch + gap)
        d.rounded_rectangle([cx0, cy0, cx0 + cw, cy0 + ch], radius=int(16 * scale),
                            fill=(*CARD, 255), outline=(*BORDER, 255), width=2)

        # Artwork frame inside card
        apad = int(10 * scale)
        ah = int(cw * 0.72)
        ax0, ay0, ax1, ay1 = cx0 + apad, cy0 + apad, cx0 + cw - apad, cy0 + apad + ah
        if art in ("3ds_top", "3ds_bot", "gba"):
            draw_abstract_viewport(d, (ax0, ay0, ax1, ay1), art, show_hud=False)
        else:
            # Braun/Analogue cartridge monogram tile
            d.rounded_rectangle([ax0, ay0, ax1, ay1], radius=int(10 * scale),
                                fill=(26, 26, 33, 255), outline=(56, 56, 68, 255), width=1)
            for k in range(3):
                ly = ay0 + int((12 + k * 7) * scale)
                d.line([(ax0 + int(12 * scale), ly), (ax1 - int(12 * scale), ly)],
                       fill=(255, 255, 255, 26), width=2)
            mf = load_font(int(34 * scale), weight="bold", mono=True)
            bb = d.textbbox((0, 0), "SF", font=mf)
            d.text(((ax0 + ax1) / 2 - (bb[2] - bb[0]) / 2 - bb[0],
                    (ay0 + ay1) / 2 - (bb[3] - bb[1]) / 2 - bb[1] + int(8 * scale)),
                   "SF", font=mf, fill=(235, 235, 240, 230))

        # System micro-badge
        bf = load_font(int(9 * scale), weight="bold", mono=True)
        draw_pill(d, int(ax0 + 8 * scale), int(ay0 + 8 * scale), sys_tag, bf,
                  fill=(9, 9, 11, 215), outline=(255, 255, 255, 50), fg=FG,
                  pad_x=int(7 * scale), height=int(18 * scale))

        nf = load_font(int(13 * scale), weight="semibold")
        mf2 = load_font(int(9.5 * scale), weight="regular", mono=True)
        d.text((cx0 + int(12 * scale), ay1 + int(12 * scale)), name, font=nf, fill=FG)
        d.text((cx0 + int(12 * scale), ay1 + int(32 * scale)), meta, font=mf2, fill=MUTED)

    # Bottom subtle performance preset pill
    by = gy + 2 * (ch + gap) + int(18 * scale)
    d.rounded_rectangle([px, by, W - px, by + int(56 * scale)], radius=int(14 * scale),
                        fill=(*SURFACE, 255), outline=(*BORDER, 255), width=2)
    f1 = load_font(int(12 * scale), weight="semibold")
    f2 = load_font(int(10 * scale), weight="regular", mono=True)
    d.text((px + int(16 * scale), by + int(11 * scale)), "Performance · Balanced", font=f1, fill=FG)
    d.text((px + int(16 * scale), by + int(31 * scale)), "NON-JIT INTERPRETER  ·  AUTO THERMAL", font=f2, fill=MUTED)

    return img


def build_hero_banner() -> None:
    W, H = 2400, 920
    img = draw_studio_backdrop(W, H, glow_center=(1760, 420), glow_radius=950)
    d = ImageDraw.Draw(img, "RGBA")

    # Outer precision hairline border
    d.rounded_rectangle([16, 16, W - 17, H - 17], radius=28, outline=(42, 42, 52, 255), width=2)

    # Left editorial block
    lx = 110
    icon = draw_rounded_icon(APP / "Resources/Assets.xcassets/AppIcon.appiconset/icon-1024.png", 120)
    img.alpha_composite(icon, (lx, 108))

    eyebrow_f = load_font(22, weight="semibold", mono=True)
    d.text((lx + 148, 126), "OPEN SOURCE  ·  iOS & iPadOS 16+", font=eyebrow_f, fill=MUTED)
    wordmark_f = load_font(78, weight="bold")
    d.text((lx + 144, 152), "PIEMU", font=wordmark_f, fill=FG)

    headline_f = load_font(44, weight="semibold")
    d.text((lx, 276), "All-in-One Handheld Emulator", font=headline_f, fill=FG)
    sub_f = load_font(26, weight="regular")
    d.text((lx, 340), "Azahar 2126.2  ·  melonDS 1.0  ·  mGBA 0.10.5", font=sub_f, fill=FG_DIM)
    d.text((lx, 380), "Engineered for standalone non-JIT App Store distribution.", font=sub_f, fill=MUTED)

    # 5 hardware system pills
    px = lx
    py = 456
    pill_f = load_font(22, weight="bold", mono=True)
    for sys_name in ["3DS", "DS", "GBA", "GBC", "GB"]:
        w = draw_pill(d, px, py, sys_name, pill_f,
                      fill=(24, 24, 30, 255), outline=(72, 72, 86, 255), fg=FG,
                      pad_x=24, height=52)
        px += w + 14

    # Bottom metrics strip
    d.line([(lx, 578), (1180, 578)], fill=(44, 44, 54, 255), width=2)
    stats = [
        ("+67.6%", "Non-JIT DynCom Peak"),
        ("FreeBIOS", "Zero-Setup DS Boot"),
        ("GPL-3.0", "No Ads · No Tracking"),
    ]
    stat_v = load_font(40, weight="bold", mono=True)
    stat_l = load_font(20, weight="regular")
    for i, (val, label) in enumerate(stats):
        sx = lx + i * 365
        d.text((sx, 616), val, font=stat_v, fill=FG)
        d.text((sx, 672), label, font=stat_l, fill=MUTED)

    # Bottom footer mono tag
    foot_f = load_font(19, weight="medium", mono=True)
    d.text((lx, 804), "VULKAN → METAL  ·  PURE OLED SKINS  ·  MULTITOUCH + MFi / XBOX / PS / SWITCH",
           font=foot_f, fill=(112, 112, 126, 255))

    # Right side: two overlapping Titanium iPhone 16 Pro hardware mockups
    phone_3ds = render_iphone_shell(render_3ds_screen("portrait", scale=0.88), landscape=False)
    phone_lib = render_iphone_shell(render_library_screen(scale=0.84), landscape=False)

    # Back-right 3DS OLED phone (slightly higher)
    img.alpha_composite(phone_3ds, (1810, 44))
    # Front-left Library phone (slightly lower)
    img.alpha_composite(phone_lib, (1410, 108))

    out_path = OUT / "hero-banner.png"
    img.convert("RGB").save(out_path, optimize=True)
    print(f"Saved {out_path} ({W}x{H})")


def build_controller_showcase() -> None:
    W, H = 2400, 980
    img = draw_studio_backdrop(W, H, glow_center=(1200, 480), glow_radius=1200)
    d = ImageDraw.Draw(img, "RGBA")
    d.rounded_rectangle([16, 16, W - 17, H - 17], radius=28, outline=(42, 42, 52, 255), width=2)

    # Header
    eyebrow_f = load_font(20, weight="semibold", mono=True)
    title_f = load_font(44, weight="bold")
    sub_f = load_font(22, weight="regular")
    d.text((92, 56), "ERGONOMIC MULTI-TOUCH ARCHITECTURE", font=eyebrow_f, fill=MUTED)
    d.text((92, 92), "Pure OLED Black. Tuned for Thumbs.", font=title_f, fill=FG)
    d.text((92, 148), "True UIKit multi-touch controls, 12 zero-overlap vector skin layouts, and unified icon utility bar.",
           font=sub_f, fill=FG_DIM)

    # 3 real hardware frames rendered directly from actual coordinates
    p_3ds = render_iphone_shell(render_3ds_screen("portrait", scale=0.72), landscape=False)
    p_gba = render_iphone_shell(render_gba_portrait(scale=0.72), landscape=False)
    p_land = render_iphone_shell(render_3ds_screen("landscape", scale=0.90), landscape=True)

    # Place cleanly with balanced breathing room between portrait captions
    y_portrait = 192
    x1 = 84
    x2 = x1 + p_3ds.width + 76
    x3 = x2 + p_gba.width + 64
    y_land = y_portrait + (p_3ds.height - p_land.height) // 2 - 20

    img.alpha_composite(p_3ds, (x1, y_portrait))
    img.alpha_composite(p_gba, (x2, y_portrait))
    img.alpha_composite(p_land, (x3, y_land))

    # Captions under each phone
    cap_t = load_font(23, weight="semibold")
    cap_s = load_font(17, weight="regular", mono=True)

    def center_caption(cx: float, y: int, title: str, detail: str) -> None:
        tb = d.textbbox((0, 0), title, font=cap_t)
        sb = d.textbbox((0, 0), detail, font=cap_s)
        d.text((cx - (tb[2] - tb[0]) / 2 - tb[0], y), title, font=cap_t, fill=FG)
        d.text((cx - (sb[2] - sb[0]) / 2 - sb[0], y + 34), detail, font=cap_s, fill=MUTED)

    cap_y = 876
    center_caption(x1 + p_3ds.width / 2, cap_y, "3DS Portrait · OLED", "78pt Stick · 46pt ABXY · L/R/ZL/ZR")
    center_caption(x2 + p_gba.width / 2, cap_y, "GBA / GBC / GB · Ergonomic", "146pt D-Pad · 66pt A/B · 12pt Slack")
    center_caption(x3 + p_land.width / 2, cap_y, "3DS Asymmetric Landscape", "Symmetric 158pt Wings · Icon Utility Bar")

    # Feature highlight strip above landscape phone
    pill_f = load_font(17, weight="semibold", mono=True)
    px = x3 + 56
    py = y_land - 36
    for tag in ["QUICK SAVE + LOAD", "FAST FORWARD", "0 OVERLAPS (12 LAYOUTS)"]:
        w = draw_pill(d, px, py, tag, pill_f,
                      fill=(22, 22, 28, 255), outline=(58, 58, 70, 255), fg=FG_DIM,
                      pad_x=16, height=36)
        px += w + 12

    out_path = OUT / "controller-showcase.png"
    img.convert("RGB").save(out_path, optimize=True)
    print(f"Saved {out_path} ({W}x{H})")


def build_benchmark_chart() -> None:
    W, H = 2400, 820
    img = draw_studio_backdrop(W, H, glow_center=(1900, 220), glow_radius=1000)
    d = ImageDraw.Draw(img, "RGBA")
    d.rounded_rectangle([16, 16, W - 17, H - 17], radius=28, outline=(42, 42, 52, 255), width=2)

    lx, rx = 104, W - 104
    eyebrow_f = load_font(20, weight="semibold", mono=True)
    title_f = load_font(44, weight="bold")
    legend_f = load_font(21, weight="medium")

    d.text((lx, 62), "APPLE SILICON ARM64  ·  NON-JIT INTERPRETER BENCHMARK", font=eyebrow_f, fill=MUTED)
    d.text((lx, 98), "DynCom Extreme Interpreter Optimization", font=title_f, fill=FG)

    # Legend top-right
    leg_y = 112
    d.rounded_rectangle([rx - 520, leg_y + 4, rx - 494, leg_y + 24], radius=5, fill=(64, 64, 78, 255))
    d.text((rx - 482, leg_y), "Bifold Baseline", font=legend_f, fill=MUTED)
    d.rounded_rectangle([rx - 268, leg_y + 4, rx - 242, leg_y + 24], radius=5, fill=(*FG, 255))
    d.text((rx - 230, leg_y), "PIEMU (24d066b)", font=legend_f, fill=FG)

    # Chart panel
    panel_top = 196
    panel_bot = 710
    d.rounded_rectangle([lx, panel_top, rx, panel_bot], radius=20,
                        fill=(*SURFACE, 235), outline=(*BORDER, 255), width=2)

    rows = [
        ("spin.elf", "Tight Loop Throughput", 507.2, 850.0, "+67.6%"),
        ("alu.elf", "Bit-Exact ALU Verification", 436.2, 710.6, "+62.9%"),
        ("StarCruiser7.3dsx", "3D Gameplay Workload", 300.5, 454.7, "+51.3%"),
        ("Anarch.3dsx", "3D First-Person Shooter", 318.0, 469.2, "+47.5%"),
    ]

    max_fps = 900.0
    label_x = lx + 44
    bar_x = lx + 430
    bar_max_w = 1360
    badge_x = rx - 180

    # Vertical reference gridlines
    grid_f = load_font(16, weight="medium", mono=True)
    for tick in (0, 200, 400, 600, 800):
        tx = bar_x + int((tick / max_fps) * bar_max_w)
        d.line([(tx, panel_top + 28), (tx, panel_bot - 42)], fill=(38, 38, 48, 255), width=1)
        d.text((tx - 16, panel_bot - 34), f"{tick}", font=grid_f, fill=MUTED)
    d.text((bar_x + bar_max_w - 30, panel_bot - 34), "FPS", font=grid_f, fill=MUTED)

    name_f = load_font(25, weight="semibold", mono=True)
    desc_f = load_font(18, weight="regular")
    val_f = load_font(20, weight="semibold", mono=True)
    delta_f = load_font(22, weight="bold", mono=True)

    row_h = (panel_bot - panel_top - 64) / len(rows)
    for i, (name, desc, before, after, delta) in enumerate(rows):
        ry = int(panel_top + 26 + i * row_h)
        if i > 0:
            d.line([(lx + 36, ry - 8), (rx - 36, ry - 8)], fill=(36, 36, 45, 255), width=1)

        d.text((label_x, ry + 14), name, font=name_f, fill=FG)
        d.text((label_x, ry + 50), desc, font=desc_f, fill=MUTED)

        # Before bar
        bw = int((before / max_fps) * bar_max_w)
        d.rounded_rectangle([bar_x, ry + 14, bar_x + bw, ry + 40], radius=7, fill=(64, 64, 78, 255))
        d.text((bar_x + bw + 14, ry + 14), f"{before:.1f} FPS", font=val_f, fill=MUTED)

        # After bar
        aw = int((after / max_fps) * bar_max_w)
        d.rounded_rectangle([bar_x, ry + 48, bar_x + aw, ry + 78], radius=8, fill=(*FG, 255))
        d.text((bar_x + aw + 14, ry + 50), f"{after:.1f} FPS", font=val_f, fill=FG)

        # Delta pill on right
        draw_pill(d, badge_x, ry + 24, delta, delta_f,
                  fill=(30, 30, 38, 255), outline=(110, 110, 128, 255), fg=FG,
                  pad_x=20, height=44)

    # Footnote (strictly honest evidence disclosure)
    foot_f = load_font(18, weight="regular")
    d.text((lx, 744),
           "Measured on macOS arm64 headless host (azios_test, software renderer, AZ_TEST_UNLIMITED=1, non-JIT interpreter). "
           "iPhone/iPad FPS varies by device generation, thermal state, and Vulkan shader compilation.",
           font=foot_f, fill=MUTED)

    out_path = OUT / "benchmark-chart.png"
    img.convert("RGB").save(out_path, optimize=True)
    print(f"Saved {out_path} ({W}x{H})")


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    build_hero_banner()
    build_controller_showcase()
    build_benchmark_chart()
