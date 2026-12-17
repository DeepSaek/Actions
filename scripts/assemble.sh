#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=config/build.env
source config/build.env
# shellcheck source=config/image.env
source config/image.env
REPO_DIR=$(pwd)
mkdir -p .cache/base output imagebuilder
prefix="source-$OPENWRT_VERSION-$TARGET_BOARD-$TARGET_SUBTARGET-"
gh api --paginate "repos/${GITHUB_REPOSITORY:?}/releases" \
  --jq ".[] | select(.draft == false and (.tag_name | startswith(\"$prefix\"))) | .tag_name" > .cache/releases
mapfile -t releases < .cache/releases
base=${releases[0]:-}
test -n "$base" || { echo '请先完成一次源码构建。' >&2; exit 1; }
gh release download "$base" --dir .cache/base \
  --pattern '*imagebuilder*.tar.zst' --pattern recipe.hash \
  --pattern build.packages --pattern SHA256SUMS
recipe=$(sha256sum config/build.env config/feeds.conf config/x86-64.config \
  scripts/source-build.sh scripts/customize.sh | sha256sum | cut -d ' ' -f 1)
test "$recipe" = "$(cat .cache/base/recipe.hash)" || \
  { echo '源码配置已变化，请先完成新的源码构建。' >&2; exit 1; }
builder=$(find .cache/base -name '*imagebuilder*.tar.zst' -print -quit)
(cd .cache/base; sha256sum --check --ignore-missing SHA256SUMS)
tar --zstd -xf "$builder" -C imagebuilder --strip-components=1
mkdir -p .cache/files
rsync -a --exclude=.gitkeep files/ .cache/files/
packages="$(tr '\n' ' ' < .cache/base/build.packages) $EXTRA_PACKAGES"
(
  cd imagebuilder
  # 独立 ImageBuilder 只使用此次源码编译的软件包，保留内核 ABI 一致性。
  test -f repositories || touch repositories
  make image PROFILE="$TARGET_PROFILE" PACKAGES="$packages" \
    FILES="$REPO_DIR/.cache/files" DISABLED_SERVICES="$DISABLED_SERVICES" \
    BIN_DIR="$REPO_DIR/output" ADD_LOCAL_KEY=1
)
compgen -G 'output/*combined*.img.gz' >/dev/null
echo "Base=$base" > output/build.txt
echo "Recipe=${GITHUB_SHA:?}" >> output/build.txt
(cd output; find . -maxdepth 1 -type f ! -name SHA256SUMS -printf '%f\0' | sort -z | xargs -0 sha256sum > "$REPO_DIR/.cache/SHA256SUMS")
mv .cache/SHA256SUMS output/SHA256SUMS
tag="image-$OPENWRT_VERSION-${GITHUB_RUN_ID:?}-${GITHUB_RUN_ATTEMPT:?}"
echo "基于 $base 快速组装；配置提交 $GITHUB_SHA。附件包含固件和 SHA256SUMS。" > .cache/release.md
gh release create "$tag" output/* --target "$GITHUB_SHA" \
  --title "OpenWrt $OPENWRT_VERSION · 快速组装 $GITHUB_RUN_ID" \
  --notes-file .cache/release.md --latest
