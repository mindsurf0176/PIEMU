# 제3자 오픈소스 라이선스 공지 · Third-Party Notices

**PIEMU**는 GNU General Public License v3.0 이상으로 배포됩니다([LICENSE.txt](LICENSE.txt)). 본 앱은 [Bifold](https://github.com/Bifold-Emu/Bifold)와 [Azahar](https://github.com/azahar-emu/azahar) 2126.2를 기반으로 하며, 컴파일된 앱에는 아래 오픈소스 구성 요소가 포함됩니다. 각 구성 요소의 라이선스 전문은 `App/Licenses/texts/`와 앱 내 **설정 › PIEMU 정보 › 오픈소스 라이선스**에서 확인할 수 있습니다.

| 구성 요소 | 라이선스 | 용도 | 소스 코드 | 전문 |
|---|---|---|---|---|
| PIEMU | GPL-3.0-or-later | 본 앱 (Bifold 기반 파생 프로젝트, 비-JIT 성능 최적화 및 자체 UI/스킨) | <https://github.com/mindsurf0176/PIEMU> | `App/Licenses/texts/GPL-3.0.txt` |
| Bifold | GPL-3.0-or-later | 기반 iOS 프론트엔드 | <https://github.com/Bifold-Emu/Bifold> | `App/Licenses/texts/GPL-3.0.txt` |
| Azahar | GPL-3.0-or-later (일부 파일 GPL-2.0-or-later) | 3DS 에뮬레이터 코어 (2126.2, Citra 후속) | <https://github.com/azahar-emu/azahar> | `App/Licenses/texts/GPL-3.0.txt` |
| melonDS | GPL-3.0-or-later | Nintendo DS 에뮬레이터 코어 (1.0, FreeBIOS 내장) | <https://github.com/melonDS-emu/melonDS> | `App/Licenses/texts/GPL-3.0.txt` |
| mGBA | MPL-2.0 | Game Boy Advance / Color / Game Boy 에뮬레이터 코어 (0.10.5) | <https://github.com/mgba-emu/mgba> | `App/Licenses/texts/MPL-2.0.txt` |
| MoltenVK | Apache-2.0 | Vulkan → Metal 변환 레이어 | <https://github.com/KhronosGroup/MoltenVK> | `App/Licenses/texts/MoltenVK.txt` |
| SPIRV-Cross (MoltenVK 내장) | Apache-2.0 | 셰이더 변환 | <https://github.com/KhronosGroup/SPIRV-Cross> | `App/Licenses/texts/SPIRV-Cross.txt` |
| cereal (MoltenVK 내장) | BSD-3-Clause | 직렬화 | <https://github.com/USCiLab/cereal> | `App/Licenses/texts/cereal.txt` |
| dynarmic | 0BSD | ARM 동적 재컴파일러 (App Store 빌드에서는 비활성) | <https://github.com/azahar-emu/dynarmic> | `App/Licenses/texts/dynarmic.txt` |
| oaknut | MIT | ARM64 코드 생성 | <https://github.com/merryhime/oaknut> | `App/Licenses/texts/oaknut.txt` |
| mcl | MIT | dynarmic 유틸리티 | <https://github.com/azahar-emu/mcl> | `App/Licenses/texts/mcl.txt` |
| robin-map | MIT | 해시 테이블 | <https://github.com/Tessil/robin-map> | `App/Licenses/texts/robin-map.txt` |
| Boost | BSL-1.0 | 범용 C++ 라이브러리 | <https://www.boost.org> | `App/Licenses/texts/Boost.txt` |
| Crypto++ | BSL-1.0 | 암호화 | <https://github.com/cryptopp-modern/cryptopp-modern> | `App/Licenses/texts/CryptoPP.txt` |
| LibreSSL | OpenSSL / SSLeay / ISC | 네트워크 암호화 | <https://www.libressl.org> | `App/Licenses/texts/LibreSSL.txt` |
| fmt | MIT | 텍스트 포맷팅 | <https://github.com/fmtlib/fmt> | `App/Licenses/texts/fmt.txt` |
| ENet | MIT | 멀티플레이 네트워크 | <https://github.com/lsalzman/enet> | `App/Licenses/texts/ENet.txt` |
| cpp-httplib | MIT | HTTP | <https://github.com/yhirose/cpp-httplib> | `App/Licenses/texts/cpp-httplib.txt` |
| cpp-jwt | MIT | 멀티플레이 로비 인증 | <https://github.com/arun11299/cpp-jwt> | `App/Licenses/texts/cpp-jwt.txt` |
| JSON for Modern C++ | MIT | JSON | <https://github.com/nlohmann/json> | `App/Licenses/texts/nlohmann-json.txt` |
| inih | BSD-3-Clause | 설정 파일 파서 | <https://github.com/benhoyt/inih> | `App/Licenses/texts/inih.txt` |
| teakra | MIT | DSP 에뮬레이션 | <https://github.com/wwylele/teakra> | `App/Licenses/texts/teakra.txt` |
| SoundTouch | LGPL-2.1 | 오디오 타임 스트레칭 | <https://codeberg.org/soundtouch/soundtouch> | `App/Licenses/texts/SoundTouch.txt` |
| OpenAL Soft | LGPL-2.0-or-later | 오디오 출력 | <https://github.com/kcat/openal-soft> | `App/Licenses/texts/OpenAL-Soft.txt` |
| FAAD2 | GPL-2.0-or-later | AAC 디코딩 | <https://github.com/knik0/faad2> | `App/Licenses/texts/FAAD2.txt` |
| FFmpeg (헤더 전용) | LGPL-2.1-or-later | 녹화 인터페이스 헤더 | <https://ffmpeg.org> | `App/Licenses/texts/FFmpeg-headers.txt` |
| Zstandard | BSD-3-Clause | 세이브 스테이트 압축 | <https://github.com/facebook/zstd> | `App/Licenses/texts/Zstandard.txt` |
| xxHash | BSD-2-Clause | 해시 | <https://github.com/Cyan4973/xxHash> | `App/Licenses/texts/xxHash.txt` |
| LodePNG | Zlib | PNG | <https://github.com/lvandeve/lodepng> | `App/Licenses/texts/LodePNG.txt` |
| dds-ktx | BSD-2-Clause | 텍스처 포맷 | <https://github.com/septag/dds-ktx> | `App/Licenses/texts/dds-ktx.txt` |
| nihstro | BSD-3-Clause | 셰이더 도구 | <https://github.com/neobrain/nihstro> | `App/Licenses/texts/nihstro.txt` |
| glslang | BSD-3-Clause 등 | 셰이더 컴파일 | <https://github.com/KhronosGroup/glslang> | `App/Licenses/texts/glslang.txt` |
| SPIRV-Tools | Apache-2.0 | 셰이더 도구 | <https://github.com/KhronosGroup/SPIRV-Tools> | `App/Licenses/texts/SPIRV-Tools.txt` |
| SPIRV-Headers | MIT (Khronos) | 셰이더 헤더 | <https://github.com/KhronosGroup/SPIRV-Headers> | `App/Licenses/texts/SPIRV-Headers.txt` |
| sirit | BSD-3-Clause | SPIR-V 생성 | <https://github.com/azahar-emu/sirit> | `App/Licenses/texts/sirit.txt` |
| Vulkan-Headers | Apache-2.0 또는 MIT | Vulkan 헤더 | <https://github.com/KhronosGroup/Vulkan-Headers> | `App/Licenses/texts/Vulkan-Headers.txt` |
| Vulkan Memory Allocator | MIT | GPU 메모리 관리 | <https://github.com/GPUOpen-LibrariesAndSDKs/VulkanMemoryAllocator> | `App/Licenses/texts/VulkanMemoryAllocator.txt` |
| 대체 시스템 데이터 (폰트, Mii 등) | GPL-2.0; 폰트 OFL-1.1 / GPL-2.0-or-later | 기기 시스템 파일 미가져오기 시 사용 | <https://github.com/B3n30/citra_system_archives> | `App/Licenses/texts/system-archives.txt` |
| Montserrat | OFL-1.1 | 대체 시스템 폰트 | <https://github.com/JulietaUla/Montserrat> | `App/Licenses/texts/Montserrat.txt` |

Azahar 및 서브모듈의 고정 리비전은 `scripts/bootstrap.sh`(현재 Azahar 2126.2)에 명시되어 있으며, PIEMU의 코어 수정분은 `patches/`에 포함되어 있습니다.
