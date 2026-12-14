<p align="center">
  <img src="docs/images/hero-banner.png" alt="PIEMU — iOS 및 iPadOS용 올인원 휴대용 에뮬레이터" width="100%" />
</p>

<p align="center">
  <a href="README.md">English</a> · <strong>한국어</strong>
  <br>
  <a href="https://mindsurf0176.github.io/PIEMU/ja/">日本語</a> · <a href="https://mindsurf0176.github.io/PIEMU/zh-hans/">简体中文</a> · <a href="https://mindsurf0176.github.io/PIEMU/zh-hant/">繁體中文</a> · <a href="https://mindsurf0176.github.io/PIEMU/fr/">Français</a> · <a href="https://mindsurf0176.github.io/PIEMU/de/">Deutsch</a> · <a href="https://mindsurf0176.github.io/PIEMU/es/">Español</a> · <a href="https://mindsurf0176.github.io/PIEMU/pt-br/">Português</a> · <a href="https://mindsurf0176.github.io/PIEMU/it/">Italiano</a>
</p>

<p align="center">
  <a href="LICENSE.txt"><img src="https://img.shields.io/badge/License-GPL%20v3%2B-18181B?style=flat-square&labelColor=09090B" alt="License: GPL v3+" /></a>
  <a href="#build"><img src="https://img.shields.io/badge/Platform-iOS%2016%2B%20%7C%20iPadOS%2016%2B-18181B?style=flat-square&labelColor=09090B" alt="Platform: iOS 16+ | iPadOS 16+" /></a>
  <a href="#supported-systems"><img src="https://img.shields.io/badge/Systems-3DS%20%C2%B7%20DS%20%C2%B7%20GBA%20%C2%B7%20GBC%20%C2%B7%20GB-18181B?style=flat-square&labelColor=09090B" alt="Systems: 3DS · DS · GBA · GBC · GB" /></a>
  <a href="https://github.com/mindsurf0176/PIEMU/releases/tag/v1.0.0"><img src="https://img.shields.io/badge/Release-v1.0.0-F5F5F7?style=flat-square&labelColor=09090B" alt="Release v1.0.0" /></a>
  <a href="https://mindsurf0176.github.io/PIEMU/ko/"><img src="https://img.shields.io/badge/Web-GitHub%20Pages-18181B?style=flat-square&labelColor=09090B" alt="GitHub Pages" /></a>
</p>

<p align="center">
  <a href="#supported-systems">지원 기종</a> ·
  <a href="#controllers">터치 컨트롤러</a> ·
  <a href="#benchmarks">비-JIT 성능</a> ·
  <a href="#architecture">아키텍처</a> ·
  <a href="#build">빌드 방법</a> ·
  <a href="https://mindsurf0176.github.io/PIEMU/support.html">지원</a> ·
  <a href="https://mindsurf0176.github.io/PIEMU/privacy.html">개인정보 처리방침</a>
</p>

---

# PIEMU — 아이폰·아이패드용 3DS, DS, GBA 에뮬레이터

PIEMU는 광고나 회원 가입 없이 3DS, 닌텐도 DS, 게임보이 어드밴스(GBA), 게임보이 컬러(GBC), 게임보이(GB)를 지원하는 오픈소스 iOS·iPadOS 에뮬레이터입니다. 보유한 게임 파일을 가져와 터치나 게임패드로 플레이하고, 세이브를 무료로 ZIP 백업할 수 있습니다.

게임과 암호화 키는 포함되지 않습니다. 이용 권한이 있는 암호화되지 않은 파일만 가져오세요.

<a id="supported-systems"></a>

## 지원 기종

| 기종 | 코어 | 라이선스 | BIOS | 지원 형식 | 특징 |
|---|---|---|---|---|---|
| **3DS** | [Azahar](https://github.com/azahar-emu/azahar) `2126.2` | `GPL-2.0+` / `GPL-3.0+` | 불필요 | `.3ds`, `.cci`, `.cxi`, `.cia`, `.3dsx` | DynCom 비-JIT 극한 최적화, Vulkan → Metal (`MoltenVK`), 로컬 Wi-Fi 멀티플레이 |
| **Nintendo DS** | [melonDS](https://github.com/melonDS-emu/melonDS) `1.0` | `GPL-3.0-or-later` | **FreeBIOS 내장** | `.nds`, `.zip` | 별도 BIOS 없이 즉시 실행, 256×192 듀얼 스크린 터치, `59.8261 Hz` 페이싱 |
| **GBA / GBC / GB** | [mGBA](https://github.com/mgba-emu/mgba) `0.10.5` | `MPL-2.0` | 불필요 | `.gba`, `.gbc`, `.gb`, `.zip` | mGBA 기반 C 코어, `59.7275 Hz` 페이싱, 선명·LCD 격자·부드럽게 필터 |

> `.zip` 압축 ROM은 `+` 가져오기 및 iOS 파일 앱 "PIEMU로 열기" 시 자동으로 압축 해제됩니다.

<a id="controllers"></a>

## 인체공학 OLED 컨트롤러

<p align="center">
  <img src="docs/images/controller-showcase.png" alt="PIEMU 3DS 세로, GBA 세로, 3DS 비대칭 가로 OLED 컨트롤러" width="100%" />
</p>

- **순수 UIKit 멀티터치 오버레이**: 방향키와 페이스 버튼 동시 입력, 버튼 간 자연스러운 슬라이드, `12pt` 히트 여유와 정확한 영역 우선 판정으로 인접 버튼 오터치를 방지합니다.
- **자체 제작 벡터 스킨 2종 (12개 레이아웃 무겹침 검증)**: `piemu-classic`(순수 OLED 블랙) 및 `piemu-minimal-flex`(반투명 플렉스)를 iPhone Edge-to-Edge, Standard, iPad 세로/가로에 맞춰 제공합니다.
- **통일된 아이콘 유틸리티 바**: 3DS·DS·GBA/GBC/GB 전 기종에서 **퀵세이브 · 퀵로드**를 나란히 배치하고 저장(`↓`)·불러오기(`↑`)·배속(`▶▶`)·메뉴(`≡`) 벡터 아이콘으로 통일했습니다.
- **물리 게임패드 풀지원**: MFi, Xbox, PlayStation, Nintendo Switch 컨트롤러 연결 시 가상 버튼 자동 숨김(풀스크린 전환) 및 핫키(`R2` 배속, `L2` 퀵세이브, `L2+R2`/`Home` 메뉴)를 지원합니다.

## 주요 기능

- **비-JIT 성능 프리셋 & 자동 보호**: 배터리 절약 / 균형 / 고성능 / 최고 화질 / 사용자 지정 5종 프리셋과 발열(`ProcessInfo.thermalState`)·메모리 압박 시 세션 한정 해상도 자동 조정.
- **자동 이어하기 & 10슬롯 세이브스테이트**: 앱 전환·일시정지 시 슬롯 0 자동 저장, 하단 원터치 퀵세이브/퀵로드와 토스트 피드백, 스크린샷 썸네일이 포함된 10개 슬롯 관리.
- **무료 ZIP 세이브 백업**: 3DS·DS·GBA/GBC/GB 전체 배터리 세이브(`saves/`)와 세이브스테이트를 표준 ZIP으로 백업·복원합니다.
- **모노크롬 보관함 & 편의 기능**: 기종 필터, 즐겨찾기, 정렬, 커스텀 표지, GBA/GBC/GB 카트리지 모노그램 자동 표지, Gateway 치트 실시간 반영(`az_reload_cheats`), 한국어·영어(`ko`/`en`) 현지화.
- **광고 없음 · 추적 없음 · 구독 없음**: 모든 플레이·저장·백업·기본 스킨은 무료이며, 선택형 1회 구매 `PIEMU Pro` (`com.minseo.piemu.pro`, StoreKit 2)로 커스텀 스킨·고급 그래픽·치트·커스텀 표지를 영구 해제할 수 있습니다.

<a id="benchmarks"></a>

## 비-JIT 인터프리터 성능

<p align="center">
  <img src="docs/images/benchmark-chart.png" alt="PIEMU vs Bifold 비-JIT DynCom 인터프리터 벤치마크 차트" width="100%" />
</p>

Apple Silicon arm64 헤드리스 호스트(`azios_test`, 소프트웨어 렌더러, `AZ_TEST_UNLIMITED=1`, 비-JIT 인터프리터)에서 기존 Bifold 베이스라인 대비 실측한 결과입니다. `alu.elf`는 `specialized == generic == loop == JIT` 비트 일치를 검증했습니다.

| 벤치마크 | Bifold 베이스라인 | PIEMU (`24d066b`) | 향상폭 |
|---|---:|---:|---:|
| `spin.elf` | 평균 `507.2` / 최고 `547.6` FPS | **평균 `850.0` / 최고 `877.1` FPS** | **+67.6% / +60.2%** |
| `alu.elf` (t=1~4s) | 평균 `436.2` / 최고 `446.7` FPS | **평균 `710.6` / 최고 `712.8` FPS** | **+62.9% / +59.6%** |
| `StarCruiser7.3dsx` (3D) | 평균 `300.5` / 최고 `323.7` FPS | **평균 `454.7` / 최고 `512.3` FPS** | **+51.3% / +58.3%** |
| `Anarch.3dsx` (3D FPS) | 평균 `318.0` / 최고 `341.7` FPS | **평균 `469.2` / 최고 `479.9` FPS** | **+47.5% / +40.4%** |

> 참고: 위 수치는 macOS arm64 호스트 측정치이며, iPhone/iPad 실기기 성능은 기기 세대·발열 상태·Vulkan 셰이더 컴파일에 따라 달라집니다.

<a id="architecture"></a>

## 아키텍처

```mermaid
flowchart LR
    UI["SwiftUI App\n보관함 · 설정 · OLED 컨트롤러"] --> Router{"GameSystem Router"}
    Router -->|"3DS"| AZ["AzaharCore (C/C++)\n비-JIT DynCom · 0003 성능 패치"]
    Router -->|"DS"| NDS["MelonDSCore (C++)\nmelonDS 1.0 · FreeBIOS 내장"]
    Router -->|"GBA / GBC / GB"| MGBA["MGBACore (C)\nmGBA 0.10.5 · MPL-2.0"]

    AZ --> MVK["MoltenVK → Metal"]
    NDS --> AUD["AVAudioEngine\n스테레오 링 버퍼"]
    MGBA --> AUD
    UI --> IO["UIKit 멀티터치 · GameController\nZIP 백업 · StoreKit 2"]
```

## 디렉터리 구조

```text
App/          SwiftUI 앱 (보관함, 3DS·DS·GBA 에뮬레이션, 자체 벡터 스킨, 설정, StoreKit 2, 다국어, 라이선스)
Core/         AzaharCore C/C++ 브리지 (세션, 입력, 치트, 멀티플레이, App Store 비-JIT 가드)
Cores/
  melonDS/    melonDS 1.0 iOS arm64 정적 코어 C/C++ 브리지 및 모듈맵
  mGBA/       mGBA 0.10.5 iOS arm64 정적 코어 C 브리지 및 모듈맵
patches/      Azahar 2126.2 / dynarmic / oaknut 패치 (0001~0003)
scripts/      bootstrap.sh, build-core-ios.sh, build-melonds-ios.sh, build-mgba-ios.sh, 스킨/에셋 생성기
docs/         GitHub Pages 랜딩(영문/국문), 개인정보 처리방침, 지원 페이지, App Store 메타데이터 및 체크리스트
Server/       선택형 자가 호스팅 멀티플레이 로비·룸 서버 (Docker Compose)
project.yml   XcodeGen 프로젝트 명세
```

<a id="build"></a>

## 빌드 방법 (macOS)

요구 사항: Xcode 16+ (iOS 16+ SDK), `brew install cmake ninja xcodegen`

```bash
# 1. Azahar 2126.2 소스 및 서브모듈을 받아 패치(0001~0003) 적용
./scripts/bootstrap.sh

# 2. App Store용 비-JIT 3DS 코어 빌드 (ThinLTO, arm64, libAzaharCore.a + MoltenVK)
./scripts/build-core-ios.sh --flavor appstore

# 3. Nintendo DS (melonDS 1.0) 및 GBA/GBC/GB (mGBA 0.10.5) iOS arm64 정적 코어 빌드
./scripts/build-melonds-ios.sh
./scripts/build-mgba-ios.sh

# 4. Xcode 프로젝트 생성 및 열기
xcodegen generate
open PIEMU.xcodeproj
```

- Xcode에서 본인의 Development Team과 Bundle ID를 설정한 뒤 실기기(iPhone/iPad)에 빌드할 수 있습니다.
- 인터프리터 핸들러를 수정한 경우 아래 명령으로 tail-call 코드를 재생성합니다:
  ```bash
  python3 scripts/tools/gen_dyncom_tailcall.py external/azahar/src/core/arm external/azahar/src/core/arm/dyncom/arm_dyncom_interpreter_tc.inc
  ```

---

## 법적 고지 및 라이선스

- **게임·펌웨어·키 미포함**: 기본 탑재 게임, 상용 게임, 시스템 펌웨어, 암호화 키(`ENABLE_BUILTIN_KEYBLOB=OFF`)는 일절 포함하지 않습니다. 사용자가 합법적으로 보유한 복호화 파일만 사용해야 합니다.
- **GNU GPL v3.0 or later**: PIEMU는 [Bifold](https://github.com/Bifold-Emu/Bifold), [Azahar](https://github.com/azahar-emu/azahar) 2126.2, [melonDS](https://github.com/melonDS-emu/melonDS) 1.0, [mGBA](https://github.com/mgba-emu/mgba) 0.10.5(`MPL-2.0`)를 기반으로 **GNU General Public License v3.0 이상**([LICENSE.txt](LICENSE.txt))으로 배포됩니다. 본 저장소는 패치(`patches/`), 빌드 스크립트(`scripts/`), 앱 및 코어 브리지 소스(`App/`, `Core/`, `Cores/`)를 포함해 대응 소스(Corresponding Source)를 제공합니다.
- 제3자 구성 요소 및 라이선스 전문은 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)와 `App/Licenses/texts/`에서 확인할 수 있습니다.
