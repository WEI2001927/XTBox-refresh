# 路线 1 实操：GitHub Actions 编出 ipa

全程只需要浏览器 + 一个 GitHub 账号。不需要 Mac、不需要装 Xcode、不需要命令行。

---

## 第 0 步：先决定仓库是公开还是私有

这一步**直接影响会不会被扣钱**，先想清楚：

| 仓库类型 | macOS runner 计费 | 结论 |
| --- | --- | --- |
| **Public（公开）** | 完全免费，不限分钟 | ← 选这个 |
| Private（私有） | 免费额度 2000 分钟/月，但 **macOS 按 10 倍扣** → 实际约 200 分钟/月 | 够编 50 次左右，也行 |

工程里没有密钥、没有证书、没有 Apple ID，公开没有风险。**建议公开**，省心。

编一次大约 2–4 分钟（首次要拉 Xcode 缓存，可能 5–6 分钟）。

---

## 第 1 步：建仓库

1. 打开 https://github.com ，注册/登录。
2. 右上角 `+` → **New repository**。
3. 填写：
   - **Repository name**：`xtbox-rebuild`（随便，记住就行）
   - **Description**：留空
   - **Public / Private**：按第 0 步选
   - **不要**勾 Add a README / .gitignore / license（勾了会多一次冲突，麻烦）
4. 点 **Create repository**。
5. 出来的页面会显示 "Quick setup"，先别关。

---

## 第 2 步：把工程传上去

### 方式 A：网页拖拽（不装 git，推荐）

1. 先把 `XTBox-replica` 整个文件夹下载到本地并**解压**。
2. 进入这个文件夹，确认里面**直接**能看到：
   ```
   .github/
   XTBox/
   XTBox.xcodeproj/
   docs/
   README.md
   ```
   ⚠️ 不要变成 `XTBox-replica/XTBox-replica/...` 这种多套一层，`.github` 必须在**仓库根目录**。
3. 在 GitHub 仓库页面点 **uploading an existing file**（或 `Add file` → `Upload files`）。
4. 把**文件夹里的所有东西**（含 `.github`）一起拖进虚线框。
   - Windows 资源管理器默认能看见 `.github`；如果看不见，查看 → 显示 → 勾"隐藏的项目"。
   - macOS Finder 按 `⌘ + Shift + .` 显示隐藏文件。
5. 等文件列表刷完（应该 20 个左右），底部 Commit changes 填 `init`，点 **Commit changes**。
6. **关键检查**：回到仓库首页，应该能在文件列表里看到 `.github` 这个文件夹。
   看不到就是没传上去，重传，否则后面 Actions 不会跑。

### 方式 B：命令行 git（你有 git 的话）

```bash
cd XTBox-replica
git init
git add -A
git commit -m "XTBox iOS rebuild"
git branch -M main
git remote add origin https://github.com/你的用户名/xtbox-rebuild.git
git push -u origin main
```

第一次 push 要认证：GitHub 密码不够用，得用 **Personal Access Token**
（Settings → Developer settings → Personal access tokens → Tokens (classic) → Generate new token，
勾 `repo` 权限），把它当密码粘进去。

---

## 第 3 步：看它自己跑

推上去后 GitHub 会自动触发（workflow 里写了 `on: push`）。

1. 仓库顶部点 **Actions** 标签。
2. 左边列表里点 **Build unsigned IPA**。
3. 右边会出现一条橙色/黄色的运行记录（`init` 或你的 commit message）。
   点进去 → 点 **build** → 展开每一步看日志。

正常流程会依次走完：

```
✓ Set up job
✓ Show toolchain            ← 打印 Xcode 版本、SDK 版本
✓ List project (diagnostics) ← 打印 scheme 列表，确认 XTBox 被识别
✓ Build (no signing)        ← xcodebuild 本体，最久，2-4 分钟
✓ Package IPA               ← 打包成 ipa
✓ Verify binary             ← file / lipo 确认是 arm64 Mach-O
✓ Upload artifact
```

全绿（✅）就成功了。

### 手动重跑

改了代码想再编：

- Actions → 左侧 **Build unsigned IPA** → 右上 **Run workflow** → 选 `main` → **Run workflow**。
- 或者再 push 一次也行。

---

## 第 4 步：下载 ipa

1. 打开**这一次**运行记录（不是 Actions 首页，要点进具体那一条）。
2. 页面**最底部**有个 **Artifacts** 区块。
3. 点 `XTBox-unsigned-ipa` 下载，得到一个 `.zip`。
4. 解压 → `XTBox-1.0-unsigned-rebuilt.ipa`。

这个 ipa 是**未签名**的，体积 300–700 KB，`file` 检查会是
`Mach-O 64-bit arm64 executable`。

---

## 第 5 步（可选）：打 tag 自动发 Release

想把 ipa 挂出来方便手机直接下：

```bash
git tag v1.0
git push origin v1.0
```

然后仓库右侧 **Releases** 会出现 `v1.0`，里面直接挂着 `.ipa` 下载链接。
手机 Safari 打开这个链接就能下（下载完在"文件"App 里，再用 TrollStore/Sideloadly 装）。

---

## 第 6 步：装到 iPhone

见 [没有Mac怎么编译.md](没有Mac怎么编译.md) 的对照表。速查：

- **iOS 14.0–17.0 且在 TrollStore 支持列表里** → 装 TrollStore，把 ipa 传进手机，TrollStore 打开它 → Install。不用签名，永久有效。
- **其它情况** → Windows 装 [Sideloadly](https://sideloadly.io)，iPhone 插 USB，拖入 ipa，Apple ID 登录，Start。签 7 天。
- 装完第一次打开会提示"未受信任的开发者"，去 设置 → 通用 → VPN与设备管理 → 信任你的 Apple ID。

---

## 报错了怎么办

把 **Build (no signing)** 那一步日志里所有 `error:` 行整段贴回来。对照表：

| 日志关键字 | 原因 | 处理 |
| --- | --- | --- |
| `does not contain a scheme named "XTBox"` | scheme 没传上去 | 确认 `XTBox.xcodeproj/xcshareddata/xcschemes/XTBox.xcscheme` 在仓库里 |
| `Signing for "XTBox" requires a development team` | 免签名参数没生效 | 检查 workflow 里 `CODE_SIGNING_ALLOWED=NO` 那几行有没有被改 |
| `cannot find 'XXX' in scope` | 我漏了类型/方法 | 贴日志，我补 |
| `value of optional type ... must be unwrapped` | 可选值 | 贴日志，我补 |
| `No such module 'XXX'` | import 写错 | 贴日志 |
| `error: Build input file cannot be found` | 某个 .swift 没上传 | 确认 `XTBox/Core/` 下三个、`UI/` 下三个都在 |
| `xcrun: error: unable to find utility "xcodebuild"` | runner 镜像不对 | 确认 workflow 里是 `runs-on: macos-15` |
| `The operation was canceled` 且 6 分钟整 | 超时 | 重跑；持续这样把 `timeout-minutes` 调大 |

日志很长，只贴含 `error:` 和 `note:` 的行就够，通常 5–20 行。

---

## 这一套跑通之后

以后改代码就是：改本地文件 → 网页上传覆盖（或 `git push`）→ Actions 自动重编 → 下 Artifacts。
不要每次都打 tag，tag 只在你想要一个固定版本时打。

想让它自动带上手机安装链接，可以在 Release 里把 ipa 的直链贴出来，
iOS 上用 TrollStore 或已配置的 Sideloadly 直接装。
