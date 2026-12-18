# Actions

使用 GitHub Actions 编译官方 OpenWrt 稳定版，面向 x86_64 软路由。当前固定为 **25.12.6**，官方源码与软件源均固定提交，仅包含官方默认软件和 LuCI HTTPS 界面。

## 两种构建

| 改动 | 工作流 | 复用内容 |
| --- | --- | --- |
| 添加插件、修改编译选项或源码 | OpenWrt 源码编译 | 工具链、内核和软件包构建目录、下载包、ccache |
| 修改默认配置、预置文件或增减已有软件包 | OpenWrt 快速组装 | 最近一次源码构建产出的独立 ImageBuilder、内核和软件包 |

首次推送自动开始源码编译；首轮必须完成完整构建。此后更改对应文件会自动触发对应工作流，也可在 GitHub **Actions → 选择工作流 → Run workflow** 手动执行。没有每日自动重编译任务。

源码构建完成后发布固件、独立 ImageBuilder 和配置到 [Releases](https://github.com/DeepSaek/Actions/releases)。快速组装使用此仓库自己的构建结果，检查编译配置指纹，保持内核与软件包一致。每次结果都有独立版本和 `checksums.sha256`，上游清单保存在 `upstream-checksums.sha256`。

若固件已编译并上传、最后的发布步骤失败，在 **OpenWrt 补发固件** 工作流填写源码运行编号即可补发。该流程校验固件和编译输入，直接复用已有产物，无需重新编译。

## 后续修改位置

- `config/x86-64.config`：插件和编译选项，采用 OpenWrt diffconfig 格式。
- `scripts/customize.sh`：添加额外插件源码、补丁，工作目录为 OpenWrt 源码根目录。
- `files/`：直接覆盖到固件根目录的文件；首次启动设置可放在 `files/etc/uci-defaults/99-custom`。
- `config/image.env`：快速组装增减已编译的软件包、关闭默认服务。
- `config/build.env`、`config/feeds.conf`：官方版本、源码和软件源提交。

添加尚未编译的软件包时，先修改源码配置并完成一次源码构建；快速组装仅使用这次源码构建已产出的软件包。如果同一次提交同时修改源码配置和默认文件，先等待源码构建结束，再手动运行快速组装。

快速组装中 `files/` 内的文件按 Linux 路径放置，shell 脚本使用 LF 换行。`files/.gitkeep` 仅用于保留空目录，不装入固件。

## 缓存

构建目录保存为压缩快照，跨任务恢复工具链、编译状态和软件包产物。源码检出后统一未修改文件的时间戳，减少重复编译。OpenWrt 根据配置和依赖重新构建受到改动影响的部分，ccache 上限为 1 GiB。

版本或软件源提交变化时自动隔离缓存；更改内核补丁、编译器或工具链关键选项时，递增 `config/build.env` 的 `CACHE_EPOCH`。故障排查可在源码工作流勾选 `clean_cache`。缓存是加速机制，可能因 GitHub 容量和过期策略被清理；具体加速效果以日志为准。

账号密码和密钥通过 GitHub Secrets 管理，避免写入公开配置文件。签名私钥不进入 Git 仓库、构建缓存或发布附件。

## 官方资料

- [官方 25.12.6 发布说明](https://github.com/openwrt/openwrt/releases/tag/v25.12.6)
- [官方软件源固定记录](https://downloads.openwrt.org/releases/25.12.6/targets/x86/64/feeds.buildinfo)
- [源码构建指南](https://openwrt.org/docs/guide-developer/toolchain/use-buildsystem)
- [ImageBuilder 指南](https://openwrt.org/docs/guide-user/additional-software/imagebuilder)
