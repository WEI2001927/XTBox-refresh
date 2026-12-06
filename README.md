# XTBox · iOS 复刻工程

从 `XTBox-1.0-unsigned.ipa` 的二进制里反推出来的、**可自行编译**的 SwiftUI 工程。
没有原始源码，全部依据：Mach-O 符号表（10768 条，其中 XTBox 模块 1624 条）、
`__TEXT,__cstring`（6952 字节界面/错误文案）、Swift 元数据、以及同一协议的官方 Web 端实现。

- 目标：在自己 Mac 上 `xcodebuild` 出功能等价的 App，自己签名装到 iPhone。
- 已核对：`tools/parity_check.py` 对原 App 二进制逐条比对 **54 / 54 全部命中**。
- **内置 12 个固件**（653,224 B，`XTBox/Resources/Firmware/`）：装上一打开就能在「固件」页
  直接点选刷写，不用再往手机里传 `.bin`。每个固件都过了长度 / CRC32 / md5t 三重校验，
  App 启动时会再核一遍：`python3 tools/check_bundled_firmware.py`。

---

## 当前 UI 修订（固件页底部提醒修订尚未构建）

以 iPhone 13 Pro Max 竖屏 428 × 926 pt 为主要适配目标。连接卡按内容收紧，连接页剩余空间均分到三段实车测试须知的上下留白；内容超出可用高度时两卡整组滚动，须知无独立滚动窗口。
固件预检详情与刷写参数各自默认折叠，结论及当前参数保持可见；固件卡按内容收紧，选择列表最高 288 pt。系统安全区、Dynamic Type、44 pt 触控区域及忙碌互锁保留。

当前未签名 IPA 已通过 GitHub Actions 的 Xcode 16.4 / iPhoneOS 18.5 Release 构建，提交 `8af6a07ac0b7d6333d7f8785b5e7cb66215d58fe`，[Actions 构建](https://github.com/WEI2001927/xtbox-rebuild/actions/runs/47609452753)。包内固件及须知原文已核验，设备布局仍待验证。
后续本地源码把「刷写期间不支持中止」提醒独立放在卡片底部，中间内容按自然高度测量，切换固件时重建滚动区。底部提醒修订尚未云端构建，现有 IPA 保持上述构建版本。
详细变更、HIG 依据、已知协议问题及验收清单见 [UI 适配评审](docs/UI适配评审.md)。

## 一分钟构建

```bash
cd XTBox-replica
open XTBox.xcodeproj
```

Xcode → 选中 `XTBox` target → **Signing & Capabilities**：
把 `PRODUCT_BUNDLE_IDENTIFIER`（默认 `cn.yige5d.xt`，与原版 `cn.niumark.xtbox` 不同，可共存）改成你自己的，
选上你的开发者 Team（免费 Apple ID 也行，7 天有效）。然后 `⌘R` 到真机。

命令行：

```bash
xcodebuild -project XTBox.xcodeproj -scheme XTBox \
  -configuration Release -sdk iphoneos \
  -destination 'generic/platform=iOS' \
  DEVELOPMENT_TEAM=YOURTEAMID \
  -derivedDataPath build
```

产物：`build/Build/Products/Release-iphoneos/XTBox.app`
打包成 ipa：

```bash
mkdir -p Payload && cp -R build/Build/Products/Release-iphoneos/XTBox.app Payload/
zip -qr XTBox-1.0-rebuilt.ipa Payload
```

没有 Xcode 但装了 XcodeGen 时：

```bash
xcodegen generate && open XTBox.xcodeproj
```

---

## 目录

```
XTBox-replica/
├─ XTBox.xcodeproj/          手写 pbxproj（objectVersion 56，Xcode 14+ 可开）
├─ project.yml               XcodeGen 备用生成器
├─ XTBox/
│  ├─ App/XTBoxApp.swift      @main
│  ├─ Core/XTBoxCore.swift    UUID / 帧 / CRC32 / 开关位 / 状态页 / OTA 帧 / 分帧
│  ├─ Core/XTBoxBLE.swift     CoreBluetooth：扫描·GATT·串行写队列·请求应答·危险帧守卫
│  ├─ Core/XTBoxEngine.swift  能力判定 / 开关读写 / OTA 状态机 / 固件清单
│  ├─ UI/ContentView.swift    主题·Card·SwitchPill·StatusPill·四个板块·底部 Dock
│  ├─ UI/DocumentPicker.swift 选 .bin（自定义 UTI cn.yige5d.xt.firmware）
│  ├─ UI/ShareSheet.swift     导出诊断日志
│  └─ Resources/              Info.plist（照原版重建）· Assets.xcassets · 原版图标
├─ tools/parity_check.py     与原始 IPA 的常量一致性自检
└─ docs/
   ├─ 复刻说明.md             逆向过程、证据、哪些是实测哪些是推断
   └─ symbols-raw.txt         XTBox 模块 1624 条 Swift 符号原始清单
```

---

## 自检

```bash
python3 tools/parity_check.py                 # 默认读 ../XTBox-1.0-unsigned.ipa
python3 tools/parity_check.py path/to/any.ipa
```

输出每个常量在原二进制里是否找得到；`MISSING 0` 表示复刻用到的字符串全部有出处。

---

## 已知与原始 App 的差异

| 项 | 说明 |
| --- | --- |
| 字节级 | 不可能一致：Swift 编译器版本、优化等级、构建路径都不同 |
| 行为级 | 协议层、OTA 时序、开关位、危险帧守卫、文案全部对齐 |
| 推断项 | `XTO.flag*` 的位值、`Theme` 的具体色号、部分私有方法内部实现 |
| 缺失 | `Assets.car` 里的多尺寸图标（这里只放了原 bundle 的两张）；`__TEXT` 段反汇编细节 |

详见 `docs/复刻说明.md`。
