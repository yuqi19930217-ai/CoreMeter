# CoreMeter

CoreMeter 是一款完全在本机运行的 macOS 性能监控工具。它提供桌面层性能卡片、菜单栏实时曲线，以及按应用汇总的内存占用排行。

Bundle ID：`io.github.yuqi19930217-ai.CoreMeter`

## 功能

- 全系统 CPU 使用率
- 与“活动监视器”口径一致的物理内存占用
- Apple Silicon GPU 使用率
- 菜单栏最近 60 秒历史曲线
- 桌面卡片每 5 秒更新，可拖动、缩放并吸附屏幕边缘和网格
- 点击内存查看应用及辅助进程按 physical footprint 汇总的内存排行
- 菜单栏面板打开时每秒采样，关闭后自动降为 5 秒以减少常驻功耗
- 菜单栏图标被系统临时隐藏时，可右键桌面卡片选择“打开控制面板”
- 可选登录时启动
- GPU 不可用时独立降级，不影响 CPU 和内存
- 不联网、不上传遥测、不读取用户文档

## 系统要求

- macOS 14 或更高版本
- Apple Silicon 或 Intel 64 位 Mac

Intel Mac 可以使用 CPU 和内存监控；GPU 数据仅支持能够通过 `AGXAccelerator` 提供利用率数据的 Apple Silicon Mac。

带刘海的 MacBook 或菜单较长的前台应用可能因为菜单栏空间不足而临时隐藏第三方状态项。这是 macOS 的系统行为；可按住 Command 将 CoreMeter 图标拖到菜单栏右侧，并使用桌面卡片右键菜单作为备用入口。

## 本地构建

需要 Swift 6 工具链。构建脚本默认生成同时包含 `arm64` 与 `x86_64` 的通用应用：

```sh
chmod +x scripts/build-app.sh scripts/package-release.sh
./scripts/build-app.sh
```

应用生成在 `dist/CoreMeter.app`。如只需要当前 Apple Silicon 架构：

```sh
COREMETER_ARCHS=arm64 ./scripts/build-app.sh
```

## 测试与诊断

```sh
swift run CoreMeterSelfTests
swift run CoreMeterDiagnostics
```

`CoreMeterSelfTests` 是不依赖完整 Xcode 的自动化测试入口，失败时返回非零退出码，可直接用于 CI。`CoreMeterDiagnostics` 会额外检查当前机器的 CPU、内存和 Apple Silicon GPU。Intel Mac 的 GPU 不受支持，因此不应把该诊断作为 Intel 发布环境的 GPU 测试。

## 生成 DMG

```sh
./scripts/package-release.sh
```

DMG 生成在 `dist/CoreMeter-<版本>.dmg`，其中包含指向“应用程序”目录的快捷方式。

### Developer ID 签名

默认构建使用 ad-hoc 签名，仅适合本机开发。公开分发时需要 Apple Developer ID：

```sh
CODE_SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" \
./scripts/package-release.sh
```

### 公证

先用 `notarytool store-credentials` 在钥匙串中保存凭据，然后传入配置名称：

```sh
CODE_SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" \
NOTARYTOOL_PROFILE="coremeter-notary" \
./scripts/package-release.sh
```

没有 Developer ID 签名和 Apple 公证的 GitHub 下载版本可能被 Gatekeeper 拦截。

## 项目结构

- `Sources/CoreMeterCore`：采样、数据模型与历史记录
- `Sources/CoreMeter`：SwiftUI/AppKit 应用、菜单栏和桌面面板
- `Sources/CoreMeterDiagnostics`：本机硬件诊断
- `Sources/CoreMeterSelfTests`：跨架构核心逻辑与采样测试
- `scripts`：应用和 DMG 构建脚本

## 隐私

CoreMeter 没有网络依赖。所有系统指标和进程信息只在本机内存中处理，不会写入日志文件或发送到外部服务。

## 许可证

CoreMeter 使用 [MIT License](LICENSE)，版权所有 © 2026 琦总大人。
