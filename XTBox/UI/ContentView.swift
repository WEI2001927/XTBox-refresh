//
//  ContentView.swift
//  XT盒子
//
//  UI：连接 / 功能开关 / 设备调试日志 / 0x370 EPAS 侦察 / 选择固件 / 刷写
//  配色与文案对齐官方静态站的 style.css 与 index.html
//

import SwiftUI
import Foundation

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
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(Theme.accent.opacity(configuration.isPressed ? 0.75 : 1))
            )
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .medium))
            .foregroundStyle(Theme.textBody)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(Theme.card2.opacity(configuration.isPressed ? 0.7 : 1))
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
        }
        .sheet(isPresented: $showPicker) {
            DocumentPicker { urls in
                guard let url = urls.first else { return }
                load(url)
            }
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
            Text("本地直连 · 无后端 · 数据不出口")
                .font(.system(size: 13))
                .foregroundStyle(Theme.dim)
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

    // MARK: 连接

    private var linkSection: some View {
        VStack(spacing: 12) {
            Card(title: "连接盒子", badge: ble.state.text) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(ble.deviceName.isEmpty ? "未连接" : ble.deviceName)
                        .font(.system(size: 13, design: .monospaced))
                        .foregroundStyle(Theme.textBody)

                    HStack(spacing: 8) {
                        Text("MCU 版本").font(.system(size: 12)).foregroundStyle(Theme.dim)
                        Spacer()
                        Text(ble.firmwareVersion.isEmpty ? "—" : ble.firmwareVersion)
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(Theme.textBody)
                    }

                    Button {
                        ble.startScan()
                    } label: {
                        HStack(spacing: 6) {
                            if ble.state == .scanning || ble.state == .connecting || ble.state == .discovering {
                                ProgressView().tint(.white)
                            }
                            Text(ble.state == .ready ? "重新连接" : "选择盒子并连接")
                        }
                    }
                    .buttonStyle(PrimaryButtonStyle())

                    Button("断开连接") { ble.disconnect() }
                        .buttonStyle(SecondaryButtonStyle())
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

    // MARK: 固件（内置固件 + 已选固件 + 刷写 合成一栏）

    private var firmwareSection: some View {
        Card(title: "内置固件与刷写", badge: engine.otaState.rawValue,
             allowsOverflow: fwDrawerOpen) {
            VStack(alignment: .leading, spacing: 12) {

                // 内置固件：抽屉，默认收起
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) { fwDrawerOpen.toggle() }
                } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("内置固件")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Theme.textBody)
                        Text(fwBadge)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(Theme.dimSoft)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().stroke(Theme.line, lineWidth: 1))
                        Spacer(minLength: 4)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Theme.dim)
                            .rotationEffect(.degrees(fwDrawerOpen ? 0 : -90))
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                fwBelowBlock
            }
        }
    }

    /// 抽屉展开时：浮层压在「已选固件 / 刷写」上面，不改动页面布局
    private var fwBelowBlock: some View {
        VStack(alignment: .leading, spacing: 12) {
            Divider().overlay(Theme.lineSoft)

            // 已选固件
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Text("已选固件")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.textBody)
                    if let g = engine.selectedFirmware?.group {
                        Text(g)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(Theme.dimSoft)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().stroke(Theme.line, lineWidth: 1))
                    }
                    Spacer(minLength: 0)
                }

                if let fw = engine.selectedFirmware {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(fw.label)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(Theme.text)
                        Text("\(fw.size) 字节 · CRC \(fw.crcHex) · md5t \(fw.md5t)")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(Theme.dim)
                        if !fw.version.isEmpty, fw.version != "—" {
                            Text("固件头版本 \(fw.version)")
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(Theme.dimSoft)
                        }
                    }
                    if !fw.note.isEmpty {
                        Text(fw.note)
                            .font(.system(size: 11))
                            .foregroundStyle(Theme.textBody)
                            .lineLimit(noteExpanded ? nil : 3)
                        Button(noteExpanded ? "收起说明" : "展开完整说明") {
                            noteExpanded.toggle()
                        }
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Theme.accent2)
                    }
                } else {
                    Text("还没选固件 —— 点上面「内置固件」任意一行，或从文件导入。")
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.dim)
                }

                Button("选择固件文件（.bin）") { showPicker = true }
                    .buttonStyle(SecondaryButtonStyle())
            }

            Divider().overlay(Theme.lineSoft)

            // 刷写
            VStack(alignment: .leading, spacing: 10) {
                Text(engine.otaMessage.isEmpty ? "⚠️ 请注意固件是否正确，选错可能导致盒子变砖" : engine.otaMessage)
                    .font(.system(size: 12))
                    .foregroundStyle(engine.otaMessage.isEmpty ? Theme.warn : Theme.textBody)

                if engine.otaState == .flashing || engine.otaState == .verifying {
                    ProgressView(value: engine.otaProgress)
                        .tint(Theme.accent)
                }

                Button {
                    Task { await engine.flash() }
                } label: {
                    Text(engine.otaState == .flashing ? "正在刷写固件 —— 开关已锁定" : "开始刷写")
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(ble.state != .ready || engine.selectedFirmware == nil
                          || engine.otaState == .flashing)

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
        .overlay(alignment: .top) {
            if fwDrawerOpen { fwDrawerPanel }
        }
    }

    /// 展开后铺在卡上的固件抽屉：浮层盖住下面的「已选固件 / 刷写」，布局零位移。
    /// 列表限制在 288pt 的框里自己滚，框再高也不会把页面撑开。
    private var fwDrawerPanel: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text("内置固件")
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
                .frame(height: 288)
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
        let check = v == n ? "全部校验通过（长度 / CRC32 / md5t）"
                           : "校验通过 \(v)/\(n)，对不上的那项在「日志」页打了 ⚠️"
        return "共 \(fwTotalBytes) 字节 · \(n) 个\(check)· 点一行就选中并收起抽屉，不用连盒子，离线也能刷。"
    }

    private var fwBadge: String {
        guard !engine.bundledFirmware.isEmpty else { return "未载入" }
        let head = "\(engine.bundledFirmware.count) 个 · \(fwSections.count) 类"
        return fwDrawerOpen ? head : head + " · 点开"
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

    private func load(_ url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else { return }
        engine.selectedFirmware = XTBoxEngine.firmware(fromFile: url, data: data)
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
