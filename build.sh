#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")"

if [ ! -f Tweak.m ]; then
  echo "LỖI: không tìm thấy Tweak.m ở thư mục gốc repo"
  ls -la
  exit 1
fi

mkdir -p build
SDK=$(xcrun --sdk iphoneos --show-sdk-path)
echo "SDK: $SDK"

xcrun --sdk iphoneos clang \
  -arch arm64 \
  -dynamiclib \
  -fobjc-arc \
  -O2 \
  -miphoneos-version-min=14.0 \
  -isysroot "$SDK" \
  -framework UIKit \
  -framework Foundation \
  -framework AVFoundation \
  -framework CoreMedia \
  -framework QuartzCore \
  -framework CoreGraphics \
  -Wno-deprecated-declarations \
  -install_name @rpath/GTok.dylib \
  -o build/GTok.dylib \
  Tweak.m

echo "Build xong: build/GTok.dylib"
ls -la build/
