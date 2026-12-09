import XCTest

/// build26 UI contract checks for the shipped SwiftUI screens.
///
/// The suite uses the real application state only: no BLE fixture, injected log entries, or
/// accessibility-only state is installed by the test.  The app may therefore remain offline;
/// selecting an existing bundled image is the real event used by the log assertions.
final class FirmwarePopupUITests: XCTestCase {
    private enum Variant: String {
        case `default` = "default"
        case xxxl = "XXXL"
        case ax3 = "AX3"
    }

    private var app: XCUIApplication!
    private var variant = Variant.default
    private var interruptionMonitor: NSObjectProtocol?

    override func setUpWithError() throws {
        continueAfterFailure = false
        executionTimeAllowance = 600
        app = XCUIApplication()
        XCUIDevice.shared.orientation = .portrait
        interruptionMonitor = addUIInterruptionMonitor(withDescription: "Bluetooth permission") { [weak self] alert in
            self?.dismissBluetoothPermission(alert) ?? false
        }
    }

    override func tearDownWithError() throws {
        if let run = testRun, run.failureCount > 0 {
            capture("failure")
            let attachment = XCTAttachment(string: app.debugDescription)
            attachment.name = "\(variant.rawValue)-accessibility-hierarchy"
            attachment.lifetime = .keepAlways
            add(attachment)
            print("FIRMWARE_UI_FAILURE_HIERARCHY \(variant.rawValue)\n\(app.debugDescription)")
        }
        if let interruptionMonitor { removeUIInterruptionMonitor(interruptionMonitor) }
        interruptionMonitor = nil
        app.terminate()
        app = nil
    }

    func testDefaultBuild26FirmwareAndLogs() throws {
        try run(variant: .default,
                contentSize: "UICTContentSizeCategoryL",
                appearance: "Light",
                requestReduceMotion: false)
    }

    func testXXXLBuild26FirmwareAndLogs() throws {
        try run(variant: .xxxl,
                contentSize: "UICTContentSizeCategoryXXXL",
                appearance: "Light",
                requestReduceMotion: false)
    }

    func testAX3Build26FirmwareAndLogs() throws {
        // The accessibility and reduced-motion launch keys are a request to the system.  We
        // record the request, but deliberately do not claim that the simulator applied it.
        try run(variant: .ax3,
                contentSize: "UICTContentSizeCategoryAccessibilityXL",
                appearance: "Dark",
                requestReduceMotion: true)
    }

    private func run(variant: Variant, contentSize: String, appearance: String,
                     requestReduceMotion: Bool) throws {
        self.variant = variant
        app.launchArguments = [
            "-AppleLanguages", "(zh-Hans)",
            "-AppleLocale", "zh_CN",
            "-UIPreferredContentSizeCategoryName", contentSize,
            "-UIUserInterfaceStyle", appearance
        ]
        if requestReduceMotion {
            app.launchArguments += ["-UIAccessibilityReduceMotionEnabled", "YES"]
            print("REDUCE_MOTION_LAUNCH_KEY_REQUESTED variant=\(variant.rawValue) key=-UIAccessibilityReduceMotionEnabled")
        }
        print("FIRMWARE_UI_VARIANT \(variant.rawValue) contentSize=\(contentSize) appearance=\(appearance)")
        app.launch()

        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let permission = springboard.alerts.firstMatch
        if permission.waitForExistence(timeout: 3) { _ = dismissBluetoothPermission(permission) }

        try verifyNativeTabBarAndCaptureAllPages()
        let firmwareTab = app.tabBars.buttons["固件"]
        try require("固件 tab remains tappable") { firmwareTab.exists && firmwareTab.isHittable }
        firmwareTab.tap()
        try waitForFirmwareContent()

        try verifyFirmwareGeometry()
        try exerciseFirmwareSelectionAndNotes()
        try exercisePersistentFlashOptions()
        try verifyRuntimeLogFlow()

        // A closed log must never strand the real firmware controls or its sheets.
        try openFirmwarePopup("preflight")
        try closeFirmwarePopup("preflight")
        capture("firmware-final")
    }

    // MARK: Navigation and screenshots

    private func verifyNativeTabBarAndCaptureAllPages() throws {
        let titles = ["连接", "固件", "开关", "诊断"]
        for title in titles {
            let tab = app.tabBars.buttons[title]
            try require("Native TabView exposes tappable tab \(title)", timeout: 30) {
                tab.exists && tab.isHittable
            }
            tab.tap()
            capture("tab-\(title)")
        }
    }

    private func waitForFirmwareContent() throws {
        let content = firmwareContent()
        try require("Firmware content appears") { content.exists && content.frame.height > 0 }
    }

    private func verifyFirmwareGeometry() throws {
        let content = firmwareContent()
        let selection = app.buttons["firmware.trigger.selection"]
        let warning = app.descendants(matching: .any).matching(identifier: "firmware.warning").firstMatch
        let window = app.windows.firstMatch.frame
        try require("Firmware summary and warning are instantiated") {
            selection.exists && warning.exists && content.exists && window.width > 0 && window.height > 0
        }
        XCTAssertGreaterThanOrEqual(selection.frame.height, 44,
                                    "The summary trigger keeps a comfortable hit region")
        XCTAssertGreaterThan(warning.frame.height, 0)

        // The standard layout has a fixed summary above the operations ScrollView.  We only
        // compare its measured frame when the actual window meets that layout's regular-size
        // gate; compact and AX layouts intentionally place the summary inside firmware.content.
        let regularWindow = window.width >= 350 && window.height >= 650 && variant == .default
        if regularWindow && selection.isHittable && content.isHittable {
            let before = selection.frame
            content.swipeUp(velocity: .slow)
            content.swipeDown(velocity: .slow)
            let after = selection.frame
            XCTAssertEqual(after.minY, before.minY, accuracy: 2,
                           "Regular firmware summary stays fixed while operations scroll")
            XCTAssertEqual(after.height, before.height, accuracy: 2)
        } else {
            // Never assert zero ScrollViews: compact and accessibility layouts use this real
            // container for the complete page, including the warning and log preview.
            try reveal(selection, in: content)
            XCTAssertTrue(selection.exists && selection.frame.height > 0)
        }
        capture("firmware-geometry")
    }

    // MARK: Firmware sheets

    private func exerciseFirmwareSelectionAndNotes() throws {
        try openFirmwarePopup("selection")
        let selectionPopup = popup("selection")
        let choicePredicate = NSPredicate(format: "identifier BEGINSWITH %@", "firmware.choice.")
        let choices = selectionPopup.buttons.matching(choicePredicate)
        try require("Bundled firmware choices are present in the real selection sheet") {
            choices.count > 0
        }
        let firstChoice = choices.firstMatch
        try reveal(firstChoice, in: selectionPopup.scrollViews.firstMatch)
        let choiceID = firstChoice.identifier
        XCTAssertFalse(choiceID.isEmpty)
        let firmwareID = choiceID.replacingOccurrences(of: "firmware.choice.", with: "")
        firstChoice.tap()
        try require("Selecting a bundled firmware dismisses its system sheet") {
            !popup("selection").exists
        }
        let trigger = app.buttons["firmware.trigger.selection"]
        try require("Selection trigger reflects the selected firmware id") {
            trigger.exists && (trigger.label.contains(firmwareID) || trigger.label.contains("\(firmwareID).bin"))
        }
        // This is the real selection event emitted by ContentView/XTBoxBLE; no test log is
        // injected.  It becomes the latest preview event used below.
        try require("The real selection event reaches the log preview") {
            app.buttons["log.disclosure"].label.contains("已选择")
                || app.buttons["log.disclosure"].label.contains("选择")
        }
        capture("firmware-selection-real-event")

        try openFirmwarePopup("preflight")
        let preflight = popup("preflight")
        let notes = preflight.descendants(matching: .any)
            .matching(identifier: "firmware.preflight.notes").firstMatch
        let notesScroll = preflight.scrollViews.firstMatch
        try require("Preflight exposes the complete static firmware explanation") {
            notes.exists && notes.label.trimmingCharacters(in: .whitespacesAndNewlines).count > 24
        }

        let completeLabel = notes.label
        let lines = completeLabel.split(separator: "\n", omittingEmptySubsequences: true)
        let firstLine = String(lines.first ?? Substring(completeLabel.prefix(16)))
        let lastLine = String(lines.last ?? Substring(completeLabel.suffix(16)))
        XCTAssertTrue(completeLabel.hasPrefix(firstLine))
        XCTAssertTrue(completeLabel.hasSuffix(lastLine))
        print("FIRMWARE_NOTES_LABEL variant=\(variant.rawValue) first=\(firstLine) last=\(lastLine) chars=\(completeLabel.count)")

        // A single accessibility Text may be taller than the sheet.  Read its complete label,
        // then inspect the head and tail by scrolling the real container; never require its
        // entire frame to fit in one viewport.
        let initialFrame = notes.frame
        let topFrame = try scrollNotesToHead(notes, in: notesScroll)
        let tailFrame = try scrollNotesToTail(notes, in: notesScroll)
        let viewport = notesScroll.frame
        XCTAssertGreaterThan(initialFrame.width, 0)
        XCTAssertTrue(topFrame.maxY > viewport.minY && topFrame.minY < viewport.maxY,
                      "The beginning of the full notes Text is reachable")
        XCTAssertGreaterThan(tailFrame.width, 0)
        XCTAssertTrue(tailFrame.maxY > viewport.minY && tailFrame.minY < viewport.maxY,
                      "The final part of the full notes Text is reachable in the real sheet ScrollView")
        XCTAssertNotEqual(topFrame.minY, tailFrame.minY,
                          "Head and tail geometry must differ after actual scrolling")
        XCTAssertEqual(notes.label, completeLabel,
                       "Scrolling must not replace the complete static Text accessibility label")
        print("FIRMWARE_NOTES_GEOMETRY variant=\(variant.rawValue) initial=\(initialFrame) top=\(topFrame) tail=\(tailFrame) viewport=\(viewport)")
        capture("preflight-complete-notes")
        try closeFirmwarePopup("preflight")
    }

    private func exercisePersistentFlashOptions() throws {
        try openFirmwarePopup("options")
        let options = popup("options")
        let retries = options.descendants(matching: .any)
            .matching(identifier: "firmware.retries").firstMatch
        let gap = options.descendants(matching: .any)
            .matching(identifier: "firmware.gap").firstMatch
        try require("Options expose both labelled native Steppers") {
            retries.exists && gap.exists
                && retries.label.contains("每包重试")
                && gap.label.contains("包间延时")
        }
        let initialRetries = try numericValue(of: retries)
        let initialGap = try numericValue(of: gap)
        XCTAssertGreaterThanOrEqual(initialRetries, 1)
        XCTAssertGreaterThanOrEqual(initialGap, 0)

        try tapStepper(retries, increment: true, in: options)
        try tapStepper(gap, increment: true, in: options)
        try require("Stepper values update through their real controls") {
            self.numericValueIfPresent(of: retries) == initialRetries + 1
                && self.numericValueIfPresent(of: gap) == initialGap + 1
        }
        let changedRetries = try numericValue(of: retries)
        let changedGap = try numericValue(of: gap)
        capture("options-changed")
        try closeFirmwarePopup("options")

        try openFirmwarePopup("options")
        let reopened = popup("options")
        let reopenedRetries = reopened.descendants(matching: .any)
            .matching(identifier: "firmware.retries").firstMatch
        let reopenedGap = reopened.descendants(matching: .any)
            .matching(identifier: "firmware.gap").firstMatch
        XCTAssertEqual(try numericValue(of: reopenedRetries), changedRetries,
                       "Retry parameter persists after closing the system sheet")
        XCTAssertEqual(try numericValue(of: reopenedGap), changedGap,
                       "Packet-delay parameter persists after closing the system sheet")
        try tapStepper(reopenedRetries, increment: false, in: reopened)
        try tapStepper(reopenedGap, increment: false, in: reopened)
        try require("Stepper decrements remain available") {
            self.numericValueIfPresent(of: reopenedRetries) == initialRetries
                && self.numericValueIfPresent(of: reopenedGap) == initialGap
        }
        capture("options-restored")
        try closeFirmwarePopup("options")
    }

    // MARK: Runtime log contract

    private func verifyRuntimeLogFlow() throws {
        let disclosure = app.buttons["log.disclosure"]
        let content = firmwareContent()
        try reveal(disclosure, in: content)
        try require("Runtime log preview is present and collapsed by default") {
            disclosure.exists && disclosure.isHittable
                && disclosure.label.contains("运行日志")
                && (disclosure.value as? String)?.contains("已收起") == true
        }
        let previewBefore = disclosure.frame
        capture("log-preview-collapsed")
        disclosure.tap()

        let panel = logPanel()
        try require("Opening the preview presents either the inline panel or its system sheet", timeout: 20) {
            panel.exists
        }
        try require("Expanded preview reports its open state and keeps the latest event") {
            (disclosure.value as? String)?.contains("已展开") == true
                && disclosure.label.contains("选择")
        }
        XCTAssertGreaterThan(previewBefore.width, 0)

        let mode = app.descendants(matching: .any).matching(identifier: "log.mode").firstMatch
        let summary = app.descendants(matching: .any).matching(identifier: "log.summary.list").firstMatch
        try require("Summary mode and its readable timeline are exposed") {
            mode.exists && summary.exists && summary.frame.height >= 60
        }
        let concise = mode.buttons["简洁"]
        let detailed = mode.buttons["详细"]
        try require("Log mode segmented control has concise and detailed choices") {
            concise.exists && detailed.exists
        }
        XCTAssertTrue(concise.isSelected || mode.label.contains("简洁"))

        let follow = app.buttons["log.follow"]
        try require("Log follow control starts in follow-latest mode") {
            follow.exists && follow.isHittable
                && follow.label.contains("暂停跟随")
                && (follow.value as? String)?.contains("跟随最新") == true
        }
        follow.tap()
        let latest = app.buttons["log.latest"]
        if latest.exists {
            try require("Explicit pause exposes a latest-recovery action") {
                follow.label.contains("继续跟随")
                    && (follow.value as? String)?.contains("已暂停") == true
                    && latest.isHittable
            }
            latest.tap()
            try require("Latest recovery resumes following and removes the recovery action") {
                (follow.value as? String)?.contains("跟随最新") == true
                    && !app.buttons["log.latest"].exists
            }
        } else {
            // AX3 must keep 最新 visible; AX4/AX5 may omit it while actions move to log.actions.
            if variant == .ax3 {
                XCTFail("AX3 must expose log.latest while following is paused")
                throw UIContractError.failed("Missing AX3 log.latest")
            }
            try require("Paused log state remains explicit when latest recovery is omitted") {
                follow.label.contains("继续跟随")
                    && (follow.value as? String)?.contains("已暂停") == true
            }
        }

        detailed.tap()
        let detail = app.descendants(matching: .any).matching(identifier: "log.detail.list").firstMatch
        try require("Detailed mode swaps in the diagnostic timeline") {
            detail.exists && detail.frame.height >= 60
        }
        capture("log-detailed")
        concise.tap()

        try exerciseLogActions()
        capture("log-summary-copy")

        try closeRuntimeLog(panel: panel)
        try require("Closing logs restores the firmware preview") {
            !logPanel().exists
                && app.buttons["log.disclosure"].exists
                && (app.buttons["log.disclosure"].value as? String)?.contains("已收起") == true
        }
        capture("log-preview-restored")
    }

    // MARK: Stable element helpers

    private func firmwareContent() -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "firmware.content").firstMatch
    }

    private func popup(_ key: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "firmware.popup.\(key)").firstMatch
    }

    private func openFirmwarePopup(_ key: String) throws {
        let trigger = app.buttons["firmware.trigger.\(key)"]
        try reveal(trigger, in: firmwareContent())
        try require("Firmware trigger \(key) is tappable") { trigger.exists && trigger.isHittable }
        trigger.tap()
        let sheet = popup(key)
        let close = app.buttons["firmware.popup.close.\(key)"]
        try require("Firmware system sheet \(key) and close control appear", timeout: 20) {
            sheet.exists && close.exists && close.isHittable
        }
        XCTAssertGreaterThan(sheet.frame.height, 0)
        capture("popup-\(key)")
    }

    private func closeFirmwarePopup(_ key: String) throws {
        let close = app.buttons["firmware.popup.close.\(key)"]
        try require("Firmware sheet \(key) has an explicit close action") {
            close.exists && close.isHittable
        }
        close.tap()
        try require("Firmware sheet \(key) closes") { !popup(key).exists }
    }

    private func logPanel() -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "log.panel").firstMatch
    }

    private func exerciseLogActions() throws {
        let directCopy = app.buttons["log.copy"]
        let directExport = app.buttons["log.export"]
        if directCopy.exists && directExport.exists {
            // AX3 keeps the two actions visible in the panel.
            try require("AX3 exposes visible copy and export actions") {
                directCopy.isHittable && directExport.isHittable
                    && directCopy.label.contains("复制日志")
                    && directExport.label.contains("导出诊断日志")
            }
            directCopy.tap()
            try require("Visible copy reports inline completion") {
                (directCopy.value as? String) == "已复制" && !app.alerts.firstMatch.exists
            }
            return
        }

        // AX4/AX5 move the same actions into a Menu.  The menu is optional on smaller text
        // sizes, so this branch is exercised only when direct controls are absent.
        let actions = app.descendants(matching: .any)
            .matching(identifier: "log.actions").firstMatch
        try require("AX4/AX5 exposes the log.actions menu") {
            actions.exists && actions.isHittable
        }
        actions.tap()
        let menuCopy = app.buttons["log.copy"]
        let menuExport = app.buttons["log.export"]
        try require("Log actions menu exposes copy and export ids") {
            menuCopy.exists && menuExport.exists
                && menuCopy.label.contains("复制日志")
                && menuExport.label.contains("导出诊断日志")
        }
        menuCopy.tap()
        try require("Menu copy reports inline completion") {
            (menuCopy.value as? String) == "已复制" && !app.alerts.firstMatch.exists
        }
        // Export remains a presence/label check; invoking it would replace the log panel with
        // the system share controller and provide no additional evidence for this UI contract.
    }
    private func closeRuntimeLog(panel: XCUIElement) throws {
        let panelClose = app.buttons["log.panel.close"]
        try require("Log panel has its explicit close action") {
            panelClose.exists && panelClose.isHittable
        }
        panelClose.tap()
        try require("Runtime log panel closes") {
            !panel.exists
        }
    }

    private func tapStepper(_ stepper: XCUIElement, increment: Bool, in container: XCUIElement) throws {
        let controls = stepper.buttons.allElementsBoundByIndex.sorted { $0.frame.minX < $1.frame.minX }
        try require("Native Stepper exposes two adjustment controls") { controls.count >= 2 }
        let button = increment ? controls.last! : controls.first!
        try reveal(button, in: container.scrollViews.firstMatch)
        button.tap()
    }

    private func numericValue(of element: XCUIElement) throws -> Int {
        guard let value = numericValueIfPresent(of: element) else {
            XCTFail("Expected numeric accessibility value for \(element.identifier)")
            throw UIContractError.missingValue(element.identifier)
        }
        return value
    }

    private func numericValueIfPresent(of element: XCUIElement) -> Int? {
        let value = (element.value as? String) ?? element.label
        let digits = value.compactMap { $0.isNumber ? $0 : nil }
        return Int(String(digits))
    }

    private func scrollNotesToHead(_ notes: XCUIElement, in scrollView: XCUIElement) throws -> CGRect {
        try require("Preflight notes ScrollView is available") {
            notes.exists && scrollView.exists && scrollView.isHittable
        }
        for _ in 0..<12 { scrollView.swipeDown(velocity: .slow) }
        try require("The beginning of firmware notes is visible after real scrolling") {
            let viewport = scrollView.frame
            let frame = notes.frame
            return frame.maxY > viewport.minY && frame.minY < viewport.maxY
        }
        return notes.frame
    }

    private func scrollNotesToTail(_ notes: XCUIElement, in scrollView: XCUIElement) throws -> CGRect {
        for _ in 0..<16 { scrollView.swipeUp(velocity: .slow) }
        try require("The end of firmware notes is visible after real scrolling") {
            let viewport = scrollView.frame
            let frame = notes.frame
            return frame.maxY > viewport.minY && frame.minY < viewport.maxY
        }
        return notes.frame
    }
    private func reveal(_ element: XCUIElement, in scrollView: XCUIElement) throws {
        if element.exists && element.isHittable { return }
        try require("A real ScrollView is available for adaptive content") {
            scrollView.exists && scrollView.isHittable
        }
        for _ in 0..<12 {
            if element.exists && element.isHittable { return }
            scrollView.swipeUp(velocity: .slow)
        }
        for _ in 0..<12 {
            if element.exists && element.isHittable { return }
            scrollView.swipeDown(velocity: .slow)
        }
        XCTFail("Element remains unreachable through real scrolling: \(element.identifier)")
        throw UIContractError.unreachable(element.identifier)
    }

    private func require(_ message: String, timeout: TimeInterval = 10,
                         _ condition: @escaping () -> Bool) throws {
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in condition() }, object: app
        )
        let result = XCTWaiter.wait(for: [expectation], timeout: timeout)
        guard result == .completed else {
            capture("assertion-failed")
            XCTFail("\(message) (\(variant.rawValue), result: \(result))")
            throw UIContractError.failed(message)
        }
    }

    private func dismissBluetoothPermission(_ alert: XCUIElement) -> Bool {
        let text = ([alert.label] + alert.staticTexts.allElementsBoundByIndex.map(\.label))
            .joined(separator: " ").lowercased()
        guard text.contains("bluetooth") || text.contains("蓝牙") else { return false }
        for title in ["允许", "好", "Allow", "OK"] {
            let button = alert.buttons[title]
            if button.exists && button.isHittable {
                button.tap()
                return true
            }
        }
        return false
    }

    private func capture(_ name: String) {
        guard app != nil else { return }
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "firmware-\(variant.rawValue)-\(name)"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private enum UIContractError: Error {
        case failed(String)
        case missingValue(String)
        case unreachable(String)
    }
}
