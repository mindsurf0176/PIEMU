#!/usr/bin/env python3
"""Generate App Store Connect-ready screenshots for PIEMU (iPhone 6.9" & iPad 13", EN & KO).

Exact Apple App Store Connect required dimensions (RGB, no alpha):
- iPhone 6.9" Display: 1320 x 2868 px
- iPad 13" Display:    2064 x 2752 px

Outputs to /Volumes/ProjectsSSD/Work/piemu/appstore-screenshots/{en,ko}/{iphone-6.9,ipad-13}/.
Zero third-party copyrighted game IP; renders PIEMU's exact UI & vector skin coordinates.
"""

from __future__ import annotations

import sys
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

sys.path.insert(0, str(Path(__file__).resolve().parent))
import generate_github_assets as g  # noqa: E402

OUT_ROOT = Path("/Volumes/ProjectsSSD/Work/piemu/appstore-screenshots")

SLIDES = {
    "en": [
        ("01-library.png", "3DS · DS · GBA · GBC · GB", "Five Consoles.\nOne Clean Library.", "Import games & .zip archives with instant system filtering."),
        ("02-3ds-oled.png", "PURE OLED VECTOR SKINS", "Dual-Screen Play,\nTuned for Thumbs.", "Side L/R/ZL/ZR paddles and zero-overlap ergonomic layout."),
        ("03-gba-ergonomic.png", "NATIVE UIKIT MULTI-TOUCH", "Crisp Retro Controls\nWith Zero Clutter.", "146pt D-Pad, 25° A/B buttons, LCD grid & unified icon bar."),
        ("04-landscape.png", "ASYMMETRIC LANDSCAPE", "Wider Dual View.\nSymmetric Wings.", "Larger top screen with dedicated touch display & gamepad support."),
        ("05-settings.png", "NON-JIT · ZERO TRACKING", "Smart Performance &\nFree Save Backups.", "One-tap presets, thermal guard, auto-resume & ZIP/iCloud backup."),
    ],
    "ko": [
        ("01-library.png", "3DS · DS · GBA · GBC · GB", "다섯 기종을\n하나의 보관함에.", ".zip 자동 압축 해제와 기종별 필터로 깔끔하게 정리합니다."),
        ("02-3ds-oled.png", "순수 OLED 벡터 스킨", "엄지에 맞춘\n듀얼 스크린 조작.", "사이드 L/R/ZL/ZR 패들과 겹침 없는 인체공학 레이아웃."),
        ("03-gba-ergonomic.png", "네이티브 UIKit 멀티터치", "군더더기 없는\n클래식 조작감.", "146pt 십자키, 25° A/B 버튼, LCD 격자, 통합 아이콘 바."),
        ("04-landscape.png", "비대칭 가로 듀얼 스크린", "더 넓은 화면,\n대칭형 조작부.", "시원한 상단 메인 화면과 MFi·Xbox·PS·Switch 게임패드 지원."),
        ("05-settings.png", "비-JIT 최적화 · 추적 없음", "원터치 성능 프리셋과\n무료 세이브 백업.", "발열 자동 보호, 자동 이어하기, ZIP·iCloud Drive 백업 지원."),
    ],
}


def load_ui_font(size: int, weight: str = "regular", lang: str = "en", mono: bool = False) -> ImageFont.FreeTypeFont:
    if mono:
        return g.load_font(size, weight=weight, mono=True)
    if lang == "ko":
        # AppleSDGothicNeo.ttc indices: 0=Regular, 2=Medium, 4=SemiBold, 6=Bold, 8=ExtraBold
        ko_path = "/System/Library/Fonts/AppleSDGothicNeo.ttc"
        idx = {"regular": 0, "medium": 2, "semibold": 4, "bold": 6, "heavy": 8}.get(weight, 0)
        return ImageFont.truetype(ko_path, size, index=idx)
    return g.load_font(size, weight=weight, mono=False)


def render_settings_screen(lang: str = "en", scale: float = 2.0) -> Image.Image:
    """Render PIEMU's clean monochrome Settings & Performance Preset screen."""
    mw, mh = 393.0, 852.0
    W, H = int(round(mw * scale)), int(round(mh * scale))
    img = Image.new("RGBA", (W, H), (*g.BG, 255))
    d = ImageDraw.Draw(img)

    px = int(22 * scale)
    y = int(76 * scale)
    tf = load_ui_font(int(26 * scale), "bold", lang)
    sf = g.load_font(int(10 * scale), "medium", mono=True)
    d.text((px, y), "Settings" if lang == "en" else "설정", font=tf, fill=g.FG)
    d.text((px, y + int(34 * scale)), "PIEMU  ·  NON-JIT ENGINE", font=sf, fill=g.MUTED)

    # One-tap Performance Presets Card
    cy = y + int(68 * scale)
    ch = int(162 * scale)
    d.rounded_rectangle([px, cy, W - px, cy + ch], radius=int(18 * scale),
                        fill=(*g.CARD, 255), outline=(*g.BORDER, 255), width=2)
    h1 = load_ui_font(int(13 * scale), "semibold", lang)
    h2 = load_ui_font(int(11 * scale), "regular", lang)
    d.text((px + int(16 * scale), cy + int(16 * scale)),
           "Performance Preset" if lang == "en" else "성능 프리셋", font=h1, fill=g.FG)
    d.text((px + int(16 * scale), cy + int(38 * scale)),
           "Auto thermal & memory protection active" if lang == "en" else "발열 · 메모리 자동 보호 활성화됨",
           font=h2, fill=g.MUTED)

    presets = ["Battery", "Speed", "Balanced", "Quality"] if lang == "en" else ["절전", "속도", "균형", "화질"]
    pgap = int(8 * scale)
    pw = (W - px * 2 - int(32 * scale) - pgap * 3) // 4
    py = cy + int(76 * scale)
    ph = int(66 * scale)
    pf = load_ui_font(int(12 * scale), "semibold", lang)
    for i, label in enumerate(presets):
        rx = px + int(16 * scale) + i * (pw + pgap)
        active = i == 2
        d.rounded_rectangle([rx, py, rx + pw, py + ph], radius=int(12 * scale),
                            fill=(*g.FG, 255) if active else (*g.RAISED, 255),
                            outline=(*g.FG, 255) if active else (*g.BORDER, 255), width=2)
        bb = d.textbbox((0, 0), label, font=pf)
        d.text((rx + (pw - (bb[2] - bb[0])) / 2 - bb[0],
                py + (ph - (bb[3] - bb[1])) / 2 - bb[1]),
               label, font=pf, fill=g.BG if active else g.FG)

    # Feature rows card
    ry = cy + ch + int(18 * scale)
    rows = (
        [
            ("Auto-Resume (Slot 0)", "ON"),
            ("Handheld Filter", "LCD Grid"),
            ("Hide Pad w/ Gamepad", "ON"),
            ("DS FreeBIOS", "Built-in"),
            ("ZIP / iCloud Backup", "Free"),
            ("Ads & Analytics", "None"),
        ]
        if lang == "en"
        else [
            ("자동 이어하기 (슬롯 0)", "켜짐"),
            ("휴대용 화면 필터", "LCD 격자"),
            ("게임패드 연결 시 풀스크린", "켜짐"),
            ("DS FreeBIOS", "내장됨"),
            ("ZIP · iCloud 세이브 백업", "무료"),
            ("광고 및 사용자 추적", "없음"),
        ]
    )
    row_h = int(56 * scale)
    card_h = row_h * len(rows)
    d.rounded_rectangle([px, ry, W - px, ry + card_h], radius=int(18 * scale),
                        fill=(*g.CARD, 255), outline=(*g.BORDER, 255), width=2)
    rf = load_ui_font(int(13 * scale), "medium", lang)
    vf = load_ui_font(int(12 * scale), "semibold", lang)
    for i, (k, v) in enumerate(rows):
        yy = ry + i * row_h
        if i > 0:
            d.line([(px + int(16 * scale), yy), (W - px - int(16 * scale), yy)], fill=(36, 36, 44, 255), width=1)
        d.text((px + int(16 * scale), yy + int(19 * scale)), k, font=rf, fill=g.FG)
        bb = d.textbbox((0, 0), v, font=vf)
        d.text((W - px - int(16 * scale) - (bb[2] - bb[0]) - bb[0], yy + int(20 * scale)),
               v, font=vf, fill=g.FG_DIM)

    # Bottom Pro card
    py2 = ry + card_h + int(18 * scale)
    ph2 = int(96 * scale)
    d.rounded_rectangle([px, py2, W - px, py2 + ph2], radius=int(18 * scale),
                        fill=(26, 26, 34, 255), outline=(88, 88, 106, 255), width=2)
    d.text((px + int(18 * scale), py2 + int(18 * scale)),
           "PIEMU Pro · One-Time Purchase" if lang == "en" else "PIEMU Pro · 1회 평생 구매",
           font=h1, fill=g.FG)
    d.text((px + int(18 * scale), py2 + int(44 * scale)),
           "Custom skins · Graphics · Cheats · Covers" if lang == "en" else "커스텀 스킨 · 고급 그래픽 · 치트 · 표지",
           font=h2, fill=g.FG_DIM)

    return img


def make_slide(W: int, H: int, lang: str, idx: int, spec: tuple[str, str, str, str], is_ipad: bool) -> Image.Image:
    fname, eyebrow, headline, sub = spec
    img = g.draw_studio_backdrop(W, H, glow_center=(W * 0.5, H * 0.42), glow_radius=W * 0.82)
    d = ImageDraw.Draw(img)

    pad_x = int(W * 0.085)
    top_y = int(H * (0.055 if not is_ipad else 0.052))

    # Eyebrow pill (use AppleSDGothicNeo for Korean so Hangul glyphs never drop)
    ef = load_ui_font(int(W * (0.023 if not is_ipad else 0.017)), "semibold", lang=lang, mono=(lang == "en"))
    g.draw_pill(d, pad_x, top_y, eyebrow, ef,
                fill=(22, 22, 28, 255), outline=(60, 60, 72, 255), fg=g.FG_DIM,
                pad_x=int(W * 0.024), height=int(H * (0.026 if not is_ipad else 0.028)))

    # Bold Headline (2 lines)
    hf = load_ui_font(int(W * (0.074 if not is_ipad else 0.056)), "bold", lang)
    hy = top_y + int(H * 0.044)
    line_step = int(W * (0.088 if not is_ipad else 0.066))
    for i, line in enumerate(headline.split("\n")):
        d.text((pad_x, hy + i * line_step), line, font=hf, fill=g.FG)

    # Subtitle
    sf = load_ui_font(int(W * (0.031 if not is_ipad else 0.023)), "regular", lang)
    sy = hy + 2 * line_step + int(H * 0.012)
    d.text((pad_x, sy), sub, font=sf, fill=g.MUTED)

    # Device Mockup Area
    dev_top = sy + int(H * 0.055)
    avail_h = H - dev_top - int(H * 0.035)
    avail_w = W - pad_x * 2

    if idx == 3:
        # Landscape 3DS showcase
        sc = min((avail_w - 140) / 852.0, (avail_h * 0.62) / 393.0)
        phone = g.render_iphone_shell(g.render_3ds_screen("landscape", scale=sc), landscape=True)
        px = (W - phone.width) // 2
        py = dev_top + int((avail_h - phone.height) * 0.36)
        img.alpha_composite(phone, (px, py))

        # Spec pills below landscape phone
        pf = g.load_font(int(W * (0.022 if not is_ipad else 0.016)), "semibold", mono=True)
        tags = ["SYMMETRIC 158pt WINGS", "DUAL TOUCH", "MFi / XBOX / PS / SWITCH"]
        # Measure total width for centered row
        widths = [d.textbbox((0, 0), t, font=pf)[2] + int(W * 0.044) for t in tags]
        gap = int(W * 0.016)
        total = sum(widths) + gap * (len(tags) - 1)
        if total <= avail_w:
            tx = (W - total) // 2
            ty = py + phone.height + int(H * 0.028)
            for t in tags:
                w = g.draw_pill(d, tx, ty, t, pf,
                                fill=(20, 20, 26, 255), outline=(58, 58, 70, 255), fg=g.FG_DIM,
                                pad_x=int(W * 0.020), height=int(H * 0.026))
                tx += w + gap
        else:
            # Stack cleanly in 2 rows on narrow iPhone portrait canvas
            ty = py + phone.height + int(H * 0.024)
            for t in tags:
                bw = d.textbbox((0, 0), t, font=pf)[2] + int(W * 0.044)
                g.draw_pill(d, (W - bw) // 2, ty, t, pf,
                            fill=(20, 20, 26, 255), outline=(58, 58, 70, 255), fg=g.FG_DIM,
                            pad_x=int(W * 0.022), height=int(H * 0.027))
                ty += int(H * 0.036)
    else:
        # Portrait iPhone mockup
        sc = min((avail_w * (0.86 if not is_ipad else 0.56)) / 393.0, (avail_h * 0.96) / 852.0)
        if idx == 0:
            screen = g.render_library_screen(scale=sc)
        elif idx == 1:
            screen = g.render_3ds_screen("portrait", scale=sc)
        elif idx == 2:
            screen = g.render_gba_portrait(scale=sc)
        else:
            screen = render_settings_screen(lang=lang, scale=sc)
        phone = g.render_iphone_shell(screen, landscape=False)
        px = (W - phone.width) // 2
        py = dev_top + (avail_h - phone.height) // 2
        img.alpha_composite(phone, (px, py))

    return img.convert("RGB")


def main() -> None:
    targets = [
        ("iphone-6.9", 1320, 2868, False),
        ("ipad-13", 2064, 2752, True),
    ]
    count = 0
    for lang, slides in SLIDES.items():
        for folder_name, W, H, is_ipad in targets:
            out_dir = OUT_ROOT / lang / folder_name
            out_dir.mkdir(parents=True, exist_ok=True)
            for idx, spec in enumerate(slides):
                im = make_slide(W, H, lang, idx, spec, is_ipad)
                out_path = out_dir / spec[0]
                im.save(out_path, optimize=True)
                assert im.size == (W, H) and im.mode == "RGB"
                count += 1
    print(f"Generated {count} App Store Connect screenshots in {OUT_ROOT}")


if __name__ == "__main__":
    main()
