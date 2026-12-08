<div align="center">

<img src="assets/icon.png" width="84" height="84" alt="biliLive-monitor" />

# biliLive-monitor

[biliLive-tools](https://github.com/renmu123/biliLive-tools) 的手机客户端，用来在手机上看录制状态、看直播、管投稿队列。支持 Android 和 iOS。

[![Release](https://img.shields.io/github/v/release/2211739979/biliLive-monitor?color=2563EB&label=Release)](https://github.com/2211739979/biliLive-monitor/releases/latest)
[![Build](https://img.shields.io/github/actions/workflow/status/2211739979/biliLive-monitor/build-mobile.yml?label=CI)](https://github.com/2211739979/biliLive-monitor/actions)
[![License](https://img.shields.io/github/license/2211739979/biliLive-monitor?color=64748B)](LICENSE)

</div>

<p align="center">
  <img src="docs/screenshots/showcase-main.png" alt="biliLive-monitor 主界面" width="100%" />
</p>

## 能做什么

- 查看所有直播间的录制状态，开播自动排前面，点开能直接看直播、弹幕和往期录播
- 看直播支持全屏和后台纯音频听播，安卓支持系统画中画小窗
- 在 B站、抖音、斗鱼、虎牙里分享链接，或复制链接切回 App 就能直接加房间
- 查看转码和投稿队列，B站登录快过期时可直接唤起本机客户端续期
- 同一 Wi-Fi 下自动发现局域网里的服务端，支持 App 内直接检查更新

<p align="center">
  <img src="docs/screenshots/showcase-themes.png" alt="登录页与配色" width="100%" />
</p>

<p align="center"><sub>自带云雾、暖杏、薄荷三套浅色配色</sub></p>

## 安装与使用

去 [Releases](https://github.com/2211739979/biliLive-monitor/releases/latest) 下载最新版本：Android 装 `arm64.apk`；iOS 下载 `unsigned.ipa` 后用 AltStore、TrollStore 或 Sideloadly 自签。

打开后填你自己的 `biliLive-tools` 后端地址（默认端口 `18010`，不是 `3000` 网页端）和访问密码（就是网页版登录密码，Docker 部署对应 `BILILIVE_TOOLS_PASSKEY`），连上就能用。

## 本地编译

```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release --target-platform android-arm64 --split-per-abi
```

## 致谢

后端基于 [renmu123/biliLive-tools](https://github.com/renmu123/biliLive-tools)，本项目使用 [MIT License](LICENSE) 开源。
