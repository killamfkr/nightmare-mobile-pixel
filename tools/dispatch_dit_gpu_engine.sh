#!/usr/bin/env bash
# Dispatch dit-engine.yml GPU builds (i8mm default + ARMv8.2 v82) on this fork.
# Requires GitHub Actions enabled on the repo (Settings → Actions → General → Allow all).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

REPO="${NM_DIT_ENGINE_REPO:-killamfkr/nightmare-mobile-pixel}"
REF="${NM_DIT_ENGINE_REF:-cursor/pixel-11-tensor-46ce}"
PATCH="$(grep -v '^#' backend-patches/dit/series-gpu | tr '\n' ' ' | sed 's/ $//')"
SKELS="${NM_DIT_ENGINE_SKELS:-v69 v73 v75}"
LDREAM="${NM_LOCAL_DREAM_REF:-v3.0.0-alpha.4}"

common=(
  -f "local_dream_ref=$LDREAM"
  -f "skels=$SKELS"
  -f "opencl=true"
  -f "patch=$PATCH"
)

echo "Repo: $REPO @ $REF"
echo "Patches: $(echo "$PATCH" | wc -w) files"

if [ "${NM_DIT_GPU_VIA_PUSH:-}" = "1" ]; then
  date -u +%Y-%m-%dT%H:%M:%SZ | xargs -I{} sed -i "s/^powervr=.*/powervr={}/" tools/dit-gpu-build.request
  git add tools/dit-gpu-build.request
  git commit -m "ci: request dit-engine GPU build (dit/115)"
  git push origin HEAD:main
  echo "Pushed tools/dit-gpu-build.request → dit-engine-gpu-powervr.yml on Actions."
  exit 0
fi

gh workflow run dit-engine.yml -R "$REPO" --ref "$REF" "${common[@]}"
echo "Dispatched GPU (i8mm). Waiting for run id…"
sleep 5
RUN_I8MM="$(gh run list -R "$REPO" -w dit-engine.yml -L 1 --json databaseId -q '.[0].databaseId')"
echo "GPU run: https://github.com/$REPO/actions/runs/$RUN_I8MM"

V82_FLAGS='-DCMAKE_C_FLAGS=-march=armv8.2-a+fp16+dotprod -DCMAKE_CXX_FLAGS=-march=armv8.2-a+fp16+dotprod'
gh workflow run dit-engine.yml -R "$REPO" --ref "$REF" "${common[@]}" -f "cmake_args=$V82_FLAGS"
sleep 5
RUN_V82="$(gh run list -R "$REPO" -w dit-engine.yml -L 1 --json databaseId -q '.[0].databaseId')"
echo "GPU v82 run: https://github.com/$REPO/actions/runs/$RUN_V82"
echo
echo "When both finish, open each run summary → Constants for DitEngine.kt, then:"
echo "  tools/publish_dit_gpu_release.sh <gpu-run-id> <v82-run-id>"