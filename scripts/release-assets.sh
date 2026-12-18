#!/usr/bin/env bash
set -euo pipefail
REPO_DIR=$(pwd)
mkdir -p .cache
# GitHub 附件名不区分大小写，使用不同名称保留两份校验清单。
if test -f output/sha256sums; then
  mv output/sha256sums output/upstream-checksums.sha256
fi
# 兼容旧工作流的产物，新的完整清单会覆盖其用途。
if test -f output/SHA256SUMS; then
  rm output/SHA256SUMS
fi
(
  cd output
  find . -maxdepth 1 -type f ! -name checksums.sha256 -printf '%f\0' | \
    sort -z | xargs -0 sha256sum > "$REPO_DIR/.cache/checksums.sha256"
)
mv .cache/checksums.sha256 output/checksums.sha256
