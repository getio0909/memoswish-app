[English](README.md)

# 忆刷客户端 Memoswish App

[![CI](https://github.com/getio0909/memoswish-app/actions/workflows/mobile.yml/badge.svg)](https://github.com/getio0909/memoswish-app/actions/workflows/mobile.yml) [![License](https://img.shields.io/badge/license-Apache--2.0-blue.svg)](LICENSE)

> **只读镜像仓库：** 本仓库是从主仓库 [**getio0909/memoswish**](https://github.com/getio0909/memoswish) 同步的只读镜像。请将所有 Issue、变更讨论、Pull Request 和安全报告提交至 [getio0909/memoswish](https://github.com/getio0909/memoswish)，直接提交到本仓库的改动会在同步时被覆盖。本仓库的 [GitHub Releases](https://github.com/getio0909/memoswish-app/releases) 仍作为 Android APK 安装包的下载位置。

官网与文档：<https://getio0909.github.io/memoswish-website/zh-cn/>

忆刷（Memoswish）是一款靠滑动卡片来做碎片化学习的应用，目前处于 1.0 候选版阶段，本仓库是它的 Flutter 客户端镜像。你可以全屏滑动复习、翻看卡片背面，也可以先把卡片存下来，以后再看。卡片支持富文本内容；服务端提供逐词时间戳时，客户端会跟着语音高亮对应的文字。朗读时，应用会自动调低背景音量，并预取后续卡片的资源。

## 下载发行版

签名的 Android 发行包将在就绪后发布于本仓库的 [GitHub Releases](https://github.com/getio0909/memoswish-app/releases)，首个签名发行版正在准备中。在此之前请从源码构建，当前发布状态与构建步骤见[官网下载页](https://getio0909.github.io/memoswish-website/zh-cn/download/)和 [Android 指南](https://getio0909.github.io/memoswish-website/zh-cn/docs/android/)。

## 环境要求

需要 Flutter 3.47.9 和 Dart 3.13.7。在 Linux 上，涉及原生资源的测试和构建需要 C/C++ 工具链。运行桌面客户端还要满足 [Flutter 的 Linux 构建要求](https://docs.flutter.dev/platform-integration/linux/setup)，装好 libsecret 开发头文件，并在图形会话中运行。构建 Android 或 Apple 平台的应用，需要对应平台的 SDK。

## 快速开始

先按默认配置在本机启动[忆刷服务端](https://github.com/getio0909/memoswish-server)（或从[完整主仓库](https://github.com/getio0909/memoswish)构建），它使用 SQLite 和演示数据。然后在本仓库根目录获取依赖，并启动 Linux 桌面端。

```sh
flutter pub get
flutter run -d linux
```

在同一台机器上，连接 `http://127.0.0.1:8787` 即可。Android 模拟器要使用宿主机的回环访问地址。真机则填写设备能访问到的服务端 URL。如果服务端启用了多租户模式，请先登录再使用。

## 配置

你可以在连接页面输入自托管服务端的 URL。如需设置编译期默认值，可以用 Flutter 的 `--dart-define-from-file` 参数传入 [config.example.json](config.example.json)，并按设备修改 `MEMOSWISH_SERVER_URL`。设置 `MEMOSWISH_CLOUD_URL` 后，会显示托管服务的连接选项。请勿在编译期配置中写入凭据。构建 Android 或 iOS 应用时，请选择 `community` 或 `commercial` flavor。

## 构建与测试

获取依赖后，在仓库根目录运行以下命令。

```sh
dart format --output=none --set-exit-if-changed lib test e2e
flutter analyze
flutter test
flutter build bundle
```

最后一条命令用来构建 Flutter 资源包。端到端测试位于 `e2e/`。运行 `tool/live-e2e` 脚本时，需要传入服务端仓库中已构建的 `memoswishd` 路径，脚本会用 curl 检查服务是否就绪。

## 目录结构

- `lib/` 包含应用代码、界面、本地化资源和公开的 Flutter 入口。
- `android/`、`ios/`、`linux/`、`macos/` 和 `windows/` 包含各平台的启动工程。
- `test/`、`protocol/` 和 `compatibility/` 包含测试及其协议数据。
- `brand/`、`assets/brand/` 和 `tool/` 包含品牌源文件和开发工具。

## 贡献、支持与安全

请将 Issue 和 Pull Request 提交至主仓库 [getio0909/memoswish](https://github.com/getio0909/memoswish)。请阅读[贡献指南](CONTRIBUTING.md)、[支持说明](SUPPORT.md)、[维护者说明](MAINTAINERS.md)和[行为准则](CODE_OF_CONDUCT.md)（[官方简体中文译本](https://www.contributor-covenant.org/zh-cn/version/2/1/code_of_conduct/)）。如发现漏洞，请按[安全政策](SECURITY.md)私下报告。

## 许可证

[Apache-2.0](LICENSE)。依赖项的授权声明见 [THIRD_PARTY_NOTICES.txt](THIRD_PARTY_NOTICES.txt)。仓库中的品牌图稿同样采用该许可证。根据其第 6 条，该许可证不授予将 Memoswish 名称或标志用作商标的权利。
