#!/bin/bash
# Builds only GPL-3.0-or-later melonDS core + PIEMU C bridge, without a GUI/JIT.
set -euo pipefail
SSD=/Volumes/ProjectsSSD
EXPECTED_UUID=70A149BB-89E8-40EB-9137-5B9C4A36917C
if ! diskutil info "$SSD" | grep -q "Volume UUID: *$EXPECTED_UUID"; then
    echo "ProjectsSSD missing or incorrect UUID; refusing to write." >&2
    exit 1
fi
export DEVELOPER_DIR="$SSD/SDKs/Shotmate-Xcode-27.2/Expanded/Xcode.pkg/Payload/Applications/Xcode.app/Contents/Developer"
xcodebuild -version
xcodebuild -showsdks
ROOT=$(cd "$(dirname "$0")/.." && pwd)
SOURCE="$SSD/Work/piemu/external/melonds"
WORK="$SSD/Work/piemu/w2-melonds"
BUILD="$WORK/build-ios"
PIN=e099cfdc5a38141135e9d5747bebae8f640978c4
mkdir -p "$(dirname "$SOURCE")" "$WORK/cmake" "$SSD/Work/piemu/cores"
if [ ! -d "$SOURCE/.git" ]; then
    git clone --depth 1 --branch 1.0 https://github.com/melonDS-emu/melonDS.git "$SOURCE"
fi
if [ "$(git -C "$SOURCE" rev-parse HEAD)" != "$PIN" ] || [ -n "$(git -C "$SOURCE" status --porcelain)" ]; then
    echo "Expected clean melonDS 1.0 checkout at $PIN: $SOURCE" >&2
    exit 1
fi
# Use upstream src/CMakeLists directly: never discover Qt, SDL or OpenGL.
# Keep generated build configuration and all products on the verified SSD.
printf '%s\n' \
    'cmake_minimum_required(VERSION 3.16)' \
    'project(PIEMUMelonDS VERSION 1.0 LANGUAGES C CXX)' \
    'set(CMAKE_CXX_STANDARD 17)' \
    'set(CMAKE_CXX_STANDARD_REQUIRED ON)' \
    'set(ENABLE_JIT OFF)' \
    'set(ENABLE_GDBSTUB OFF)' \
    'set(ENABLE_OGLRENDERER OFF)' \
    'list(APPEND CMAKE_MODULE_PATH "${MELONDS_SOURCE}/cmake")' \
    'add_subdirectory("${MELONDS_SOURCE}/src" melon-core)' \
    'add_library(piemu_bridge STATIC "${PIEMU_ROOT}/Cores/melonDS/src/melonds_bridge.cpp" "${PIEMU_ROOT}/Cores/melonDS/src/melonds_platform.cpp")' \
    'target_include_directories(piemu_bridge PRIVATE "${PIEMU_ROOT}/Cores/melonDS/include")' \
    'target_link_libraries(piemu_bridge PRIVATE core)' \
    > "$WORK/cmake/CMakeLists.txt"
SDK=$(xcrun --sdk iphoneos --show-sdk-path)
cmake -S "$WORK/cmake" -B "$BUILD" \
    -DMELONDS_SOURCE="$SOURCE" -DPIEMU_ROOT="$ROOT" \
    -DCMAKE_SYSTEM_NAME=iOS -DCMAKE_OSX_SYSROOT="$SDK" \
    -DCMAKE_OSX_ARCHITECTURES=arm64 -DCMAKE_OSX_DEPLOYMENT_TARGET=16.0 \
    -DCMAKE_BUILD_TYPE=Release -DCMAKE_C_FLAGS_RELEASE='-O3 -DNDEBUG' \
    -DCMAKE_CXX_FLAGS_RELEASE='-O3 -DNDEBUG' \
    -DCMAKE_INTERPROCEDURAL_OPTIMIZATION=OFF \
    -DTEAKRA_BUILD_TOOLS=OFF -DTEAKRA_BUILD_UNIT_TESTS=OFF
cmake --build "$BUILD" --target piemu_bridge -j 2
OUTPUT="$SSD/Work/piemu/cores/libMelonDSCore.a"
xcrun --sdk iphoneos libtool -static -o "$OUTPUT" \
    "$BUILD/libpiemu_bridge.a" "$BUILD/melon-core/libcore.a" \
    "$BUILD/melon-core/teakra/src/libteakra.a"
# The repo-local gitignored convenience path is a symlink: no binary is copied
# onto internal storage even if this worktree resides there.
mkdir -p "$ROOT/build/ios-cores"
ln -sfn "$OUTPUT" "$ROOT/build/ios-cores/libMelonDSCore.a"
xcrun lipo -info "$OUTPUT"
file "$OUTPUT"
echo "Built $OUTPUT (melonDS 1.0, $PIN)"
