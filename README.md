# PIEMU — iOS All-in-One Handheld Emulator (3DS · DS · GBA · GBC · GB)

[![License: GPL v3+](https://img.shields.io/badge/License-GPLv3%2B-blue.svg)](LICENSE.txt)
[![Platform: iOS 16+](https://img.shields.io/badge/Platform-iOS%2016%2B%20%7C%20iPadOS%2016%2B-black.svg)](#build)

**PIEMU**는 [Azahar](https://github.com/azahar-emu/azahar) 2126.2 (3DS), [melonDS](https://github.com/melonDS-emu/melonDS) 1.0 (NDS), [mGBA](https://github.com/mgba-emu/mgba) 0.10.5 (GBA/GBC/GB) 코어를 [Bifold](https://github.com/Bifold-Emu/Bifold) 기반의 모노크롬 미니멀 SwiftUI 앱으로 통합한 App Store 독립 배포(비-JIT) iOS/iPadOS 멀티 휴대용 에뮬레이터입니다.

**PIEMU** is an open-source all-in-one iOS/iPadOS handheld emulator combining [Azahar](https://github.com/azahar-emu/azahar) 2126.2 (3DS), [melonDS](https://github.com/melonDS-emu/melonDS) 1.0 (DS, built-in FreeBIOS), and [mGBA](https://github.com/mgba-emu/mgba) 0.10.5 (GBA/GBC/GB) in a clean monochrome SwiftUI interface engineered for standalone App Store distribution (non-JIT).

- **Privacy Policy**: <https://mindsurf0176.github.io/PIEMU/privacy.html> ([docs/PRIVACY_POLICY.md](docs/PRIVACY_POLICY.md))
- **Support**: <https://mindsurf0176.github.io/PIEMU/support.html> ([docs/SUPPORT.md](docs/SUPPORT.md))
- **License**: GNU GPL v3.0 or later ([LICENSE.txt](LICENSE.txt)) · [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)

---

## 주요 기능 · Features

- **올인원 휴대용 콘솔 지원 (3DS · DS · GBA · GBC · GB)**:
  - **3DS (`Azahar 2126.2`)**: 비-JIT DynCom 인터프리터 극한 최적화(`patches/azahar/0003-piemu-extreme-interpreter-perf.patch`), Vulkan → Metal 렌더링, 세로/가로 OLED 스킨.
  - **DS (`melonDS 1.0`)**: FreeBIOS 내장(별도 BIOS 파일 없이 실행), 256×192 듀얼 스크린 터치, 세이브스테이트, `AVAudioEngine` 실시간 오디오.
  - **GBA / GBC / GB (`mGBA 0.10.5`)**: 순수 C 인터프리터 60 FPS 풀스피드, 픽셀 선명화(Nearest/Linear), 배속, 배터리 세이브 및 10슬롯 세이브스테이트.
- **비-JIT 성능 프리셋 & 자동 보호**: 배터리 절약 / 균형 / 고성능 / 최고 화질 / 사용자 지정 프리셋 5종, 발열(`ProcessInfo.thermalState`)·메모리 압박 시 세션 한정 해상도 자동 조정, 실시간 프레임·끊김 모니터.
- **오리지널 디자인 시스템 & 자체 벡터 스킨**: 모노크롬 미니멀 단일 화면 UI, 순수 OLED 블랙 기반 인체공학 세로·가로 비대칭 듀얼 스크린 벡터 스킨 2종(`piemu-classic`, `piemu-minimal-flex`), 한국어·영어(`ko`/`en`) 현지화.
- **보관함 & 편의 기능**: 정렬·즐겨찾기·그리드/리스트 전환·커스텀 표지, 세이브 ZIP 백업/복원(및 iCloud Drive 백업 지원), Gateway 치트 관리 및 실행 중 실시간 반영(`az_reload_cheats`).
- **Vulkan → Metal 렌더링 & 입력**: MoltenVK 렌더링, MFi/Xbox/PlayStation/Switch 게임패드, 블루투스 키보드, 자이로/모션, 로컬 Wi-Fi(Bonjour) 및 Azahar 호환 멀티플레이.
- **무료 플레이 + 1회성 Pro**: 모든 게임 플레이·저장·스킨 기본 기능은 무료이며, 선택형 1회 구매 `PIEMU Pro` (`com.minseo.piemu.pro`, StoreKit 2)는 광고·구독 없이 추가 편의 기능을 제공합니다.

---

## 비-JIT 인터프리터 성능 개선 (호스트 arm64 실측)

Apple Silicon arm64 헤드리스 호스트(`azios_test`, 소프트웨어 렌더러, `AZ_TEST_UNLIMITED=1`, 비-JIT 인터프리터)에서 기존 Bifold 베이스라인 대비 측정한 결과입니다. `alu.elf`는 `specialized == generic == loop == JIT` 비트 일치를 검증했습니다.

| 벤치마크 | BEFORE (Bifold) | AFTER (PIEMU `24d066b`) | 향상폭 |
|---|---|---|---|
| `spin.elf` | 평균 507.2 / 최고 547.6 FPS | **850.0 / 877.1 FPS** | **+67.6% 평균 / +60.2% 최고** |
| `alu.elf` (t=1~4s) | 평균 436.2 / 최고 446.7 FPS | **710.6 / 712.8 FPS** | **+62.9% 평균 / +59.6% 최고** |
| `Anarch.3dsx` (3D FPS) | 평균 318.0 / 최고 341.7 FPS | **469.2 / 479.9 FPS** | **+47.5% 평균 / +40.4% 최고** |
| `StarCruiser7.3dsx` (3D) | 평균 300.5 / 최고 323.7 FPS | **454.7 / 512.3 FPS** | **+51.3% 평균 / +58.3% 최고** |

> 참고: 위 수치는 macOS arm64 호스트 측정치이며, iPhone/iPad 실기기 성능은 기기 세대·발열 상태·Vulkan 셰이더 컴파일에 따라 달라집니다.

---

## 디렉터리 구조 · Repository Layout

```text
App/         SwiftUI 앱 (보관함, 에뮬레이션, 자체 벡터 스킨, 설정, StoreKit 2, 다국어, 라이선스)
Core/        AzaharCore C/C++ 브리지 (세션, 입력, 치트, 멀티플레이, App Store 비-JIT 가드)
patches/     Azahar 2126.2 / dynarmic / oaknut 패치 (0001~0003)
scripts/     bootstrap.sh, build-core-ios.sh, run-host-tests.sh, gen_dyncom_tailcall.py
docs/        개인정보 처리방침, 지원 페이지(GitHub Pages 포함), App Store 제출 체크리스트 및 메타데이터
Server/      선택형 자가 호스팅 멀티플레이 로비·룸 서버 (Docker Compose)
project.yml  XcodeGen 프로젝트 명세
```

---

## 빌드 방법 · Build Instructions (macOS)

요구 사항: Xcode 16+ (iOS 16+ SDK), `brew install cmake ninja xcodegen`

```bash
# 1. Azahar 2126.2 소스 및 서브모듈을 받아 패치(0001~0003) 적용
./scripts/bootstrap.sh

# 2. App Store용 비-JIT 코어 빌드 (ThinLTO, arm64, libAzaharCore.a + MoltenVK)
./scripts/build-core-ios.sh --flavor appstore

# 3. Xcode 프로젝트 생성 및 열기
xcodegen generate
open PIEMU.xcodeproj
```

- Xcode에서 본인의 Development Team과 Bundle ID를 선택한 뒤 실기기(iPhone/iPad)에 빌드할 수 있습니다.
- 인터프리터 핸들러를 수정한 경우 `python3 scripts/tools/gen_dyncom_tailcall.py external/azahar/src/core/arm external/azahar/src/core/arm/dyncom/arm_dyncom_interpreter_tc.inc`로 tail-call 코드를 재생성합니다.

---

## 법적 고지 및 라이선스 · Legal & License

- **게임·펌웨어·키 미포함**: 기본 탑재 게임, 상용 게임, 시스템 펌웨어, 암호화 키(`ENABLE_BUILTIN_KEYBLOB=OFF`)는 일절 포함하지 않습니다. 사용자가 합법적으로 보유한 복호화 파일만 사용해야 합니다.
- **GNU GPL v3.0 or later**: PIEMU는 [Bifold](https://github.com/Bifold-Emu/Bifold)와 [Azahar](https://github.com/azahar-emu/azahar) 2126.2의 파생 프로젝트이며 GNU General Public License v3.0 이상으로 배포됩니다. 본 저장소는 패치(`patches/`), 빌드 스크립트(`scripts/`), 앱 소스(`App/`, `Core/`)를 포함해 대응 소스(Corresponding Source)를 제공합니다.
- 제3자 구성 요소와 라이선스 전문은 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) 및 `App/Licenses/texts/`에서 확인할 수 있습니다.
