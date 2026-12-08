<div align="center">

<img src="assets/icons/icon_variant_a_1024.png" width="88" height="88" alt="biliLive-monitor icon" />

# biliLive-monitor

**为 [biliLive-tools](https://github.com/renmu123/biliLive-tools) 打造的纯白极简移动端监控与看播客户端**

[![Release](https://img.shields.io/github/v/release/2211739979/biliLive-monitor?color=2563EB&label=Release)](https://github.com/2211739979/biliLive-monitor/releases/latest)
[![Platform](https://img.shields.io/badge/Platform-Android%20%7C%20iOS-0D9F6E)](#下载安装)
[![Flutter](https://img.shields.io/badge/Flutter-3.x-38BDF8)](https://flutter.dev)
[![Build](https://img.shields.io/github/actions/workflow/status/2211739979/biliLive-monitor/build-mobile.yml?label=CI)](https://github.com/2211739979/biliLive-monitor/actions)
[![License](https://img.shields.io/github/license/2211739979/biliLive-monitor?color=64748B)](LICENSE)

[下载安装](#下载安装) · [界面预览](#界面预览) · [功能特性](#功能特性) · [快速上手](#快速上手) · [本地编译](#本地编译)

</div>

<br />

<p align="center">
  <img src="docs/screenshots/showcase-main.png" alt="biliLive-monitor 主界面预览" width="100%" />
</p>

---

## 简介

`biliLive-monitor` 是自建 **[biliLive-tools](https://github.com/renmu123/biliLive-tools)**（`:18010` 后端服务）的移动端伴侣应用，支持 **Android / iOS**。采用纯白直铺、无卡片堆叠、零胶囊按钮的克制排版，把多路直播录制监控、实时看播、后台队列与账号续期收进一个轻巧顺手的 App 里。

任何自建了 `biliLive-tools` 的用户都可直接安装，填入自己的服务器地址和访问密码即可连接使用。

---

## 功能特性

- **首页 2×3 监控墙与渐隐长条**：首页按「录制中 → 已开播 → 监听中 → 已暂停」自动排序，最多精选 6 路对齐展示；录制页默认采用「左实右虚」水平渐隐长条，并支持右上角一键切换 2 列宫格，自动加载平台高清头像与直播实时封面。
- **沉浸全屏与纯画面小窗**：直连服务端直播流、实时 SSE 弹幕与往期录播回放；支持横/竖屏自适应全屏、3.5 秒控制栏自动隐藏、安卓系统画中画纯视频悬浮小窗（PiP）以及省流纯音频后台听播。
- **一秒添加直播间**：支持在 B站 / 抖音 / 斗鱼 / 虎牙 App 中通过「系统分享 → 添加至 biliLive 监控」直接导入，或复制直播间链接切回应用自动识别并沿用服务端默认投稿模板。
- **防误触与稳态同步**：仅在首次打开或手动下拉时按需拉取平台实时信息，后台静默同步零额外上游请求；停止或跳过本场录制均需二次确认，避免看播误触中断录制。
- **极简队列与本机一键续期**：`全部 / 进行中 / 已完成` 三栏查看转码、弹幕转换与 B站投稿进度，点击展开控制；B站登录过期前可直接唤起本机客户端免扫码续期。
- **局域网发现、气泡引导与在线更新**：同一 Wi-Fi 下自动发现本地 `biliLive-tools` 服务；首次进入首页提供步骤气泡引导（可在「我的 → 使用教程」重看）；内置基于 GitHub Releases 的应用内覆盖更新（含国内加速线路兜底）。

---

## 界面预览

内置 **云雾多色 / 暖杏多色 / 薄荷多色** 三套亮色纯白主题，支持首页一键切换或在「我的」中固定选择：

<p align="center">
  <img src="docs/screenshots/showcase-themes.png" alt="登录页与三套主题配色" width="100%" />
</p>

---

## 下载安装

前往 [GitHub Releases](https://github.com/2211739979/biliLive-monitor/releases/latest) 获取最新构建：

| 平台 | 安装包 | 说明 |
| --- | --- | --- |
| **Android** | `biliLive-monitor-v*-arm64.apk` | 下载直接安装，后续可在「我的 → 当前版本」内在线覆盖升级 |
| **iOS** | `biliLive-monitor-v*-ios-unsigned.ipa` | 未签名包，可通过 AltStore / TrollStore / Sideloadly 自签安装 |

---

## 快速上手

1. **确认后端已启动**：确保你的 `biliLive-tools` 后端服务正在运行（默认接口端口 `18010`，请勿填 `3000` 网页端端口）。
2. **连接服务器**：
   - 手机与服务器在同一 Wi-Fi 下时，登录页会自动列出局域网内发现的服务，点一下即可填入地址。
   - 手动填写时直接输入 IP（如 `192.168.1.10`）会自动补全 `http://` 和 `:18010`；使用域名反代时保持原地址不追加端口。
   - **访问密码**：即打开 `biliLive-tools` 网页版时输入的密码（Docker 部署对应环境变量 `BILILIVE_TOOLS_PASSKEY`）。
3. **开始监控**：首次登录后按首页气泡引导即可完成上手，凭证仅加密保存在本机系统钥匙串中。

---

## 本地编译

环境要求：Flutter 3.x（Dart `>= 3.10`）、Android SDK / Xcode。

```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release --target-platform android-arm64 --split-per-abi
```

Windows 环境（路径含中文时自动使用盘符目录映射）也可直接运行：

```powershell
.\build-apk.ps1
```

---

## 致谢与协议

- 后端录制、弹幕与投稿能力基于开源项目 **[renmu123/biliLive-tools](https://github.com/renmu123/biliLive-tools)**。
- 本项目采用 [MIT License](LICENSE) 开源。
