import XCTest

/// Exercises the real, offline firmware workspace. No Bluetooth connection, injected
/// selection, scroll-to helper, or gesture-based navigation is used.
/// Keep this class/file name: the existing CI project installs this source verbatim.
final class FirmwarePopupUITests: XCTestCase {
    private var app: XCUIApplication!
    private var variant = "unstarted"
    private var interruptionMonitor: NSObjectProtocol?
    private var fixedFrames: [String: CGRect] = [:]
    private let modes = [(key: "preflight", label: "预检"),
                         (key: "notes", label: "说明"),
                         (key: "options", label: "参数")]
    private let completeWarning = "刷写期间不支持中止 —— 中途断电或退出会写坏固件。请保持前台等它跑完。"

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
            let hierarchy = XCTAttachment(string: app.debugDescription)
            hierarchy.name = "firmware-\(variant)-failure-hierarchy"
            hierarchy.lifetime = .keepAlways
            add(hierarchy)
            print("FIRMWARE_FIXED_UI_FAILURE \(variant)\n\(app.debugDescription)")
        }
        if let monitor = interruptionMonitor { removeUIInterruptionMonitor(monitor) }
        interruptionMonitor = nil
        app.terminate()
        app = nil
    }

    func testFixedFirmwareWorkspaceAtDefaultTextSize() throws {
        try runFixedWorkspace(category: "UICTContentSizeCategoryL", name: "default")
    }

    func testFixedFirmwareWorkspaceAtXXXLTextSize() throws {
        try runFixedWorkspace(category: "UICTContentSizeCategoryXXXL", name: "XXXL")
    }

    func testFixedFirmwareWorkspaceAtAccessibilityXXXLTextSize() throws {
        try launchFirmware(category: "UICTContentSizeCategoryAccessibilityXXXL", name: "AXXXXL")
        try openSelection()
        try exercisePager("selection", mustHaveNext: true)
        let choice = try visibleChoices().first.unwrap("Firmware choice at maximum accessibility text")
        try tap(choice, "Select firmware at maximum accessibility text")
        try expectWorkspace("preflight")
        try expectSelectedMode("preflight")
        let title = try selectedTitle()
        for key in ["preflight", "notes", "options"] {
            try chooseMode(key)
            try exercisePager(key, mustHaveNext: true)
            try assertSelection(title: title, agreed: false)
            try checkpoint("accessibility-\(key)")
        }
        try setAgreement(true)
        try checkpoint("accessibility-completed")
    }

    private func launchFirmware(category: String, name: String) throws {
        variant = name
        app.launchArguments = [
            "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN",
            "-UIPreferredContentSizeCategoryName", category
        ]
        app.launch()
        let systemAlert = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        if systemAlert.waitForExistence(timeout: 3) { _ = dismissBluetoothPermission(systemAlert) }

        try tap(app.buttons["固件"], "Firmware dock")
        try expectWorkspace("preflight")
        try expectSelectedMode("preflight")
        try require("Native segmented Picker firmware.mode is visible") {
            self.modePicker.exists && self.modePicker.isHittable
        }
        XCTAssertEqual(modePicker.buttons.count, 3, "Use the three native segmented buttons")
        for mode in modes { try assertButton(segment(mode.key), "Mode \(mode.label)") }
        let baseline = try waitForStableLayout()
        fixedFrames = measuredFixedFrames(in: baseline)
        XCTAssertEqual(fixedFrames.count, fixedElements().count, "Every fixed anchor needs a real frame")
        recordFrames(fixedFrames, name: "baseline")
        try checkpoint("default-preflight")
        try assertAgreement(false)
    }

    private func runFixedWorkspace(category: String, name: String) throws {
        try launchFirmware(category: category, name: name)

        // Swipes are negative tests only. All navigation below uses explicit buttons.
        app.swipeUp()
        try checkpoint("after-swipe-up")
        try expectWorkspace("preflight")
        try expectSelectedMode("preflight")
        app.swipeDown()
        try checkpoint("after-swipe-down")
        try expectWorkspace("preflight")
        try expectSelectedMode("preflight")

        // All modes must work before selection. A mode tap also exits selection.
        for key in ["notes", "options", "preflight"] {
            try openSelection()
            try chooseMode(key)
            try checkpoint("empty-\(key)")
        }
        try openSelection()
        try assertButton(element("firmware.import"), "Import firmware")
        try assertButton(element("firmware.selection.done"), "Done selecting firmware")
        try exercisePager("selection", mustHaveNext: true)
        try tap(element("firmware.selection.done"), "Done selecting firmware")
        try expectWorkspace("preflight")
        try expectSelectedMode("preflight")
        try checkpoint("selection-done")

        // Read a real firmware row from the first page; do not assume page capacity.
        try openSelection()
        try firstPage("selection")
        let firstChoice = try visibleChoices().first.unwrap("Bundled firmware choice")
        let firstID = firstChoice.identifier
        try assertButton(firstChoice, "First firmware choice")
        try tap(firstChoice, "Select first firmware")
        try expectWorkspace("preflight")
        try expectSelectedMode("preflight")
        let firstTitle = try selectedTitle()
        try assertAgreement(false)
        try checkpoint("first-selected-preflight")
        try setAgreement(true)
        try checkpoint("first-risk-checked")

        // Find a different bundled item using next buttons, even at one row per page.
        try openSelection()
        let secondChoice = try differentChoice(excluding: firstID)
        let secondID = secondChoice.identifier
        XCTAssertNotEqual(secondID, firstID)
        try tap(secondChoice, "Select another firmware")
        try expectWorkspace("preflight")
        try expectSelectedMode("preflight")
        try require("Another firmware changes the displayed selected title") {
            let title = self.element("firmware.trigger.selection")
            return title.exists && title.label.contains("当前固件") && title.label != firstTitle
        }
        let secondTitle = try selectedTitle()
        try assertAgreement(false)
        try checkpoint("second-selected-preflight")

        // Selected firmware and agreement survive modes and page replacement.
        try setAgreement(true)
        for key in ["preflight", "notes", "options"] {
            try chooseMode(key)
            try assertSelection(title: secondTitle, agreed: true)
            try exercisePager(key, mustHaveNext: key == "notes" || key == "preflight")
            try assertSelection(title: secondTitle, agreed: true)
            try checkpoint("selected-\(key)")
        }
        try exerciseSteppers(selectedTitle: secondTitle)

        // The fourth region is the inline selector, not a sheet over the workspace.
        try openSelection()
        try exercisePager("selection", mustHaveNext: true)
        try assertSelection(title: secondTitle, agreed: true)
        try chooseMode("notes")
        try assertSelection(title: secondTitle, agreed: true)
        try chooseMode("preflight")
        try setAgreement(false)
        try checkpoint("risk-unchecked")
        try setAgreement(true)
        try checkpoint("risk-rechecked-offline")
        XCTAssertFalse(element("firmware.start").isEnabled,
                       "No BLE connection: start stays disabled even with a firmware and agreement")
        capture("completed")
    }

    // MARK: Native controls and inline workspaces

    private func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private var modePicker: XCUIElement {
        app.segmentedControls.matching(identifier: "firmware.mode").firstMatch
    }

    private func segment(_ key: String) -> XCUIElement {
        let label = modes.first { $0.key == key }!.label
        // Scope to the UISegmentedControl: a content heading can share this label.
        return modePicker.buttons.matching(NSPredicate(format: "label == %@", label)).firstMatch
    }

    private func workspace(_ key: String) -> XCUIElement {
        element("firmware.workspace.\(key)")
    }

    private func expectWorkspace(_ key: String) throws {
        try require("Inline workspace \(key) exists exclusively") {
            guard self.workspace(key).exists else { return false }
            return ["selection", "preflight", "notes", "options"]
                .filter { $0 != key }.allSatisfy { !self.workspace($0).exists }
        }
        XCTAssertEqual(app.sheets.count, 0, "Firmware regions replace content in place")
        XCTAssertEqual(app.popovers.count, 0, "Firmware selection is an inline workspace")
        try assertInApplication(workspace(key), "Workspace \(key)")
    }

    private func expectSelectedMode(_ key: String) throws {
        try require("Native Picker selects \(key)") {
            let button = self.segment(key)
            return button.exists && (button.isSelected || (button.value as? String) == "1")
        }
        for mode in modes where mode.key != key {
            let button = segment(mode.key)
            XCTAssertFalse(button.isSelected || (button.value as? String) == "1",
                           "Only one native segment may be selected")
        }
    }

    private func chooseMode(_ key: String) throws {
        try tap(segment(key), "Mode \(key)")
        try expectWorkspace(key)
        try expectSelectedMode(key)
        try checkpoint("mode-\(key)")
    }

    private func openSelection() throws {
        try tap(element("firmware.trigger.selection"), "Select firmware")
        try expectWorkspace("selection")
        XCTAssertTrue(modePicker.exists && modePicker.isHittable,
                      "Picker remains visible while selecting firmware")
        for mode in modes { try assertButton(segment(mode.key), "Mode \(mode.label) in selection") }
        try assertButton(element("firmware.import"), "Import firmware")
        try assertButton(element("firmware.selection.done"), "Done selecting firmware")
        try checkpoint("selection")
    }

    // MARK: Button pagination (never scrolling)

    private func pagerText(_ key: String) -> String {
        let pager = element("firmware.pager.\(key)")
        return [pager.label, pager.value as? String ?? ""].joined(separator: "|")
    }

    private func pageContentSignature(_ key: String) -> String {
        if key == "notes" || key == "preflight" {
            return element("firmware.reading.\(key)").label
        }
        let prefix = key == "selection" ? "firmware.choice." : "firmware.stepper."
        let items = workspace(key).descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH %@", prefix)
        ).allElementsBoundByIndex.filter { $0.exists && $0.isHittable }
        let content = items.map { "\($0.identifier):\($0.label)" }.sorted()
        let unlock = workspace(key).buttons["firmware.unlock"]
        return (content + (unlock.exists && unlock.isHittable ? [unlock.label] : [])).joined(separator: "|")
    }

    private func pageButton(_ direction: String, _ key: String) -> XCUIElement {
        app.buttons["firmware.page.\(direction).\(key)"]
    }

    private func firstPage(_ key: String) throws {
        for _ in 0..<40 {
            let previous = pageButton("previous", key)
            try require("Previous-page control exists for \(key)") { previous.exists }
            if !previous.isEnabled { return }
            try turnPage("previous", key)
        }
        XCTFail("\(key) did not reach its first page within 40 explicit taps")
        throw FirmwareUIError.failed("Unbounded \(key) pager")
    }

    private func turnPage(_ direction: String, _ key: String) throws {
        let before = pagerText(key)
        let selected = element("firmware.trigger.selection")
        let beforeTitle = selected.exists ? selected.label : nil
        let beforeContent = pageContentSignature(key)
        let beforeAgreement = element("firmware.agreement").value as? String
        let selectedMode = modes.first { segment($0.key).isSelected || (segment($0.key).value as? String) == "1" }?.key
        try tap(pageButton(direction, key), "\(key) \(direction) page")
        try require("\(key) pager changes after the \(direction) button") { self.pagerText(key) != before }
        try expectWorkspace(key)
        if let mode = selectedMode { try expectSelectedMode(mode) }
        try require("\(key) page button replaces real workspace content") {
            self.pageContentSignature(key) != beforeContent
        }
        if let title = beforeTitle { XCTAssertEqual(element("firmware.trigger.selection").label, title) }
        XCTAssertEqual(element("firmware.agreement").value as? String, beforeAgreement,
                       "Pagination retains agreement")
        try checkpoint("\(key)-\(direction)-page")
    }

    private func exercisePager(_ key: String, mustHaveNext: Bool) throws {
        try firstPage(key)
        let previous = pageButton("previous", key)
        let next = pageButton("next", key)
        let pager = element("firmware.pager.\(key)")
        try require("\(key) exposes its pager and both page controls") {
            previous.exists && next.exists && pager.exists
        }
        XCTAssertFalse(previous.isEnabled, "First page disables previous")
        try assertButton(previous, "\(key) previous", enabled: false)
        try assertButton(next, "\(key) next", enabled: next.isEnabled)
        try assertInApplication(pager, "\(key) page indicator")
        if mustHaveNext { XCTAssertTrue(next.isEnabled, "\(key) has real paginated content") }
        if next.isEnabled {
            let first = pagerText(key)
            try turnPage("next", key)
            XCTAssertTrue(previous.isEnabled)
            try turnPage("previous", key)
            XCTAssertEqual(pagerText(key), first, "Previous restores the original page")
        }
    }

    private func visibleChoices() throws -> [XCUIElement] {
        let query = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "firmware.choice."))
        try require("At least one firmware row is visible without scrolling") {
            query.allElementsBoundByIndex.contains { $0.exists && $0.isHittable }
        }
        let choices = query.allElementsBoundByIndex.filter { $0.exists && $0.isHittable }
        for choice in choices { try assertButton(choice, "Firmware choice \(choice.identifier)") }
        return choices
    }

    private func differentChoice(excluding id: String) throws -> XCUIElement {
        try firstPage("selection")
        for _ in 0..<40 {
            if let choice = try visibleChoices().first(where: { $0.identifier != id }) { return choice }
            let next = pageButton("next", "selection")
            guard next.exists && next.isEnabled else { break }
            try turnPage("next", "selection")
        }
        XCTFail("Bundled selector must expose at least two distinct firmware choices via pagination")
        throw FirmwareUIError.failed("Second firmware missing")
    }

    // MARK: State, agreement, native Stepper

    private func selectedTitle() throws -> String {
        // A native Button combines its label children for VoiceOver. Its accessible
        // label is the user-facing source of truth, not a duplicate hidden Text node.
        let trigger = element("firmware.trigger.selection")
        try require("Selection control exposes the current firmware name") {
            trigger.exists && trigger.isHittable && trigger.label.contains("当前固件")
        }
        let title = element("firmware.selected.title")
        if title.exists && !title.label.isEmpty {
            XCTAssertTrue(trigger.label.contains(title.label), "Title and selection button agree")
        }
        return trigger.label
    }

    private func assertSelection(title: String, agreed: Bool) throws {
        XCTAssertEqual(try selectedTitle(), title, "Mode/page changes retain the selected firmware")
        try assertAgreement(agreed)
    }

    private func assertAgreement(_ selected: Bool) throws {
        let agreement = element("firmware.agreement")
        try require("Agreement accessibilityValue reflects \(selected)") {
            (agreement.value as? String) == (selected ? "已勾选" : "未勾选")
        }
    }

    private func setAgreement(_ selected: Bool) throws {
        let agreement = element("firmware.agreement")
        if (agreement.value as? String) != (selected ? "已勾选" : "未勾选") {
            try tap(agreement, "Risk agreement")
        }
        try assertAgreement(selected)
        try checkpoint(selected ? "agreement-on" : "agreement-off")
    }

    private func findOption(_ id: String) throws -> XCUIElement {
        try expectWorkspace("options")
        try firstPage("options")
        for _ in 0..<12 {
            let option = element(id)
            if option.exists && option.isHittable { return option }
            let next = pageButton("next", "options")
            guard next.exists && next.isEnabled else { break }
            try turnPage("next", "options")
        }
        XCTFail("Parameter \(id) must be reachable using page buttons")
        throw FirmwareUIError.failed("Missing \(id)")
    }

    private func stepperValue(_ stepper: XCUIElement) throws -> Int {
        guard let raw = stepper.value as? String,
              let number = raw.split(whereSeparator: { !$0.isNumber }).first,
              let value = Int(number) else {
            XCTFail("Native Stepper \(stepper.identifier) must expose its current engine value")
            throw FirmwareUIError.failed("Missing numeric Stepper accessibilityValue")
        }
        return value
    }

    private func adjustStepper(_ stepper: XCUIElement, increment: Bool) throws {
        XCTAssertEqual(stepper.elementType, .stepper, "Use a native Stepper")
        let buttons = stepper.buttons.allElementsBoundByIndex.sorted { $0.frame.minX < $1.frame.minX }
        XCTAssertEqual(buttons.count, 2, "Native Stepper has decrement and increment children")
        guard buttons.count == 2 else { throw FirmwareUIError.failed("Missing native Stepper buttons") }
        // The test launches zh-Hans (LTR); avoid English-only Increment/Decrement labels.
        try tap(buttons[increment ? 1 : 0], "Stepper \(increment ? "increment" : "decrement")")
    }

    private func exerciseSteppers(selectedTitle: String) throws {
        for key in ["retries", "gap"] {
            try chooseMode("options")
            let id = "firmware.stepper.\(key)"
            let stepper = try findOption(id)
            XCTAssertEqual(stepper.elementType, .stepper)
            try assertInApplication(stepper, "\(key) Stepper")
            let initial = try stepperValue(stepper)
            XCTAssertLessThan(initial, key == "retries" ? 20 : 500, "Fresh value allows a real increment")
            try adjustStepper(stepper, increment: true)
            try require("Increment changes \(key) engine value by one") {
                (try? self.stepperValue(self.element(id))) == initial + 1
            }
            try checkpoint("\(key)-increment")
            try chooseMode("notes")
            try openSelection()
            try chooseMode("preflight")
            try assertSelection(title: selectedTitle, agreed: true)
            try chooseMode("options")
            let reopened = try findOption(id)
            XCTAssertEqual(try stepperValue(reopened), initial + 1,
                           "\(key) survives mode and selection workspace changes")
            try adjustStepper(reopened, increment: false)
            try require("Decrement restores \(key)") { (try? self.stepperValue(self.element(id))) == initial }
            try chooseMode("preflight")
            try chooseMode("options")
            XCTAssertEqual(try stepperValue(try findOption(id)), initial, "Restored \(key) persists")
            try checkpoint("\(key)-restored")
        }
        let unlock = try findOption("firmware.unlock")
        try assertButton(unlock, "Unlock write channel")
        // Do not send an unlock command; accessibility and placement are the UI contract.
    }

    // MARK: Geometry, reachability and evidence

    private func fixedElements() -> [(String, XCUIElement)] {
        [("header", app.staticTexts["小特盒子 2.0"]),
         ("selection-trigger", element("firmware.trigger.selection")),
         ("mode-picker", modePicker),
         ("workspace", app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "firmware.workspace.")).firstMatch),
         ("page-previous", app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "firmware.page.previous.")).firstMatch),
         ("page-next", app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "firmware.page.next.")).firstMatch),
         ("page-indicator", app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "firmware.pager.")).firstMatch),
         ("agreement", element("firmware.agreement")),
         ("start", element("firmware.start")),
         ("warning", element("firmware.warning"))]
        + ["连接", "固件", "开关", "日志"].map { ("dock-\($0)", app.buttons[$0]) }
    }

    // Public XCTest snapshot APIs only. Snapshot attributes are immutable captured
    // values; hit testing deliberately remains on live XCUIElement proxies below.
    // https://developer.apple.com/documentation/xcuiautomation/xcuielementsnapshotproviding/snapshot()
    // https://developer.apple.com/documentation/xcuiautomation/xcuielementsnapshot/children
    // https://developer.apple.com/documentation/xcuiautomation/xcuielementattributes
    private struct CapturedNode {
        let identifier: String
        let elementType: XCUIElement.ElementType
        let label: String
        let value: Any?
        let isEnabled: Bool
        let isSelected: Bool
        let frame: CGRect
        let children: [CapturedNode]

        init(_ snapshot: any XCUIElementSnapshot) {
            identifier = snapshot.identifier
            elementType = snapshot.elementType
            label = snapshot.label
            value = snapshot.value
            isEnabled = snapshot.isEnabled
            isSelected = snapshot.isSelected
            frame = snapshot.frame
            children = snapshot.children.map { CapturedNode($0) }
        }

        var flattened: [CapturedNode] { [self] + children.flatMap { $0.flattened } }
    }

    private struct CapturedTree {
        let nodes: [CapturedNode]
        init(_ root: any XCUIElementSnapshot) { nodes = CapturedNode(root).flattened }

        func node(id: String) -> CapturedNode? {
            nodes.first { $0.identifier == id }
        }

        func node(prefix: String, type: XCUIElement.ElementType? = nil) -> CapturedNode? {
            nodes.first { $0.identifier.hasPrefix(prefix) && (type == nil || $0.elementType == type) }
        }

        func node(label: String, type: XCUIElement.ElementType) -> CapturedNode? {
            nodes.first { $0.label == label && $0.elementType == type }
        }

        var window: CapturedNode? { nodes.first { $0.elementType == .window } }
    }

    // Mirrors all 14 original fixedElements() selectors against the same AX tree.
    // No coordinates, descriptions, query-string parsing, or fabricated nodes.
    private func capturedFixedNode(_ key: String, in tree: CapturedTree) -> CapturedNode? {
        switch key {
        case "header": return tree.node(label: "小特盒子 2.0", type: .staticText)
        case "selection-trigger": return tree.node(id: "firmware.trigger.selection")
        case "mode-picker": return tree.nodes.first {
            $0.identifier == "firmware.mode" && $0.elementType == .segmentedControl
        }
        case "workspace": return tree.node(prefix: "firmware.workspace.")
        case "page-previous": return tree.node(prefix: "firmware.page.previous.", type: .button)
        case "page-next": return tree.node(prefix: "firmware.page.next.", type: .button)
        case "page-indicator": return tree.node(prefix: "firmware.pager.")
        case "agreement": return tree.node(id: "firmware.agreement")
        case "start": return tree.node(id: "firmware.start")
        case "warning": return tree.node(id: "firmware.warning")
        default:
            guard key.hasPrefix("dock-") else { return nil }
            return tree.node(label: String(key.dropFirst("dock-".count)), type: .button)
        }
    }

    private func measuredFixedFrames(in tree: CapturedTree) -> [String: CGRect] {
        Dictionary(uniqueKeysWithValues: fixedElements().compactMap { name, _ in
            guard let node = capturedFixedNode(name, in: tree),
                  !node.frame.isEmpty, !node.frame.isNull else { return nil }
            return (name, node.frame)
        })
    }

    private func waitForStableLayout() throws -> CapturedTree {
        var previous: [String: CGRect] = [:]
        var stableSince: Date?
        var latest: CapturedTree?
        try require("All fixed frames remain stable for at least 0.4 seconds", timeout: 8) {
            // One public remote snapshot per stability sample, with a fresh tree on
            // every poll. The accepted final sample is reused for all assertions.
            guard let snapshot = try? self.app.snapshot() else {
                stableSince = nil
                return false
            }
            let tree = CapturedTree(snapshot)
            let frames = self.measuredFixedFrames(in: tree)
            guard frames.count == self.fixedElements().count else {
                stableSince = nil
                return false
            }
            let unchanged = frames.allSatisfy { key, frame in
                guard let old = previous[key] else { return false }
                return abs(frame.minY - old.minY) < 0.2 && abs(frame.maxY - old.maxY) < 0.2
                    && abs(frame.minX - old.minX) < 0.2 && abs(frame.maxX - old.maxX) < 0.2
            }
            previous = frames
            if !unchanged { stableSince = nil; return false }
            if stableSince == nil { stableSince = Date() }
            latest = tree
            return Date().timeIntervalSince(stableSince!) >= 0.4
        }
        return try XCTUnwrap(latest, "A fresh final stable snapshot is required")
    }

    private func assertCapturedInApplication(_ node: CapturedNode, _ name: String,
                                              window: CGRect) {
        let frame = node.frame
        XCTAssertFalse(frame.isEmpty, "\(name) has a nonempty visible frame")
        XCTAssertFalse(frame.isNull, "\(name) has a real captured frame")
        XCTAssertGreaterThanOrEqual(frame.minX, window.minX - 1, "\(name) left clipped")
        XCTAssertGreaterThanOrEqual(frame.minY, window.minY - 1, "\(name) top clipped")
        XCTAssertLessThanOrEqual(frame.maxX, window.maxX + 1, "\(name) right clipped")
        XCTAssertLessThanOrEqual(frame.maxY, window.maxY + 1, "\(name) bottom clipped")
    }

    private func assertCapturedButton(_ node: CapturedNode, live item: XCUIElement,
                                      _ name: String, window: CGRect, enabled: Bool = true) throws {
        // Snapshot presence does not establish real hit reachability.
        try require("\(name) is visible and hittable") { item.isHittable }
        XCTAssertEqual(node.isEnabled, enabled, "\(name) enabled state")
        XCTAssertGreaterThanOrEqual(node.frame.width, 44 - 0.5, "\(name) needs a 44pt touch target")
        XCTAssertGreaterThanOrEqual(node.frame.height, 44 - 0.5, "\(name) needs a 44pt touch target")
        assertCapturedInApplication(node, name, window: window)
    }

    private func checkpoint(_ name: String) throws {
        let tree = try waitForStableLayout()
        let window = try XCTUnwrap(tree.window, "Application window is in the snapshot").frame
        // Exactly the original count==0 coverage, from the full application tree.
        XCTAssertEqual(tree.nodes.filter { $0.elementType == .scrollView }.count, 0,
                       "Firmware page contains no ScrollView (system document picker is not open)")
        XCTAssertEqual(tree.nodes.filter { $0.elementType == .table }.count, 0,
                       "Firmware page contains no List/table")
        XCTAssertEqual(tree.nodes.filter { $0.elementType == .collectionView }.count, 0,
                       "Firmware page contains no scrolling collection/List")
        let frames = measuredFixedFrames(in: tree)
        for (key, _) in fixedElements() {
            let node = try XCTUnwrap(capturedFixedNode(key, in: tree), "Fixed \(key) exists")
            assertCapturedInApplication(node, "Fixed \(key)", window: window)
            guard let original = fixedFrames[key], let current = frames[key] else {
                XCTFail("Missing fixed frame: \(key)")
                throw FirmwareUIError.failed("Missing \(key) geometry")
            }
            XCTAssertEqual(current.minY, original.minY, accuracy: 1, "\(name): \(key) minY moved")
            XCTAssertEqual(current.maxY, original.maxY, accuracy: 1, "\(name): \(key) maxY moved")
            if key != "page-indicator" { // Same original allowance for page-count width.
                XCTAssertEqual(current.minX, original.minX, accuracy: 1, "\(name): \(key) minX moved")
                XCTAssertEqual(current.maxX, original.maxX, accuracy: 1, "\(name): \(key) maxX moved")
            }
        }
        let trigger = try XCTUnwrap(tree.node(id: "firmware.trigger.selection"))
        let agreement = try XCTUnwrap(tree.node(id: "firmware.agreement"))
        let start = try XCTUnwrap(tree.node(id: "firmware.start"))
        try assertCapturedButton(trigger, live: element("firmware.trigger.selection"),
                                 "Fixed selection trigger", window: window)
        try assertCapturedButton(agreement, live: element("firmware.agreement"),
                                 "Fixed risk agreement", window: window)
        try assertCapturedButton(start, live: element("firmware.start"),
                                 "Fixed start", window: window, enabled: false)
        XCTAssertFalse(start.isEnabled, "Start is disabled while offline")
        for label in ["连接", "固件", "开关", "日志"] {
            let dockButton = try XCTUnwrap(tree.node(label: label, type: .button))
            try assertCapturedButton(dockButton, live: app.buttons[label], "Dock \(label)", window: window)
        }
        try assertCapturedWarning(in: tree, window: window)
        for key in ["notes", "preflight"] {
            guard let reading = tree.node(id: "firmware.reading.\(key)") else { continue }
            XCTAssertFalse(reading.label.isEmpty, "Reading page contains actual content")
            XCTAssertTrue(element("firmware.reading.\(key)").isHittable,
                          "Reading page is visible without a gesture")
            assertCapturedInApplication(reading, "\(key) reading page", window: window)
            let container = try XCTUnwrap(tree.node(id: "firmware.workspace.\(key)")).frame
            let previous = try XCTUnwrap(tree.node(id: "firmware.page.previous.\(key)")).frame
            XCTAssertGreaterThanOrEqual(reading.frame.minY, container.minY - 1)
            XCTAssertLessThanOrEqual(reading.frame.maxY, previous.minY + 1,
                                     "Paginated text must fit above its page controls")
        }
        recordFrames(frames, name: name)
        capture(name)
    }

    private func assertCapturedWarning(in tree: CapturedTree, window: CGRect) throws {
        let warning = try XCTUnwrap(tree.node(id: "firmware.warning"), "Complete persistent warning exists")
        XCTAssertTrue(warning.label.contains(completeWarning), "Complete persistent warning is exposed")
        try require("Complete persistent warning is hittable") { self.element("firmware.warning").isHittable }
        XCTAssertFalse(warning.label.contains("…"), "Do not truncate the persistent warning")
        assertCapturedInApplication(warning, "Complete warning", window: window)
        let dockTop = try ["连接", "固件", "开关", "日志"].map { label in
            try XCTUnwrap(tree.node(label: label, type: .button)).frame.minY
        }.min().unwrap("Four dock buttons exist")
        XCTAssertLessThanOrEqual(warning.frame.maxY, dockTop + 1, "Warning must be entirely above the global dock")
        for id in ["firmware.agreement", "firmware.start"] {
            let control = try XCTUnwrap(tree.node(id: id))
            let overlap = warning.frame.intersection(control.frame)
            XCTAssertTrue(overlap.isNull || overlap.width <= 1 || overlap.height <= 1,
                          "Warning must not overlap \(id)")
        }
    }

    private func assertButton(_ item: XCUIElement, _ name: String, enabled: Bool = true) throws {
        try require("\(name) is visible and hittable") { item.exists && item.isHittable }
        XCTAssertEqual(item.isEnabled, enabled, "\(name) enabled state")
        XCTAssertGreaterThanOrEqual(item.frame.width, 44 - 0.5, "\(name) needs a 44pt touch target")
        XCTAssertGreaterThanOrEqual(item.frame.height, 44 - 0.5, "\(name) needs a 44pt touch target")
        try assertInApplication(item, name)
    }

    private func assertInApplication(_ item: XCUIElement, _ name: String) throws {
        try require("\(name) has a nonempty visible frame") { item.exists && !item.frame.isEmpty }
        let frame = item.frame
        let window = app.windows.firstMatch.frame
        XCTAssertGreaterThanOrEqual(frame.minX, window.minX - 1, "\(name) left clipped")
        XCTAssertGreaterThanOrEqual(frame.minY, window.minY - 1, "\(name) top clipped")
        XCTAssertLessThanOrEqual(frame.maxX, window.maxX + 1, "\(name) right clipped")
        XCTAssertLessThanOrEqual(frame.maxY, window.maxY + 1, "\(name) bottom clipped")
    }

    private func tap(_ item: XCUIElement, _ name: String) throws {
        try require("\(name) is directly reachable without scrolling") {
            item.exists && item.isHittable && item.isEnabled
        }
        item.tap()
    }

    private func require(_ message: String, timeout: TimeInterval = 10,
                         condition: @escaping () -> Bool) throws {
        if condition() { return }
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in condition() }, object: app)
        let result = XCTWaiter.wait(for: [expectation], timeout: timeout)
        guard result == .completed else {
            capture("assertion-failed")
            XCTFail("\(message) (\(variant), result: \(result))")
            throw FirmwareUIError.failed(message)
        }
    }

    private func recordFrames(_ frames: [String: CGRect], name: String) {
        let lines = frames.keys.sorted().map { key -> String in
            let f = frames[key]!
            return "\(key): minX=\(f.minX), minY=\(f.minY), maxX=\(f.maxX), maxY=\(f.maxY)"
        }
        let attachment = XCTAttachment(string: lines.joined(separator: "\n"))
        attachment.name = "firmware-\(variant)-\(name)-frames"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "firmware-\(variant)-\(name)"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func dismissBluetoothPermission(_ alert: XCUIElement) -> Bool {
        let message = ([alert.label] + alert.staticTexts.allElementsBoundByIndex.map { $0.label })
            .joined(separator: " ").lowercased()
        guard message.contains("bluetooth") || message.contains("蓝牙") else { return false }
        for label in ["允许", "好", "Allow", "OK"] {
            let button = alert.buttons[label]
            if button.exists && button.isHittable { button.tap(); return true }
        }
        return false
    }

    private enum FirmwareUIError: Error { case failed(String) }
}

private extension Optional {
    func unwrap(_ message: String, file: StaticString = #filePath, line: UInt = #line) throws -> Wrapped {
        try XCTUnwrap(self, message, file: file, line: line)
    }
}
