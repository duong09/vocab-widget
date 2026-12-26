#!/bin/bash
# Biên dịch lõi Rust cho iPhone thật và máy giả lập.
set -euo pipefail
cd "$(dirname "$0")/.."
export IPHONEOS_DEPLOYMENT_TARGET=17.0
build() {
  cargo build --lib --manifest-path core/Cargo.toml --release --target "$1"
  mkdir -p "build/core/$2"
  cp "core/target/$1/release/libvocab_core.a" "build/core/$2/"
}
build aarch64-apple-ios iphoneos
build aarch64-apple-ios-sim iphonesimulator
