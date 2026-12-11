#!/usr/bin/env bash
# mGBA 0.10.5 is a pure C ARM/SM83 interpreter; no JIT or executable mappings.
# The consuming app links system zlib and CoreFoundation (-lz -framework CoreFoundation).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SSD=/Volumes/ProjectsSSD
EXPECTED_UUID=70A149BB-89E8-40EB-9137-5B9C4A36917C
actual_uuid="$(diskutil info -plist "$SSD" | plutil -extract VolumeUUID raw -)"
if [[ "$actual_uuid" != "$EXPECTED_UUID" ]] || ! mount | grep -Fq " on $SSD ("; then
  echo "Required ProjectsSSD volume is not mounted with UUID $EXPECTED_UUID" >&2
  exit 1
fi

export DEVELOPER_DIR="$SSD/SDKs/Shotmate-Xcode-27.2/Expanded/Xcode.pkg/Payload/Applications/Xcode.app/Contents/Developer"
xcodebuild -version
SRC="$SSD/Work/piemu/external/mgba"
BUILD="$SSD/Work/piemu/w1-mgba/build-ios"
OUT="$SSD/Work/piemu/cores"
PIN=26b7884bc25a5933960f3cdcd98bac1ae14d42e2 # stable release 0.10.5
mkdir -p "$(dirname "$SRC")" "$BUILD" "$OUT"
if [[ ! -d "$SRC/.git" ]]; then
  git clone --depth 1 --branch 0.10.5 https://github.com/mgba-emu/mgba.git "$SRC"
fi
if [[ "$(git -C "$SRC" rev-parse HEAD)" != "$PIN" ]] || [[ -n "$(git -C "$SRC" status --porcelain)" ]]; then
  echo "Existing mGBA checkout must be clean and pinned to $PIN (0.10.5)" >&2
  exit 1
fi

SDK="$(xcrun --sdk iphoneos --show-sdk-path)"
cmake -S "$SRC" -B "$BUILD" -G Ninja \
  -DCMAKE_POLICY_VERSION_MINIMUM=3.5 \
  -DCMAKE_SYSTEM_NAME=iOS -DCMAKE_OSX_SYSROOT="$SDK" \
  -DCMAKE_OSX_ARCHITECTURES=arm64 -DCMAKE_OSX_DEPLOYMENT_TARGET=16.0 \
  -DCMAKE_BUILD_TYPE=Release -DCMAKE_C_FLAGS_RELEASE='-O3 -DNDEBUG' \
  -DCMAKE_CXX_FLAGS_RELEASE='-O3 -DNDEBUG' \
  -DCMAKE_DISABLE_FIND_PACKAGE_PkgConfig=ON \
  -DBUILD_QT=OFF -DBUILD_SDL=OFF -DBUILD_LIBRETRO=OFF \
  -DBUILD_SUITE=OFF -DBUILD_PYTHON=OFF -DBUILD_OPENEMU=OFF \
  -DBUILD_PERF=OFF -DBUILD_TEST=OFF -DBUILD_CINEMA=OFF \
  -DBUILD_ROM_TEST=OFF -DBUILD_EXAMPLE=OFF -DBUILD_DOCGEN=OFF \
  -DBUILD_GL=OFF -DBUILD_GLES2=OFF -DBUILD_GLES3=OFF \
  -DUSE_FFMPEG=OFF -DUSE_LIBZIP=OFF -DUSE_PNG=OFF -DUSE_SQLITE3=OFF \
  -DUSE_LUA=OFF -DUSE_DISCORD_RPC=OFF -DUSE_EDITLINE=OFF \
  -DUSE_DEBUGGERS=OFF -DUSE_GDB_STUB=OFF -DUSE_ELF=OFF \
  -DUSE_LZMA=OFF -DUSE_MINIZIP=OFF -DUSE_EPOXY=OFF \
  -DUSE_ZLIB=ON -DM_CORE_GBA=ON -DM_CORE_GB=ON \
  -DBUILD_STATIC=ON -DBUILD_SHARED=OFF -DBUILD_LTO=OFF -DENABLE_SCRIPTING=OFF \
  -DCOLOR_16_BIT=OFF
# 0.10.5 calls the core toggles M_CORE_GBA/M_CORE_GB (not USE_GBA/USE_GB).
cmake --build "$BUILD" --target mgba -j 2

xcrun --sdk iphoneos clang -std=c11 -O3 -arch arm64 -isysroot "$SDK" \
  -miphoneos-version-min=16.0 -DBUILD_STATIC -D_DARWIN_C_SOURCE \
  -I "$ROOT/Cores/mGBA/include" -I "$SRC/include" -I "$BUILD/include" \
  -c "$ROOT/Cores/mGBA/src/mgba_bridge.c" -o "$BUILD/mgba_bridge.o"
LIBS=()
while IFS= read -r library; do LIBS+=("$library"); done < <(find "$BUILD" -name '*.a' -type f | sort)
[[ ${#LIBS[@]} -gt 0 ]]
xcrun --sdk iphoneos libtool -static -o "$OUT/libMGBACore.a" \
  "${LIBS[@]}" "$BUILD/mgba_bridge.o"

# Keep the local gitignored artifact on SSD as well; the repo path is a link.
if [[ ! -e "$ROOT/build" && ! -L "$ROOT/build" ]]; then
  mkdir -p "$SSD/Work/piemu/w1-mgba/local-build"
  ln -s "$SSD/Work/piemu/w1-mgba/local-build" "$ROOT/build"
fi
local_build="$(cd "$ROOT/build" && pwd -P)"
case "$local_build/" in
  "$SSD/"*) ;;
  *) echo "Repository build/ must resolve onto ProjectsSSD" >&2; exit 1 ;;
esac
mkdir -p "$ROOT/build/ios-cores"
cp "$OUT/libMGBACore.a" "$ROOT/build/ios-cores/libMGBACore.a"
xcrun lipo -info "$OUT/libMGBACore.a"
file "$OUT/libMGBACore.a"
echo "Built $OUT/libMGBACore.a (consumer links -lz -framework CoreFoundation)"
