# Denial 词典笔分支

上游作者为 Doctor Logix 与 Denial 贡献者。本分支从 v0.6.9 的 `0418bb0c4060b495b22e5f7e0ed932202589ba51` 开始，保留上游提交历史和 GPL-3.0-or-later 声明。插件、引擎和素材有独立来源。[原仓库与基线](https://github.com/denialwm/denial/tree/0418bb0c4060b495b22e5f7e0ed932202589ba51) · [许可证](LICENSE)

本分支的词典笔改动集中在合成器的可见面板、旋转和电源处理，桌面壳中的窄屏布局、系统输入，以及本地应用中心。Settings 位于上游单独维护的 denial-apps 仓库，GPUI 版本也由来源锁指定。[Settings 与 GPUI 来源](settings/SOURCE_LOCK.json)

将本仓库克隆为与 `denial-port/` 同级的 `denial/`。合成器与壳分别由集成仓库的 `tools/build-compositor-local.sh` 与 `tools/build-shell-local.py` 构建。词典笔专用改动请向本仓库的 `pen` 分支提交 PR，注明固件、桌面版本和验证所覆盖的行为。原版桌面的通用改动可按上游 CONTRIBUTING.md 参与。[设备进度](https://github.com/Magniswan/denial-port/blob/main/DEVICE_STATUS.md) · [词典笔 PR 规范](https://github.com/Magniswan/denial-port/blob/main/CONTRIBUTING.md)
