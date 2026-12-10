# 没有 Mac，怎么把这份源码变成能装到 iPhone 的 App

三条路，按"最省事"排序。**第一条不用付钱、不用 Mac、只要一个浏览器。**

---

## 路线 1：GitHub Actions 云端 Mac 编译（推荐）

GitHub 的 `macos-15` runner 就是一台真 Mac mini，公开仓库完全免费，私有仓库每月 2000 分钟免费额度。
这个工程编一次大约 2–4 分钟，一个月够你编几百次。

### 步骤

1. 注册 GitHub 账号，建一个**私有**仓库（Private 也行，额度够用）。
2. 把 `XTBox-replica/` 里的全部内容推上去（`.github/workflows/` 必须一起推）：

```bash
cd XTBox-replica
git init && git add -A && git commit -m "XTBox iOS rebuild"
git branch -M main
git remote add origin https://github.com/<你的用户名>/xtbox-rebuild.git
git push -u origin main
```

3. 推上去后自动开始跑。看 **Actions** 标签页 → `Build unsigned IPA` → 日志。
   第一次大概率会红——那是我这边没 Mac 验证不了的编译错误，把报错贴回来我改。
4. 绿了以后，页面底部 **Artifacts** 下载 `XTBox-unsigned-ipa`，解压得到
   `小特盒子2.0.ipa`（未签名）。
5. 手动触发：Actions → 左侧 `Build unsigned IPA` → `Run workflow`。

打 tag 会自动发 Release（`.ipa` 直接挂在 Release 页，方便手机下载）：

```bash
git tag v1.0 && git push origin v1.0
```

### 这个 ipa 怎么装进手机

未签名 ipa 不能直接装。手机上装需要一个签名器，**Windows 电脑就行，不需要 Mac**：

| 工具 | 平台 | 说明 |
| --- | --- | --- |
| **Sideloadly** | Windows / macOS | 最省事。插上 iPhone，拖入 ipa，填 Apple ID，点 Start。免费账号签 7 天，过期重签 |
| **AltStore / AltServer** | Windows / macOS | 需在手机和电脑同 Wi-Fi，自动 7 天续签，适合长期用 |
| **TrollStore** | 仅 iOS 14.0–17.0 特定版本 | **不需要任何签名**，装上就用，永久有效。直接把未签名 ipa 拷进手机用 TrollStore 打开安装 |
| **ESign / Scarlet / Feather** | 手机上自签 | 需要企业证书或自备 p12，稳定性看证书 |

判断用哪个：设置 → 通用 → 关于本机 → 看「iOS 版本」。
在 TrollStore 支持范围内就优先 TrollStore（最干净，不掉签）；否则 Sideloadly。

> 注意：免费 Apple ID 签出来的 App，**Bundle ID 会被 Sideloadly 自动改成唯一值**，
> 这没关系。工程默认 Bundle ID 已是 `cn.yige5d.xt`，和原版 `cn.niumark.xtbox` 不同，
> 本来就装得到一起；Sideloadly 再改成别的唯一值也不会影响使用。

---

## 路线 2：Codemagic（不想用 GitHub Actions 时）

`codemagic.yaml` 已经放在工程根目录。到 [codemagic.io](https://codemagic.io) 用 GitHub 账号登录，
连上仓库，它会自动识别 `codemagic.yaml`，点 Start new build。免费额度 500 分钟/月，
产物在构建页的 Artifacts 里下载。

---

## 路线 3：租一台云 Mac（要改代码、要反复调试时）

按小时计费，适合你想自己盯着 Xcode 报错改：

| 服务 | 大致价格 | 说明 |
| --- | --- | --- |
| Scaleway Apple silicon | €0.10/小时起 | 欧洲机房，M1，性价比最高 |
| MacStadium | $79/月起 | 老牌，按月起 |
| MacInCloud | $1/小时左右 | 有按小时套餐，网页远程桌面 |
| AWS EC2 mac2/mac1 | $0.65/小时起 | 有 24 小时最短计费，不建议短期用 |

连上去就是完整 macOS + Xcode，`git clone` 你的仓库，`open XTBox.xcodeproj`，⌘R 或跑
`scripts/make-ipa.sh`。用完关机。

---

## 路线 4：完全在 Linux 上编（可行但折腾，不推荐）

开源 Swift 工具链有 Linux 版，社区也有 `theos` + iOS SDK 的 Linux 构建方案。
但这条路要求：

- 自己搞到 iPhoneOS SDK（约 3 GB，来自 Xcode，分发受 Apple 许可限制）
- 装 `ldid` 做伪签名
- SwiftUI + CoreBluetooth 的链接在 Linux 上坑很多

实际耗时远大于路线 1，**只在你有特殊理由时才考虑**。本机（这台 Linux NAS）也没有
Swift 工具链和 SDK，所以我没法在这里替你编译验证。

---

## 附：只想用现成的，不想编译

你手上那个 `XTBox-1.0-unsigned.ipa` 本来就是可用的二进制。**不需要编译**，直接：

1. iOS 在 TrollStore 支持范围 → 装 TrollStore，把这个 ipa 传进手机，用它打开安装。
2. 否则 → Windows 装 Sideloadly，拖入这个 ipa，用你的 Apple ID 签，装。

也就是说：**编译是"自己造一份"，安装是"用现成那份"，两件事可以分开。**

---

## 第一次构建失败怎么办

把 Actions 日志里 `error:` 开头的行整段贴回来。多半是这几类：

- `cannot find 'Xxx' in scope` —— 我漏了某个类型/方法
- `value of optional type ... must be unwrapped` —— 可选值处理
- `Sendable` / `actor-isolated` 警告升级成错误 —— Swift 6 语言模式，改 `SWIFT_VERSION` 或加 `@preconcurrency`
- `Signing for "XTBox" requires a development team` —— 说明 `CODE_SIGNING_ALLOWED=NO` 没生效，检查 workflow 参数

我这边没法编译，只能靠日志一轮轮收。
