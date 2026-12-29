#!/bin/bash
# Vẽ tranh cho flashcard bằng FLUX.2 klein 4B (Apache 2.0) trên CPU. Tham số: thư mục ra, phần thứ mấy, tổng số phần.
# tools/tranh-dot.txt là đợt cần vẽ, mỗi dòng "mã hạt-giống". Cảnh của từng cụm nằm ở tools/tranh.txt.
set -euo pipefail
OUT=$1 PART=$2 PARTS=$3
ROOT=$(cd "$(dirname "$0")/.." && pwd)
WORK=${WORK:-/tmp/tranh}
REPO=ai/flux.2-klein
HUB=https://registry-1.docker.io/v2/$REPO
STYLE="warm painted storybook illustration, soft gouache texture, gentle golden light, rich colors, clean composition, expressive human characters with natural faces, the painting fills the whole frame, no border, no text, no letters"
mkdir -p "$OUT" "$WORK/m" "$WORK/src"

if [ ! -x "$WORK/sd" ]; then
  # Bản mã nguồn cố định trên PyPI, kiểm mã băm rồi mới dựng.
  pip download -q --no-deps --no-binary :all: -d "$WORK/src" stable-diffusion-cpp-python==0.4.7
  echo "998d1957260dd5ae4e18a8acc0c14b0a8757aaa9f96515197b6d5bbf46df9282  $WORK/src/stable_diffusion_cpp_python-0.4.7.tar.gz" | sha256sum -c -
  tar xzf "$WORK"/src/*.tar.gz -C "$WORK/src"
  cd "$WORK"/src/*/vendor/stable-diffusion.cpp
  cmake -B b -DCMAKE_BUILD_TYPE=Release -DSD_WEBP=OFF -DSD_WEBM=OFF >/dev/null
  cmake --build b -j"$(nproc)" --target sd-cli >/dev/null
  cp b/bin/sd-cli "$WORK/sd"
fi

# Tải model từ kho chính thức của Docker, mã băm của từng tệp nằm trong bản kê.
TOKEN=$(curl -fsS "https://auth.docker.io/token?service=registry.docker.io&scope=repository:$REPO:pull" | jq -r .token)
curl -fsS -H "Authorization: Bearer $TOKEN" -H 'Accept: application/vnd.oci.image.manifest.v1+json' "$HUB/manifests/4b-q4_K_M" |
  jq -r '.layers[] | "\(.digest) \(.annotations["org.cncf.model.filepath"])"' | while read -r digest file; do
    file=$WORK/m/$(basename "$file")
    [ -f "$file" ] || curl -fsSL --retry 5 -H "Authorization: Bearer $TOKEN" -o "$file" "$HUB/blobs/$digest"
    echo "${digest#sha256:}  $file" | sha256sum -c -
  done

n=0
while read -r id seed; do
  n=$((n + 1))
  [ $((n % PARTS)) -eq "$PART" ] || continue
  scene=$(grep "^$id|" "$ROOT/tools/tranh.txt" | cut -d'|' -f2)
  [ -n "$scene" ] || { echo "Không có cảnh cho $id"; exit 1; }
  "$WORK/sd" --diffusion-model "$WORK/m/flux-2-klein-4b-Q4_K_M.gguf" --llm "$WORK/m/Qwen3-4B-Q8_0.gguf" \
    --vae "$WORK/m/diffusion_pytorch_model.safetensors" --diffusion-fa -p "$scene, $STYLE" \
    --cfg-scale 1 --steps 4 -W 640 -H 512 -s "$seed" -o "$OUT/$id.png" </dev/null >"$WORK/$id.log" 2>&1 ||
    { tail -5 "$WORK/$id.log"; continue; }
  grep -o 'generate_image completed.*' "$WORK/$id.log" | sed "s/^/$id /"
done <"$ROOT/tools/tranh-dot.txt"
