#!/usr/bin/env bash
# Download dit-engine CI artifacts, publish GitHub releases, print DitEngine.kt constants.
set -euo pipefail
if [[ $# -lt 2 ]]; then
  echo "Usage: $0 <gpu-i8mm-run-id> <gpu-v82-run-id> [tag-prefix]" >&2
  exit 1
fi
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
REPO="${NM_DIT_ENGINE_REPO:-killamfkr/nightmare-mobile-pixel}"
RUN_GPU="$1"
RUN_V82="$2"
TAG_PREFIX="${3:-dit-engine-abi111-anima113-gpu-powervr}"

WORKDIR="$(mktemp -d)"
trap 'rm -rf "$WORKDIR"' EXIT

fetch_zip() {
  local run_id="$1" dest="$2"
  mkdir -p "$dest"
  gh run download "$run_id" -R "$REPO" -D "$dest"
  find "$dest" -name 'dit-engine-abi*.zip' | head -1
}

ZIP_GPU="$(fetch_zip "$RUN_GPU" "$WORKDIR/gpu")"
ZIP_V82="$(fetch_zip "$RUN_V82" "$WORKDIR/v82")"
ABI="$(basename "$ZIP_GPU" .zip | sed 's/dit-engine-abi//')"

TAG_GPU="${TAG_PREFIX}"
TAG_V82="${TAG_PREFIX}-v82"
GPU_ASSET="$(basename "$ZIP_GPU")"
V82_ASSET="$(basename "$ZIP_V82")"

gh release create "$TAG_GPU" -R "$REPO" --title "Nightmare DiT GPU engine (ABI $ABI)" \
  --notes "PowerVR OpenCL (dit/115). CI run $RUN_GPU." \
  "$ZIP_GPU"
gh release create "$TAG_V82" -R "$REPO" --title "Nightmare DiT GPU engine ARMv8.2 (ABI $ABI)" \
  --notes "Cores without i8mm (#147). CI run $RUN_V82." \
  "$ZIP_V82"

summarize() {
  local zip="$1" tag="$2"
  local so_bytes sha bytes asset
  asset="$(basename "$zip")"
  bytes=$(stat -c%s "$zip")
  sha=$(sha256sum "$zip" | awk '{print $1}')
  so_bytes=$(unzip -p "$zip" libdit_engine.so | wc -c)
  echo "https://github.com/$REPO/releases/download/$tag/$asset"
  echo "BYTES = ${bytes}L"
  echo "FILE_BYTES = ${so_bytes}L"
  echo "SHA256 = \"$sha\""
}

echo "=== GPU_URL ==="
summarize "$ZIP_GPU" "$TAG_GPU"
echo
echo "=== GPU_V82_URL ==="
summarize "$ZIP_V82" "$TAG_V82"
echo
echo "Paste into DitEngine.kt (GPU_* and GPU_V82_* constants)."