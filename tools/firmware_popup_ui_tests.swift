import XCTest

/// Runs against the shipped SwiftUI screens, without Bluetooth or injected UI state.
final class FirmwarePopupUITests: XCTestCase {
    private var app: XCUIApplication!
    private var variant = "unstarted"
    private var interruptionMonitor: NSObjectProtocol?
    private let firstFirmwareID = "mcu_1.1.49_dialcompat_unlocked"
    private let secondFirmwareID = "mcu_1.1.49_dialcompat"
    // Catalog bookends catch an explanation truncated after its opening lines.
    private let firstNotePrefix = "这是作者 2026-11-30/12-01 新版稳定固件的【解锁版】"
    private let firstNoteSuffix = "★ 与官方原样版功能一致，区别仅在于跳过激活校验。未实车验证，刷前留回滚。"
    private let secondNote = "保留官方表盘连接能力的稳定版，包含打灯变道，红绿灯自动停车"
    private let flashWarning = "刷写期间不支持中止 —— 中途断电或退出会写坏固件。请保持前台等它跑完。"

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        XCUIDevice.shared.orientation = .portrait
        interruptionMonitor = addUIInterruptionMonitor(withDescription: "Bluetooth permission") { [weak self] alert in
            self?.dismissBluetoothPermission(alert) ?? false
        }
    }

    override func tearDownWithError() throws {
        if let run = testRun, run.failureCount > 0 {
            capture("failure")
            print("FIRMWARE_UI_FAILURE_HIERARCHY \(variant)\n\(app.debugDescription)")
            let hierarchy = XCTAttachment(string: app.debugDescription)
            hierarchy.name = "\(variant)-accessibility-hierarchy"
            hierarchy.lifetime = .keepAlways
            add(hierarchy)
        }
        if let monitor = interruptionMonitor { removeUIInterruptionMonitor(monitor) }
        interruptionMonitor = nil
        app.terminate()
        app = nil
    }

    func testFixedFirmwareAreaAndAdaptiveDrawersAtDefaultTextSize() throws {
        try runFirmwareFlow(category: "UICTContentSizeCategoryL", name: "default")
    }

    func testFixedFirmwareAreaAndAdaptiveDrawersAtLargeTextSize() throws {
        try runFirmwareFlow(category: "UICTContentSizeCategoryXXXL", name: "XXXL")
    }

    private func runFirmwareFlow(category: String, name: String) throws {
        variant = name
        app.launchArguments = [
            "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN",
            "-UIPreferredContentSizeCategoryName", category
        ]
        app.launch()
        let systemAlert = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        if systemAlert.waitForExistence(timeout: 3) { _ = dismissBluetoothPermission(systemAlert) }

        // The app launches on the connection page; navigate using its real dock button.
        let firmwareTab = app.buttons["固件"]
        // A cold simulator can expose the first app snapshot late; wait for the real dock,
        // without relaunching the app or treating a timeout as a passing UI check.
        let dockWaitStarted = Date()
        try require("Firmware dock button is tappable", timeout: 60) {
            let exists = firmwareTab.exists
            let hittable = exists && firmwareTab.isHittable
            print("FIRMWARE_LAUNCH_WAIT \(self.variant) exists=\(exists) hittable=\(hittable) elapsed=\(Date().timeIntervalSince(dockWaitStarted))")
            return exists && hittable
        }
        print("FIRMWARE_LAUNCH_READY \(variant) dock_frame=\(firmwareTab.frame)")
        firmwareTab.tap()
        try require("Firmware selection trigger appears") { self.trigger("selection").exists }
        assertNoStandaloneNotes()

        try verifyFixedFirmwareArea()
        assertNoManualRecovery()

        // Verify explicit dismissal as well as selecting a bundled firmware row.
        try open("selection")
        let firstChoice = popup("selection").buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "firmware.choice.")
        ).firstMatch
        try require("First bundled firmware choice is visible") { firstChoice.exists && firstChoice.isHittable }
        XCTAssertEqual(firstChoice.identifier, "firmware.choice.\(firstFirmwareID)")
        try close("selection")
        try open("selection", suffix: "choose")
        let choice = app.buttons["firmware.choice.\(firstFirmwareID)"]
        try require("Bundled firmware can be selected") { choice.exists && choice.isHittable }
        choice.tap()
        try require("Selecting firmware dismisses the list") { !self.popup("selection").exists }
        try require("Selected firmware is reflected in the selection trigger") {
            self.trigger("selection").label.contains(self.firstFirmwareID)
        }

        try open("preflight")
        let fileName = popup("preflight").staticTexts["文件名"]
        try require("Preflight content is visible") { fileName.exists && fileName.isHittable }
        let selectedName = popup("preflight").staticTexts["\(firstFirmwareID).bin"]
        try require("Preflight shows the selected file") { selectedName.exists && selectedName.isHittable }
        capture("preflight-content")
        let longPreflightViewportHeight = popup("preflight").scrollViews.firstMatch.frame.height
        let longNotesHeight = popup("preflight").staticTexts[
            "firmware.preflight.notes"
        ].frame.height
        try verifyMergedNotes(firmwareID: firstFirmwareID, prefix: firstNotePrefix,
                              suffix: firstNoteSuffix)
        try close("preflight", fromTrigger: true)

        // Exercise presentation lifecycle across the real dock and between panels.
        try open("preflight", suffix: "before-tab-switch")
        let connectionTab = app.buttons["连接"]
        try require("Connection dock button remains usable") { connectionTab.exists && connectionTab.isHittable }
        connectionTab.tap()
        try require("Leaving firmware dismisses its panel") { !self.popup("preflight").exists }
        firmwareTab.tap()
        try open("preflight", suffix: "after-tab-switch")
        try open("selection", suffix: "replaces-preflight")
        try close("selection")
        try open("preflight", suffix: "after-selection-close")
        try verifyMergedNotes(firmwareID: firstFirmwareID, prefix: firstNotePrefix,
                              suffix: firstNoteSuffix, screenshotSuffix: "-reopened")
        try close("preflight")

        // Select a genuinely different bundled row, then reopen to catch stale notes.
        try open("selection", suffix: "change-firmware")
        let secondChoice = popup("selection").buttons["firmware.choice.\(secondFirmwareID)"]
        try reveal(secondChoice, in: popup("selection").scrollViews.firstMatch)
        secondChoice.tap()
        try require("Changing firmware dismisses the list and updates the selection") {
            !self.popup("selection").exists
                && self.trigger("selection").label.contains(self.secondFirmwareID + ".bin")
        }
        try open("preflight", suffix: "changed-firmware")
        if variant == "default" {
            let shortNotes = popup("preflight").staticTexts["firmware.preflight.notes"]
            try require("Shorter firmware notes must shrink the preflight content viewport and notes after measurement settles") {
                shortNotes.exists
                    && shortNotes.frame.height < longNotesHeight - 8
                    && self.popup("preflight").scrollViews.firstMatch.frame.height < longPreflightViewportHeight - 8
            }
        }
        try verifyMergedNotes(firmwareID: secondFirmwareID, prefix: secondNote,
                              suffix: secondNote, screenshotSuffix: "-changed-firmware")
        try close("preflight")
        try open("preflight", suffix: "retained-changed-firmware")
        try verifyMergedNotes(firmwareID: secondFirmwareID, prefix: secondNote,
                              suffix: secondNote, screenshotSuffix: "-changed-firmware-reopened")
        try close("preflight")

        try open("options")
        let retries = retryStepper()
        try require("Retry stepper is present") { retries.exists }
        let initial = try retryValue()
        XCTAssertLessThan(initial, 20, "Fresh retry setting must allow an increment")
        try tapRetryButton(increment: true)
        try require("Increment updates the retry setting") { self.retryValueIfPresent() == initial + 1 }
        capture("options-incremented")
        try close("options", fromTrigger: true)

        try open("options", suffix: "retained-increment")
        XCTAssertEqual(try retryValue(), initial + 1, "Closing and reopening must preserve the changed value")
        try tapRetryButton(increment: false)
        try require("Decrement updates the retry setting") { self.retryValueIfPresent() == initial }
        capture("options-decremented")
        try close("options")

        try open("options", suffix: "retained-decrement")
        XCTAssertEqual(try retryValue(), initial, "Reopening must preserve the decremented value")
        try close("options")

        // A final real tap proves the lower entry did not strand the earlier controls.
        try open("preflight", suffix: "after-options")
        try close("preflight")
        try require("Closing drawers restores all five real operation buttons") {
            [self.trigger("preflight"), self.trigger("options"),
             self.app.buttons["选择固件文件（.bin）"],
             self.app.buttons["我知道刷写有风险：中途断电会停在 bootloader，回退需重刷官方原版。"],
             self.app.buttons["开始刷写"]].allSatisfy {
                $0.exists && $0.frame.height > 0 && (!$0.isEnabled || $0.isHittable)
            }
        }
        assertNoManualRecovery()
        capture("completed")
        try verifyDisconnectedSwitches()
        try verifyLogPage()
    }

    /// The selected bundled file must leave all seven real offline controls unknown and disabled.
    private func verifyDisconnectedSwitches() throws {
        let switchTab = app.buttons["开关"]
        try require("Switch dock button remains reachable") { switchTab.exists && switchTab.isHittable }
        switchTab.tap()
        let allOff = app.buttons["switch-all-off"]
        try require("Switch page shows its real bulk control") { allOff.exists }
        XCTAssertFalse(allOff.isEnabled, "Offline bulk action must remain disabled")
        XCTAssertEqual(allOff.label, "全部关闭（仅保留 0x08 / 0x10）")
        let ruleDescriptions = [
            "开启时同步开启高速自动暂停。",
            "启用 AP 自动变道；与 EAP 界面层级注入互斥，开启时关闭 EAP，后打开的生效。",
            "需固件支持：启用界面层级注入与自动泊车；与 AP自动变道互斥，开启时关闭 AP，后打开的生效。0x3FD mux1 层级改 7+b47，同时启用 0x331 收→改→重发（TLSSC 免重启）。",
            "需固件支持，并同时启用 EAP；通过 0x3FD mux1 清 b19。",
            "「全部关闭」保留绿灯续行（0x08）和高速自动暂停（0x10）的当前状态，其余开关全部关闭，包括 EAP 界面层级注入和召唤解锁。"
        ]
        for description in ruleDescriptions {
            XCTAssertTrue(app.staticTexts[description].exists,
                          "Switch explanations must describe the current rules: \(description)")
        }
        for legacyLabel in ["0x293 全程 AP", "0x3FD 红绿灯启停", "0x3C2 免打扰", "↳ 绿灯续行使能",
                            "⚠ 闸门使能未开，此功能不会生效"] {
            XCTAssertFalse(app.staticTexts[legacyLabel].exists, "Retired switch copy must stay absent")
        }
        for id in ["switch-v3-entry", "switch-v3-reset", "switch-state-refresh"] {
            XCTAssertFalse(app.buttons[id].exists, "Offline layout must not expose connected-only V3 controls")
        }
        // Compare AX geometry in actual screenshot pixels. The UI keeps its explicit 52x44pt
        // frame; the captured @3x failure differed by one pixel plus floating-point noise.
        let raster = try XCTUnwrap(XCUIScreen.main.screenshot().image.cgImage)
        let window = app.windows.firstMatch.frame
        XCTAssertGreaterThan(window.width, 0)
        XCTAssertGreaterThan(window.height, 0)
        let scaleX = CGFloat(raster.width) / window.width
        let scaleY = CGFloat(raster.height) / window.height
        XCTAssertTrue(scaleX.isFinite && scaleX >= 1)
        XCTAssertTrue(scaleY.isFinite && scaleY >= 1)
        XCTAssertEqual(scaleX, scaleY, accuracy: 0.000001,
                       "Full-screen screenshot and AX window must share a scale")
        let floatingPointSlackPx: CGFloat = 0.000001
        let keys = ["AP_293","TLSSC_3FD","DND","GOG","GOG_GATE","EAP","SUMMON"]
        let labels = ["AP自动变道", "红绿灯自动启停", "辅助AP提醒", "🚦 绿灯续行",
                      "高速自动暂停", "EAP 界面层级注入", "召唤解锁"]
        for (key, label) in zip(keys, labels) {
            let control = app.buttons["feature-switch-\(key)"]
            try require("Offline \(key) remains visible in the accessibility tree") { control.exists }
            XCTAssertEqual(control.label, label, "Switch accessibility label must use its current name")
            XCTAssertFalse(control.isEnabled, "Offline or unidentified switches must remain disabled")
            XCTAssertEqual(control.value as? String, "未连接，状态未知",
                           "Offline control must retain unknown value rather than a false OFF state")
            let height = control.frame.height
            XCTAssertTrue(height.isFinite)
            print("SWITCH_HIT_AREA \(variant) key=\(key) height_pt=\(height) scale=\(scaleY) minimum_pt=44 tolerance_px=1")
            XCTAssertGreaterThanOrEqual(height * scaleY, 44 * scaleY - 1 - floatingPointSlackPx,
                                        "\(key): preserve the 44pt frame; AX measurement allowance is at most 1px")
        }
        capture("switches-disconnected")
    }

    /// Uses real firmware-selection events already produced above; no fake BLE state or injected logs.
    private func verifyLogPage() throws {
        let firmwareTab = app.buttons["固件"]
        try require("Firmware tab is available for runtime logs") { firmwareTab.exists && firmwareTab.isHittable }
        firmwareTab.tap()

        let disclosure = app.buttons["log.disclosure"]
        let panel = app.descendants(matching: .any).matching(identifier: "log.panel").firstMatch
        let mode = app.segmentedControls["log.mode"]
        let summary = app.scrollViews["log.summary.list"]
        let detail = app.scrollViews["log.detail.list"]
        let export = app.buttons["log.export"]
        let copy = app.buttons["log.copy"]
        let selection = trigger("selection")
        let options = trigger("options")
        let warning = app.staticTexts[flashWarning]
        let latestFirmwareLog = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@", "已选择内置固件：稳定版 · 稳定版·表盘兼容")
        ).firstMatch
        let loadedFirmwareLog = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@", "默认已选：")
        ).firstMatch
        // 预览块在 Button 标签内部，无障碍上并入入口本身，因此用标签文本核对内容。
        try require("Runtime logs are collapsed at the bottom of the firmware page") {
            disclosure.exists && disclosure.isHittable
                && (disclosure.value as? String)?.contains("已收起") == true
                && warning.exists && warning.isHittable
                && !panel.exists && !mode.exists && !summary.exists
                && !export.exists && !copy.exists
        }
        XCTAssertTrue(disclosure.label.contains("运行日志"))
        XCTAssertTrue(disclosure.label.contains("已选择内置固件：稳定版"),
                      "Collapsed preview accessibility label must expose the latest real firmware-selection event")
        try require("Collapsed runtime logs expose the latest event in a preview-sized card") {
            // 预览块在所有字号下常驻，入口高度按实测锁定，且不低于 96 pt。
            let minimumHeight: CGFloat = 96
            return disclosure.exists && disclosure.frame.width > 0
                && disclosure.frame.height >= minimumHeight
                && disclosure.label.contains("已选择内置固件：稳定版")
        }
        let collapsedDisclosureFrame = disclosure.frame
        let collapsedCardFrame = warning.frame
        XCTAssertFalse(app.buttons["diagnostics.drawer"].exists)
        XCTAssertFalse(app.buttons["日志"].exists)
        capture("firmware-log-collapsed-preview")

        disclosure.tap()
        try require("Expanded runtime logs keep the newest event visible in the trigger itself") {
            disclosure.frame.height > 0
                && abs(disclosure.frame.height - collapsedDisclosureFrame.height) <= 1
                && disclosure.label.contains("已选择内置固件：稳定版")
                && (disclosure.value as? String)?.contains("已展开") == true
        }
        try require("Expanding the runtime log does not push the firmware card or the warning row") {
            // 生长式展开只改面板高度，固件卡片与常显警示行不应发生位移。
            abs(warning.frame.minY - collapsedCardFrame.minY) <= 1
                && abs(disclosure.frame.minY - collapsedDisclosureFrame.minY) <= 1
                && abs(disclosure.frame.height - collapsedDisclosureFrame.height) <= 1
        }
        try require("Runtime log panel opens as a solid overlay while preserving the selection row, warning, and dock") {
            (disclosure.value as? String)?.contains("已展开") == true
                && panel.exists && mode.exists && mode.buttons["简洁"].isSelected
                && export.exists && export.isHittable && copy.exists && copy.isHittable
                && selection.isHittable && !options.exists
                && warning.isHittable && self.app.buttons["诊断"].isHittable
        }
        try require("Runtime log timeline retains a readable viewport at this text size") {
            summary.exists && summary.isHittable && summary.frame.height >= 50
        }
        try require("The latest real firmware-selection event is visible at the runtime log tail") {
            guard latestFirmwareLog.exists else { return false }
            let logFrame = latestFirmwareLog.frame
            let viewport = summary.frame
            return logFrame.width > 0 && logFrame.height > 0
                && logFrame.maxY > viewport.minY + 1
                && logFrame.minY < viewport.maxY - 1
        }
        let availableLogRegion = (warning.frame.minY - 8) - (selection.frame.maxY + 8)
        try require("Expanded runtime log panel fills at least 98% of the available solid-card region") {
            availableLogRegion > 0
                && panel.frame.height >= availableLogRegion * 0.98
                && panel.frame.minY >= selection.frame.maxY + 7
                && panel.frame.maxY <= warning.frame.minY - 7
        }
        XCTAssertLessThan(mode.frame.minY, disclosure.frame.minY)
        XCTAssertLessThan(selection.frame.maxY, panel.frame.minY,
                          "The log panel begins below the firmware selection row")
        XCTAssertLessThan(panel.frame.maxY, warning.frame.minY,
                          "The persistent firmware interruption warning remains visible")
        XCTAssertLessThanOrEqual(disclosure.frame.maxY, self.app.buttons["固件"].frame.minY + 1,
                                 "The log trigger stays above the dock")
        XCTAssertEqual(copy.label, "复制日志")
        XCTAssertFalse(app.buttons["log.follow"].exists)
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "log.panel.grip").firstMatch.exists,
                      "The panel keeps a drag grip above the timeline")
        capture("firmware-log-summary")

        let startupLogIntersectsViewport = {
            guard loadedFirmwareLog.exists else { return false }
            let logFrame = loadedFirmwareLog.frame
            let viewport = summary.frame
            return logFrame.width > 0 && logFrame.height > 0
                && logFrame.maxY > viewport.minY + 1
                && logFrame.minY < viewport.maxY - 1
        }
        func recordStartupLogSearch(direction: String, attempt: Int, phase: String) {
            let viewport = summary.frame
            let exists = loadedFirmwareLog.exists
            let targetFrame = exists ? String(describing: loadedFirmwareLog.frame) : "not-instantiated"
            let visibleRows = summary.staticTexts.allElementsBoundByIndex.compactMap { row -> String? in
                let frame = row.frame
                guard frame.width > 0 && frame.height > 0,
                      frame.maxY > viewport.minY + 1, frame.minY < viewport.maxY - 1 else { return nil }
                return "\(row.label.replacingOccurrences(of: "\n", with: " ")) @ \(frame)"
            }
            let scrollbars = summary.descendants(matching: .other).matching(
                NSPredicate(format: "label CONTAINS %@ OR label CONTAINS[c] %@", "滚动条", "scroll bar")
            ).allElementsBoundByIndex.map { "\($0.label)=\($0.value as? String ?? "unknown")" }
            print("FIRMWARE_LOG_SCROLL \(variant) direction=\(direction) attempt=\(attempt) phase=\(phase) target_exists=\(exists) target_frame=\(targetFrame) viewport=\(viewport) scrollbars=\(scrollbars) visible_rows=\(visibleRows)")
        }
        recordStartupLogSearch(direction: "initial", attempt: 0, phase: "before")
        if !startupLogIntersectsViewport() {
            // Follow-latest may already have moved to the tail. LazyVStack can omit older
            // rows from AX there, so search both directions rather than assume offset 0.
            let targetIsBelow = loadedFirmwareLog.exists
                && loadedFirmwareLog.frame.minY >= summary.frame.maxY
            let directions = targetIsBelow ? ["up", "down"] : ["down", "up"]
            for direction in directions {
                for attempt in 1...24 {
                    if startupLogIntersectsViewport() { break }
                    recordStartupLogSearch(direction: direction, attempt: attempt, phase: "before")
                    let upper = summary.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15))
                    let lower = summary.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85))
                    let start = direction == "down" ? upper : lower
                    let end = direction == "down" ? lower : upper
                    // Keep successive observations overlapping, and hold briefly to suppress
                    // flick inertia. A short press avoids invoking selectable text's long press.
                    start.press(forDuration: 0.05, thenDragTo: end,
                                withVelocity: .slow, thenHoldForDuration: 0.2)
                    recordStartupLogSearch(direction: direction, attempt: attempt, phase: "after")
                    if startupLogIntersectsViewport() { break }
                }
                if startupLogIntersectsViewport() { break }
            }
        }
        if !startupLogIntersectsViewport() {
            print("FIRMWARE_LOG_SEARCH_BUDGET_EXHAUSTED \(variant) maximum_drags_per_direction=24")
            capture("firmware-log-search-exhausted")
        }
        try require("The firmware startup event enters the visible runtime log viewport while scrolling") {
            startupLogIntersectsViewport()
        }
        capture("firmware-log-startup")

        let crcDetails = NSPredicate(format: "label CONTAINS %@", " · CRC ")
        XCTAssertEqual(summary.staticTexts.matching(crcDetails).count, 0,
                       "Concise logs must hide firmware checksum metadata")
        mode.buttons["详细"].tap()
        try require("Detailed mode displays the actual firmware checksum lines") {
            detail.exists && mode.buttons["详细"].isSelected
                && detail.staticTexts.matching(crcDetails).firstMatch.exists
                && export.isHittable && copy.isHittable
        }
        let actualCRCLines = detail.staticTexts.matching(crcDetails).allElementsBoundByIndex.map { $0.label }
        capture("firmware-log-detailed")
        copy.tap()
        try require("Copy reports completion inline and preserves detailed mode") {
            (copy.value as? String) == "已复制" && mode.buttons["详细"].isSelected
                && detail.exists && copy.isHittable && export.isHittable
        }
        XCTAssertEqual(detail.staticTexts.matching(crcDetails).allElementsBoundByIndex.map { $0.label }, actualCRCLines)
        XCTAssertFalse(app.alerts.firstMatch.exists)
        XCTAssertFalse(app.sheets.firstMatch.exists)

        // A firmware popup and the log panel never remain open together.
        try require("Firmware selector remains available above the log overlay") { selection.exists && selection.isHittable }
        selection.tap()
        try require("Opening a firmware drawer closes the log panel") {
            !panel.exists && self.popup("selection").exists
        }
        try close("selection")

        // Returning to the log entry starts with the panel closed and fresh copy feedback.
        try require("Closing the firmware drawer leaves runtime logs collapsed") {
            !panel.exists && (disclosure.value as? String)?.contains("已收起") == true
        }
        disclosure.tap()
        try require("Detailed records persist when reopening the runtime log") {
            panel.exists && mode.buttons["详细"].isSelected
                && detail.staticTexts.matching(crcDetails).firstMatch.exists
                && (copy.value as? String) == "尚未复制"
        }
        disclosure.tap()
        try require("Closing the runtime log restores the firmware screen") {
            !panel.exists && !mode.exists && !copy.exists && warning.isHittable
        }

        let diagnosticsTab = app.buttons["诊断"]
        diagnosticsTab.tap()
        let diagnostics = app.scrollViews["diagnostics.list"]
        let heading = app.staticTexts["诊断与通信"]
        let lastRow = app.staticTexts["v5 / 0x82 分页"]
        try require("Diagnostics remain a separate page without a duplicate log entry") {
            heading.exists && heading.isHittable && !disclosure.exists && !panel.exists
        }
        XCTAssertFalse(app.buttons["diagnostics.drawer"].exists)
        let labels = ["盒子回报", "固件 flags", "3FD 设位计数", "3FD 清位计数", "App 本地记录",
                      "保存指令被 App 拦截", "扩展诊断", "D1 固件调试帧", "0x370 EPAS 数据",
                      "通信通道", "144/0 隐道分页", "v5 / 0x82 分页"]
        if variant == "default" {
            try require("All diagnosis groups fit without scrolling on the 13 Pro Max at default size") {
                !diagnostics.exists && lastRow.isHittable
            }
        }
        for label in labels {
            let field = app.staticTexts[label]
            if diagnostics.exists { try reveal(field, in: diagnostics) }
            else { XCTAssertTrue(field.isHittable, "Diagnostic field should fit: \(label)") }
        }
        if diagnostics.exists {
            for _ in 0..<3 where lastRow.frame.maxY > diagnostics.frame.maxY + 1 {
                diagnostics.swipeUp(velocity: .slow)
            }
        }
        XCTAssertTrue(lastRow.isHittable)
        XCTAssertTrue(app.staticTexts.matching(identifier: "未读取").firstMatch.exists)
        XCTAssertFalse(app.staticTexts["最后命中层级 b40-42"].exists)
        XCTAssertFalse(app.staticTexts["0x370 EPAS 侦察"].exists)
        capture("diagnostics-without-log")
    }

    private func verifyMergedNotes(firmwareID: String, prefix: String, suffix: String,
                                   screenshotSuffix: String = "") throws {
        let panel = popup("preflight")
        let scrollView = panel.scrollViews.firstMatch
        let heading = scrollView.staticTexts["固件说明"]
        let version = scrollView.staticTexts["版本串"]
        // Query the Text identifier without assuming a selectable Text's element type.
        let note = scrollView.descendants(matching: .any).matching(
            identifier: "firmware.preflight.notes"
        ).firstMatch
        try require("Preflight contains the current firmware and its complete explanation") {
            guard panel.staticTexts[firmwareID + ".bin"].exists, heading.exists,
                  version.exists, note.exists else { return false }
            return [note.label, note.value as? String ?? ""].contains {
                $0.hasPrefix(prefix) && $0.hasSuffix(suffix)
            }
        }
        XCTAssertGreaterThanOrEqual(heading.frame.minY, version.frame.maxY - 1,
                                    "Firmware notes must follow all seven preflight rows")
        try reveal(heading, in: scrollView)
        // Scroll until the complete note accessibility frame is inside the actual drawer viewport.
        for _ in 0..<8 {
            let noteFrame = note.frame
            let viewport = scrollView.frame
            if noteFrame.minY >= viewport.minY - 1 && noteFrame.maxY <= viewport.maxY + 1 { break }
            scrollView.swipeUp(velocity: .slow)
        }
        try require("The final lines of the firmware explanation are readable inside preflight") {
            guard note.exists else { return false }
            let noteFrame = note.frame
            let viewport = scrollView.frame
            return noteFrame.width > 0 && noteFrame.height > 0
                && noteFrame.minY >= viewport.minY - 1
                && noteFrame.maxY <= viewport.maxY + 1
        }
        try require("Flashing warning stays visible while reading notes") {
            let warning = self.app.staticTexts[self.flashWarning]
            return warning.exists && warning.isHittable
        }
        assertNoStandaloneNotes()
        if !screenshotSuffix.contains("reopened") {
            capture("preflight-with-notes\(screenshotSuffix)")
        }
    }

    private func verifyFixedFirmwareArea() throws {
        let window = app.windows.firstMatch.frame
        let warning = app.staticTexts[flashWarning]
        let controls = [trigger("preflight"), trigger("options"),
                        app.buttons["选择固件文件（.bin）"],
                        app.buttons["我知道刷写有风险：中途断电会停在 bootloader，回退需重刷官方原版。"],
                        app.buttons["开始刷写"]]
        try require("All fixed firmware controls are visible without scrolling") {
            warning.exists && warning.isHittable && controls.allSatisfy {
                $0.exists && (!$0.isEnabled || $0.isHittable) && $0.frame.height > 0
                    && $0.frame.minY >= window.minY
                    && $0.frame.maxY <= warning.frame.minY + 1
            }
        }
        XCTAssertEqual(app.scrollViews.count, 0, "Main firmware operation region must contain no scroll view")
        let before = controls.map { $0.frame }
        let warningBefore = warning.frame
        capture("fixed-area-before-drag")
        // Drag along the card's inner edge, away from actionable controls.
        let start = app.coordinate(withNormalizedOffset: .zero).withOffset(
            CGVector(dx: window.maxX - 24, dy: before.last!.maxY - 4))
        let end = app.coordinate(withNormalizedOffset: .zero).withOffset(
            CGVector(dx: window.maxX - 24, dy: before.first!.minY + 4))
        start.press(forDuration: 0.05, thenDragTo: end)
        for (control, frame) in zip(controls, before) {
            XCTAssertEqual(control.frame.minY, frame.minY, accuracy: 1,
                           "Dragging the operation region must not move its controls")
        }
        end.press(forDuration: 0.05, thenDragTo: start)
        for (control, frame) in zip(controls, before) {
            XCTAssertEqual(control.frame.minY, frame.minY, accuracy: 1)
        }
        XCTAssertEqual(warning.frame.minY, warningBefore.minY, accuracy: 1)
        let dock = app.buttons["固件"].frame
        XCTAssertLessThanOrEqual(warning.frame.maxY, dock.minY + 1,
                                 "Complete warning must remain above the dock")
        capture("fixed-area-after-drag")
    }

    private func assertNoManualRecovery() {
        XCTAssertFalse(app.buttons["firmware.operation.recover"].exists,
                       "Automatic finish must expose no manual recovery action")
        XCTAssertFalse(app.buttons["解除写通道锁定"].exists)
        XCTAssertFalse(app.staticTexts["解除写通道锁定"].exists,
                       "The removed recovery control must leave no placeholder")
        XCTAssertFalse(app.buttons["正在恢复写通道…"].exists)
    }

    private func assertNoStandaloneNotes() {
        XCTAssertFalse(trigger("notes").exists, "Notes must have no standalone trigger")
        XCTAssertFalse(popup("notes").exists, "Notes must have no standalone popup")
        XCTAssertFalse(app.buttons["firmware.popup.close.notes"].exists)
        XCTAssertFalse(app.buttons["展开说明"].exists)
    }

    private func dismissBluetoothPermission(_ alert: XCUIElement) -> Bool {
        let message = ([alert.label] + alert.staticTexts.allElementsBoundByIndex.map { $0.label })
            .joined(separator: " ").lowercased()
        guard message.contains("bluetooth") || message.contains("蓝牙") else { return false }
        for label in ["允许", "好", "Allow", "OK"] {
            let button = alert.buttons[label]
            if button.exists && button.isHittable {
                button.tap()
                return true
            }
        }
        return false
    }

    private func trigger(_ key: String) -> XCUIElement {
        app.buttons["firmware.trigger.\(key)"]
    }

    private func popup(_ key: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "firmware.popup.\(key)").firstMatch
    }

    private func open(_ key: String, suffix: String = "open") throws {
        let entry = trigger(key)
        try reveal(entry, in: app.scrollViews.firstMatch)
        let entryBeforeOpening = entry.frame
        entry.tap()
        let panel = popup(key)
        let closeButton = app.buttons["firmware.popup.close.\(key)"]
        try require("\(key) panel and close control are visible") {
            panel.exists && closeButton.exists && closeButton.isHittable
        }
        try require("\(key) trigger remains above its panel") {
            let visibleEntry = self.trigger(key)
            return self.app.buttons.matching(identifier: "firmware.trigger.\(key)").count == 1
                && visibleEntry.exists && visibleEntry.isHittable
                && visibleEntry.frame.height > 0 && panel.frame.height >= 76
                && visibleEntry.frame.maxY <= panel.frame.minY + 2
        }
        let liveEntry = trigger(key)
        XCTAssertEqual(liveEntry.frame.minY, entryBeforeOpening.minY, accuracy: 1,
                       "The animated drawer must not move its trigger")
        let window = app.windows.firstMatch.frame
        let bounds = panel.frame
        XCTAssertGreaterThanOrEqual(bounds.minX, window.minX - 1)
        XCTAssertLessThanOrEqual(bounds.maxX, window.maxX + 1)
        XCTAssertGreaterThanOrEqual(bounds.minY, window.minY - 1)
        XCTAssertLessThanOrEqual(bounds.maxY, window.maxY + 1, "Panel must stay on screen at \(variant)")
        let warning = app.staticTexts[flashWarning]
        try require("Flashing warning remains visible below every firmware panel") {
            warning.exists && warning.isHittable
        }
        XCTAssertGreaterThanOrEqual(warning.frame.minY, bounds.maxY - 1)
        if key == "selection", warning.frame.minY - 10 - bounds.minY > 320 {
            XCTAssertGreaterThan(bounds.height, 288,
                                 "Long firmware drawer must use available height rather than the old fixed cap")
        }
        XCTAssertLessThanOrEqual(warning.frame.maxY, window.maxY + 1)
        for other in ["selection", "preflight", "options"] where other != key {
            XCTAssertFalse(popup(other).exists, "Only one firmware panel may be open")
        }
        try require("Presented drawer hides background operation controls from accessibility") {
            !self.app.buttons["选择固件文件（.bin）"].exists
                && !self.app.buttons["解除写通道锁定"].exists
                && !self.app.buttons["开始刷写"].exists
                && !self.app.buttons["我知道刷写有风险：中途断电会停在 bootloader，回退需重刷官方原版。"].exists
                && ["preflight", "options"].allSatisfy { entry in
                    let buttons = self.app.buttons.matching(identifier: "firmware.trigger.\(entry)")
                    return buttons.count == (entry == key ? 1 : 0)
                }
        }
        assertNoStandaloneNotes()
        // Keep distinct evidence states; failure teardown still captures every failure.
        if suffix == "open" || suffix == "changed-firmware" {
            capture("\(key)-\(suffix)")
        }
    }

    private func close(_ key: String, fromTrigger: Bool = false) throws {
        let closeButton = app.buttons["firmware.popup.close.\(key)"]
        let dismissal = fromTrigger ? trigger(key) : closeButton
        try require("\(key) dismissal control is tappable") { dismissal.exists && dismissal.isHittable }
        dismissal.tap()
        try require("\(key) panel disappears after closing") { !self.popup(key).exists }
        XCTAssertFalse(app.buttons["firmware.popup.close.\(key)"].exists)
        assertNoStandaloneNotes()
    }

    private func retryStepper() -> XCUIElement {
        popup("options").steppers.matching(NSPredicate(format: "label CONTAINS %@", "每包重试")).firstMatch
    }

    private func retryValueIfPresent() -> Int? {
        guard retryStepper().exists, let value = retryStepper().value as? String else { return nil }
        return Int(value.filter { $0.isNumber })
    }

    private func retryValue() throws -> Int {
        guard let value = retryValueIfPresent() else {
            XCTFail("Retry stepper must expose its numeric accessibilityValue")
            throw FirmwareUIError.failed("Missing retry value")
        }
        return value
    }

    private func tapRetryButton(increment: Bool) throws {
        // UIKit Stepper's child labels are localized. Use the two real buttons in
        // physical LTR order rather than depending on English Increment/Decrement.
        let controls = retryStepper().buttons.allElementsBoundByIndex.sorted { $0.frame.minX < $1.frame.minX }
        XCTAssertEqual(controls.count, 2, "Native retry Stepper must expose both adjustment buttons")
        guard controls.count == 2 else { throw FirmwareUIError.failed("Missing stepper buttons") }
        let button = controls[increment ? 1 : 0]
        try reveal(button, in: popup("options").scrollViews.firstMatch)
        button.tap()
    }

    private func reveal(_ element: XCUIElement, in scrollView: XCUIElement) throws {
        if element.exists && element.isHittable { return }
        try require("Scrollable firmware content is available") { scrollView.exists && scrollView.isHittable }
        for _ in 0..<8 {
            scrollView.swipeUp(velocity: .slow)
            if element.exists && element.isHittable { return }
        }
        for _ in 0..<8 {
            scrollView.swipeDown(velocity: .slow)
            if element.exists && element.isHittable { return }
        }
        XCTFail("Control remains unreachable through real scrolling: \(element)")
        throw FirmwareUIError.failed("Unreachable firmware control")
    }

    private func require(_ message: String, timeout: TimeInterval = 10,
                         condition: @escaping () -> Bool) throws {
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in condition() }, object: app
        )
        let result = XCTWaiter.wait(for: [expectation], timeout: timeout)
        guard result == .completed else {
            capture("assertion-failed")
            XCTFail("\(message) (\(variant), result: \(result))")
            throw FirmwareUIError.failed(message)
        }
    }

    private func capture(_ name: String) {
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "firmware-\(variant)-\(name)"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    private enum FirmwareUIError: Error {
        case failed(String)
    }
}
