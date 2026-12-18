#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=config/build.env
source config/build.env
[[ "${SOURCE_RUN_ID:-}" =~ ^[0-9]+$ ]] || { echo '请填写源码构建的运行编号。' >&2; exit 1; }
source_sha=$(gh api "repos/${GITHUB_REPOSITORY:?}/actions/runs/$SOURCE_RUN_ID" --jq .head_sha)
build_ok=$(gh api "repos/$GITHUB_REPOSITORY/actions/runs/$SOURCE_RUN_ID/jobs?per_page=100" \
  --jq '[.jobs[].steps[] | select(.name == "增量编译" and .conclusion == "success")] | length')
test "$build_ok" -gt 0 || { echo '该运行没有成功完成源码编译。' >&2; exit 1; }
# 发布脚本变化无需重编译；编译输入变化时拒绝补发旧产物。
for path in config/build.env config/feeds.conf config/x86-64.config scripts/customize.sh; do
  original=$(git show "$source_sha:$path" | git hash-object --stdin)
  current=$(git hash-object "$path")
  test "$original" = "$current" || { echo "编译输入已变化：$path" >&2; exit 1; }
done
mkdir -p output
gh run download "$SOURCE_RUN_ID" --repo "$GITHUB_REPOSITORY" \
  --name "openwrt-$OPENWRT_VERSION-source" --dir output
if test -f output/SHA256SUMS; then
  (cd output; sha256sum --check SHA256SUMS)
else
  (cd output; sha256sum --check checksums.sha256)
fi
bash scripts/source-build.sh publish
