//
//  ContentView.swift
//  小特盒子2.0 · build26
//  Native navigation, adaptive reading layouts and device-confirmed feedback.
//

import SwiftUI
import Foundation
import UniformTypeIdentifiers
import UIKit

// MARK: - Semantic appearance

enum Theme {
    private static func adaptive(_ light: UInt32, _ dark: UInt32,
                                 highLight: UInt32? = nil, highDark: UInt32? = nil) -> Color {
        Color(UIColor { traits in
            let darkMode = traits.userInterfaceStyle == .dark
            let high = traits.accessibilityContrast == .high
            let hex = darkMode ? (high ? highDark ?? dark : dark)
                               : (high ? highLight ?? light : light)
            return UIColor(red: CGFloat((hex >> 16) & 255) / 255,
                           green: CGFloat((hex >> 8) & 255) / 255,
                           blue: CGFloat(hex & 255) / 255, alpha: 1)
        })
    }

    static let bg = adaptive(0xF2F4F7, 0x0B0F14)
    static let card = adaptive(0xFFFFFF, 0x131A22)
    static let card2 = adaptive(0xE9EEF5, 0x1A2532)
    static let line = adaptive(0xD9E0E9, 0x344359, highLight: 0x7B8797, highDark: 0x8092AA)
    static let text = adaptive(0x16202B, 0xE6EDF3, highLight: 0x000000, highDark: 0xFFFFFF)
    static let textBody = adaptive(0x243447, 0xCAD6E3, highLight: 0x000000, highDark: 0xFFFFFF)
    static let dim = adaptive(0x536173, 0x9EADBF, highLight: 0x344155, highDark: 0xCBD5E1)
    static let accent = adaptive(0x1D4ED8, 0x60A5FA, highLight: 0x123BB4, highDark: 0x93C5FD)
    static let button = Color(red: 37 / 255, green: 99 / 255, blue: 235 / 255)
    static let ok = adaptive(0x176A35, 0x4ADE80)
    static let okBg = adaptive(0xEAF7EE, 0x102B1D)
    static let warn = adaptive(0x855000, 0xFBBF24)
    static let warnBg = adaptive(0xFFF4D6, 0x30230E)
    static let err = adaptive(0xB42318, 0xFF8A80)
    static let errBg = adaptive(0xFFF0EE, 0x341B1B)
}

private enum AppLayout {
    static let pageInset: CGFloat = 16
    static let cardInset: CGFloat = 16
    static let maximumWidth: CGFloat = 720
    static let minimumHitSize: CGFloat = 44
}

private struct Card<Content: View>: View {
    let title: String
    var badge: String? = nil
    private let content: () -> Content
    @Environment(\.dynamicTypeSize) private var typeSize

    init(title: String, badge: String? = nil, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.badge = badge
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 6) { heading; badgeView }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    heading
                    Spacer(minLength: 0)
                    badgeView
                }
            }
            content()
        }
        .padding(AppLayout.cardInset)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.card))
    }

    private var heading: some View {
        Text(title).font(.headline).foregroundStyle(Theme.text)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder private var badgeView: some View {
        if let badge {
            Text(badge).font(.footnote).foregroundStyle(Theme.dim)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .foregroundStyle(enabled ? Color.white : Theme.dim)
            .frame(maxWidth: .infinity, minHeight: AppLayout.minimumHitSize)
            .padding(.horizontal, 14).padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(enabled ? Theme.button : Theme.card2))
            .opacity(configuration.isPressed ? 0.76 : 1)
            .contentShape(Rectangle())
    }
}

private struct SecondaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.medium))
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .foregroundStyle(enabled ? Theme.accent : Theme.dim)
            .frame(maxWidth: .infinity, minHeight: AppLayout.minimumHitSize)
            .padding(.horizontal, 12).padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.card2))
            .opacity(configuration.isPressed ? 0.66 : 1)
            .contentShape(Rectangle())
    }
}

private struct DestructiveButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .foregroundStyle(enabled ? Theme.err : Theme.dim)
            .frame(maxWidth: .infinity, minHeight: AppLayout.minimumHitSize)
            .padding(.horizontal, 12).padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(enabled ? Theme.errBg : Theme.card2))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(enabled ? Theme.err.opacity(0.42) : Theme.line, lineWidth: 1))
            .opacity(configuration.isPressed ? 0.72 : 1)
            .contentShape(Rectangle())
    }
}

private struct RowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.55 : 1)
    }
}

private struct StatusLabel: View {
    let text: String
    let symbol: String
    let color: Color
    var body: some View {
        Label(text, systemImage: symbol)
            .font(.footnote.weight(.medium)).foregroundStyle(color)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
    }
}

private struct SheetSizing: ViewModifier {
    var fullHeight = false
    @ViewBuilder func body(content: Content) -> some View {
        if #available(iOS 16.0, *) {
            if fullHeight {
                content.presentationDetents([.large]).presentationDragIndicator(.visible)
            } else {
                content.presentationDetents([.medium, .large]).presentationDragIndicator(.visible)
            }
        } else {
            content
        }
    }
}

private struct LogTailPositionKey: PreferenceKey {
    static let defaultValue: CGFloat = .greatestFiniteMagnitude
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}

// MARK: - App

struct ContentView: View {
    enum DockTab: String, CaseIterable, Identifiable {
        case link, firmware, switches, log
        var id: String { rawValue }
        var title: String {
            switch self {
            case .link: return "连接"
            case .firmware: return "固件"
            case .switches: return "开关"
            case .log: return "诊断"
            }
        }
        var icon: String {
            switch self {
            case .link: return "dot.radiowaves.left.and.right"
            case .firmware: return "arrow.down.circle.fill"
            case .switches: return "switch.2"
            case .log: return "waveform.path.ecg"
            }
        }
    }

    private enum SheetRoute: String, Identifiable {
        case selection, preflight, options, file, share
        var id: String { rawValue }
        var title: String {
            switch self {
            case .selection: return "选择固件"
            case .preflight: return "预检与固件说明"
            case .options: return "刷写参数"
            case .file: return "导入固件"
            case .share: return "导出日志"
            }
        }
    }

    private struct SwitchItem: Identifiable {
        let id: String
        let label: String
        let description: String
        var specialFirmware = false
        var experimental = false
    }

    private struct SwitchGroup: Identifiable {
        let main: SwitchItem
        var additions: [SwitchItem] = []
        var id: String { main.id }
    }

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var ble = XiaoteBoxBLE()
    @StateObject private var engine = XiaoteBoxEngine()
    @State private var tab: DockTab
    @State private var didLoad = false
    @State private var sheet: SheetRoute?
    @State private var pendingSheet: SheetRoute?
    @State private var flashAgree = false
    @State private var localFirmware: [URL] = []
    @State private var localDeleteTarget: URL?
    @State private var localDeleteMessage = ""
    @State private var localDeleteErrorMessage = ""
    @State private var showLocalDeleteError = false
    @State private var preflightCache: [String: FwPreflight] = [:]
    @State private var shareURL: URL?
    @State private var importErrorMessage = ""
    @State private var showImportError = false
    @State private var logExportErrorMessage = ""
    @State private var showLogExportError = false
    @State private var showV3FirmwareConfirmation = false
    @State private var logDetailPresented = false
    @State private var openLogAfterTabChange = false
    @State private var followLog = true
    @State private var logScrollRequest = 0
    @State private var logUserDragging = false
    @State private var logTailVisible = false
    @State private var logExplicitPause = false
    @State private var hasCopiedLog = false
    @State private var logMode: LogDisplayMode = .summary

    private enum LogDisplayMode: String, CaseIterable, Identifiable {
        case summary = "简洁", detailed = "详细"
        var id: String { rawValue }
    }

    // The source site's card hierarchy is visual only. Every item keeps its own switch ID.
    private static let standardSwitchGroups: [SwitchGroup] = [
        .init(main: .init(id: "AP_293", label: "AP 自动变道",
                          description: "标准 AP 激活期间，打转向灯拨杆到底即可自动变道；开启时会自动关闭 EAP 界面层级注入")),
        .init(main: .init(id: "TLSSC_3FD", label: "红绿灯自动启停",
                          description: "AP 激活期间支持红绿灯自动识别启停"),
              additions: [
                .init(id: "GOG_GATE", label: "高速自动暂停",
                      description: "仅对红绿灯自动启停生效：驶入封闭高速自动暂停，下高速后恢复"),
                .init(id: "GOG", label: "绿灯续行",
                      description: "行驶中遇绿灯且前方有引导车时，尝试免确认跟车通过（红灯刹停后仍需手动起步）",
                      experimental: true)
              ]),
        .init(main: .init(id: "DND", label: "辅助AP提醒",
                          description: "自动辅助处理AP开启时的提醒"))
    ]

    private static let additionalSwitches: [SwitchItem] = [
        .init(id: "EAP", label: "EAP 界面层级注入",
              description: "需已安装支持此功能的专属固件。启用界面层级注入与自动泊车；开启时会自动关闭 AP 自动变道。",
              specialFirmware: true),
        .init(id: "SUMMON", label: "召唤解锁",
              description: "需已安装支持此功能的专属固件。单独控制召唤解锁，实际效果取决于当前固件与车辆条件。",
              specialFirmware: true)
    ]

    init(initialTab: DockTab = .link) { _tab = State(initialValue: initialTab) }

    var body: some View {
        TabView(selection: $tab) {
            page(.link) { linkSection }.tabItem { Label("连接", systemImage: DockTab.link.icon) }.tag(DockTab.link)
            page(.firmware) { firmwareSection }.tabItem { Label("固件", systemImage: DockTab.firmware.icon) }.tag(DockTab.firmware)
            page(.switches) { switchesSection }.tabItem { Label("开关", systemImage: DockTab.switches.icon) }.tag(DockTab.switches)
            page(.log) { diagnosticsSection }.tabItem { Label("诊断", systemImage: DockTab.log.icon) }.tag(DockTab.log)
        }
        .tint(Theme.accent)
        .onAppear {
            guard !didLoad else { return }
            didLoad = true
            engine.ble = ble
            engine.loadBundledFirmware()
            for firmware in engine.bundledFirmware { cachePreflight(firmware) }
            #if DEBUG
            seedLocalFirmwareForUITest()
            #endif
            scanLocalFirmware()
        }
        .onChange(of: tab) { newTab in
            if newTab == .log && openLogAfterTabChange {
                openLogAfterTabChange = false
                logDetailPresented = true
            }
            sheet = nil
            pendingSheet = nil
            showV3FirmwareConfirmation = false
        }
        .onChange(of: engine.selectedFirmware) { firmware in
            flashAgree = false
            if let firmware { cachePreflight(firmware) }
            if sheet == .selection { sheet = nil }
        }
        .onChange(of: ble.state) { state in
            if state != .ready { showV3FirmwareConfirmation = false }
        }
        .onOpenURL { url in load(url) }
        .sheet(item: $sheet, onDismiss: sheetDidDismiss) { route in
            sheetContent(route)
        }
        .alert("固件导入未完成", isPresented: $showImportError) {
            Button("知道了", role: .cancel) {}
        } message: { Text(importErrorMessage) }
        .alert("日志导出失败", isPresented: $showLogExportError) {
            Button("知道了", role: .cancel) {}
        } message: { Text(logExportErrorMessage) }
        .confirmationDialog("确认当前盒子的专属固件", isPresented: $showV3FirmwareConfirmation,
                            titleVisibility: .visible) {
            Button("已安装专属固件") {
                guard !deviceOperationBusy, !otaBusy else { return }
                _ = engine.confirmCurrentV3Firmware()
            }
            .accessibilityIdentifier("switch-v3-confirm")
            Button("取消", role: .cancel) {}
        } message: {
            Text("仅在确定盒子实际已安装支持 EAP 与召唤解锁的专属固件时确认。这只声明当前固件类型，不刷写固件，也不修改开关。本次连接有效，断线后需重新确认。")
        }
    }

    @ViewBuilder
    private func page<Content: View>(_ current: DockTab,
                                     @ViewBuilder content: () -> Content) -> some View {
        if current == .log {
            NavigationView {
                ZStack {
                    VStack(spacing: 0) {
                        pageHeader(current)
                        content()
                            .frame(maxWidth: AppLayout.maximumWidth)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    }
                    .navigationBarTitle("诊断", displayMode: .inline)
                    .navigationBarHidden(true)
                    NavigationLink(destination: runtimeLogPage, isActive: $logDetailPresented) {
                        EmptyView()
                    }
                    .hidden()
                    .accessibilityHidden(true)
                }
                .background(Theme.bg.ignoresSafeArea())
            }
            .navigationViewStyle(.stack)
        } else {
            VStack(spacing: 0) {
                pageHeader(current)
                content()
                    .frame(maxWidth: AppLayout.maximumWidth)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
            .background(Theme.bg.ignoresSafeArea())
        }
    }

    private var runtimeLogPage: some View {
        logPanel(active: true)
            .padding(.horizontal, AppLayout.pageInset)
            .padding(.top, 12)
            .padding(.bottom, 16)
            .background(Theme.bg.ignoresSafeArea())
            .navigationBarTitle("运行日志", displayMode: .inline)
            .navigationBarBackButtonHidden(true)
            .navigationBarItems(leading: Button {
                closeRuntimeLog()
            } label: {
                Label("诊断", systemImage: "chevron.left")
            }
            .accessibilityIdentifier("log.detail.back"))
            .navigationBarHidden(false)
    }

    private func pageHeader(_ current: DockTab) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(current.title).font(.title2.bold()).foregroundStyle(Theme.text)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                Text("Xiaote Box 2.0").font(.caption).foregroundStyle(Theme.dim)
            }
            StatusLabel(text: ble.state.text, symbol: connectionSymbol, color: connectionColor)
                .accessibilityIdentifier("connection.status")
        }
        .padding(.horizontal, AppLayout.pageInset)
        .padding(.top, 12).padding(.bottom, 12)
        .frame(maxWidth: AppLayout.maximumWidth, alignment: .leading)
        .frame(maxWidth: .infinity)
    }

    private var connectionSymbol: String {
        switch ble.state {
        case .ready: return "checkmark.circle.fill"
        case .scanning, .connecting, .discovering: return "antenna.radiowaves.left.and.right"
        case .idle: return "circle.dotted"
        default: return "exclamationmark.triangle.fill"
        }
    }
    private var connectionColor: Color {
        switch ble.state {
        case .ready: return Theme.ok
        case .scanning, .connecting, .discovering: return Theme.accent
        case .idle: return Theme.dim
        default: return Theme.err
        }
    }
    private var otaBusy: Bool {
        switch engine.otaState {
        case .enteringOTA, .flashing, .verifying, .rebooting: return true
        case .idle, .recovering: return false
        }
    }
    private var deviceOperationBusy: Bool {
        engine.isReading || engine.pendingSwitch != nil || engine.allOffBusy || engine.isFinishingFlash
    }
    private var connectionBusy: Bool {
        switch ble.state {
        case .scanning, .connecting, .discovering: return true
        default: return false
        }
    }

    // MARK: - Connection

    private var linkHint: String {
        switch ble.state {
        case .scanning: return "正在搜索附近的盒子，将自动连接第一个匹配设备。"
        case .connecting, .discovering: return "正在准备通信，请保持 App 在前台。"
        case .ready: return "开关改动即时写入盒子，并自动回读核对。更换盒子前请先断开。"
        case .bluetoothOff: return "请先在系统设置中打开蓝牙，再重新搜索。"
        case .unauthorized: return "蓝牙权限未开启，请前往系统设置允许本 App 使用蓝牙。"
        case .unsupported: return "此设备不支持蓝牙低功耗，请换一台支持 BLE 的设备。"
        case .failed(let message): return "\(message)。请确认盒子已上电、未被其他手机占用，再重新搜索。"
        case .idle: return "给盒子通电并靠近手机，点击搜索即可自动连接。附近有多个盒子时，请仅给目标盒子通电。"
        }
    }

    private var linkSection: some View {
        ScrollView {
            VStack(spacing: 20) {
                Card(title: "连接盒子") {
                    Text(linkHint).font(.callout).foregroundStyle(Theme.textBody)
                        .fixedSize(horizontal: false, vertical: true)
                    if ble.state == .ready {
                        detailRow("设备", value: ble.deviceName.isEmpty ? "—" : ble.deviceName)
                        detailRow("固件版本", value: ble.firmwareVersion.isEmpty ? "未读取" : ble.firmwareVersion)
                    }
                    Button { ble.startScan() } label: {
                        HStack(spacing: 8) {
                            if connectionBusy { ProgressView().tint(.white) }
                            Text(connectionBusy ? ble.state.text : "搜索并自动连接")
                        }
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(connectionBusy || ble.state == .ready || otaBusy)
                    .accessibilityIdentifier("connection.search")
                    if ble.state == .unauthorized {
                        Button("打开系统设置") {
                            if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                        }.buttonStyle(SecondaryButtonStyle())
                    }
                    adaptiveActions {
                        Button(connectionBusy ? "取消连接" : "断开连接") { ble.disconnect() }
                            .disabled((ble.state != .ready && !connectionBusy) || otaBusy)
                        Button(engine.isReading ? "正在刷新…" : "刷新状态") {
                            Task { await engine.readState() }
                        }
                        .disabled(ble.state != .ready || deviceOperationBusy || otaBusy)
                    }
                    feedbackView(engine.stateFeedback, identifier: "connection.feedback")
                }
                Card(title: "使用须知") {
                    Text("操作前先停稳车辆、挂 P 档。刷写时保持 App 在前台，等待盒子完成并重连。")
                        .font(.callout).foregroundStyle(Theme.textBody)
                    DisclosureGroup("查看完整测试须知") { safetyDetails.padding(.top, 12) }
                        .font(.body).tint(Theme.accent)
                }
            }
            .padding(.horizontal, AppLayout.pageInset).padding(.bottom, 20)
        }
        .accessibilityIdentifier("connection.content")
    }

    private var safetyDetails: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("测试前必做：① 车辆停稳、挂 P 档、空载；② 选封闭场地或空旷路段，不要在公共道路或车流密集处测试；③ 车上不要坐人（尤其不要坐后排）；④ 先确认原厂功能与仪表显示一切正常，再逐项开启。")
            Text("测试中：① 一次只开一个功能，确认表现正常再开下一个；② 行车中禁止操作手机、禁止刷写固件，需要操作请先停车；③ 任何一步出现异常，立即停止测试，关闭对应开关并回退固件。")
            Text("红绿灯自动启停、绿灯续行等辅助驾驶实验功能，仅限在封闭场地内做功能验证。实际效果取决于固件与车辆条件。需要恢复官方原版时，使用官方 App 或官方小程序恢复原厂版本。")
            Text("建议每次测试前后记录一次车辆状态，便于核对仪表、报警与续航变化。")
        }
        .font(.callout).foregroundStyle(Theme.textBody)
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private func adaptiveActions<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        if typeSize.isAccessibilitySize {
            VStack(spacing: 8, content: content).buttonStyle(SecondaryButtonStyle())
        } else {
            HStack(spacing: 8, content: content).buttonStyle(SecondaryButtonStyle())
        }
    }

    // MARK: - Switches

    private var switchStateLabel: String {
        if ble.state != .ready { return "未连接" }
        if engine.isReading { return "正在读取" }
        return engine.status == nil ? "未读取" : "已读取"
    }

    private var switchesSection: some View {
        ScrollView {
            VStack(spacing: 16) {
                if ble.state != .ready {
                    Card(title: "先连接盒子") {
                        Text("连接并同步状态后，可以查看和调整已识别的功能。灰色横线表示状态未知。")
                            .font(.callout).foregroundStyle(Theme.textBody)
                        Button("前往连接") { tab = .link }.buttonStyle(PrimaryButtonStyle())
                    }
                }

                VStack(alignment: .leading, spacing: 16) {
                    HStack(alignment: .center, spacing: 12) {
                        Text("3. 辅助功能开关")
                            .font(.title3.weight(.bold)).foregroundStyle(Theme.text)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)
                        Spacer(minLength: 8)
                        Text(switchStateLabel)
                            .font(.footnote.weight(.semibold)).foregroundStyle(Theme.dim)
                            .padding(.horizontal, 12).padding(.vertical, 7)
                            .background(Capsule().fill(Theme.card2))
                            .overlay(Capsule().stroke(Theme.line, lineWidth: 1))
                            .accessibilityIdentifier("switch-state-badge")
                    }

                    Text("小特盒子原有功能不受影响；不同车型及车机软件版本可能存在差异，不保证所有车辆的功能均可用。")
                        .font(.callout.weight(.medium)).foregroundStyle(Theme.textBody)
                        .fixedSize(horizontal: false, vertical: true)

                    if typeSize.isAccessibilitySize {
                        VStack(spacing: 8) {
                            readSwitchesButton
                            allOffButton
                        }
                    } else {
                        HStack(spacing: 10) {
                            readSwitchesButton.layoutPriority(1)
                            allOffButton.frame(width: 132)
                        }
                    }

                    Text("读取状态后再调整开关；写入结果以小特盒子回读为准。")
                        .font(.footnote).foregroundStyle(Theme.dim)
                        .fixedSize(horizontal: false, vertical: true)
                    feedbackView(engine.stateFeedback, identifier: "switch-state-feedback")
                    feedbackView(engine.bulkSwitchFeedback, identifier: "switch-all-off-feedback")
                }
                .padding(AppLayout.cardInset)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.card))
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("switches.header-card")

                ForEach(Self.standardSwitchGroups) { group in
                    switchCard(group)
                }
                VStack(alignment: .leading, spacing: 12) {
                    Text("新增功能").font(.headline).foregroundStyle(Theme.text)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.horizontal, 4)
                    ForEach(Self.additionalSwitches) { item in
                        switchCard(SwitchGroup(main: item))
                    }
                    if ble.state == .ready { v3FirmwareControls }
                }
                Text("功能是否实际生效，取决于当前固件和车辆条件。状态已保存不代表已完成实车验证。")
                    .font(.footnote).foregroundStyle(Theme.dim)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 4)
            }
            .padding(.horizontal, AppLayout.pageInset).padding(.bottom, 20)
        }
        .accessibilityIdentifier("switches.content")
    }

    private var readSwitchesButton: some View {
        Button {
            Task { await engine.readState() }
        } label: {
            HStack(spacing: 8) {
                if engine.isReading { ProgressView().tint(.white).controlSize(.small) }
                Text(engine.isReading ? "正在读取…" : "读取当前开关")
            }
            .frame(maxWidth: .infinity, minHeight: AppLayout.minimumHitSize)
        }
        .buttonStyle(PrimaryButtonStyle())
        .disabled(ble.state != .ready || deviceOperationBusy || otaBusy)
        .accessibilityIdentifier("switch-state-refresh")
    }

    private var allOffButton: some View {
        Button {
            Task { await engine.allOff() }
        } label: {
            Text(engine.allOffBusy ? "正在关闭…" : "全部关闭")
                .frame(maxWidth: .infinity, minHeight: AppLayout.minimumHitSize)
        }
        .buttonStyle(DestructiveButtonStyle())
        .disabled(!engine.canEditRecognizedSwitches || deviceOperationBusy || otaBusy)
        .accessibilityIdentifier("switch-all-off")
    }

    private var v3FirmwareControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            adaptiveActions {
                if engine.v3FirmwareConfirmed {
                    Button("清除固件确认") { _ = engine.clearCurrentV3FirmwareConfirmation() }
                        .disabled(!engine.canEditRecognizedSwitches || deviceOperationBusy || otaBusy)
                        .accessibilityIdentifier("switch-v3-reset")
                } else {
                    Button("确认专属固件") { showV3FirmwareConfirmation = true }
                        .disabled(!engine.canEditRecognizedSwitches || deviceOperationBusy || otaBusy)
                        .accessibilityIdentifier("switch-v3-entry")
                }
            }
            Text(engine.v3FirmwareConfirmed ? "本次连接的专属固件类型已由你确认。"
                 : "EAP 与召唤需先确认盒子实际安装了专属固件；选择待刷文件不会确认设备能力。")
                .font(.footnote).foregroundStyle(Theme.dim)
        }
    }

    private func switchCard(_ group: SwitchGroup) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            switchRow(group.main)
            if !group.additions.isEmpty {
                VStack(alignment: .leading, spacing: 16) {
                    ForEach(group.additions) { item in
                        VStack(alignment: .leading, spacing: 12) {
                            Divider().overlay(Theme.line)
                            switchRow(item, isAdditional: true)
                        }
                    }
                }
                .padding(.leading, 12)
                .overlay(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 1).fill(Theme.line).frame(width: 2)
                        .accessibilityHidden(true)
                }
                .padding(.leading, typeSize.isAccessibilitySize ? 4 : 8)
                Text("附加设置分别保存，切换时仅修改当前项。")
                    .font(.footnote).foregroundStyle(Theme.dim)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(AppLayout.cardInset)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.card))
        .accessibilityIdentifier("switch-card-\(group.id)")
    }

    private func switchRow(_ item: SwitchItem, isAdditional: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if isAdditional {
                Text("附加设置").font(.footnote.weight(.medium)).foregroundStyle(Theme.dim)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if typeSize >= .xxxLarge {
                VStack(alignment: .leading, spacing: 8) {
                    switchTitle(item)
                    switchControl(item).frame(maxWidth: .infinity, alignment: .trailing)
                }
            } else {
                HStack(alignment: .center, spacing: 12) {
                    switchTitle(item)
                    Spacer(minLength: 0)
                    switchControl(item)
                }
            }
            Text(item.description).font(.footnote).foregroundStyle(Theme.dim)
                .fixedSize(horizontal: false, vertical: true)
            if item.specialFirmware && !engine.v3FirmwareConfirmed {
                StatusLabel(text: "需确认当前固件", symbol: "info.circle", color: Theme.dim)
            }
            feedbackView(engine.switchFeedback[item.id] ?? .idle,
                         identifier: "switch-feedback-\(item.id)")
        }
        .accessibilityElement(children: .contain)
    }

    private func switchTitle(_ item: SwitchItem) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(item.label).font(.body.weight(.semibold)).foregroundStyle(Theme.text)
                .fixedSize(horizontal: false, vertical: true)
            if item.experimental {
                Text("实验性").font(.footnote.weight(.medium)).foregroundStyle(Theme.warn)
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(Capsule().fill(Theme.warnBg))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder private func switchControl(_ item: SwitchItem) -> some View {
        if let value = engine.recognizedSwitchValue(item.id) {
            Toggle(item.label, isOn: Binding(get: { value }, set: { requested in
                guard requested != value else { return }
                Task { await engine.toggle(item.id) }
            }))
            .labelsHidden().tint(Theme.accent)
            .disabled(!engine.canEditRecognizedSwitches || deviceOperationBusy || otaBusy)
            .frame(minWidth: 52, minHeight: AppLayout.minimumHitSize)
            .accessibilityLabel(item.label)
            .accessibilityHint("仅修改此项，结果以盒子回读为准")
            .accessibilityIdentifier("feature-switch-\(item.id)")
        } else {
            Text("—").font(.body.weight(.medium)).foregroundStyle(Theme.dim)
                .frame(width: 52, height: AppLayout.minimumHitSize)
                .background(Capsule().fill(Theme.card2))
                .accessibilityLabel("\(item.label)，状态未知")
                .accessibilityIdentifier("feature-switch-\(item.id)")
        }
    }

    @ViewBuilder private func feedbackView(_ feedback: XiaoteBoxEngine.OperationFeedback,
                                          identifier: String) -> some View {
        if let message = feedback.message {
            HStack(alignment: .top, spacing: 8) {
                switch feedback {
                case .working: ProgressView().controlSize(.small)
                case .success: Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.ok)
                case .failure: Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.err)
                case .idle: EmptyView()
                }
                Text(message).fixedSize(horizontal: false, vertical: true)
            }
            .font(.footnote)
            .foregroundStyle(feedback.isFailure ? Theme.err : Theme.dim)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(identifier)
        }
    }

    // MARK: - Firmware page

    private var firmwareSection: some View {
        GeometryReader { geometry in
            let compact = typeSize >= .xxxLarge || geometry.size.height < 650 || geometry.size.width < 350
            VStack(spacing: 12) {
                if compact {
                    ScrollView {
                        VStack(spacing: 16) {
                            firmwareSummary
                            firmwareOperations
                            flashWarning
                        }
                        .padding(.bottom, 8)
                    }
                    .accessibilityIdentifier("firmware.content")
                } else {
                    firmwareSummary
                    ScrollView { firmwareOperations.padding(.bottom, 8) }
                        .accessibilityIdentifier("firmware.content")
                    flashWarning
                }
            }
            .padding(.horizontal, AppLayout.pageInset).padding(.bottom, 12)
        }
    }

    private var firmwareSummary: some View {
        let firmware = engine.selectedFirmware
        let result = firmware.map { preflight($0) } ?? FwPreflight()
        return Card(title: "当前固件", badge: firmware == nil ? nil : result.verdict) {
            Button { scanLocalFirmware(); localDeleteMessage = ""; present(.selection) } label: {
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(firmware.map { fwRowText($0).title } ?? "选择一个固件")
                            .font(.body.weight(.semibold)).foregroundStyle(Theme.text)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(firmware.map { "\(fwGroupTitle($0)) · \($0.size.formatted()) 字节" }
                             ?? "内置固件离线可用，也可以导入本地文件。")
                            .font(.footnote).foregroundStyle(Theme.dim)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.up.chevron.down").font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.accent).padding(.top, 4)
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            }
            .buttonStyle(RowButtonStyle())
            .disabled(otaBusy)
            .accessibilityLabel(firmware.map { "当前固件：\($0.url?.lastPathComponent ?? $0.id)，\(fwRowText($0).title)" } ?? "选择固件")
            .accessibilityHint("打开内置固件和本机文件列表")
            .accessibilityIdentifier("firmware.trigger.selection")
        }
    }

    private var firmwareOperations: some View {
        let firmware = engine.selectedFirmware
        let result = firmware.map { preflight($0) } ?? FwPreflight()
        return Card(title: otaBusy ? "正在刷写" : "刷写准备", badge: otaStatusText) {
            Button { present(.preflight) } label: {
                disclosureRow("预检与固件说明",
                              detail: firmware == nil ? "选择固件后自动检查，离线可用"
                                  : (result.ok ? "结构预检通过，请核对车辆与固件适配" : result.verdict),
                              symbol: result.ok ? "checkmark.shield" : "doc.text.magnifyingglass")
            }
            .buttonStyle(RowButtonStyle())
            .accessibilityIdentifier("firmware.trigger.preflight")
            if firmware != nil && !result.ok {
                runtimeLogShortcut("查看预检记录", identifier: "firmware.preflight.view-logs")
            }
            Divider().overlay(Theme.line)
            Button { present(.options) } label: {
                disclosureRow("刷写参数", detail: "每包重试 \(engine.flashRetries) 次 · 包间延时 \(engine.flashGapMs) ms",
                              symbol: "slider.horizontal.3")
            }
            .buttonStyle(RowButtonStyle()).disabled(otaBusy)
            .accessibilityIdentifier("firmware.trigger.options")
            Button { present(.file) } label: {
                Label("导入固件文件", systemImage: "doc.badge.plus")
            }
            .buttonStyle(SecondaryButtonStyle()).disabled(otaBusy)
            .accessibilityIdentifier("firmware.import")
            Divider().overlay(Theme.line)
            if !engine.otaMessage.isEmpty {
                StatusLabel(text: engine.otaMessage,
                            symbol: engine.otaFailed ? "exclamationmark.triangle.fill" : "info.circle",
                            color: engine.otaFailed ? Theme.err : Theme.textBody)
                    .accessibilityIdentifier("firmware.result")
                if engine.otaFailed {
                    runtimeLogShortcut("查看运行日志", identifier: "firmware.view-logs")
                }
            }
            if otaBusy {
                ProgressView(value: engine.otaProgress).tint(Theme.accent)
                    .accessibilityLabel("固件刷写进度")
            }
            Toggle(isOn: $flashAgree) {
                Text("我已核对固件与车辆适配，知晓中途断电需要重新恢复固件。")
                    .font(.callout).foregroundStyle(Theme.textBody)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .tint(Theme.accent).disabled(otaBusy)
            .accessibilityIdentifier("firmware.consent")
            Button { Task { await engine.flash() } } label: {
                HStack(spacing: 8) {
                    if otaBusy { ProgressView().tint(.white) }
                    Text(otaBusy ? otaStatusText : "开始刷写")
                }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(fwBlockReason != nil)
            .accessibilityIdentifier("firmware.start")
            if let reason = fwBlockReason {
                Text(reason).font(.footnote).foregroundStyle(Theme.dim)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("firmware.block-reason")
            }
            Text("刷写时保持前台。完成后盒子会重启并短暂断开，App 将自动重连并刷新状态。")
                .font(.footnote).foregroundStyle(Theme.dim)
        }
    }

    private func runtimeLogShortcut(_ title: String, identifier: String) -> some View {
        Button {
            showRuntimeLogsFromContext()
        } label: {
            Label(title, systemImage: "list.bullet.rectangle")
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        }
        .buttonStyle(RowButtonStyle())
        .foregroundStyle(Theme.accent)
        .accessibilityIdentifier(identifier)
    }

    private func showRuntimeLogsFromContext() {
        hasCopiedLog = false
        followLog = true
        logExplicitPause = false
        logUserDragging = false
        if tab == .log {
            logScrollRequest += 1
            logDetailPresented = true
        } else {
            openLogAfterTabChange = true
            tab = .log
        }
    }

    private var flashWarning: some View {
        Label("刷写期间不支持中止 —— 中途断电或退出会写坏固件。请保持前台等它跑完。",
              systemImage: "exclamationmark.triangle.fill")
            .font(.footnote).foregroundStyle(Theme.warn)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier("firmware.warning")
    }

    private var fwBlockReason: String? {
        if otaBusy { return "正在刷写，请等待完成。" }
        if engine.isFinishingFlash { return "正在刷新设备状态…" }
        if ble.state != .ready { return "先连接盒子，再开始刷写。" }
        if deviceOperationBusy { return "正在读取或保存设置，请等待完成。" }
        guard let firmware = engine.selectedFirmware else { return "请先选择固件。" }
        if !preflight(firmware).ok { return "预检未通过，请查看详情或更换固件。" }
        if !flashAgree { return "请先核对适配并确认刷写须知。" }
        return nil
    }

    private var otaStatusText: String {
        switch engine.otaState {
        case .idle: return engine.otaFailed ? "上次未完成" : "待刷写"
        case .enteringOTA: return "准备刷写"
        case .flashing: return "刷写中 \(Int(engine.otaProgress * 100))%"
        case .verifying: return "正在校验"
        case .rebooting: return "等待重启"
        case .recovering: return "请查看结果"
        }
    }

    private func disclosureRow(_ title: String, detail: String, symbol: String) -> some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: symbol).font(.body).foregroundStyle(Theme.dim)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.body.weight(.medium)).foregroundStyle(Theme.text)
                Text(detail).font(.footnote).foregroundStyle(Theme.dim)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.accent).accessibilityHidden(true)
        }
        .frame(minHeight: 44)
    }

    // MARK: - One system sheet at a time

    private func present(_ route: SheetRoute) {
        if sheet != nil {
            pendingSheet = route
            sheet = nil
        } else {
            sheet = route
        }
    }

    private func sheetDidDismiss() {
        if let next = pendingSheet {
            pendingSheet = nil
            sheet = next
        }
    }

    @ViewBuilder private func sheetContent(_ route: SheetRoute) -> some View {
        switch route {
        case .file:
            DocumentPicker { urls in
                sheet = nil
                if let url = urls.first { load(url) }
            }
        case .share:
            if let shareURL { ShareSheet(items: [shareURL]) }
        case .selection, .preflight, .options:
            NavigationView {
                ScrollView {
                    Group {
                        switch route {
                        case .selection: fwSelectionContent
                        case .preflight: fwPreflightDetails
                        case .options: fwOptionsDetails
                        default: EmptyView()
                        }
                    }
                    .padding(20).frame(maxWidth: AppLayout.maximumWidth, alignment: .leading)
                    .frame(maxWidth: .infinity, alignment: .center)
                }
                .background(Theme.card)
                .accessibilityIdentifier("firmware.popup.\(route.rawValue)")
                .navigationTitle(route.title).navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("关闭") { sheet = nil }
                            .accessibilityIdentifier("firmware.popup.close.\(route.rawValue)")
                    }
                }
            }
            .navigationViewStyle(.stack)
            .modifier(SheetSizing(fullHeight: route != .options || typeSize.isAccessibilitySize))
        }
    }

    private var fwPreflightDetails: some View {
        VStack(alignment: .leading, spacing: 20) {
            if let firmware = engine.selectedFirmware {
                let result = preflight(firmware)
                StatusLabel(text: result.verdict,
                            symbol: result.ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill",
                            color: result.ok ? Theme.ok : Theme.err)
                detailRow("文件名", value: firmware.url?.lastPathComponent ?? firmware.label)
                detailRow("大小", value: result.sizeText)
                detailRow("头长字段", value: result.lenText, good: result.lenOK)
                detailRow("完整性值", value: result.md5Text, good: result.md5OK)
                detailRow("CRC32", value: result.crcText, good: result.crcOK)
                detailRow("向量表", value: result.vectorText, good: result.vectorOK)
                detailRow("版本串", value: result.verText)
                if !firmware.note.isEmpty {
                    Divider().overlay(Theme.line)
                    Text("固件说明").font(.headline).foregroundStyle(Theme.text)
                        .accessibilityAddTraits(.isHeader)
                    Text(firmware.note).font(.body).foregroundStyle(Theme.textBody)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                        .accessibilityIdentifier("firmware.preflight.notes")
                }
            } else {
                Text("先选择一个内置固件或导入本地文件，即可离线查看预检和说明。")
                    .font(.body).foregroundStyle(Theme.textBody)
            }
        }
    }

    private var fwOptionsDetails: some View {
        VStack(alignment: .leading, spacing: 24) {
            Stepper(value: $engine.flashRetries, in: 1...20) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("每包重试").font(.body)
                    Text("\(engine.flashRetries) 次").font(.callout.monospacedDigit()).foregroundStyle(Theme.dim)
                }
            }
            .accessibilityIdentifier("firmware.retries")
            .accessibilityValue("\(engine.flashRetries) 次")
            Stepper(value: $engine.flashGapMs, in: 0...500) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("包间延时").font(.body)
                    Text("\(engine.flashGapMs) ms").font(.callout.monospacedDigit()).foregroundStyle(Theme.dim)
                }
            }
            .accessibilityIdentifier("firmware.gap")
            .accessibilityValue("\(engine.flashGapMs) ms")
            Text("丢包较多时，可尝试将包间延时调至 10–20 ms。增加重试次数会延长失败前的等待时间。修改即时保留。")
                .font(.callout).foregroundStyle(Theme.dim)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(Theme.text)
        .disabled(otaBusy)
    }

    private var fwSelectionContent: some View {
        VStack(alignment: .leading, spacing: 24) {
            if !localFirmware.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    sectionHeading("本机文件")
                    Text("点右侧垃圾桶可把导入的文件从手机里删掉。")
                        .font(.footnote).foregroundStyle(Theme.dim)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(localFirmware, id: \.self) { url in
                        HStack(spacing: 4) {
                            Button { load(url); sheet = nil } label: {
                                Label(url.lastPathComponent, systemImage: "doc")
                                    .font(.body).foregroundStyle(Theme.textBody)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            }
                            .buttonStyle(RowButtonStyle())
                            .accessibilityIdentifier("firmware.local.\(url.lastPathComponent)")
                            Button { localDeleteTarget = url } label: {
                                Image(systemName: "trash")
                                    .font(.body)
                                    .foregroundStyle(Theme.err)
                                    .frame(width: 44, height: 44)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .disabled(otaBusy)
                            .accessibilityLabel("删除本机文件")
                            .accessibilityValue(url.lastPathComponent)
                            .accessibilityHint("从手机里删除这个导入的固件文件")
                            .accessibilityIdentifier("firmware.local.delete.\(url.lastPathComponent)")
                        }
                        Divider().overlay(Theme.line)
                    }
                }
            }
            if !localDeleteMessage.isEmpty {
                Text(localDeleteMessage)
                    .font(.footnote).foregroundStyle(Theme.dim)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("firmware.local.delete-result")
            }
            ForEach(fwSections, id: \.title) { group in
                VStack(alignment: .leading, spacing: 12) {
                    sectionHeading(group.title)
                    ForEach(group.items) { firmware in
                        Button {
                            engine.selectBundled(id: firmware.id)
                            sheet = nil
                        } label: { firmwareRow(firmware) }
                        .buttonStyle(RowButtonStyle())
                        .accessibilityIdentifier("firmware.choice.\(firmware.id)")
                        .accessibilityAddTraits(engine.selectedFirmware?.id == firmware.id ? .isSelected : [])
                        Divider().overlay(Theme.line)
                    }
                }
            }
            Text("共 \(engine.bundledFirmware.count) 个内置固件，结构预检通过 \(engine.bundledVerified) 个。选择一项即可返回，之后仍需核对车辆适配。")
                .font(.footnote).foregroundStyle(Theme.dim)
                .fixedSize(horizontal: false, vertical: true)
        }
        .confirmationDialog("删除本机固件文件？", isPresented: deleteDialogPresented,
                            titleVisibility: .visible) {
            Button("删除", role: .destructive) {
                if let url = localDeleteTarget { deleteLocalFirmware(url) }
                localDeleteTarget = nil
            }
            .accessibilityIdentifier("firmware.local.delete.confirm")
            Button("取消", role: .cancel) { localDeleteTarget = nil }
        } message: {
            Text(localDeleteTarget.map { "将从手机里删除 \($0.lastPathComponent)，App 列表会立即刷新。已导入到「文件」App 其他位置的原件不受影响。" } ?? "")
        }
        .alert("删除未完成", isPresented: $showLocalDeleteError) {
            Button("知道了", role: .cancel) {}
        } message: { Text(localDeleteErrorMessage) }
    }

    private var deleteDialogPresented: Binding<Bool> {
        Binding(get: { localDeleteTarget != nil },
                set: { if !$0 { localDeleteTarget = nil } })
    }

    private func firmwareRow(_ firmware: XiaoteBoxEngine.Firmware) -> some View {
        let selected = engine.selectedFirmware?.id == firmware.id
        let parsed = fwRowText(firmware)
        return HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                Text(parsed.title).font(.body.weight(selected ? .semibold : .regular)).foregroundStyle(Theme.text)
                if !parsed.sub.isEmpty { Text(parsed.sub).font(.footnote).foregroundStyle(Theme.dim) }
                if !preflight(firmware).ok {
                    StatusLabel(text: preflight(firmware).verdict,
                                symbol: "exclamationmark.triangle", color: Theme.err)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                .font(.title3).foregroundStyle(selected ? Theme.accent : Theme.dim)
                .accessibilityHidden(true)
        }
        .frame(minHeight: 44).padding(.vertical, 4)
    }

    private func detailRow(_ title: String, value: String, good: Bool? = nil) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.footnote).foregroundStyle(Theme.dim)
            Text(value).font(.body.monospaced())
                .foregroundStyle(good.map { $0 ? Theme.ok : Theme.err } ?? Theme.textBody)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func sectionHeading(_ title: String) -> some View {
        Text(title).font(.headline).foregroundStyle(Theme.text)
            .fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
    }
    /// 固件预检结果：镜像站「3 · 选择固件」那六行，全部离线算，不连盒子也能出结果
    private struct FwPreflight {
        var sizeText = "—"
        var lenText = "—"
        var md5Text = "—"
        var crcText = "—"
        var vectorText = "—"
        var verText = "—"
        var lenOK = false
        var md5OK = false
        var crcOK = false
        var vectorOK = false
        var verdict = "未选固件"
        var ok = false
    }

    private func preflightKey(_ fw: XiaoteBoxEngine.Firmware) -> String {
        fw.url?.absoluteString ?? fw.id
    }

    private func cachePreflight(_ fw: XiaoteBoxEngine.Firmware) {
        preflightCache[preflightKey(fw)] = calculatePreflight(fw)
    }

    private func preflight(_ fw: XiaoteBoxEngine.Firmware) -> FwPreflight {
        preflightCache[preflightKey(fw)] ?? calculatePreflight(fw)
    }

    // 预检只在载入 / 更换文件时重新算，避免每条 BLE 日志都触发整包 CRC 运算。
    private func calculatePreflight(_ fw: XiaoteBoxEngine.Firmware) -> FwPreflight {
        var r = FwPreflight()
        let d = fw.data
        let info = XTCrc32.info(d)
        let meta = XTFirmwareCatalog.meta(id: fw.id)

        r.sizeText = "\(d.count) 字节（\(info.totalNumber) 包 × \(info.packetLength)B）"

        // 0x08000258：映像总长度（u16 小端）。设备在最后一包拿它跟 OTA 申报长度比对，
        // 不一致就报「包 #N 连续失败」并断开。
        if d.count >= 0x25A {
            let hdrLen = Int(d[0x258]) | Int(d[0x259]) << 8
            r.lenOK = (hdrLen == d.count)
            r.lenText = "\(hdrLen) / 实际 \(d.count)"
                + (r.lenOK ? "  ✓ 一致" : "  ✗ 不一致，刷到末包会失败")
        } else {
            r.lenText = "✗ 文件太短，读不到 0x259"
        }

        // 0x025A..0x0269：整固件 MD5[8:24] 大写。bootloader 在末包校验，不符直接复位断开。
        let stored = fw.md5t
        if let want = meta?.md5t, !want.isEmpty {
            r.md5OK = stored.uppercased() == want.uppercased()
            r.md5Text = stored + (r.md5OK ? "  ✓ 一致" : "  ✗ 清单为 \(want)")
        } else {
            r.md5OK = stored.count == 16 && stored.allSatisfy { $0.isHexDigit }
            r.md5Text = stored + (r.md5OK ? "  （外部文件，仅格式校验）" : "  ✗ 不是 16 位十六进制")
        }

        if let want = meta?.crcHex, !want.isEmpty {
            r.crcOK = fw.crcHex.uppercased() == want.uppercased()
            r.crcText = "0x" + fw.crcHex + (r.crcOK ? "  ✓ 与清单一致" : "  ✗ 清单为 0x\(want.uppercased())")
        } else {
            r.crcOK = true
            r.crcText = "0x" + fw.crcHex + "  （外部文件，本地计算）"
        }

        if d.count >= 8 {
            let sp = UInt32(d[0]) | UInt32(d[1]) << 8 | UInt32(d[2]) << 16 | UInt32(d[3]) << 24
            let pc = UInt32(d[4]) | UInt32(d[5]) << 8 | UInt32(d[6]) << 16 | UInt32(d[7]) << 24
            r.vectorOK = (pc & 1) == 1
            r.vectorText = String(format: "SP=0x%08X  Reset=0x%08X", sp, pc)
                + (r.vectorOK ? "（Thumb）" : "（⚠ 不是有效 Thumb 地址）")
        } else {
            r.vectorText = "✗ 文件太短"
        }

        r.verText = (fw.version.isEmpty || fw.version == "—") ? "（未检出）" : fw.version

        r.ok = r.lenOK && r.md5OK && r.crcOK && r.vectorOK
        if r.ok {
            r.verdict = "预检通过"
        } else if !r.crcOK {
            r.verdict = "CRC 不符"
        } else if !r.lenOK {
            r.verdict = "头长字段不符"
        } else if !r.md5OK {
            r.verdict = "完整性值不符"
        } else {
            r.verdict = "向量表异常"
        }
        return r
    }

    private struct FwGroup { let title: String; let items: [XiaoteBoxEngine.Firmware] }

    private static let fwGroupOrder = ["★ 推荐先用", "实验版·表盘兼容",
                                      "V-R4 系（不连官方表盘）", "测试版 V3 / V1", "官方与回退"]

    private var fwTotalBytes: Int { engine.bundledFirmware.reduce(0) { $0 + $1.size } }

    private func fwGroupTitle(_ fw: XiaoteBoxEngine.Firmware) -> String {
        let id = fw.id
        if id.contains("_1130_eap331") { return "测试版 V3 / V1" }
        if id.contains("_rollback") || id.hasPrefix("A1_stock") { return "官方与回退" }
        if id.contains("vr4e") { return "V-R4 系（不连官方表盘）" }
        if id.contains("_eap") || id.contains("_autopark") { return "实验版·表盘兼容" }
        return "★ 推荐先用"
    }

    private var fwSections: [FwGroup] {
        var buckets: [String: [XiaoteBoxEngine.Firmware]] = [:]
        for fw in engine.bundledFirmware { buckets[fwGroupTitle(fw), default: []].append(fw) }
        return Self.fwGroupOrder.compactMap { title in
            buckets[title].map { FwGroup(title: title, items: $0) }
        }
    }

    private var fwFooter: String {
        let n = engine.bundledFirmware.count
        let v = engine.bundledVerified
        let check = v == n ? "全部预检通过（长度 / CRC32 / md5t）"
                           : "预检通过 \(v)/\(n)，不一致项可前往「诊断」查看运行日志"
        return "共 \(fwTotalBytes) 字节 · \(n) 个\(check)"
    }

    private var fwBadge: String {
        guard !engine.bundledFirmware.isEmpty else { return "未载入" }
        return "\(engine.bundledFirmware.count) 个 · \(fwSections.count) 类"
    }

    /// 把长标签拆成「短名 + 一行要点」：
    /// 「★★ 解锁版·新版稳定（无需激活｜3/Y｜官方表盘兼容｜AP自动变道+红绿灯）」
    ///   → (解锁版·新版稳定, 无需激活 · 3/Y · 官方表盘兼容 · AP自动变道+红绿灯)
    private func fwShortLabel(_ label: String) -> (title: String, sub: String) {
        var head = label
        var tail = ""
        if let i = label.firstIndex(of: "（") ?? label.firstIndex(of: "(") {
            head = String(label[..<i])
            let rest = label[label.index(after: i)...]
            tail = (rest.hasSuffix("）") || rest.hasSuffix(")")) ? String(rest.dropLast()) : String(rest)
        }
        head = head.replacingOccurrences(of: "★★ ", with: "")
                   .replacingOccurrences(of: "★ ", with: "")
        let sub = tail.split(separator: "｜")
            .map { seg -> String in
                // 有的标签把右括号收在第一段里（「（无需激活）｜3/Y｜…」），逐段剥掉
                var t = String(seg).trimmingCharacters(in: .whitespaces)
                while t.hasSuffix("）") || t.hasSuffix(")") { t = String(t.dropLast()) }
                return t.trimmingCharacters(in: .whitespaces)
            }
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
        return (head, sub)
    }

    /// 标签里没有括号说明时（三个 V3 / V1），用 id 补一行短要点
    private func fwRowText(_ fw: XiaoteBoxEngine.Firmware) -> (title: String, sub: String) {
        var r = fwShortLabel(fw.label)
        guard r.sub.isEmpty else { return r }
        if fw.id.contains("eap331") {
            var bits = ["EAP331 实验位", "持久化"]
            if fw.id.contains("nolog") { bits.append("不写调试日志") } else { bits.append("带调试日志通道") }
            if fw.id.hasSuffix("_nolog_persist") { bits.append("未带 gog 修正") }
            r.sub = bits.joined(separator: " · ")
        }
        return r
    }


    // MARK: - Runtime logs

    private var extremeLogType: Bool { typeSize >= .accessibility4 }

    private var logDisclosure: some View {
        let latest = ble.logStore.entries.last
        let count = ble.logStore.entries.count
        let message = latest?.message ?? "连接盒子后，这里会记录连接、操作结果和异常。"
        return Card(title: "运行日志", badge: count == 0 ? "暂无记录" : "\(count) 条") {
            Button {
                openRuntimeLogFromDiagnostic()
            } label: {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        if let latest {
                            Text(latest.timeText).font(.caption.monospacedDigit()).foregroundStyle(Theme.dim)
                            Label(latest.level.rawValue, systemImage: logLevelStyle(latest.level).symbol)
                                .font(.caption).foregroundStyle(logLevelStyle(latest.level).color)
                            if latest.repetitions > 1 {
                                Text("×\(latest.repetitions)").font(.caption).foregroundStyle(Theme.dim)
                            }
                        } else {
                            Text("最近事件").font(.footnote).foregroundStyle(Theme.dim)
                        }
                        Spacer(minLength: 8)
                        HStack(spacing: 4) {
                            Text("查看")
                            Image(systemName: "chevron.right")
                        }
                        .font(.footnote.weight(.medium)).foregroundStyle(Theme.accent)
                    }
                    Text(message).font(.callout).foregroundStyle(Theme.textBody)
                        .lineLimit(typeSize.isAccessibilitySize ? 3 : 2)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("log.preview.message")
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            }
            .buttonStyle(RowButtonStyle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("运行日志，最新：\(message)")
            .accessibilityValue("关键事件 \(count) 条，查看全部")
            .accessibilityHint("打开完整运行日志")
            .accessibilityIdentifier("log.disclosure")
        }
    }

    private func openRuntimeLogFromDiagnostic() {
        hasCopiedLog = false
        followLog = true
        logExplicitPause = false
        logUserDragging = false
        logScrollRequest += 1
        logDetailPresented = true
    }

    private func closeRuntimeLog() {
        logDetailPresented = false
        hasCopiedLog = false
        logUserDragging = false
    }

    private func logPanel(active: Bool) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("关键事件 · \(ble.logStore.entries.count) 条")
                        .font(.footnote).foregroundStyle(Theme.dim)
                    Text("原始记录 · \(min(200, ble.logStore.diagnosticLines.count)) 条")
                        .font(.caption).foregroundStyle(Theme.dim)
                }
                Spacer(minLength: 0)
                if extremeLogType {
                    Menu {
                        Button { exportLog() } label: { Label("导出", systemImage: "square.and.arrow.up") }
                            .accessibilityLabel("导出诊断日志")
                            .accessibilityIdentifier("log.export")
                        Button { copyLog() } label: { Label(hasCopiedLog ? "已复制" : "复制日志", systemImage: "doc.on.doc") }
                            .accessibilityLabel("复制日志")
                            .accessibilityValue(hasCopiedLog ? "已复制" : "尚未复制")
                            .accessibilityIdentifier("log.copy")
                    } label: {
                        Image(systemName: "ellipsis.circle").font(.body).frame(minWidth: 44, minHeight: 44)
                    }
                    .accessibilityLabel("日志操作")
                    .accessibilityIdentifier("log.actions")
                }
            }
            .accessibilityIdentifier("log.panel.header")
            Picker("日志显示方式", selection: $logMode) {
                ForEach(LogDisplayMode.allCases) { mode in Text(mode.rawValue).tag(mode) }
            }
            .pickerStyle(.segmented).frame(minHeight: 44)
            .accessibilityIdentifier("log.mode")
            .onChange(of: logMode) { _ in
                logExplicitPause = false
                followLog = true
                logScrollRequest += 1
            }
            HStack(spacing: 8) {
                Button {
                    followLog.toggle()
                    logExplicitPause = !followLog
                    if followLog { logScrollRequest += 1 }
                } label: {
                    Label(followLog ? "暂停跟随" : "继续跟随",
                          systemImage: followLog ? "pause.circle" : "play.circle")
                        .font(.footnote.weight(.medium)).frame(minHeight: 44)
                }
                .buttonStyle(RowButtonStyle()).foregroundStyle(Theme.accent)
                .accessibilityIdentifier("log.follow")
                .accessibilityValue(followLog ? "跟随最新" : "已暂停")
                Spacer(minLength: 0)
                if !followLog && !extremeLogType {
                    Button {
                        logExplicitPause = false
                        followLog = true
                        logScrollRequest += 1
                    } label: {
                        Label("最新", systemImage: "arrow.down.to.line")
                            .font(.footnote.weight(.medium)).frame(minWidth: 44, minHeight: 44)
                    }
                    .buttonStyle(RowButtonStyle()).foregroundStyle(Theme.accent)
                    .accessibilityIdentifier("log.latest")
                }
            }
            if otaBusy {
                ProgressView(value: engine.otaProgress).tint(Theme.accent)
                    .accessibilityLabel("固件刷写进度")
            }
            logTimeline(active: active).frame(minHeight: 60, maxHeight: .infinity)
            if !extremeLogType {
                adaptiveActions {
                    Button { exportLog() } label: { Label("导出", systemImage: "square.and.arrow.up") }
                        .accessibilityLabel("导出诊断日志").accessibilityIdentifier("log.export")
                    Button { copyLog() } label: {
                        Label(hasCopiedLog ? "已复制" : "复制", systemImage: "doc.on.doc")
                    }
                    .accessibilityLabel("复制日志")
                    .accessibilityValue(hasCopiedLog ? "已复制" : "尚未复制")
                    .accessibilityHint("复制完整中文摘要和原始诊断记录")
                    .accessibilityIdentifier("log.copy")
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("log.panel")
        .accessibilityAction(.escape) { closeRuntimeLog() }
        .onAppear { if active { logScrollRequest += 1 } }
        .onChange(of: active) { visible in
            if visible { logScrollRequest += 1 }
        }
    }

    private func logTimeline(active: Bool) -> some View {
        let diagnosticLines = logMode == .detailed ? Array(ble.logStore.diagnosticLines.suffix(200)) : []
        return GeometryReader { viewport in
            ScrollViewReader { reader in
                ScrollView(.vertical, showsIndicators: true) {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        if logMode == .summary {
                            if ble.logStore.entries.isEmpty {
                                Text("暂无关键事件。连接盒子后，这里会记录连接、操作结果和异常。")
                                    .font(.body).foregroundStyle(Theme.dim)
                            }
                            ForEach(ble.logStore.entries) { entry in logSummaryRow(entry) }
                        } else if diagnosticLines.isEmpty {
                            Text("暂无原始数据。连接后可查看收发记录。")
                                .font(.body).foregroundStyle(Theme.dim)
                        } else {
                            ForEach(Array(diagnosticLines.enumerated()), id: \.offset) { _, line in
                                Text(line).font(.callout.monospaced()).foregroundStyle(Theme.textBody)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                        Color.clear.frame(height: 1).id("log-tail")
                            .background(GeometryReader { tail in
                                Color.clear.preference(key: LogTailPositionKey.self,
                                                       value: tail.frame(in: .named("log.viewport")).maxY)
                            })
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.trailing, 4).textSelection(.enabled)
                }
                .coordinateSpace(name: "log.viewport")
                .accessibilityIdentifier(logMode == .summary ? "log.summary.list" : "log.detail.list")
                .simultaneousGesture(DragGesture(minimumDistance: 8)
                    .onChanged { _ in
                        logUserDragging = true
                        logExplicitPause = false
                        followLog = false
                    }
                    .onEnded { _ in
                        logUserDragging = false
                        if logTailVisible { followLog = true }
                    })
                .onPreferenceChange(LogTailPositionKey.self) { position in
                    guard active else { return }
                    logTailVisible = position >= 0 && position <= viewport.size.height + 12
                    if logTailVisible && !logUserDragging && !logExplicitPause { followLog = true }
                }
                .onAppear { if active { scrollLogToTail(reader) } }
                .onChange(of: ble.logStore.summaryRevision) { _ in
                    if active && logMode == .summary { scrollLogToTail(reader) }
                }
                .onChange(of: ble.logStore.diagnosticLines.last) { _ in
                    if active && logMode == .detailed { scrollLogToTail(reader) }
                }
                .onChange(of: logScrollRequest) { _ in if active { scrollLogToTail(reader) } }
                .onChange(of: active) { visible in if visible { scrollLogToTail(reader) } }
            }
        }
    }

    private func scrollLogToTail(_ reader: ScrollViewProxy) {
        guard logDetailPresented && followLog else { return }
        DispatchQueue.main.async {
            guard logDetailPresented && followLog else { return }
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) { reader.scrollTo("log-tail", anchor: .bottom) }
        }
    }

    private func logSummaryRow(_ entry: XTLogEntry) -> some View {
        let style = logLevelStyle(entry.level)
        return VStack(alignment: .leading, spacing: 8) {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) {
                    Text(entry.timeText).font(.caption.monospacedDigit()).foregroundStyle(Theme.dim)
                    Label(entry.level.rawValue, systemImage: style.symbol).font(.footnote).foregroundStyle(style.color)
                }
            } else {
                HStack(spacing: 10) {
                    Text(entry.timeText).font(.caption.monospacedDigit()).foregroundStyle(Theme.dim)
                    Label(entry.level.rawValue, systemImage: style.symbol).font(.caption).foregroundStyle(style.color)
                }
            }
            Text(entry.message).font(.callout).foregroundStyle(Theme.textBody)
                .fixedSize(horizontal: false, vertical: true)
            if entry.repetitions > 1 {
                Text("已重复 \(entry.repetitions) 次").font(.caption).foregroundStyle(Theme.dim)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 10).fill(style.background))
        .accessibilityElement(children: .combine)
    }

    private func logLevelStyle(_ level: XTLogLevel) -> (symbol: String, color: Color, background: Color) {
        switch level {
        case .info: return ("info.circle", Theme.dim, Theme.card2)
        case .success: return ("checkmark.circle", Theme.ok, Theme.card2)
        case .warning: return ("exclamationmark.triangle.fill", Theme.warn, Theme.warnBg)
        case .error: return ("xmark.octagon.fill", Theme.err, Theme.errBg)
        }
    }

    // MARK: - Diagnostics

    private var diagnosticsSection: some View {
        ScrollView {
            VStack(spacing: 20) {
                Card(title: "盒子回报") {
                    Text("只显示已经读到的数据；“未读取”不代表设备异常。")
                        .font(.callout).foregroundStyle(Theme.dim)
                    detailRow("连接状态", value: ble.state.text)
                    detailRow("状态同步", value: engine.status == nil ? "未同步" : "已同步")
                    detailRow("读取通道", value: diagnosticChannelText)
                    detailRow("固件 flags", value: engine.status == nil ? "未读取" : String(format: "0x%02X", engine.flags))
                    detailRow("3FD 设位计数", value: engine.status.map { "\($0.inj3fdSet)" } ?? "未读取")
                    detailRow("3FD 清位计数", value: engine.status.map { "\($0.inj3fdClear)" } ?? "未读取")
                    Text("计数来自盒子状态页，用于观察回读结果，不代表车辆功能已经通过实车验证。")
                        .font(.footnote).foregroundStyle(Theme.dim)
                }
                Card(title: "App 本地记录") {
                    detailRow("保存指令被 App 拦截", value: "\(engine.dangerBlocked) 次")
                    Text("这是本机的指令检查计数，不是盒子上报的诊断数据。")
                        .font(.footnote).foregroundStyle(Theme.dim)
                }
                Card(title: "扩展诊断") {
                    detailRow("D1 固件调试帧", value: "未读取")
                    detailRow("0x370 EPAS 数据", value: "未读取")
                    Text("当前版本尚未接入这些扩展字段；未读取的数据不会以 0 代替。")
                        .font(.footnote).foregroundStyle(Theme.dim)
                }
                Card(title: "通信通道") {
                    detailRow("144/0 隐道分页", value: engine.channel == .covert ? "当前通道" : "未使用")
                    detailRow("v5 / 0x82 分页", value: engine.channel == .v5 ? "当前通道" : "未使用")
                    Text("收发通道来自当前连接的实际状态读取。")
                        .font(.footnote).foregroundStyle(Theme.dim)
                }
                logDisclosure
            }
            .padding(.horizontal, AppLayout.pageInset).padding(.bottom, 20)
        }
        .accessibilityIdentifier("diagnostics.list")
    }

    private var diagnosticChannelText: String {
        guard ble.state == .ready else { return "未连接" }
        switch engine.channel {
        case .v5: return "v5 / 0x82"
        case .covert: return "144/0"
        case .none: return engine.isReading ? engine.readStage : "未确认"
        }
    }
    /// 扫 App 自己的 Documents / Inbox：Finder 文件共享、或「文件」App 里拖进来的 .bin
    private func scanLocalFirmware() {
        let fm = FileManager.default
        var dirs: [URL] = []
        if let d = fm.urls(for: .documentDirectory, in: .userDomainMask).first {
            dirs.append(d)
            dirs.append(d.appendingPathComponent("Inbox", isDirectory: true))
        }
        var out: [URL] = []
        for dir in dirs {
            guard let items = try? fm.contentsOfDirectory(at: dir,
                                                          includingPropertiesForKeys: [.fileSizeKey],
                                                          options: [.skipsHiddenFiles]) else { continue }
            for u in items where ["bin", "fw", "img"].contains(u.pathExtension.lowercased()) {
                out.append(u)
            }
        }
        localFirmware = out.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    #if DEBUG
    /// 仅 UI 测试使用：带 `-UITestSeedLocalFirmware` 启动参数时，往 Documents 放一个假固件，
    /// 用来验收「本机文件」的删除入口。Release 构建里整段不编译。
    private func seedLocalFirmwareForUITest() {
        guard ProcessInfo.processInfo.arguments.contains("-UITestSeedLocalFirmware") else { return }
        guard let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        let target = docs.appendingPathComponent("ui-test-local.bin")
        guard !FileManager.default.fileExists(atPath: target.path) else { return }
        try? Data(repeating: 0x5A, count: 4096).write(to: target, options: .atomic)
    }
    #endif

    /// 删掉本机导入的固件文件：同名的 Documents / Inbox 副本一起清掉，再刷新列表
    private func deleteLocalFirmware(_ url: URL) {
        guard !otaBusy else {
            localDeleteErrorMessage = "正在刷写固件，等盒子重连后再删文件。"
            showLocalDeleteError = true
            return
        }
        let name = url.lastPathComponent
        let targets = localFirmware.filter { $0.lastPathComponent == name }
        let toRemove = targets.isEmpty ? [url] : targets
        var removed = 0
        var lastError: String?
        for target in toRemove {
            do {
                try FileManager.default.removeItem(at: target)
                removed += 1
            } catch {
                lastError = error.localizedDescription
            }
        }
        if removed == 0 {
            let detail = lastError ?? "未知错误"
            localDeleteErrorMessage = "删不掉 \(name)：\(detail)"
            showLocalDeleteError = true
            ble.log("⚠️ 删除本机固件失败：\(name) · \(detail)")
            scanLocalFirmware()
            return
        }
        if engine.selectedFirmware?.url?.lastPathComponent == name {
            engine.selectedFirmware = nil
        }
        scanLocalFirmware()
        localDeleteMessage = "已删除本机文件：\(name)（共 \(removed) 份）"
        ble.log("🗑️ 已删除本机固件：\(name) · \(removed) 份")
    }

    private func load(_ url: URL) {
        guard !otaBusy else {
            importErrorMessage = "正在刷写固件，请等待盒子重连后再选择新文件。"
            showImportError = true
            return
        }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        var bytes = try? Data(contentsOf: url)
        if bytes == nil {
            // 就地打开失败时，把文件复制到临时目录再读一次（绕过 some provider 的读取限制）
            let tmp = FileManager.default.temporaryDirectory
                .appendingPathComponent(url.lastPathComponent)
            try? FileManager.default.removeItem(at: tmp)
            if (try? FileManager.default.copyItem(at: url, to: tmp)) != nil {
                bytes = try? Data(contentsOf: tmp)
            }
        }
        guard let data = bytes else {
            ble.log("⚠️ 读不到这个文件：\(url.lastPathComponent)")
            ble.log("   如果它在 iCloud 里，先在「文件」App 里下载到本机再选一次。")
            importErrorMessage = "读不到 \(url.lastPathComponent)。如果文件在 iCloud，请先在「文件」App 里下载到本机，再重新选择。"
            showImportError = true
            return
        }
        guard !data.isEmpty else {
            ble.log("⚠️ 文件是空的：\(url.lastPathComponent)")
            importErrorMessage = "\(url.lastPathComponent) 是空文件，请重新下载完整固件后再选择。"
            showImportError = true
            return
        }
        let fw = XiaoteBoxEngine.firmware(fromFile: url, data: data)
        engine.selectedFirmware = fw
        if sheet == .selection { sheet = nil }
        ble.log("已选择本地固件：\(url.lastPathComponent) · \(fw.size) 字节")
        ble.log("  CRC \(fw.crcHex) · md5t \(fw.md5t)")
    }

    private func copyLog() {
        #if canImport(UIKit)
        // 与导出共用完整缓冲区及截断说明；只写剪贴板，不读取已有内容。
        UIPasteboard.general.string = ble.logStore.exportText
        hasCopiedLog = true
        #endif
    }

    private func exportLog() {
        let f = DateFormatter()
        f.dateFormat = "yyyyMMdd-HHmmss"
        let name = "XiaoteBox-log-\(f.string(from: Date())).txt"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        do {
            try ble.logStore.exportText.write(to: url, atomically: true, encoding: .utf8)
            shareURL = url
            present(.share)
            ble.log("已导出诊断：\(name)")
        } catch {
            shareURL = nil
            if sheet == .share { sheet = nil }
            ble.log("日志导出失败：\(error.localizedDescription)")
            logExportErrorMessage = "诊断日志未保存，请检查手机可用存储空间后重试。\n\(error.localizedDescription)"
            showLogExportError = true
        }
    }
}

struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        Group {
            ContentView(initialTab: .firmware)
                .preferredColorScheme(.light)
                .previewDevice(PreviewDevice(rawValue: "iPhone 13 Pro Max"))
                .previewDisplayName("build26 · 浅色固件")
            ContentView(initialTab: .switches)
                .preferredColorScheme(.dark)
                .previewDevice(PreviewDevice(rawValue: "iPhone SE (3rd generation)"))
                .previewDisplayName("build26 · 小屏开关")
            ContentView(initialTab: .firmware)
                .environment(\.dynamicTypeSize, .accessibility3)
                .previewDevice(PreviewDevice(rawValue: "iPhone 13 Pro Max"))
                .previewDisplayName("build26 · 辅助功能字号")
        }
    }
}
