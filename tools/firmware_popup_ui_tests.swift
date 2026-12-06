import XCTest

/// Runs against the shipped SwiftUI screens, without Bluetooth or injected UI state.
final class FirmwarePopupUITests: XCTestCase {
    private var app: XCUIApplication!
    private var variant = "unstarted"
    private var interruptionMonitor: NSObjectProtocol?
    private let firstFirmwareID = "mcu_1.1.49_dialcompat_unlocked"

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

    func testFourFirmwarePopupsAtDefaultTextSize() throws {
        try runFirmwareFlow(category: "UICTContentSizeCategoryL", name: "default")
    }

    func testFourFirmwarePopupsAtLargeTextSize() throws {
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
        try require("Firmware dock button is tappable") { firmwareTab.exists && firmwareTab.isHittable }
        firmwareTab.tap()
        try require("Firmware selection trigger appears") { self.trigger("selection").exists }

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
        try close("preflight")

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
        try close("preflight")

        try open("notes")
        let note = popup("notes").staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH %@", "这是作者")
        ).firstMatch
        try require("Selected firmware explanation is visible") { note.exists && note.isHittable }
        capture("notes-content")
        try close("notes")

        try open("options")
        let retries = retryStepper()
        try require("Retry stepper is present") { retries.exists }
        let initial = try retryValue()
        XCTAssertLessThan(initial, 20, "Fresh retry setting must allow an increment")
        try tapRetryButton(increment: true)
        try require("Increment updates the retry setting") { self.retryValueIfPresent() == initial + 1 }
        capture("options-incremented")
        try close("options")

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
        capture("completed")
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
        let window = app.windows.firstMatch.frame
        let bounds = panel.frame
        XCTAssertGreaterThanOrEqual(bounds.minX, window.minX - 1)
        XCTAssertLessThanOrEqual(bounds.maxX, window.maxX + 1)
        XCTAssertGreaterThanOrEqual(bounds.minY, window.minY - 1)
        XCTAssertLessThanOrEqual(bounds.maxY, window.maxY + 1, "Panel must stay on screen at \(variant)")
        for other in ["selection", "preflight", "notes", "options"] where other != key {
            XCTAssertFalse(popup(other).exists, "Only one firmware panel may be open")
        }
        capture("\(key)-\(suffix)")
    }

    private func close(_ key: String) throws {
        let closeButton = app.buttons["firmware.popup.close.\(key)"]
        try require("\(key) close button is tappable") { closeButton.exists && closeButton.isHittable }
        closeButton.tap()
        try require("\(key) panel disappears after closing") { !self.popup(key).exists }
        XCTAssertFalse(app.buttons["firmware.popup.close.\(key)"].exists)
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
