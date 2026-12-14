<p align="center">
  <img src="docs/images/hero-banner.png" alt="PIEMU — All-in-One Handheld Emulator for iOS & iPadOS" width="100%" />
</p>

<p align="center">
  <strong>English</strong> · <a href="README.ko.md">한국어</a>
  <br>
  <a href="https://mindsurf0176.github.io/PIEMU/ja/">日本語</a> · <a href="https://mindsurf0176.github.io/PIEMU/zh-hans/">简体中文</a> · <a href="https://mindsurf0176.github.io/PIEMU/zh-hant/">繁體中文</a> · <a href="https://mindsurf0176.github.io/PIEMU/fr/">Français</a> · <a href="https://mindsurf0176.github.io/PIEMU/de/">Deutsch</a> · <a href="https://mindsurf0176.github.io/PIEMU/es/">Español</a> · <a href="https://mindsurf0176.github.io/PIEMU/pt-br/">Português</a> · <a href="https://mindsurf0176.github.io/PIEMU/it/">Italiano</a>
</p>

<p align="center">
  <a href="LICENSE.txt"><img src="https://img.shields.io/badge/License-GPL%20v3%2B-18181B?style=flat-square&labelColor=09090B" alt="License: GPL v3+" /></a>
  <a href="#build"><img src="https://img.shields.io/badge/Platform-iOS%2016%2B%20%7C%20iPadOS%2016%2B-18181B?style=flat-square&labelColor=09090B" alt="Platform: iOS 16+ | iPadOS 16+" /></a>
  <a href="#supported-systems"><img src="https://img.shields.io/badge/Systems-3DS%20%C2%B7%20DS%20%C2%B7%20GBA%20%C2%B7%20GBC%20%C2%B7%20GB-18181B?style=flat-square&labelColor=09090B" alt="Systems: 3DS · DS · GBA · GBC · GB" /></a>
  <a href="https://github.com/mindsurf0176/PIEMU/releases/tag/v1.0.0"><img src="https://img.shields.io/badge/Release-v1.0.0-F5F5F7?style=flat-square&labelColor=09090B" alt="Release v1.0.0" /></a>
  <a href="https://mindsurf0176.github.io/PIEMU/"><img src="https://img.shields.io/badge/Web-GitHub%20Pages-18181B?style=flat-square&labelColor=09090B" alt="GitHub Pages" /></a>
</p>

<p align="center">
  <a href="#supported-systems">Systems</a> ·
  <a href="#controllers">Controllers</a> ·
  <a href="#benchmarks">Benchmarks</a> ·
  <a href="#architecture">Architecture</a> ·
  <a href="#build">Build</a> ·
  <a href="https://mindsurf0176.github.io/PIEMU/support.html">Support</a> ·
  <a href="https://mindsurf0176.github.io/PIEMU/privacy.html">Privacy Policy</a>
</p>

---

# PIEMU — 3DS, DS and GBA emulator for iPhone and iPad

PIEMU is an open-source iOS and iPadOS emulator for 3DS, Nintendo DS, Game Boy Advance (GBA), Game Boy Color (GBC) and Game Boy (GB). Import your own games, play with touch controls or a gamepad and export ZIP backups of your saves. No ads or account required.

Games and encryption keys are not included. Import only unencrypted files you have the right to use.

<a id="supported-systems"></a>

## Supported Systems

| System | Core | License | BIOS | Formats | Highlights |
|---|---|---|---|---|---|
| **3DS** | [Azahar](https://github.com/azahar-emu/azahar) `2126.2` | `GPL-2.0+` / `GPL-3.0+` | Not required | `.3ds`, `.cci`, `.cxi`, `.cia`, `.3dsx` | Extreme non-JIT DynCom optimization, Vulkan → Metal (`MoltenVK`), local Wi-Fi multiplayer |
| **Nintendo DS** | [melonDS](https://github.com/melonDS-emu/melonDS) `1.0` | `GPL-3.0-or-later` | **FreeBIOS built-in** | `.nds`, `.zip` | Zero-setup boot without external BIOS files, 256×192 dual-screen touch, native `59.8261 Hz` pacing |
| **GBA / GBC / GB** | [mGBA](https://github.com/mgba-emu/mgba) `0.10.5` | `MPL-2.0` | Not required | `.gba`, `.gbc`, `.gb`, `.zip` | Native C core, native `59.7275 Hz` pacing, Sharp / LCD Grid / Smooth filters |

> `.zip` ROM archives are automatically extracted on import (`+` picker) and when opened from the iOS Files app.

<a id="controllers"></a>

## Ergonomic OLED Controllers

<p align="center">
  <img src="docs/images/controller-showcase.png" alt="PIEMU 3DS Portrait, GBA Portrait, and 3DS Asymmetric Landscape OLED Controllers" width="100%" />
</p>

- **Native UIKit Multi-Touch Engine**: Simultaneous D-Pad + face-button presses, fluid thumb-slide input across face buttons, forgiving `12pt` hit slack, and exact-frame-first hit resolution so adjacent pills never misfire.
- **2 Custom Vector Skins (12 Zero-Overlap Layouts)**: `piemu-classic` (pure OLED black) and `piemu-minimal-flex` (translucent overlay) tailored for iPhone Edge-to-Edge, iPhone Standard, and iPad in both portrait and landscape.
- **Unified Icon Utility Bar**: Quick Save and Quick Load sit side-by-side across all 5 systems alongside Fast-Forward and Menu using matching crisp vector icons (`↓` `↑` `▶▶` `≡`).
- **Full Hardware Gamepad Support**: MFi, Xbox, PlayStation, and Nintendo Switch controllers with automatic full-screen virtual control hiding and hardware hotkeys (`R2` Fast-Forward, `L2` Quick Save, `L2+R2` / `Home` Menu).

## Highlights

- **Non-JIT Performance Presets & Auto-Protection**: 5 presets (`Battery Saver`, `Balanced`, `Performance`, `Quality`, `Custom`) with automatic session-only resolution throttling under thermal (`ProcessInfo.thermalState`) or memory pressure.
- **Auto-Resume & 10-Slot Save States**: Automatic slot-0 state saving on pause or backgrounding, one-tap bottom Quick Save / Quick Load with toast confirmation, and 10 thumbnail-backed save slots.
- **Free ZIP Save Backups**: Export and restore ZIP archives containing 3DS, DS, and GBA/GBC/GB battery saves (`saves/`) and save states.
- **Monochrome Editorial Library**: System filter pills, favorites, sorting, custom cover art, Braun/Analogue-inspired cartridge monogram covers for GBA/GBC/GB, live Gateway cheat reloading (`az_reload_cheats`), and English / Korean (`en` / `ko`) localization.
- **No Ads · No Tracking · No Subscriptions**: Playing, saving, backups, and default skins are completely free. Optional one-time `PIEMU Pro` (`com.minseo.piemu.pro`, StoreKit 2) permanently unlocks custom skins, advanced graphics, cheats, and custom cover art.

<a id="benchmarks"></a>

## Non-JIT Interpreter Performance

<p align="center">
  <img src="docs/images/benchmark-chart.png" alt="PIEMU vs Bifold Non-JIT DynCom Interpreter Benchmark Chart" width="100%" />
</p>

Measured on an Apple Silicon arm64 headless host (`azios_test`, software renderer, `AZ_TEST_UNLIMITED=1`, non-JIT interpreter) against the upstream Bifold baseline. `alu.elf` was verified bit-exact (`specialized == generic == loop == JIT`).

| Benchmark | Bifold Baseline | PIEMU (`24d066b`) | Gain |
|---|---:|---:|---:|
| `spin.elf` | `507.2` avg / `547.6` peak FPS | **`850.0` avg / `877.1` peak FPS** | **+67.6% / +60.2%** |
| `alu.elf` (t=1–4s) | `436.2` avg / `446.7` peak FPS | **`710.6` avg / `712.8` peak FPS** | **+62.9% / +59.6%** |
| `StarCruiser7.3dsx` (3D) | `300.5` avg / `323.7` peak FPS | **`454.7` avg / `512.3` peak FPS** | **+51.3% / +58.3%** |
| `Anarch.3dsx` (3D FPS) | `318.0` avg / `341.7` peak FPS | **`469.2` avg / `479.9` peak FPS** | **+47.5% / +40.4%** |

> Note: Figures above are macOS arm64 host measurements. Real iPhone/iPad frame rates vary by device generation, thermal state, and Vulkan shader compilation.

<a id="architecture"></a>

## Architecture

```mermaid
flowchart LR
    UI["SwiftUI App\nLibrary · Settings · OLED Controls"] --> Router{"GameSystem Router"}
    Router -->|"3DS"| AZ["AzaharCore (C/C++)\nNon-JIT DynCom · 0003 Perf Patch"]
    Router -->|"DS"| NDS["MelonDSCore (C++)\nmelonDS 1.0 · Built-in FreeBIOS"]
    Router -->|"GBA / GBC / GB"| MGBA["MGBACore (C)\nmGBA 0.10.5 · MPL-2.0"]

    AZ --> MVK["MoltenVK → Metal"]
    NDS --> AUD["AVAudioEngine\nStereo Frame Ring"]
    MGBA --> AUD
    UI --> IO["UIKit Multi-Touch · GameController\nZIP Backup · StoreKit 2"]
```

## Repository Layout

```text
App/          SwiftUI app (Library, 3DS/DS/GBA emulation, vector skins, Settings, StoreKit 2, L10n, Licenses)
Core/         AzaharCore C/C++ bridge (session, input, cheats, multiplayer, App Store non-JIT guards)
Cores/
  melonDS/    melonDS 1.0 iOS arm64 static core C/C++ bridge & modulemap
  mGBA/       mGBA 0.10.5 iOS arm64 static core C bridge & modulemap
patches/      Azahar 2126.2 / dynarmic / oaknut patches (0001–0003)
scripts/      bootstrap.sh, build-core-ios.sh, build-melonds-ios.sh, build-mgba-ios.sh, skin/asset generators
docs/         GitHub Pages site (EN & KO), Privacy Policy, Support, App Store metadata & checklist
Server/       Optional self-hosted multiplayer lobby & room server (Docker Compose)
project.yml   XcodeGen project specification
```

<a id="build"></a>

## Build Instructions (macOS)

Requirements: Xcode 16+ (iOS 16+ SDK), `brew install cmake ninja xcodegen`

```bash
# 1. Fetch Azahar 2126.2 sources & submodules and apply patches (0001–0003)
./scripts/bootstrap.sh

# 2. Build standalone non-JIT 3DS core (ThinLTO, arm64, libAzaharCore.a + MoltenVK)
./scripts/build-core-ios.sh --flavor appstore

# 3. Build Nintendo DS (melonDS 1.0) and GBA/GBC/GB (mGBA 0.10.5) iOS arm64 static cores
./scripts/build-melonds-ios.sh
./scripts/build-mgba-ios.sh

# 4. Generate and open the Xcode project
xcodegen generate
open PIEMU.xcodeproj
```

- Select your own Development Team and Bundle Identifier in Xcode to build and deploy to an iPhone or iPad.
- If you modify DynCom interpreter handlers, regenerate the tail-call dispatch code:
  ```bash
  python3 scripts/tools/gen_dyncom_tailcall.py external/azahar/src/core/arm external/azahar/src/core/arm/dyncom/arm_dyncom_interpreter_tc.inc
  ```

---

## Legal & License

- **No Games, Firmware, or Keys Included**: PIEMU does not bundle any games, system firmware, or encryption keys (`ENABLE_BUILTIN_KEYBLOB=OFF`). Use only decrypted files that you legally own.
- **GNU GPL v3.0 or later**: PIEMU is derived from [Bifold](https://github.com/Bifold-Emu/Bifold), [Azahar](https://github.com/azahar-emu/azahar) 2126.2, [melonDS](https://github.com/melonDS-emu/melonDS) 1.0, and [mGBA](https://github.com/mgba-emu/mgba) 0.10.5 (`MPL-2.0`), and is distributed under the **GNU General Public License v3.0 or later** ([LICENSE.txt](LICENSE.txt)). This repository provides the full Corresponding Source including patches (`patches/`), build scripts (`scripts/`), and app/core sources (`App/`, `Core/`, `Cores/`).
- Full third-party notices and license texts are in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) and `App/Licenses/texts/`.
