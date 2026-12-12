# Xiaote Box 2.0

**小特盒子的 iOS 固件刷写客户端。** 从官方未签名 IPA 反推出的完整 SwiftUI 工程，可自行编译、签名并安装到 iPhone / iPad。

[![Build unsigned IPA](https://github.com/WEI2001927/XTBox-refresh/actions/workflows/build-unsigned-ipa.yml/badge.svg)](https://github.com/WEI2001927/XTBox-refresh/actions/workflows/build-unsigned-ipa.yml)
![Version](https://img.shields.io/badge/version-2.0%20(26)-1f6feb)
![Platform](https://img.shields.io/badge/iOS%20%7C%20iPadOS-15.0%2B-000000)
![Swift](https://img.shields.io/badge/Swift-5.0-F05138)
![UI](https://img.shields.io/badge/SwiftUI-native-0A84FF)

原始 App 没有公开源码。本工程全部依据 Mach-O 符号表（10,768 条，其中 XTBox 模块 1,624 条）、`__TEXT,__cstring`（6,952 字节界面与错误文案）、Swift 元数据，以及同一协议的官方 Web 端实现还原，并用真实固件与回归用例反复校验。

---

## 能做什么

| 能力 | 说明 |
| --- | --- |
| 蓝牙连接 | CoreBluetooth 扫描与 GATT 连接，串行写队列、请求应答配对、危险帧守卫；主动作命名为「搜索并自动连接」 |
| 七项功能开关 | 按镜像站位含义显示并读写，写前读取、写后完整回读校验，只有回读匹配才报成功 |
| OTA 刷写 | 版本查询 → 信息帧 → 数据帧 → 结果帧的完整状态机，含包拒绝重试、超时判定、断线收尾与写通道互锁 |
| 内置固件 | **12 个固件**（合计 653,224 B）随包分发，装上即可点选刷写，每个都过长度 / CRC32 / md5t 三重校验 |
| 导入本地固件 | App 内「固件 → 导入固件文件」以复制模式选取 `.bin` / `.fw` / `.img`；已有本机文件可点选或删除 |
| 诊断与日志 | 中文关键事件与原始收发分层显示，支持跟随暂停、复制与导出；「文件」App / Finder 可直接访问 App 本机目录 |

## 兼容性

| 项 | 值 |
| --- | --- |
| 系统 | iOS / iPadOS **15.0 及以上**，未设最高版本上限 |
| 设备 | iPhone 与 iPad（`UIDeviceFamily 1,2`），需支持低功耗蓝牙 |
| 构建 | Xcode 16.4 起可开；工程 `objectVersion 56` |
| 分发 | 产物为 **arm64 未签名 IPA**，安装前需自行签名 |
| Bundle | `cn.yige5d.xt`，与原版 `cn.niumark.xtbox` 不同，可与原版共存 |

## 快速开始

```bash
# Xcode 打开
open XiaoteBox.xcodeproj

# 或命令行出未签名 App
xcodebuild -project XiaoteBox.xcodeproj -scheme XiaoteBox \
  -configuration Release -sdk iphoneos \
  -destination 'generic/platform=iOS' \
  CODE_SIGNING_ALLOWED=NO DEVELOPMENT_TEAM="" \
  -derivedDataPath build
```

签名到真机：Xcode → `XiaoteBox` target → **Signing & Capabilities**，换成自己的 Bundle ID 与开发者 Team（免费 Apple ID 也可，7 天有效），然后 `⌘R`。

本地打包 IPA（需 macOS + Xcode，输出到交付批次目录）：

```bash
bash scripts/make-ipa.sh '/path/to/交付批次目录'
```

没有 Xcode 只有 XcodeGen 时：`xcodegen generate && open XiaoteBox.xcodeproj`。
完全没有 Mac：见 [没有 Mac 怎么编译](docs/没有Mac怎么编译.md)。

**云端构建**走 [GitHub Actions](docs/GitHub-Actions-从零开始.md)，两种模式共用同一份源码：

- `quick`（快速生成 IPA）：核心回归 + Release 编译 + 架构与包内固件检查，约 5 分钟。
- `full`（完整 UI 验收）：再加默认字号 / XXXL / AX3 三档模拟器 UI 与交互用例，约 35 分钟。

## 仓库结构

```text
.
├─ XiaoteBox.xcodeproj/        手写 pbxproj + 共享 Scheme
├─ XiaoteBox/
│  ├─ App/XiaoteBoxApp.swift   @main
│  ├─ Core/                    UUID·帧·CRC32·开关位·状态页·OTA 帧·BLE 队列·引擎
│  ├─ UI/                      ContentView（四板块 + 底部 Dock）· 文件选择 · 日志分享
│  └─ Resources/               Info.plist · Assets.xcassets · 12 个内置固件
├─ tools/                      回归用例、固件校验、parity 检查、IPA 补丁与 UI 测试
├─ scripts/make-ipa.sh         本地未签名打包
├─ docs/                       复刻说明、安装使用、逐版设计与修复记录
└─ .github/workflows/          quick / full 出包流程
```

## 自检

```bash
python3 tools/check_bundled_firmware.py     # 12 个内置固件的长度 / CRC32 / md5t
python3 tools/parity_check.py [path/to/any.ipa]   # 与原版的常量、文案检查点
```

CI 在构建 App 之前会编译并运行 `tools/switch_sync_regression.swift`（实际 Core / Catalog / Engine + mock BLE）和 `tools/ble_reply_regression.swift`（实际 BLE 队列）。当前共 8 组核心回归、4 项模拟器 UI 用例。软件回归不能代替实车验证。

## 验收状态

已交付 **2.0 (26)**：完整 UI 验收一次通过（[run 48927022082](https://github.com/WEI2001927/XTBox-refresh/actions/runs/48927022082)，云端 34 分 39 秒）。

- 8 组核心回归通过；iPhone 13 Pro Max / iOS 18.5 模拟器四项 UI 用例通过（默认字号、XXXL、AX3、本机文件删除）。
- 产物 `XiaoteBox-2.0-unsigned.ipa`，arm64 未签名，12 个内置固件共 653,224 字节与源码逐字节一致。
- **尚未覆盖：** 实机签名安装、真机蓝牙连接与刷写效果、iOS 27 及更高版本。

## 与原始 App 的差异

| 项 | 说明 |
| --- | --- |
| 字节级 | 不可能一致：Swift 编译器版本、优化等级、构建路径都不同 |
| 行为级 | 协议常量与官方 Web 端对照，状态同步按查询 / 回读语义修订；OTA 时序与实机效果仍待硬件验证 |
| 推断项 | `XTO.flag*` 的位值、`Theme` 具体色号、部分私有方法内部实现 |
| 缺失 | 原 bundle `Assets.car` 里的多尺寸图标；`__TEXT` 段反汇编细节 |

详见 [复刻说明](docs/复刻说明.md)。

## 边界

- 仅在**自己拥有的盒子**上使用；刷写有变砖风险，固件文件与刷写过程由使用者自行负责。
- 本工程与设备厂商无隶属关系，不含厂商授权代码；仅用于个人设备维护与协议研究。
- 所有「已通过」只对应文中写明的构建与模拟器设备，不构成真机或实车结论。

## 文档

- [文档索引](docs/README.md) —— 全部文档一览
- [安装与使用](docs/安装与使用.md) · [复刻说明](docs/复刻说明.md) · [GitHub Actions](docs/GitHub-Actions-从零开始.md)
- [版本记录](docs/版本记录.md) —— 逐版改动、失败定位与耗时对照
