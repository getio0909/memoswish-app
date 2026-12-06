[English](README.md)

# 忆刷客户端 Memoswish App

[![CI](https://github.com/getio0909/memoswish-app/actions/workflows/mobile.yml/badge.svg)](https://github.com/getio0909/memoswish-app/actions/workflows/mobile.yml) [![License](https://img.shields.io/badge/license-Apache--2.0-blue.svg)](LICENSE)

> **只读镜像仓库：** 本仓库是 Android 客户端的只读镜像。完整公开源码见 [**getio0909/memoswish**](https://github.com/getio0909/memoswish)。请通过下方的 Issues 和 Discussions 链接提交反馈，漏洞请按 [SECURITY.md](SECURITY.md) 私下报告。在完成单一公开上游切换（OPEN7）前，代码变更经由唯一可写上游合入，公开仓库暂不接收直接的 Pull Request。本仓库尚无公开版本；最终 `1.0.0` 签名 Android APK（`com.memoswish.app`，Tier 1，资格待验）将在资格验证并推广后发布于本仓库的 [GitHub Releases](https://github.com/getio0909/memoswish-app/releases)。

官网与文档：<https://getio0909.github.io/memoswish-website/zh-cn/>

忆刷（Memoswish）是一款单一的 Apache-2.0 开源滑动闪卡微学习应用，目前处于 1.0 候选版阶段，并将持续公开开发，本仓库是它的 Flutter 客户端镜像。你可以全屏滑动复习、翻看卡片背面，也可以先把卡片存下来，以后再看。卡片支持富文本内容；服务端提供逐词时间戳时，客户端会跟着语音高亮对应的文字。朗读时，应用会自动调低背景音量，并预取后续卡片的资源。

## 下载发行版

目前尚无公开的 Android 发行版。最终 `1.0.0` 单一签名 Android APK（`com.memoswish.app`，Tier 1，资格待验）将在资格验证并推广后发布于本仓库的 [GitHub Releases](https://github.com/getio0909/memoswish-app/releases)。官方安装包仅通过 GitHub Releases 分发，不上架 Google Play、F-Droid、App Store 或其他应用商店。在此之前请从源码构建，当前发布状态与构建步骤见[官网下载页](https://getio0909.github.io/memoswish-website/zh-cn/download/)和 [Android 指南](https://getio0909.github.io/memoswish-website/zh-cn/docs/android/)。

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

在连接页面可输入自托管服务端的 URL。如需预填地址，可用 Flutter 的 `--dart-define-from-file` 参数传入 [config.example.json](config.example.json)，并按设备修改 `MEMOSWISH_SERVER_URL`。社区构建还可通过 `MEMOSWISH_DEFAULT_SERVER_URL` 提供公共 HTTPS 服务器入口，地址可带部署路径前缀。用户选择该入口后，App 才会发现服务器能力。该参数为空或无效时直接显示自托管连接页面。两项构建参数均不可包含凭据。忆刷作为单一开源应用（`com.memoswish.app`）发布。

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

请在公开主仓库 [getio0909/memoswish](https://github.com/getio0909/memoswish) 提交 [Issue](https://github.com/getio0909/memoswish/issues) 或参与 [Discussions](https://github.com/getio0909/memoswish/discussions)；在完成单一公开上游切换（OPEN7）前，代码变更经由唯一可写上游合入，公开仓库暂不接收直接的 Pull Request。请阅读[贡献指南](CONTRIBUTING.md)、[支持说明](SUPPORT.md)、[维护者说明](MAINTAINERS.md)和[行为准则](CODE_OF_CONDUCT.md)（[官方简体中文译本](https://www.contributor-covenant.org/zh-cn/version/2/1/code_of_conduct/)）。如发现漏洞，请按[安全政策](SECURITY.md)私下报告。

## 许可证

[Apache-2.0](LICENSE)。依赖项的授权声明见 [THIRD_PARTY_NOTICES.txt](THIRD_PARTY_NOTICES.txt)。仓库中的品牌图稿同样采用该许可证。根据其第 6 条，该许可证不授予将 Memoswish 名称或标志用作商标的权利。
