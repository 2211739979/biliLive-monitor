# biliLive-monitor

![Release](https://img.shields.io/github/v/release/2211739979/biliLive-monitor)
![Downloads](https://img.shields.io/github/downloads/2211739979/biliLive-monitor/total)

这是一个为 [biliLive-tools](https://github.com/renmu123/biliLive-tools) 开发的移动端监控与看播客户端，支持 Android 和 iOS。

如果你在服务器、NAS 或电脑上跑着 `biliLive-tools`，出门在外想随时看一眼主播有没有开播、顺手看看直播和弹幕、查一下转码投稿队列有没有卡住，或者在手机上刷到直播间想顺手加进录播列表，你可以来试试本软件。  
做这款客户端的初衷是服务端自带的 WebUI 在手机浏览器里操作不太顺手，看播、切小窗、复制链接加房间、B站账号到期续期这些高频动作在手机端都比较繁琐。  
软件的目标是轻巧、干净、开箱即用，填上你自己的服务端地址和访问密码即可直连使用；所有凭证仅保存在手机本地，没有任何数据追踪。

# 功能介绍

- 支持 B站、抖音、斗鱼、虎牙多平台直播间录制监控，开播自动置顶排序
- 支持首页 2×3 监控墙视图，以及录制页左实右虚渐隐长条 / 2 列宫格自由切换，自动加载高清头像与直播画面封面
- 支持直连服务端观看实时直播、查看实时弹幕与往期录播回放
- 支持自适应横竖屏沉浸全屏、纯音频后台听播、倍速拖动及安卓系统画中画悬浮小窗（PiP）
- 支持从 B站、抖音、斗鱼、虎牙 App 通过「系统分享」或复制链接切回应用快速添加直播间
- 支持查看与控制转码、弹幕转换及 B站投稿队列，已完成稿件可一键跳转 B站查看
- 支持查看服务端磁盘剩余空间与一键清理缓存，空间不足、任务异常或账号快过期时自动在首页提示
- 支持 B站客户端免扫码本机续期（附二维码兜底）以及斗鱼扫码绑定与授权刷新
- 支持同一 Wi-Fi 下自动发现局域网内的 `biliLive-tools` 服务端
- 支持主播开播提醒、异常提醒与磁盘不足提醒，支持首次使用气泡引导
- 支持云雾、暖杏、薄荷三套浅色配色，支持应用内检查并覆盖更新

![主界面预览](./docs/screenshots/showcase-main.png)

![登录与配色预览](./docs/screenshots/showcase-themes.png)

# 更新历史

[更新历史](./CHANGELOG.md)

# 安装

客户端可直接在 [Releases](https://github.com/2211739979/biliLive-monitor/releases/latest) 中下载：

- **Android**：下载 `biliLive-monitor-v*-arm64.apk` 直接安装，后续可在「我的 → 当前版本」内在线覆盖更新。
- **iOS**：下载 `biliLive-monitor-v*-ios-unsigned.ipa`，使用 AltStore、TrollStore 或 Sideloadly 自签安装。

首次打开后填写你的 `biliLive-tools` 后端地址（默认端口为 `18010`，请勿填写 `3000` 网页端端口）和访问密码（即网页版登录密码，Docker 部署对应环境变量 `BILILIVE_TOOLS_PASSKEY`）即可连接。

# 开发

环境要求：Flutter 3.x（Dart `>= 3.10`）。

```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release --target-platform android-arm64 --split-per-abi
```

## 关于 PR

提 PR 前，最好先提一个 issue 说明想法或问题，避免重复开发。

# License

MIT

# 参考资料 & 鸣谢

- [renmu123/biliLive-tools](https://github.com/renmu123/biliLive-tools)
- [Flutter](https://flutter.dev)
