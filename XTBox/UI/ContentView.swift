//
//  ContentView.swift
//  小特盒子2.0
//
//  UI：连接 / 功能开关 / 设备调试日志 / 0x370 EPAS 侦察 / 选择固件 / 刷写
//  配色与文案对齐官方静态站的 style.css 与 index.html
//

import SwiftUI
import Foundation
import UniformTypeIdentifiers

// MARK: - 主题

enum Theme {
    static let bg        = Color(hex: 0x0B0F14)
    static let card      = Color(hex: 0x131A22)
    static let card2     = Color(hex: 0x1A222C)
    static let line      = Color(hex: 0x243040)
    static let lineSoft  = Color(hex: 0x2C3A4C)
    static let text      = Color(hex: 0xE6EDF3)
    static let textBody  = Color(hex: 0xCAD6E3)
    static let dim       = Color(hex: 0x8B9CB0)
    static let dimSoft   = Color(hex: 0x6B7C90)
    static let accent    = Color(hex: 0x3B82F6)
    static let accent2   = Color(hex: 0x60A5FA)
    static let ok        = Color(hex: 0x22C55E)
    static let okBg      = Color(hex: 0x0F2A1B)
    static let warn      = Color(hex: 0xF59E0B)
    static let warnBg    = Color(hex: 0x2E2110)
    static let err       = Color(hex: 0xEF4444)
    static let note      = Color(hex: 0xE9C87D)   // 安全须知的暖金字
    static let noteLine  = Color(hex: 0x8A6428)   // 安全须知的描边
    static let errBg     = Color(hex: 0x2E1414)
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255.0,
                  green: Double((hex >> 8) & 0xFF) / 255.0,
                  blue: Double(hex & 0xFF) / 255.0,
                  opacity: 1.0)
    }
}

// MARK: - 基础组件

struct Card<Content: View>: View {
    let title: String
    let badge: String?
    /// true 时允许卡内内容（抽屉浮层）溢出到卡外，不裁剪
    var allowsOverflow: Bool = false
    /// true 时这张卡吃满页面剩下的高度（内部自己开小窗口滚）
    var fillsHeight: Bool = false
    private let content: () -> Content

    init(title: String, badge: String? = nil, allowsOverflow: Bool = false,
         fillsHeight: Bool = false, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.badge = badge
        self.allowsOverflow = allowsOverflow
        self.fillsHeight = fillsHeight
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.text)
                Spacer()
                if let badge {
                    Text(badge)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Theme.dim)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(
                            Capsule().stroke(Theme.line, lineWidth: 1)
                        )
                }
            }
            content()
        }
        .frame(maxHeight: fillsHeight ? CGFloat.infinity : nil, alignment: .top)
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 12).fill(Theme.card))
        .overlay(
            RoundedRectangle(cornerRadius: 12).stroke(Theme.line, lineWidth: 1)
        )
        // 负 inset = 放大裁剪区：圆角照旧由上面的 RoundedRectangle 背景负责，
        // 但内容（展开的抽屉）可以溢出卡外盖住下面的东西。
        .clipShape(RoundedRectangle(cornerRadius: 12).inset(by: allowsOverflow ? -1200 : 0))
    }
}

/// 可折叠抽屉卡片：标题行整行可点，默认收起，展开后才渲染内容
struct DrawerCard<Content: View>: View {
    let title: String
    let badge: String?
    @Binding var isOpen: Bool
    private let content: () -> Content

    init(title: String, badge: String? = nil,
         isOpen: Binding<Bool>, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.badge = badge
        self._isOpen = isOpen
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: isOpen ? 10 : 0) {
            Button {
                withAnimation(.easeInOut(duration: 0.18)) { isOpen.toggle() }
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(title)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.text)
                    Spacer(minLength: 4)
                    if let badge {
                        Text(badge)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Theme.dim)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Capsule().stroke(Theme.line, lineWidth: 1))
                    }
                    Image(systemName: "chevron.down")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.dim)
                        .rotationEffect(.degrees(isOpen ? 0 : -90))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isOpen {
                content()
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(14)
        .background(Theme.card)
        .overlay(
            RoundedRectangle(cornerRadius: 12).stroke(Theme.line, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

struct SwitchPill: View {
    let isOn: Bool

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: isOn ? .trailing : .leading) {
                Capsule().fill(isOn ? Theme.accent : Theme.lineSoft)
                Circle()
                    .fill(Color.white.opacity(isOn ? 0.95 : 0.7))
                    .padding(2.5)
                    .frame(width: g.size.height, height: g.size.height)
            }
        }
        .frame(width: 44, height: 26)
        .animation(.easeOut(duration: 0.18), value: isOn)
    }
}

struct StatusPill: View {
    enum Kind {
        case ok, warn, err, dim
    }

    let text: String
    let kind: Kind
    var icon: String? = nil

    private var fg: Color {
        switch kind {
        case .ok:   return Theme.ok
        case .warn: return Theme.warn
        case .err:  return Theme.err
        case .dim:  return Theme.dim
        }
    }

    private var bg: Color {
        switch kind {
        case .ok:   return Theme.okBg
        case .warn: return Theme.warnBg
        case .err:  return Theme.errBg
        case .dim:  return Theme.card2
        }
    }

    var body: some View {
        HStack(spacing: 4) {
            if let icon {
                Image(systemName: icon).font(.system(size: 10, weight: .bold))
            }
            Text(text).font(.system(size: 11, weight: .semibold))
        }
            .foregroundStyle(fg)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(bg))
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    /// 禁用时整体变灰（未连盒子 / 未勾风险 / 预检没过都走这条）
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(isEnabled ? Color.white : Theme.dim)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(isEnabled
                          ? Theme.accent.opacity(configuration.isPressed ? 0.75 : 1)
                          : Theme.card2)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(isEnabled ? Color.clear : Theme.line, lineWidth: 1)
            )
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    /// 禁用时只留淡字淡框，别让人以为还能点
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .medium))
            .foregroundStyle(isEnabled ? Theme.textBody : Theme.dim)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(Theme.card2.opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.45))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10).stroke(Theme.line, lineWidth: 1)
            )
    }
}

struct NavigationContainer<Content: View>: View {
    private let content: () -> Content

    init(@ViewBuilder content: @escaping () -> Content) {
        self.content = content
    }

    var body: some View {
        // 整页固定：不滚动，板块要么自己定高，要么用 fillsHeight 撑满后内部开小窗口滚
        VStack(alignment: .leading, spacing: 12) {
            content()
        }
        .padding(.horizontal, 12)
        .padding(.top, 4)
        .padding(.bottom, 10)
        .frame(maxWidth: 720)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .clipped()
        .background(Theme.bg)
    }
}

// MARK: - 开关条目

/// 开关定义，字段与镜像站 app.js 的 SW_DEFS 一一对应
struct SwitchItem: Identifiable {
    let id: String
    let label: String
    let desc: String
    var inverted = false       // 反向位：位清 0 才是"开"
    var needs: String? = nil   // 依赖位：没开会给出"不会生效"提示
    var specialFw = false     // 需要改造固件才解锁（V3 / EAP 实验版等都算，不在这里点名）
}

// MARK: - 主界面

struct ContentView: View {

    enum DockTab: String, CaseIterable, Identifiable {
        case link, firmware, switches, log

        var id: String { rawValue }

        var title: String {
            switch self {
            case .link:     return "连接"
            case .switches: return "开关"
            case .firmware: return "固件"
            case .log:      return "日志"
            }
        }

        var icon: String {
            switch self {
            case .link:     return "dot.radiowaves.left.and.right"
            case .switches: return "switch.2"
            case .firmware: return "arrow.down.circle"
            case .log:      return "text.alignleft"
            }
        }
    }

    @StateObject private var ble = XTBoxBLE()
    @StateObject private var engine = XTBoxEngine()

    @State private var tab: DockTab = .link
    @State private var showPicker = false
    @State private var showShare = false
    @State private var shareURL: URL?
    @State private var noteExpanded = false
    @State private var fwDrawerOpen = false
    @State private var flashAgree = false
    @State private var localFirmware: [URL] = []

    /// 开关表：文案与顺序逐条对齐镜像站 app.js 的 SW_DEFS
    private static let switchDefs: [SwitchItem] = [
        SwitchItem(id: "AP_293",    label: "0x293 全程 AP", desc: "自动变道 / AP 注入"),
        SwitchItem(id: "TLSSC_3FD", label: "0x3FD 红绿灯启停", desc: "交通灯识别启停"),
        SwitchItem(id: "GOG",       label: "🚦 绿灯续行",
                   desc: "红灯停稳后绿灯亮自动起步（须固件支持；还须开下面的闸门使能）",
                   inverted: true, needs: "GOG_GATE", specialFw: true),
        SwitchItem(id: "GOG_GATE",  label: "↳ 绿灯续行使能",
                   desc: "固件闸门位，绿灯催起步的前置条件；不开则绿灯永不催"),
        SwitchItem(id: "DND",       label: "0x3C2 免打扰", desc: "方向盘滚轮抑制"),
        SwitchItem(id: "EAP",       label: "EAP 界面层级注入",
                   desc: "EAP 实验版总闸：0x3FD mux1 层级改 7+b47，同时启用 0x331 收→改→重发（TLSSC 免重启）。开启后自动带自动泊车",
                   specialFw: true),
        SwitchItem(id: "SUMMON",    label: "召唤解锁",
                   desc: "仅 EAP 实验版固件有效：0x3FD mux1 清 b19（需同时开 EAP）",
                   specialFw: true)
    ]

    /// 开关一律全部显示；能不能拨由「当前所选固件是否解锁」决定。
    /// 镜像站是直接隐藏（visibleSwDefs），隐藏后用户根本不知道有这两个功能，
    /// 所以这里反过来：常显 + 上锁标注，告诉他刷哪版固件能解锁。
    private var visibleSwitches: [SwitchItem] { Self.switchDefs }

    /// 镜像站 visibleSwDefs 的判定口径，改用来算"解锁没解锁"：
    ///   EAP / SUMMON：固件 id 含 _eap（V3 家族的 _eap331_* 也算，所以 V3 同样解锁）
    ///   GOG：含 _eap / _autopark / gog 之一
    private func fwUnlocked(_ sw: SwitchItem) -> Bool {
        guard sw.specialFw else { return true }
        let fwId = engine.selectedFirmware?.id ?? ""
        let isEap = fwId.contains("_eap")
        switch sw.id {
        case "EAP", "SUMMON": return isEap
        case "GOG":           return isEap || fwId.contains("_autopark") || fwId.contains("gog")
        default:              return true
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            NavigationContainer {
                switch tab {
                case .link:     linkSection
                case .switches: switchesSection
                case .firmware: firmwareSection
                case .log:      logSection
                }
            }
            dock
        }
        .background(Theme.bg.ignoresSafeArea())
        .onAppear {
            engine.ble = ble
            engine.loadBundledFirmware()
            scanLocalFirmware()
        }
        // 用「导入模式」的选择器：选中即复制进沙盒，不依赖就地打开
        .sheet(isPresented: $showPicker) {
            DocumentPicker { urls in
                guard let url = urls.first else {
                    ble.log("已取消选择固件文件")
                    return
                }
                load(url)
            }
        }
        // 从「文件」App 或其他 App 分享/打开 .bin 到本 App
        .onOpenURL { url in
            ble.log("收到外部文件：\(url.lastPathComponent)")
            load(url)
        }
        .sheet(isPresented: $showShare) {
            if let shareURL { ShareSheet(items: [shareURL]) }
        }
    }

    // MARK: 头部

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("小特盒子 2.0")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(Theme.text)
                Spacer()
                if ble.state == .ready {
                    StatusPill(text: ble.state.text, kind: .ok, icon: "checkmark.circle.fill")
                } else {
                    StatusPill(text: ble.state.text, kind: stateKind)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 10)
    }

    private var stateKind: StatusPill.Kind {
        switch ble.state {
        case .ready: return .ok
        case .scanning, .connecting, .discovering: return .warn
        case .idle: return .dim
        default: return .err
        }
    }

    // MARK: 连接（对齐镜像站「1 · 连接盒子」）

    /// 连接提示：镜像站那条 hint 的 iOS 版，按状态换话
    private var linkHint: String {
        switch ble.state {
        case .scanning:
            return "正在搜附近的小特盒子…名字以 XiaoteBox 开头，选一个连上。"
        case .connecting, .discovering:
            return "正在连接，别走开，也别切后台。"
        case .ready:
            return "已连上。开关改动即时写进盒子；「刷新状态」重新读一遍。要换设备先「断开」再连。"
        case .bluetoothOff:
            return "蓝牙没开。去 设置 → 蓝牙 打开，再点「选择盒子并连接」。"
        case .unauthorized:
            return "蓝牙权限被拒。去 设置 → 小特盒子2.0 → 蓝牙 打开。"
        case .unsupported:
            return "这台手机不支持蓝牙低功耗（BLE），换一台再试。"
        case .failed(let m):
            return "\(m)。点「选择盒子并连接」重试。"
        case .idle:
            return "点下面的按钮，扫一遍附近的小特盒子，选名字以 XiaoteBox 开头的设备。"
        }
    }

    private var linkHintWarn: Bool {
        switch ble.state {
        case .bluetoothOff, .unauthorized, .unsupported, .failed:
            return true
        default:
            return false
        }
    }

    private var linkSection: some View {
        VStack(spacing: 12) {
            Card(title: "连接盒子", badge: ble.state.text) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(linkHint)
                        .font(.system(size: 12))
                        .foregroundStyle(linkHintWarn ? Theme.note : Theme.dim)
                        .fixedSize(horizontal: false, vertical: true)

                    if ble.state == .ready {
                        HStack(spacing: 8) {
                            Text(ble.deviceName.isEmpty ? "—" : ble.deviceName)
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundStyle(Theme.textBody)
                            Spacer()
                            Text("MCU \(ble.firmwareVersion.isEmpty ? "—" : ble.firmwareVersion)")
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundStyle(Theme.dim)
                        }
                    }

                    Button {
                        ble.startScan()
                    } label: {
                        HStack(spacing: 6) {
                            if ble.state == .scanning || ble.state == .connecting || ble.state == .discovering {
                                ProgressView().tint(.white)
                            }
                            Text("选择盒子并连接")
                        }
                    }
                    .buttonStyle(PrimaryButtonStyle())

                    HStack(spacing: 8) {
                        Button("断开") { ble.disconnect() }
                            .buttonStyle(SecondaryButtonStyle())
                            .disabled(ble.state != .ready)

                        Button("刷新状态") { Task { await engine.readState() } }
                            .buttonStyle(SecondaryButtonStyle())
                            .disabled(ble.state != .ready || engine.isReading)
                    }
                }
            }

            safetyCard
        }
    }

    // MARK: 实车测试安全须知

    /// 一条一段金框：文字照抄实车须知，别改口气
    private func safetyBox(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 13))
            .foregroundStyle(Theme.note)
            .lineSpacing(4)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(Theme.card2.opacity(0.72))
            .overlay(
                RoundedRectangle(cornerRadius: 10).stroke(Theme.noteLine, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private var safetyCard: some View {
        Card(title: "实车测试安全须知", badge: "先读再试") {
            VStack(alignment: .leading, spacing: 10) {
                safetyBox("测试前必做： ① 车辆停稳、挂 P 档、空载；② 选封闭场地或空旷路段，不要在公共道路或车流密集处测试；③ 车上不要坐人（尤其不要坐后排）；④ 先确认原厂功能与仪表显示一切正常，再逐项开启。")

                safetyBox("测试中： ① 一次只开一个功能，确认表现正常再开下一个，不要同时叠加多个改动；② 行车中禁止操作手机、禁止刷写固件，需要操作请先停车；③ 任何一步出现异常（仪表报警、异响、动力异常、功能误触发），立即停止测试，关闭对应开关并回退固件。")

                safetyBox("测试边界与可用性提醒： 红绿灯自动启停、绿灯续行等辅助驾驶实验功能，严禁在公共道路上启用或测试，仅限在封闭场地内做功能验证。本工具为临时交流测试用途，不保证持续有效或长期可用，如需恢复官方原版，请直接使用官方 App（或官方小程序）恢复原厂版本即可。")

                Text("建议每次测试前后各记录一次车辆状态（仪表、报警、续航），有问题可对照回溯。")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.dim)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: 开关

    private var switchBadge: String {
        if ble.state != .ready { return engine.isReading ? engine.readStage : "未连接" }
        switch engine.channel {
        case .v5:     return "v5 通道"
        case .covert: return "144/0 隐道"
        case .none:   return engine.isReading ? engine.readStage : "已连接"
        }
    }

    private var switchesSection: some View {
        Card(title: "功能开关", badge: switchBadge) {
            VStack(alignment: .leading, spacing: 0) {
                Text("连上盒子后，这里会列出可开/关的功能，勾选即时写入盒子并自动回读校验。不必重新刷固件即可改开关；用「解锁版」固件时开关不受授权限制。")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.dim)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 8)

                let rows = visibleSwitches
                        ForEach(rows) { sw in
                            switchRow(sw)
                            if sw.id != rows.last?.id {
                                Divider().overlay(Theme.line)
                            }
                        }

                        if visibleSwitches.contains(where: { !fwUnlocked($0) }) {
                            Text("带 🔒 的行要刷改造固件才解锁：到「固件」页换一版改造固件刷进去，回来锁就开了。")
                                .font(.system(size: 11))
                                .foregroundStyle(Theme.dimSoft)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.top, 8)
                        }

                        if ble.state != .ready {
                            Text("未连接盒子：开关先摆出来，状态未知（连上后自动读取）。点上面的「选择盒子并连接」，连上才能开关。")
                                .font(.system(size: 12))
                                .foregroundStyle(Theme.warn)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.top, 8)
                        }
                Button {
                    Task { await engine.allOff() }
                } label: {
                    Text(engine.allOffBusy ? "正在关闭…" : "全部关闭（保留模式位）")
                }
                .buttonStyle(SecondaryButtonStyle())
                .disabled(ble.state != .ready)
                .padding(.top, 10)

                Text("开关改动会立即写入盒子。写入后自动回读校验，回读一致才算成功。")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.dimSoft)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 6)
                Text("「全部关闭」只清功能位，模式位（绿灯续行使能 0x10 / 绿灯续行 0x08）保留，不会被误清。")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.dimSoft)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 2)
            }
        }
    }

    private func switchRow(_ sw: SwitchItem) -> some View {
        let connected = ble.state == .ready
        let locked = !fwUnlocked(sw)
        // 未连接/未解锁时不谎报状态：全部按"关"画，整行压暗，靠说明文字讲清楚
        let on = connected && !locked && XTBoxEngine.isSwitchOn(engine.intentFlags, sw.id)
        let unmet = connected && !locked && (sw.needs != nil) && on
            && !XTBoxEngine.isSwitchOn(engine.intentFlags, sw.needs ?? "")
        let dim = connected && !locked ? 1.0 : 0.55
        return HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(sw.label)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(Theme.text)
                    if locked {
                        Text("🔒 需改造固件")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(Theme.warn)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Theme.warnBg))
                    }
                }
                HStack(spacing: 0) {
                    Text(sw.desc)
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.dim)
                    if unmet {
                        Text(" ⚠ 闸门使能未开，此功能不会生效")
                            .font(.system(size: 12))
                            .foregroundStyle(Theme.warn)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Button {
                Task { await engine.toggle(sw.id) }
            } label: {
                SwitchPill(isOn: on)
            }
            .buttonStyle(.plain)
            .disabled(!connected || locked)
        }
        .padding(.vertical, 9)
        .padding(.horizontal, unmet || locked ? 8 : 0)
        .background(unmet ? Theme.warnBg.opacity(0.55)
                    : (locked ? Theme.card2.opacity(0.6) : Color.clear))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .opacity(dim)
    }

    // MARK: 固件（选择固件 + 预检 + 刷写，对齐刷写台「3 · 选择固件 / 4 · 刷写」）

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

    private func preflight(_ fw: XTBoxEngine.Firmware) -> FwPreflight {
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

    private func fwKV(_ k: String, _ v: String, ok: Bool?) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(k)
                .font(.system(size: 11))
                .foregroundStyle(Theme.dim)
                .frame(width: 60, alignment: .leading)
            Text(v)
                .font(.system(size: 10.5, design: .monospaced))
                .foregroundStyle(ok == nil ? Theme.textBody : (ok! ? Theme.ok : Theme.err))
                .lineLimit(nil)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)
        }
    }

    private var firmwareSection: some View {
        Card(title: "选择固件与刷写", badge: engine.otaState.rawValue,
             allowsOverflow: fwDrawerOpen, fillsHeight: true) {
            VStack(alignment: .leading, spacing: 10) {
                fwSelectRow
                fwScrollArea
            }
            .frame(maxHeight: .infinity, alignment: .top)
        }
    }

    /// 选择器固定在卡顶，下面的预检 / 说明 / 刷写在卡内小窗里滚 —— 整页仍然不滚，
    /// 但字不会被页面底边裁掉，小屏也能看全。
    private var fwScrollArea: some View {
        ZStack(alignment: .top) {
            ScrollView(.vertical, showsIndicators: true) {
                fwLowerBlock
                    .padding(.bottom, 4)
            }
            .frame(maxHeight: .infinity)

            // 抽屉和滚动区同格：整块换成固件列表，位置不动、必定能点，
            // 也不会有「浮层超出可视区被裁掉」的问题。
            if fwDrawerOpen {
                fwDrawerPanel
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .zIndex(1)
            }
        }
        .frame(maxHeight: .infinity)
    }

    /// 对齐镜像站的 `<select>`：一行显示当前固件 + 预检结论，点开是抽屉
    private var fwSelectRow: some View {
        let sel = engine.selectedFirmware
        let pf = sel.map { preflight($0) } ?? FwPreflight()
        return Button {
            scanLocalFirmware()
            withAnimation(.easeInOut(duration: 0.18)) { fwDrawerOpen.toggle() }
        } label: {
            HStack(spacing: 8) {
                Text("固件")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.dim)
                VStack(alignment: .leading, spacing: 2) {
                    Text(sel.map { fwRowText($0).title } ?? "未选择固件")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(sel == nil ? Theme.dim : Theme.text)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                    Text(sel == nil
                         ? "包里有 \(engine.bundledFirmware.count) 个，点开挑一个"
                         : "\(fwGroupTitle(sel!)) · \(sel!.size) 字节 · 点一下换一个")
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.dimSoft)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                if sel != nil {
                    Text(pf.verdict)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(pf.ok ? Theme.ok : Theme.err)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .background(Capsule().fill(pf.ok ? Theme.okBg : Theme.errBg))
                }
                Image(systemName: "chevron.down")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Theme.dim)
                    .rotationEffect(.degrees(fwDrawerOpen ? 180 : 0))
            }
            .padding(9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 8).fill(Theme.bg.opacity(0.5)))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.line, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// 预检 / 说明 / 刷写：抽屉展开时浮层盖住这一整块，页面布局零位移
    private var fwLowerBlock: some View {
        let sel = engine.selectedFirmware
        let pf = sel.map { preflight($0) } ?? FwPreflight()
        return VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text("预检")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.accent2)
                    Text(sel == nil ? "选一个固件就自动算，离线可用"
                                    : (pf.ok ? "六项全部对上，可以刷" : "有一项不对 —— 先别刷"))
                        .font(.system(size: 10.5))
                        .foregroundStyle(sel == nil ? Theme.dimSoft : (pf.ok ? Theme.dimSoft : Theme.err))
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }

                if sel != nil {
                    VStack(alignment: .leading, spacing: 4) {
                        fwKV("大小", pf.sizeText, ok: nil)
                        fwKV("头长字段", pf.lenText, ok: pf.lenOK)
                        fwKV("完整性值", pf.md5Text, ok: pf.md5OK)
                        fwKV("CRC32", pf.crcText, ok: pf.crcOK)
                        fwKV("向量表", pf.vectorText, ok: pf.vectorOK)
                        fwKV("版本串", pf.verText, ok: nil)
                    }
                    .padding(8)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Theme.bg.opacity(0.35)))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.lineSoft, lineWidth: 1))
                } else if !engine.bundledFirmware.isEmpty {
                    Text("包内 \(engine.bundledFirmware.count) 个固件随 App 带走，不连盒子也能算出 CRC32 / 头长字段 / md5t。")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.dimSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if let fw = sel, !fw.note.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text(fw.note)
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.textBody)
                        .lineLimit(noteExpanded ? nil : 2)
                    Button(noteExpanded ? "收起说明" : "展开完整说明") {
                        noteExpanded.toggle()
                    }
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.accent2)
                }
            }

            Button("选择固件文件（.bin）") {
                fwDrawerOpen = false
                showPicker = true
            }
                .buttonStyle(SecondaryButtonStyle())

            Divider().overlay(Theme.lineSoft)

            fwFlashBlock
        }
    }

    /// 刷写：参数（每包重试 / 包间延时）+ 风险勾选 + 开始刷写，对齐镜像站「4 · 刷写」
    private var fwFlashBlock: some View {
        let sel = engine.selectedFirmware
        let pfOk = sel.map { preflight($0).ok } ?? false
        return VStack(alignment: .leading, spacing: 10) {
            Text(engine.otaMessage.isEmpty ? "⚠️ 请注意固件是否正确，选错可能导致盒子变砖" : engine.otaMessage)
                .font(.system(size: 12))
                .foregroundStyle(engine.otaMessage.isEmpty ? Theme.warn : Theme.textBody)
                .fixedSize(horizontal: false, vertical: true)

            fwStepRow("每包重试", value: $engine.flashRetries, range: 1...20, unit: " 次")
            fwStepRow("包间延时", value: $engine.flashGapMs, range: 0...500, unit: " ms")
            Text("丢包频繁就把「包间延时」调到 10–20ms；重试次数越大越耐丢包，代价是失败时等得久。")
                .font(.system(size: 10.5))
                .foregroundStyle(Theme.dimSoft)
                .fixedSize(horizontal: false, vertical: true)

            if engine.otaState == .flashing || engine.otaState == .verifying {
                ProgressView(value: engine.otaProgress)
                    .tint(Theme.accent)
            }

            Button {
                flashAgree.toggle()
            } label: {
                HStack(alignment: .top, spacing: 7) {
                    Image(systemName: flashAgree ? "checkmark.square.fill" : "square")
                        .font(.system(size: 15))
                        .foregroundStyle(flashAgree ? Theme.accent2 : Theme.dim)
                    Text("我知道刷写有风险：中途断电会停在 bootloader，回退需重刷官方原版。")
                        .font(.system(size: 11))
                        .foregroundStyle(flashAgree ? Theme.textBody : Theme.dim)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                Task { await engine.flash() }
            } label: {
                Text(engine.otaState == .flashing ? "正在刷写固件 —— 开关已锁定" : "开始刷写")
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(ble.state != .ready || sel == nil || !pfOk || !flashAgree
                      || engine.otaState == .flashing || engine.otaState == .verifying)

            if let why = fwBlockReason {
                Text(why)
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.dimSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Button("解除写通道锁定") {
                Task { await engine.unlockWriteChannel() }
            }
            .buttonStyle(SecondaryButtonStyle())

            Text("刷写过程中不要锁屏、不要切后台、不要离开 App。刷完盒子会重启并暂时掉线，属正常现象。")
                .font(.system(size: 11))
                .foregroundStyle(Theme.dimSoft)
            Text("刷写期间不支持中止 —— 中途断电或退出会写坏固件。请保持前台等它跑完。")
                .font(.system(size: 11))
                .foregroundStyle(Theme.warn)
        }
    }

    /// 「开始刷写」为什么是灰的，直接写出来，不用猜
    private var fwBlockReason: String? {
        if engine.otaState == .flashing || engine.otaState == .verifying { return "正在刷写，等它跑完。" }
        if ble.state != .ready { return "先连上盒子，「开始刷写」才会亮。" }
        guard let fw = engine.selectedFirmware else { return "还没选固件 —— 点上面那行挑一个。" }
        if !preflight(fw).ok { return "预检没过（\(preflight(fw).verdict)），换个固件再刷。" }
        if !flashAgree { return "勾上「我知道刷写有风险」之后才能点。" }
        return nil
    }

    private func fwStepRow(_ title: String, value: Binding<Int>,
                           range: ClosedRange<Int>, unit: String) -> some View {
        HStack(spacing: 8) {
            Text(title)
                .font(.system(size: 11))
                .foregroundStyle(Theme.dim)
            Spacer(minLength: 4)
            Button {
                if value.wrappedValue > range.lowerBound { value.wrappedValue -= 1 }
            } label: {
                Image(systemName: "minus")
                    .font(.system(size: 11, weight: .bold))
                    .frame(width: 24, height: 20)
            }
            .buttonStyle(.plain)
            .foregroundStyle(value.wrappedValue > range.lowerBound ? Theme.accent2 : Theme.dimSoft)

            Text("\(value.wrappedValue)\(unit)")
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(Theme.textBody)
                .frame(minWidth: 46)

            Button {
                if value.wrappedValue < range.upperBound { value.wrappedValue += 1 }
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 11, weight: .bold))
                    .frame(width: 24, height: 20)
            }
            .buttonStyle(.plain)
            .foregroundStyle(value.wrappedValue < range.upperBound ? Theme.accent2 : Theme.dimSoft)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: 7).fill(Theme.bg.opacity(0.4)))
        .overlay(RoundedRectangle(cornerRadius: 7).stroke(Theme.lineSoft, lineWidth: 1))
    }

    /// 展开后铺在卡上的固件抽屉：浮层盖住「预检 / 刷写」，布局零位移。
    /// 列表限制在 288pt 的框里自己滚，框再高也不会把页面撑开。
    private var fwDrawerPanel: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text("选择固件")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Theme.dimSoft)
                Text(fwBadge)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Theme.dimSoft)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().stroke(Theme.line, lineWidth: 1))
                Spacer(minLength: 0)
                Button("收起") {
                    withAnimation(.easeInOut(duration: 0.18)) { fwDrawerOpen = false }
                }
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme.accent2)
                .buttonStyle(.plain)
            }
            .padding(.bottom, 2)

            if !localFirmware.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 6) {
                        Text("本机文件")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Theme.accent2)
                        Text("\(localFirmware.count)")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(Theme.dimSoft)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Capsule().stroke(Theme.line, lineWidth: 1))
                        Rectangle().fill(Theme.line).frame(height: 1)
                    }
                    .padding(.bottom, 2)

                    ForEach(localFirmware, id: \.self) { url in
                        Button {
                            noteExpanded = false
                            load(url)
                            withAnimation(.easeInOut(duration: 0.18)) { fwDrawerOpen = false }
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "doc")
                                    .font(.system(size: 12))
                                    .foregroundStyle(Theme.dim)
                                Text(url.lastPathComponent)
                                    .font(.system(size: 13))
                                    .foregroundStyle(Theme.textBody)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                                Spacer(minLength: 4)
                                if let sz = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? Int {
                                    Text("\(sz) 字节")
                                        .font(.system(size: 10))
                                        .foregroundStyle(Theme.dimSoft)
                                }
                            }
                            .padding(.vertical, 7)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.bottom, 8)
            }

            if engine.bundledFirmware.isEmpty {
                Text("包内固件没读到，用下面的按钮从文件选 .bin。")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.dim)
                    .padding(.vertical, 6)
            } else {
                ScrollView(.vertical, showsIndicators: true) {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(fwSections, id: \.title) { sec in
                            VStack(alignment: .leading, spacing: 0) {
                                HStack(spacing: 6) {
                                    Text(sec.title)
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(Theme.accent2)
                                    Text("\(sec.items.count)")
                                        .font(.system(size: 9, weight: .semibold))
                                        .foregroundStyle(Theme.dimSoft)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1)
                                        .background(Capsule().stroke(Theme.line, lineWidth: 1))
                                    Rectangle().fill(Theme.line).frame(height: 1)
                                }
                                .padding(.bottom, 2)

                                ForEach(sec.items) { fw in
                                    Button {
                                        noteExpanded = false
                                        engine.selectBundled(id: fw.id)
                                        withAnimation(.easeInOut(duration: 0.18)) { fwDrawerOpen = false }
                                    } label: {
                                        firmwareRow(fw)
                                    }
                                    .buttonStyle(.plain)

                                    if fw.id != sec.items.last?.id {
                                        Divider().overlay(Theme.lineSoft)
                                    }
                                }
                            }
                            .padding(.top, sec.title == fwSections.first?.title ? 0 : 8)
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                }
                .frame(minHeight: 160)
                .frame(maxHeight: .infinity)
                .background(Theme.bg.opacity(0.55))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.lineSoft, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 8))

                Text(fwFooter)
                    .font(.system(size: 10.5))
                    .foregroundStyle(Theme.dimSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12).fill(Theme.card2))
        .contentShape(Rectangle())
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.lineSoft, lineWidth: 1))
        .shadow(color: Color.black.opacity(0.6), radius: 18, x: 0, y: 10)
        .transition(.opacity)
    }

    // MARK: 内置固件分组

    private struct FwGroup { let title: String; let items: [XTBoxEngine.Firmware] }

    private static let fwGroupOrder = ["★ 推荐先用", "实验版·表盘兼容",
                                      "V-R4 系（不连官方表盘）", "测试版 V3 / V1", "官方与回退"]

    private var fwTotalBytes: Int { engine.bundledFirmware.reduce(0) { $0 + $1.size } }

    private func fwGroupTitle(_ fw: XTBoxEngine.Firmware) -> String {
        let id = fw.id
        if id.contains("_1130_eap331") { return "测试版 V3 / V1" }
        if id.contains("_rollback") || id.hasPrefix("A1_stock") { return "官方与回退" }
        if id.contains("vr4e") { return "V-R4 系（不连官方表盘）" }
        if id.contains("_eap") || id.contains("_autopark") { return "实验版·表盘兼容" }
        return "★ 推荐先用"
    }

    private var fwSections: [FwGroup] {
        var buckets: [String: [XTBoxEngine.Firmware]] = [:]
        for fw in engine.bundledFirmware { buckets[fwGroupTitle(fw), default: []].append(fw) }
        return Self.fwGroupOrder.compactMap { title in
            buckets[title].map { FwGroup(title: title, items: $0) }
        }
    }

    private var fwFooter: String {
        let n = engine.bundledFirmware.count
        let v = engine.bundledVerified
        let check = v == n ? "全部预检通过（长度 / CRC32 / md5t）"
                           : "预检通过 \(v)/\(n)，对不上的那项在「日志」页打了 ⚠️"
        return "共 \(fwTotalBytes) 字节 · \(n) 个\(check)· 点一行就选中并收起抽屉，不用连盒子，离线也能预检。"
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
    private func fwRowText(_ fw: XTBoxEngine.Firmware) -> (title: String, sub: String) {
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

    private func firmwareRow(_ fw: XTBoxEngine.Firmware) -> some View {
        let selected = engine.selectedFirmware?.id == fw.id
        let parsed = fwRowText(fw)
        let pf = preflight(fw)
        return HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(parsed.title)
                    .font(.system(size: 13, weight: selected ? .semibold : .regular))
                    .foregroundStyle(selected ? Theme.text : Theme.textBody)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                if !parsed.sub.isEmpty {
                    Text(parsed.sub)
                        .font(.system(size: 10.5))
                        .foregroundStyle(Theme.dimSoft)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 6)
            if !pf.ok {
                Text(pf.verdict)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(Theme.err)
                    .lineLimit(1)
            }
            Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 15))
                .foregroundStyle(selected ? Theme.accent2 : Theme.lineSoft)
        }
        .padding(.vertical, 7)
        .contentShape(Rectangle())
    }

    // MARK: 日志

    private var logSection: some View {
        VStack(spacing: 12) {
            Card(title: "设备调试日志", badge: engine.support == .none ? "未装诊断固件" : nil) {
                VStack(alignment: .leading, spacing: 6) {
                    row("固件读到的 flags", String(format: "0x%02X", engine.flags))
                    row("0x3FD 钩子命中次数", engine.status.map { "\($0.inj3fd)" } ?? "0（收不到）")
                    row("最后命中层级 b40-42", engine.status.map { "\($0.cnt331)" } ?? "—")
                    row("危险帧累计拦截", "\(engine.dangerBlocked)")
                }
            }

            Card(title: "0x370 EPAS 侦察") {
                VStack(alignment: .leading, spacing: 6) {
                    row("改造固件（隐道）", engine.support == .covert || engine.support == .v5 ? "可用" : "—")
                    row("144/0 隐道分页", engine.channel == .covert ? "当前通道" : "待尝试")
                    row("v5 探针/分页", engine.channel == .v5 ? "当前通道" : "待尝试")
                }
            }

            // 日志越长越占地方：锁进小窗口自己滚，导出按钮固定在底部
            Card(title: "日志", fillsHeight: true) {
                VStack(alignment: .leading, spacing: 4) {
                    ScrollView(.vertical, showsIndicators: true) {
                        VStack(alignment: .leading, spacing: 4) {
                            if ble.logLines.isEmpty {
                                Text("暂无记录\n\n连接盒子后，这里会逐条记录每一帧收发。")
                                    .font(.system(size: 12, design: .monospaced))
                                    .foregroundStyle(Theme.dim)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            } else {
                                ForEach(Array(ble.logLines.suffix(200).indices), id: \.self) { i in
                                    Text(ble.logLines[i])
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundStyle(Theme.textBody)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                            }
                        }
                        .padding(.trailing, 2)
                    }
                    .frame(maxHeight: .infinity)

                    Button("导出诊断日志") { exportLog() }
                        .buttonStyle(SecondaryButtonStyle())
                        .padding(.top, 6)
                }
                .frame(maxHeight: .infinity, alignment: .top)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }


    private func row(_ k: String, _ v: String) -> some View {
        HStack {
            Text(k).font(.system(size: 12)).foregroundStyle(Theme.dim)
            Spacer()
            Text(v).font(.system(size: 12, design: .monospaced)).foregroundStyle(Theme.textBody)
        }
    }

    // MARK: 底部 Dock

    private var dock: some View {
        HStack(spacing: 0) {
            ForEach(DockTab.allCases) { t in
                Button {
                    tab = t
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: t.icon).font(.system(size: 16))
                        Text(t.title).font(.system(size: 10, weight: .medium))
                    }
                    .foregroundStyle(tab == t ? Theme.accent2 : Theme.dim)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                }
                .buttonStyle(.plain)
            }
        }
        .background(Theme.card)
        .overlay(Rectangle().fill(Theme.line).frame(height: 1), alignment: .top)
    }

    // MARK: 动作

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

    private func load(_ url: URL) {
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
            return
        }
        guard !data.isEmpty else {
            ble.log("⚠️ 文件是空的：\(url.lastPathComponent)")
            return
        }
        let fw = XTBoxEngine.firmware(fromFile: url, data: data)
        engine.selectedFirmware = fw
        noteExpanded = false
        fwDrawerOpen = false
        ble.log("已选择本地固件：\(url.lastPathComponent) · \(fw.size) 字节")
        ble.log("  CRC \(fw.crcHex) · md5t \(fw.md5t)")
    }

    private func exportLog() {
        let f = DateFormatter()
        f.dateFormat = "yyyyMMdd-HHmmss"
        let name = "xtbox-log-\(f.string(from: Date())).txt"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        let body = ble.logLines.joined(separator: "\n")
        try? body.write(to: url, atomically: true, encoding: .utf8)
        shareURL = url
        showShare = true
        ble.log("已导出诊断：\(name)")
    }
}

struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView()
    }
}
