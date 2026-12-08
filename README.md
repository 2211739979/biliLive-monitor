# biliLive-monitor

一款为 **[biliLive-tools](https://github.com/renmu123/biliLive-tools)**（`:18010` 后端服务）打造的纯白直铺极简移动端监控客户端（Android / iOS）。

任何自建 `biliLive-tools` 服务的用户均可直接安装，填写自己的服务器地址与密钥即可直连使用。

## 设计与功能亮点

- **纯白直铺无框设计**：全屏零灰底圆角框、零卡片堆叠、零胶囊按钮，仅由无框双色矢量线标、留白与 `1px` 细分割线构成；内置「云雾多色 / 暖杏多色 / 薄荷多色」三套亮色主题与纯白冷启动页。
- **与原版一致的通用直连登录**：输入服务器地址（如 `http://127.0.0.1:18010`，支持自动补全 `http://` 与防误填 `3000` 前端端口校验）和 `PASSKEY` 密钥即可联通测试并进入，凭证加密保存在本机系统钥匙串，`401` 失效自动退回登录页。
- **系统分享与剪贴板一秒添加**：在手机 B站 / 斗鱼 / 虎牙 / 抖音 App 点「系统分享 → 添加至 biliLive 监控」，或复制直播间链接切回应用自动解析主播信息，一键沿用服务端默认投稿模板。
- **看播、锁屏后台听播与系统小窗**：直连服务端代理直播流（`POST /recorder/:id/stream`）、实时 SSE 弹幕流（`/sse/recorder/danma`）及往期录像直放（`/common/applyVideoId`），支持纯音频省流后台听播、倍速拖动及安卓系统画中画悬浮小窗（PiP）。
- **极简队列与本机一键续期**：`全部 / 进行中 / 已完成` 三栏筛选，点击运行中任务展开 `暂停 | 中止`，已完成稿件一键跳转 B站；支持直接通过 `bilibili://` 唤起本机 B站客户端免扫码续期（附二维码切换兜底）。
- **应用内在线更新**：基于 GitHub Releases 自动检测新版本（附国内加速线路兜底），支持应用内进度条下载并自动唤起安卓系统覆盖安装，保留原有登录态。

## 下载安装

前往本仓库的 [Releases 页面](https://github.com/2211739979/biliLive-monitor/releases/latest) 下载：

- **Android**：下载 `biliLive-monitor-v*-arm64.apk` 直接安装。
- **iOS**：下载 `biliLive-monitor-v*-ios-unsigned.ipa` 通过 AltStore / TrollStore / Sideloadly 签名安装。

## 本地开发与编译

```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release --target-platform android-arm64 --split-per-abi
```

## 致谢与协议

- 后端服务端基于开源项目 [renmu123/biliLive-tools](https://github.com/renmu123/biliLive-tools)。
- 本客户端采用 [MIT License](LICENSE) 开源。
