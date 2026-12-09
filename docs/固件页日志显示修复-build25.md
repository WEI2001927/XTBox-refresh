# build25：修复固件页运行日志展开空白

## 问题与修复

build24 将固件抽屉浮层挂在固件卡片上，将日志浮层另挂在整页固件区域；日志面板依赖同一组锚点偏好值跨越嵌套 overlay 传递，形成容易失效的布局依赖。build24 的 quick 构建跳过了模拟器 UI XCTest，无法确认它在具体设备布局中的呈现状态。

build25 将固件抽屉和日志面板放到同一个固件页外层 `overlayPreferenceValue` 中绘制。选择行、参数行、预检视口和警示行都由该 GeometryReader 在同一坐标空间解析，两个浮层共用一次偏好读取。

R2 完整 UI 验收中，iPhone 13 Pro Max 的 XXXL 日志面板虽已展开，但日志列表视口高为 0 pt：模式提示、分段控件和操作区挤满了入口间的可用高度。R4 首次修订为 XXXL 收紧内边距与组距、折叠非关键提示、缩短操作按钮可见文字并保留完整无障碍标签；云端截图确认 XXXL 时间线已达 59.3 pt。R3 完整验收随后发现默认字号因可用高度较小仍被标准布局压到 50 pt 以下。当前修订按日志面板实际高度切换紧凑布局，默认字号和 XXXL 都为时间线保留至少 50 pt，同时操作按钮维持 44 pt 点击高度。面板锚点间距继续避让固件选择、刷写参数入口和常显警示。

R6 的 default 无障碍树显示最新「已选择内置固件：稳定版」行位于时间线视口内，但宽泛前缀的 `.firstMatch` 命中了旧的屏幕外日志，XCTest 因而报 activation point invalid。XXXL 树则显示完整说明 AX frame 已在预检滚动视口内，失败来自静态文本的 `isHittable` 检查。R7 按稳定版的具体事件前缀定位，并以元素 frame 与滚动视口几何边界验证日志/说明可见，不将只读文本当成可点击控件。

R7 Actions run `48140270137` 的核心回归、模拟器准备和 UI 编译通过；两字号 XCTest 都在启动记录断言失败。附件无障碍树和截图显示日志已生成且面板有内容，先前最新固件事件断言也已通过。失败发生在后续 `loadedFirmwareLog.isHittable`：默认视口 55 pt、大字号视口 59.3 pt，启动文本的 AX frame 分别约 53 pt 和 89.7 pt。特别是 XXXL 行高超过整个视口，静态文本的 `isHittable` 无法表达“有一部分日志可读”。R8 保留原来的真实向旧记录滚动步骤，改用日志 frame 与视口的交集检测，并在目标行进入视口时停止；这针对测试断言，不调整 App 日志实现。

R8 Actions run `48152193716` 的核心回归、模拟器准备和 UI 编译均通过，但 XCTest Runner 在开始用例前报 `The test runner failed to initialize for UI testing` / `Timed out waiting for AX loaded notification`。xcresult 只有 `System Failures` runner 初始化错误，没有任何测试用例结果；最终截图仍是模拟器主屏幕。因此该次没有验证 R8 的双字号断言，也没有进入 Release 构建。R9 在 workflow 中加了限定恢复：仅当两条 Runner 初始化错误同时出现且还没有 UI 用例启动时，才保存首份 xcresult、重启同一模拟器并复跑一次；测试断言失败、其他错误及复跑失败仍让整步失败。

R9 Actions run `48159773345` 的核心 Swift 回归、模拟器准备和 UI 测试 App 编译通过；Runner 正常启动，两项真实 UI 测试都运行到尾部后在上述启动日志可见性条件失败，默认/XXXL 用例时长分别 374 秒和 339 秒。失败 artifact `16219221277` 的 assertion 截图显示日志面板已有实际记录，xcresult 数据库及 AX 树都包含 `默认已选：` 行。此时默认视口为 y=295..350 pt、日志行从 y=382 pt 开始；XXXL 视口为 y=316.7..376 pt、日志行从 y=418.7 pt 开始。两棵 AX 树的滚动指示均显示 value `0%`，activity 记录为 8 次 `Swipe down "log.summary.list"`，即从初始偏移向错误方向拖动，未推进到下一条。两种字号均停在该同一测试断言，Release 阶段因门禁跳过。R9 的 runner AX 自动重启条件没有触发；这不是 runner 初始化故障，也不是 App 缺少启动记录。

R10 仅将启动记录的真实滚动动作从 `swipeDown` 改为 `swipeUp`，保持“日志 frame 与 viewport 相交”的可见性验证、循环上限及 App 展示代码原样。候选须重新通过默认与 XXXL 全流程后，才进入 Release IPA 构建。

## UI 回归

`tools/firmware_popup_ui_tests.swift` 检查日志面板及控件、至少 50 pt 的时间线、最新稳定版选择事件在视口内可见，再在视口初始偏移处向上滚动内容、以日志 frame 和时间线 viewport 的几何交集确认启动时「默认已选：」记录可见。简洁／详细模式、CRC 明细、复制、切换固件抽屉关闭日志均纳入回归。R5 证明打开抽屉关闭日志后复制完成标记仍保留；R6 在日志面板开合时重置复制反馈，重新展开后回到“尚未复制”。XXXL 说明验证完整无障碍 frame 落在实际预检滚动视口内。

默认字号核对长短说明文本与预检正文视口的高度差，并保留重复打开、重新打开后的说明内容检查。

## 构建状态

版本为 `2.0 (25)`，build24 保持原样。用户此前选择的完整 UI 验收已用于 R5–R9。R5 Actions run `48120811749` 的核心回归、模拟器准备和 UI 编译通过；两字号 XCTest 分别暴露预检高度测试使用错误 AX 外框、日志复制反馈未重置。R6 run `48130820147` 的核心回归、模拟器准备和 UI 编译通过；两字号 UI 用例因默认日志查询误命中旧记录、XXXL 静态文本误用 `isHittable` 而失败，Release 未执行。R7 run `48140270137` 的核心回归、模拟器准备和 UI 编译成功；两字号用例最终失败于启动日志的 `isHittable` 断言，Release 未执行。R8 run `48152193716` 在 XCTest Runner 初始化阶段因 AX 通知超时失败，未进入任何 UI 测试用例和 Release 阶段。R9 run `48159773345` 的核心回归、模拟器准备和 UI 测试 App 编译成功；两字号均因旧记录滚动方向错误而失败，Release 未执行。R10 冻结候选只把 UI XCTest 的 `swipeDown` 改为 `swipeUp` 并修订诊断说明，App 业务展示代码保持不变；待新的构建模式选择及云端完整验收后再补最终 IPA 校验回执。
