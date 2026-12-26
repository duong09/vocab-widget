#!/bin/bash
# Tải model âm và ONNX Runtime bản chính thức vào vendor/, kiểm mã băm trước khi dùng.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p vendor
get() { # file, mã băm, địa chỉ
  echo "$2  $1" | shasum -a 256 -c - 2>/dev/null && return
  curl -fsSL --retry 3 -o "$1" "$3"
  echo "$2  $1" | shasum -a 256 -c -
}
get vendor/phones.onnx 52103da71501481a503681ac90c6d6fcf01e08bfeeb14d155998cbf7dc6ea811 \
  https://huggingface.co/OpenPronounce/wav2vec2-base-phones-en/resolve/main/onnx/model_int8.onnx
if [ ! -d vendor/onnxruntime.xcframework ]; then
  V=1.32.0
  get vendor/ort.zip a9150bc2992cbbb6722070da9910e1ffa989a8bfc67bdd5bb8e745ca755641db \
    https://api.nuget.org/v3-flatcontainer/microsoft.ml.onnxruntime/$V/microsoft.ml.onnxruntime.$V.nupkg
  unzip -qo vendor/ort.zip runtimes/ios/native/onnxruntime.xcframework.zip -d vendor
  unzip -qo vendor/runtimes/ios/native/onnxruntime.xcframework.zip -d vendor
  rm -rf vendor/ort.zip vendor/runtimes
fi
