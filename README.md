<div align="center">

<img src="assets/icon.png" width="88" height="88" alt="biliLive-monitor" />

# biliLive-monitor

[![Release](https://img.shields.io/github/v/release/2211739979/biliLive-monitor?color=2563EB&label=Release)](https://github.com/2211739979/biliLive-monitor/releases/latest)
[![Build](https://img.shields.io/github/actions/workflow/status/2211739979/biliLive-monitor/build-mobile.yml?label=CI)](https://github.com/2211739979/biliLive-monitor/actions)
[![License](https://img.shields.io/github/license/2211739979/biliLive-monitor?color=64748B)](LICENSE)

自建 [biliLive-tools](https://github.com/renmu123/biliLive-tools) 在手机浏览器里看录播和管任务不太顺手，所以用 Flutter 写了个手机客户端，连上自己的 `:18010` 后端就能随时看录制、看直播、管队列。

</div>

<p align="center">
  <img src="docs/screenshots/showcase-main.png" alt="biliLive-monitor 主界面" width="100%" />
</p>

## 支持平台

- [x] Android（提供直装 APK，支持应用内更新）
- [x] iOS（提供未签名 IPA，需使用 AltStore / TrollStore / Sideloadly 自签安装）

## 功能清单

- [x] 多平台直播间监控（B站 / 抖音 / 斗鱼 / 虎牙）
- [x] 首页 2×3 监控墙与录制页渐隐长条 / 宫格切换
- [x] 实时直播观看、实时弹幕与往期录播回放
- [x] 自适应横竖屏全屏、后台纯音频听播、安卓画中画小窗
- [x] 系统分享 / 剪贴板链接快速添加直播间
- [x] 转码、弹幕处理与 B站投稿队列管理
- [x] B站客户端免扫码续期
- [x] 局域网服务端自动发现
- [x] 首次使用气泡引导
- [x] 三套浅色配色（云雾 / 暖杏 / 薄荷）
- [x] 应用内检查更新
- [ ] 深色模式

<p align="center">
  <img src="docs/screenshots/showcase-themes.png" alt="登录页与三套配色" width="100%" />
</p>

## 下载与使用

前往 [Releases](https://github.com/2211739979/biliLive-monitor/releases/latest) 下载对应平台的安装包。

首次打开填写你的 `biliLive-tools` 后端地址（默认端口 `18010`，非 `3000` 网页端）与访问密码（即网页版登录密码，Docker 部署对应 `BILILIVE_TOOLS_PASSKEY`）即可连接。

## 本地编译

```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release --target-platform android-arm64 --split-per-abi
```

## 致谢

后端基于开源项目 [renmu123/biliLive-tools](https://github.com/renmu123/biliLive-tools)，本项目使用 [MIT License](LICENSE) 开源。
