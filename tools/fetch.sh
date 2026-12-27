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
# Lấy bản gốc rồi cất trọng số ở 16 bit. Các bản 8 bit nhẹ hơn nhưng lệch tiếng rõ.
K=https://huggingface.co/onnx-community/Kokoro-82M-v1.0-ONNX/resolve/main
if [ ! -f vendor/kokoro.onnx ]; then
  get vendor/goc.onnx 8fbea51ea711f2af382e88c833d9e288c6dc82ce5e98421ea61c058ce21a34cb $K/onnx/model.onnx
  python3 -m venv vendor/py
  vendor/py/bin/pip install -q onnx numpy
  vendor/py/bin/python tools/half.py vendor/goc.onnx vendor/kokoro.onnx
  rm -rf vendor/goc.onnx vendor/py
fi
get vendor/af_heart.bin d583ccff3cdca2f7fae535cb998ac07e9fcb90f09737b9a41fa2734ec44a8f0b $K/voices/af_heart.bin
get vendor/am_michael.bin 1d1f21dd8da39c30705cd4c75d039d265e9bc4a2a93ed09bc9e1b1225eb95ba1 $K/voices/am_michael.bin
if [ ! -d vendor/onnxruntime.xcframework ]; then
  V=1.32.0
  get vendor/ort.zip a9150bc2992cbbb6722070da9910e1ffa989a8bfc67bdd5bb8e745ca755641db \
    https://api.nuget.org/v3-flatcontainer/microsoft.ml.onnxruntime/$V/microsoft.ml.onnxruntime.$V.nupkg
  unzip -qo vendor/ort.zip runtimes/ios/native/onnxruntime.xcframework.zip -d vendor
  unzip -qo vendor/runtimes/ios/native/onnxruntime.xcframework.zip -d vendor
  rm -rf vendor/ort.zip vendor/runtimes
fi
