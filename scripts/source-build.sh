#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C
REPO_DIR=$(pwd)
# shellcheck source=config/build.env
source config/build.env
TARGET_DIR="bin/targets/$TARGET_BOARD/$TARGET_SUBTARGET"

recipe_hash() {
  sha256sum config/build.env config/feeds.conf config/x86-64.config \
    scripts/customize.sh | sha256sum | cut -d ' ' -f 1
}

case "${1:-}" in
  prepare)
    git clone --depth 1 --branch "v$OPENWRT_VERSION" \
      https://github.com/openwrt/openwrt.git openwrt
    test "$(git -C openwrt rev-parse HEAD)" = "$OPENWRT_COMMIT"
    cp config/feeds.conf openwrt/feeds.conf
    (
      cd openwrt
      ./scripts/feeds update -a
      ./scripts/feeds install -a
      # 固定未修改源码的时间戳，避免新检出触发无意义的重新编译。
      for tree in . feeds/*; do
        test -d "$tree/.git" || continue
        epoch=$(git -C "$tree" log -1 --format=%ct)
        git -C "$tree" ls-files -z | (cd "$tree"; xargs -0 -r touch -h -d "@$epoch")
      done
      bash "$REPO_DIR/scripts/customize.sh"
    )
    compat=$(sha256sum config/build.env config/feeds.conf | sha256sum | cut -c1-16)
    {
      echo "prefix=owrt-ubuntu24-$TARGET_BOARD-$TARGET_SUBTARGET-$OPENWRT_VERSION-$compat"
      echo "version=$OPENWRT_VERSION"
    } >> "${GITHUB_OUTPUT:?}"
    ;;
  configure)
    if test -f .cache/build.tar.zst; then
      tar --zstd -xf .cache/build.tar.zst -C openwrt
    fi
    cp config/x86-64.config openwrt/.config
    mkdir -p openwrt/files
    rsync -a --exclude=.gitkeep files/ openwrt/files/
    (
      cd openwrt
      make defconfig
      # 配置项被依赖规则删除时立即报错，避免产出缺少插件的固件。
      while IFS= read -r setting; do
        [[ "$setting" == CONFIG_*=* ]] || continue
        grep -qxF "$setting" .config || { echo "配置未生效：$setting" >&2; exit 1; }
      done < "$REPO_DIR/config/x86-64.config"
    )
    ;;
  build)
    cd openwrt
    make download -j"$(nproc)" || make download -j1 V=s
    make -j"$(nproc)" V=s 2>&1 | tee "$REPO_DIR/build.log" || \
      make -j1 V=s 2>&1 | tee -a "$REPO_DIR/build.log"
    ;;
  collect)
    mkdir -p .cache output
    find "openwrt/$TARGET_DIR" -maxdepth 1 -type f -exec cp -t output/ {} +
    compgen -G 'output/*imagebuilder*.tar.zst' >/dev/null
    compgen -G 'output/*combined*.img.gz' >/dev/null
    (cd openwrt; ./scripts/diffconfig.sh) > output/diffconfig
    cp openwrt/.config output/full.config
    recipe_hash > output/recipe.hash
    manifest=$(find output -maxdepth 1 -name '*generic.manifest' -print -quit)
    test -n "$manifest"
    awk '{print $1}' "$manifest" > output/build.packages
    {
      echo "OpenWrt=$OPENWRT_VERSION"
      echo "Source=$OPENWRT_COMMIT"
      echo "Recipe=${GITHUB_SHA:-local}"
      echo "Target=$TARGET_BOARD/$TARGET_SUBTARGET/$TARGET_PROFILE"
    } > output/build.txt
    bash scripts/release-assets.sh
    ;;
  snapshot)
    mkdir -p .cache
    # 只缓存构建状态；源码、固件预置文件及根目录签名私钥不进入缓存。
    paths=(build_dir staging_dir)
    for path in bin/packages "$TARGET_DIR/packages"; do
      test ! -d "openwrt/$path" || paths+=("$path")
    done
    tar -C openwrt --exclude='*/root-*' --exclude='*imagebuilder*' \
      -I 'zstd -T0 -3' -cf .cache/build.tar.zst "${paths[@]}"
    du -h .cache/build.tar.zst
    ;;
  publish)
    mkdir -p .cache
    recipe_hash > output/recipe.hash
    bash scripts/release-assets.sh
    tag="source-$OPENWRT_VERSION-$TARGET_BOARD-$TARGET_SUBTARGET-${GITHUB_RUN_ID:?}-${GITHUB_RUN_ATTEMPT:?}"
    cat > .cache/release.md <<EOF
官方 OpenWrt $OPENWRT_VERSION，$TARGET_BOARD/$TARGET_SUBTARGET，源码提交 $OPENWRT_COMMIT。

配置提交：${GITHUB_SHA:?}。固件、独立 ImageBuilder 和构建配置见附件；校验使用 checksums.sha256。

编译记录：https://github.com/${GITHUB_REPOSITORY:?}/actions/runs/${SOURCE_RUN_ID:-$GITHUB_RUN_ID}
EOF
    gh release create "$tag" output/* --target "$GITHUB_SHA" \
      --title "OpenWrt $OPENWRT_VERSION · 源码构建 $GITHUB_RUN_ID" \
      --notes-file .cache/release.md --latest=false
    ;;
  *) echo '用法：source-build.sh prepare|configure|build|collect|snapshot|publish' >&2; exit 2 ;;
esac
