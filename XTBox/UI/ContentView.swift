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
import UIKit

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
    static let button    = Color(hex: 0x2563EB)   // 白字对比度约 5.17:1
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

// MARK: - 屏幕适配

private enum AppLayout {
    static let pageInset: CGFloat = 16
    static let cardInset: CGFloat = 16
    static let minimumHitSize: CGFloat = 44
}

private struct ScaledAppFont: ViewModifier {
    @ScaledMetric private var size: CGFloat
    let weight: Font.Weight
    let design: Font.Design

    init(size: CGFloat, weight: Font.Weight, design: Font.Design) {
        _size = ScaledMetric(wrappedValue: size, relativeTo: .body)
        self.weight = weight
        self.design = design
    }

    func body(content: Content) -> some View {
        content.font(.system(size: size, weight: weight, design: design))
    }
}

private struct ContentHeightPreferenceKey: PreferenceKey {
    static let defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

private extension View {
    func onContentHeightChange(subtracting extraHeight: CGFloat = 0,
                               _ perform: @escaping (CGFloat) -> Void) -> some View {
        background(GeometryReader { geometry in
            Color.clear.preference(key: ContentHeightPreferenceKey.self,
                                   value: max(0, geometry.size.height - extraHeight))
        })
        .onPreferenceChange(ContentHeightPreferenceKey.self, perform: perform)
    }

    func appFont(_ size: CGFloat, weight: Font.Weight = .regular,
                 design: Font.Design = .default) -> some View {
        modifier(ScaledAppFont(size: size, weight: weight, design: design))
    }
}

// MARK: - 基础组件

struct Card<Content: View>: View {
    let title: String
    let badge: String?
    /// true 时这张卡吃满页面剩下的高度（内部自己开小窗口滚）
    var fillsHeight: Bool = false
    private let content: () -> Content

    init(title: String, badge: String? = nil,
         fillsHeight: Bool = false, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.badge = badge
        self.fillsHeight = fillsHeight
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .appFont(16, weight: .semibold)
                    .foregroundStyle(Theme.text)
                    .fixedSize(horizontal: false, vertical: true)
                    .layoutPriority(1)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                if let badge {
                    Text(badge)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .accessibilityLabel(badge)
                        .appFont(12, weight: .medium)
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
        .frame(maxWidth: .infinity, maxHeight: fillsHeight ? CGFloat.infinity : nil, alignment: .top)
        .padding(AppLayout.cardInset)
        .background(RoundedRectangle(cornerRadius: 12).fill(Theme.card))
        .overlay(
            RoundedRectangle(cornerRadius: 12).stroke(Theme.line, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

/// 可折叠抽屉卡片：标题行整行可点，默认收起，展开后才渲染内容
struct DrawerCard<Content: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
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
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.18)) { isOpen.toggle() }
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(title)
                        .appFont(15, weight: .semibold)
                        .foregroundStyle(Theme.text)
                    Spacer(minLength: 4)
                    if let badge {
                        Text(badge)
                            .appFont(12, weight: .medium)
                            .foregroundStyle(Theme.dim)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Capsule().stroke(Theme.line, lineWidth: 1))
                    }
                    Image(systemName: "chevron.down")
                        .appFont(12, weight: .semibold)
                        .foregroundStyle(Theme.dim)
                        .rotationEffect(.degrees(isOpen ? 0 : -90))
                }
                .frame(minHeight: AppLayout.minimumHitSize)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(isOpen ? "已展开" : "已收起")
            .accessibilityHint("点按展开或收起设备诊断")

            if isOpen {
                content()
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(.horizontal, AppLayout.cardInset)
        .padding(.vertical, 8)
        .background(Theme.card)
        .overlay(
            RoundedRectangle(cornerRadius: 12).stroke(Theme.line, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

struct SwitchPill: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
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
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: isOn)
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
                Image(systemName: icon).appFont(12, weight: .bold)
            }
            Text(text)
                .appFont(12, weight: .semibold)
                .lineLimit(1)
                .truncationMode(.tail)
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
            .appFont(15, weight: .semibold)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .foregroundStyle(isEnabled ? Color.white : Theme.dim)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 10)
            .padding(.vertical, 12)
            .frame(minHeight: AppLayout.minimumHitSize)
            .contentShape(Rectangle())
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(isEnabled
                          ? Theme.button.opacity(configuration.isPressed ? 0.75 : 1)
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
            .appFont(15, weight: .medium)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .foregroundStyle(isEnabled ? Theme.textBody : Theme.dim)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 10)
            .padding(.vertical, 12)
            .frame(minHeight: AppLayout.minimumHitSize)
            .contentShape(Rectangle())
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
        .padding(.horizontal, AppLayout.pageInset)
        .padding(.top, 4)
        .padding(.bottom, 12)
        .frame(maxWidth: 720)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .clipped()
        .background(Theme.bg)
    }
}

// MARK: - 固件固定工作区组件

/// 沿用工具类产品的冷灰底色；配对色同时支持明暗外观与高对比度设置。
private enum FirmwareInk {
    private static func paired(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat((hex >> 16) & 255) / 255,
                           green: CGFloat((hex >> 8) & 255) / 255,
                           blue: CGFloat(hex & 255) / 255, alpha: 1)
        })
    }
    static let surface = paired(0xF4F6F9, 0x131A22)
    static let well = paired(0xFFFFFF, 0x0B0F14)
    static let ink = paired(0x18212F, 0xE6EDF3)
    static let secondary = paired(0x516174, 0x9CACC0)
    static let accent = paired(0x1D4ED8, 0x82B6FF)
    static let signal = paired(0x8A4B00, 0xFBBF24)
}

private struct FirmwareControlStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(isEnabled ? FirmwareInk.accent : FirmwareInk.secondary)
            .background(RoundedRectangle(cornerRadius: 10)
                .fill(FirmwareInk.well.opacity(configuration.isPressed ? 0.6 : 1)))
            .overlay(RoundedRectangle(cornerRadius: 10)
                .stroke(FirmwareInk.secondary.opacity(configuration.isPressed ? 0.7 : 0.3), lineWidth: 1))
    }
}

/// 固定原生控件自身的尺寸，避免 SwiftUI 只把 32 pt 控件居中放进 44 pt 外框。
private final class FirmwareSegmentedControl: UISegmentedControl {
    override var intrinsicContentSize: CGSize {
        CGSize(width: super.intrinsicContentSize.width, height: 44)
    }

    override func sizeThatFits(_ size: CGSize) -> CGSize {
        CGSize(width: super.sizeThatFits(size).width, height: 44)
    }
}

/// 原生分段控件直接占满 44 pt 高度，避免 SwiftUI Picker 外框与实际命中区不同。
private struct FirmwareModeControl: UIViewRepresentable {
    @Binding var selection: String
    let titles: [String]
    let values: [String]

    final class Coordinator: NSObject {
        var parent: FirmwareModeControl
        init(_ parent: FirmwareModeControl) { self.parent = parent }
        @objc func changed(_ control: UISegmentedControl) {
            guard parent.values.indices.contains(control.selectedSegmentIndex) else { return }
            parent.selection = parent.values[control.selectedSegmentIndex]
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIView(context: Context) -> UISegmentedControl {
        let control = FirmwareSegmentedControl(items: titles)
        control.apportionsSegmentWidthsByContent = false
        control.accessibilityIdentifier = "firmware.mode"
        control.addTarget(context.coordinator, action: #selector(Coordinator.changed(_:)), for: .valueChanged)
        return control
    }
    func updateUIView(_ control: UISegmentedControl, context: Context) {
        context.coordinator.parent = self
        let font = UIFontMetrics(forTextStyle: .subheadline).scaledFont(
            for: .systemFont(ofSize: 15, weight: .medium), maximumPointSize: 22)
        control.setTitleTextAttributes([.font: font], for: .normal)
        control.setTitleTextAttributes([.font: font], for: .selected)
        UIView.performWithoutAnimation {
            control.selectedSegmentIndex = values.firstIndex(of: selection) ?? UISegmentedControl.noSegment
        }
    }
}

private struct FirmwarePageControls: View {
    @Binding var page: Int
    let count: Int
    let key: String
    private var current: Int { min(max(0, page), max(0, count - 1)) }
    var body: some View {
        HStack(spacing: 8) {
            Button { page = max(0, current - 1) } label: {
                Label("上一页", systemImage: "chevron.left")
                    .frame(minWidth: 86, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .disabled(current == 0)
            .accessibilityIdentifier("firmware.page.previous.\(key)")
            Spacer(minLength: 0)
            Text("\(current + 1) / \(max(1, count))")
                .monospacedDigit()
                .foregroundStyle(FirmwareInk.secondary)
                .accessibilityLabel("第 \(current + 1) 页，共 \(max(1, count)) 页")
                .accessibilityIdentifier("firmware.pager.\(key)")
            Spacer(minLength: 0)
            Button { page = min(count - 1, current + 1) } label: {
                Label("下一页", systemImage: "chevron.right")
                    .labelStyle(.titleAndIcon)
                    .frame(minWidth: 86, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .disabled(current >= count - 1)
            .accessibilityIdentifier("firmware.page.next.\(key)")
        }
        .font(.footnote.weight(.medium))
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .buttonStyle(.borderless)
        .tint(FirmwareInk.accent)
        .frame(height: 44)
    }
}

/// 依实际字体和可用宽高分页；不截去剩余文字，也不创建任何滚动容器。
private struct FirmwareReadingPages: View {
    let text: String
    let fontSize: CGFloat
    var monospaced = false
    @Binding var page: Int
    let key: String

    var body: some View {
        GeometryReader { geometry in
            let font = monospaced ? UIFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)
                                  : UIFont.systemFont(ofSize: fontSize)
            let pages = Self.paginate(text, font: font, width: geometry.size.width,
                                      height: geometry.size.height - 56)
            let current = min(max(0, page), max(0, pages.count - 1))
            if !pages.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text(pages[current])
                    .font(.system(size: fontSize, design: monospaced ? .monospaced : .default))
                    .lineSpacing(5)
                    .foregroundStyle(FirmwareInk.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .textSelection(.enabled)
                    .accessibilityIdentifier("firmware.reading.\(key)")
                FirmwarePageControls(page: $page, count: pages.count, key: key)
            }
            }
        }
    }

    static func paginate(_ text: String, font: UIFont, width: CGFloat, height: CGFloat) -> [String] {
        guard !text.isEmpty else { return [""] }
        // GeometryReader 初始零尺寸时等待真实布局，不把整篇误报成一页。
        guard width > 1, height >= font.lineHeight + 12 else { return [] }
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 5
        let attributes: [NSAttributedString.Key: Any] = [.font: font, .paragraphStyle: paragraph]
        let characters = Array(text)
        var result: [String] = []
        var start = 0
        // 留出字形 leading 余量，避免 SwiftUI / NSString 排版差异遮住末行。
        let limit = height - 12
        while start < characters.count {
            var low = start + 1
            var high = characters.count
            var end = low
            while low <= high {
                let mid = (low + high) / 2
                let candidate = String(characters[start..<mid])
                let measured = (candidate as NSString).boundingRect(
                    with: CGSize(width: max(1, width - 2), height: .greatestFiniteMagnitude),
                    options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: attributes, context: nil)
                if ceil(measured.height) <= limit {
                    end = mid
                    low = mid + 1
                } else { high = mid - 1 }
            }
            result.append(String(characters[start..<end]))
            start = end
        }
        return result.isEmpty ? [text] : result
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
    var specialFw = false     // 需要设备固件支持，实际效果依设备与车辆条件确认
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

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var ble = XTBoxBLE()
    @StateObject private var engine = XTBoxEngine()

    @State private var tab: DockTab = .link
    @State private var showPicker = false
    @State private var showShare = false
    @State private var showImportError = false
    @State private var importErrorMessage = ""
    @State private var shareURL: URL?
    private enum FirmwarePane: String, CaseIterable, Identifiable {
        case preflight, notes, options
        var id: String { rawValue }
        var tabTitle: String {
            switch self {
            case .preflight: return "预检"
            case .notes: return "说明"
            case .options: return "参数"
            }
        }
        var title: String {
            switch self {
            case .preflight: return "预检结果"
            case .notes: return "固件说明"
            case .options: return "刷写参数"
            }
        }
    }

    @State private var fwPane: FirmwarePane = .preflight
    @State private var fwChoosing = false
    @State private var fwSelectionPage = 0
    @State private var fwPreflightPage = 0
    @State private var fwNotesPage = 0
    @State private var fwOptionsPage = 0
    @ScaledMetric(relativeTo: .body) private var fwReadingSize: CGFloat = 17
    @State private var flashAgree = false
    @State private var localFirmware: [URL] = []
    @State private var diagnosticsOpen = false
    @State private var followLog = true
    @State private var preflightCache: [String: FwPreflight] = [:]
    @State private var linkContentHeight: CGFloat = 0

    init(initialTab: DockTab = .link) {
        _tab = State(initialValue: initialTab)
    }

    /// 开关标识与顺序对齐镜像站 app.js 的 SW_DEFS，支持说明以当前设备为准。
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
                   desc: "需固件支持：启用界面层级注入与自动泊车；0x3FD mux1 层级改 7+b47，同时启用 0x331 收→改→重发（TLSSC 免重启）。",
                   specialFw: true),
        SwitchItem(id: "SUMMON",    label: "召唤解锁",
                   desc: "需固件支持，并同时启用 EAP；通过 0x3FD mux1 清 b19。",
                   specialFw: true)
    ]

    /// 七项常显；状态取当前连接回读，操作取已确认的设备读写通道。
    private var visibleSwitches: [SwitchItem] { Self.switchDefs }

    private var switchProtocolConfirmed: Bool {
        engine.channel == .v5 || engine.channel == .covert
    }

    var body: some View {
        VStack(spacing: 0) {
            header
                .dynamicTypeSize(...(tab == .firmware ? .xxxLarge : .accessibility5))
            NavigationContainer {
                switch tab {
                case .link:     linkSection
                case .switches: switchesSection
                case .firmware: firmwareSection
                case .log:      logSection
                }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            dock.dynamicTypeSize(...(tab == .firmware ? .xxxLarge : .accessibility5))
        }
        .background(Theme.bg.ignoresSafeArea())
        .onChange(of: tab) { _ in fwChoosing = false }
        .onAppear {
            engine.ble = ble
            engine.loadBundledFirmware()
            if preflightCache.isEmpty {
                for fw in engine.bundledFirmware { cachePreflight(fw) }
            }
            if let fw = engine.selectedFirmware { cachePreflight(fw) }
            scanLocalFirmware()
        }
        .onChange(of: engine.selectedFirmware) { fw in
            flashAgree = false
            fwChoosing = false
            fwPane = .preflight
            fwPreflightPage = 0
            fwNotesPage = 0
            if let fw { cachePreflight(fw) }
        }
        // 用「导入模式」的选择器：选中即复制进沙盒，不依赖就地打开
        .sheet(isPresented: $showPicker) {
            DocumentPicker { urls in
                showPicker = false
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
        .alert("固件导入未完成", isPresented: $showImportError) {
            Button("知道了", role: .cancel) {}
        } message: {
            Text(importErrorMessage)
        }
    }

    // MARK: 头部

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("小特盒子 2.0")
                    .appFont(20, weight: .semibold)
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .layoutPriority(1)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 12)
                if ble.state == .ready {
                    StatusPill(text: ble.state.text, kind: .ok, icon: "checkmark.circle.fill")
                } else {
                    StatusPill(text: ble.state.text, kind: stateKind)
                }
            }
        }
        .padding(.horizontal, AppLayout.pageInset)
        .padding(.top, 12)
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

    private var otaBusy: Bool {
        switch engine.otaState {
        case .enteringOTA, .flashing, .verifying, .rebooting: return true
        case .idle, .recovering: return false
        }
    }

    private var deviceOperationBusy: Bool {
        engine.isReading || engine.pendingSwitch != nil || engine.allOffBusy
    }

    private var connectionBusy: Bool {
        switch ble.state {
        case .scanning, .connecting, .discovering: return true
        default: return false
        }
    }

    // MARK: 连接（对齐镜像站「1 · 连接盒子」）

    /// 连接提示：镜像站那条 hint 的 iOS 版，按状态换话
    private var linkHint: String {
        switch ble.state {
        case .scanning:
            return "正在搜附近的小特盒子…会自动连接识别到的 XiaoteBox 设备。"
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
            return "点下面的按钮，搜索并连接附近的小特盒子，自动识别名字以 XiaoteBox 开头的设备。"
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
        GeometryReader { geometry in
            let extraHeight = linkContentHeight > 0 ? max(0, geometry.size.height - linkContentHeight) : 0
            Group {
                if linkContentHeight > geometry.size.height + 0.5 {
                    // 小屏或大字号仅按原文自然高度整组滚动，须知本身没有滚动窗口。
                    ScrollView(.vertical, showsIndicators: false) {
                        linkCards()
                    }
                } else {
                    // 连接卡保持紧凑，剩余高度均分到三段须知的上下留白。
                    linkCards(extraHeight: extraHeight)
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height, alignment: .top)
        }
    }

    /// 紧凑操作区 + 自适应阅读区：须知附注自然落在页面底部。
    private func linkCards(extraHeight: CGFloat = 0) -> some View {
        VStack(spacing: 10) {
            Card(title: "连接盒子", badge: ble.state.text) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(linkHint)
                        .appFont(13)
                        .foregroundStyle(linkHintWarn ? Theme.note : Theme.dim)
                        .fixedSize(horizontal: false, vertical: true)

                    if ble.state == .ready {
                        VStack(alignment: .leading, spacing: 4) {
                            row("设备", ble.deviceName.isEmpty ? "—" : ble.deviceName)
                            row("MCU 版本", ble.firmwareVersion.isEmpty ? "—" : ble.firmwareVersion)
                        }
                    }

                    Button { ble.startScan() } label: {
                        HStack(spacing: 8) {
                            if connectionBusy { ProgressView().tint(Theme.dim) }
                            Text(connectionBusy ? ble.state.text : "选择盒子并连接")
                        }
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(connectionBusy || ble.state == .ready || otaBusy)

                    HStack(spacing: 8) {
                        Button(connectionBusy ? "取消连接" : "断开") { ble.disconnect() }
                            .buttonStyle(SecondaryButtonStyle())
                            .disabled((ble.state != .ready && !connectionBusy) || otaBusy)
                        Button(engine.isReading ? "正在刷新…" : "刷新状态") {
                            Task { await engine.readState() }
                        }
                        .buttonStyle(SecondaryButtonStyle())
                        .disabled(ble.state != .ready || deviceOperationBusy || otaBusy)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            safetyCard(extraHeight: extraHeight)
        }
        .frame(maxWidth: .infinity, alignment: .top)
        .fixedSize(horizontal: false, vertical: true)
        .onContentHeightChange(subtracting: extraHeight) { naturalHeight in
            // 偏好值已扣掉分配的留白，保持自然高度与视口高度相互独立。
            if abs(linkContentHeight - naturalHeight) > 0.5 { linkContentHeight = naturalHeight }
        }
    }

    // MARK: 实车测试安全须知

    /// 一条一段金框：文字照抄实车须知，别改口气
    private func safetyBox(_ text: String, extraHeight: CGFloat = 0) -> some View {
        Text(text)
            .appFont(13)
            .foregroundStyle(Theme.note)
            .lineSpacing(2)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 10)
            .padding(.vertical, 10 + extraHeight / 2)
            .background(Theme.card2.opacity(0.72))
            .overlay(
                RoundedRectangle(cornerRadius: 10).stroke(Theme.noteLine, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private func safetyCard(extraHeight: CGFloat = 0) -> some View {
        Card(title: "实车测试安全须知", badge: "先读再试") {
            VStack(alignment: .leading, spacing: 8) {
                safetyBox("测试前必做： ① 车辆停稳、挂 P 档、空载；② 选封闭场地或空旷路段，不要在公共道路或车流密集处测试；③ 车上不要坐人（尤其不要坐后排）；④ 先确认原厂功能与仪表显示一切正常，再逐项开启。", extraHeight: extraHeight / 3)

                safetyBox("测试中： ① 一次只开一个功能，确认表现正常再开下一个，不要同时叠加多个改动；② 行车中禁止操作手机、禁止刷写固件，需要操作请先停车；③ 任何一步出现异常（仪表报警、异响、动力异常、功能误触发），立即停止测试，关闭对应开关并回退固件。", extraHeight: extraHeight / 3)

                safetyBox("测试边界与可用性提醒： 红绿灯自动启停、绿灯续行等辅助驾驶实验功能，严禁在公共道路上启用或测试，仅限在封闭场地内做功能验证。本工具为临时交流测试用途，不保证持续有效或长期可用，如需恢复官方原版，请直接使用官方 App（或官方小程序）恢复原厂版本即可。", extraHeight: extraHeight / 3)

                Text("建议每次测试前后各记录一次车辆状态（仪表、报警、续航），有问题可对照回溯。")
                    .appFont(12)
                    .foregroundStyle(Theme.dim)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: 开关

    private var switchBadge: String {
        if ble.state != .ready { return engine.isReading ? engine.readStage : "未连接" }
        if engine.status == nil { return engine.isReading ? "正在读取" : "状态未同步" }
        switch engine.channel {
        case .v5:     return "v5 通道"
        case .covert: return "144/0 隐道"
        case .none:   return engine.isReading ? engine.readStage : "已连接"
        }
    }

    private var switchesSection: some View {
        Card(title: "功能开关", badge: switchBadge, fillsHeight: true) {
            VStack(alignment: .leading, spacing: 10) {
                ScrollView(.vertical, showsIndicators: true) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("连接盒子并同步状态后，可操作下列开关。写入后会自动回读校验，界面以盒子实际返回的状态为准。")
                            .appFont(13)
                            .foregroundStyle(Theme.dim)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.bottom, 10)

                        ForEach(visibleSwitches) { sw in
                            switchRow(sw)
                            if sw.id != visibleSwitches.last?.id {
                                Divider().overlay(Theme.line)
                            }
                        }

                        if visibleSwitches.contains(where: { $0.specialFw }) {
                            Text("标注「需固件支持」的功能是否生效，取决于盒子当前固件及车辆条件。待刷文件的选择不代表设备已支持；状态读回一致也不等于功能效果已通过实车验证。")
                                .appFont(12)
                                .foregroundStyle(Theme.dim)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.top, 10)
                        }
                        Text("开关改动会立即写入盒子。写入后自动回读校验，回读一致表示设置位已同步。")
                            .appFont(12)
                            .foregroundStyle(Theme.dim)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 8)
                        Text("「全部关闭」只清功能位，模式位（绿灯续行使能 0x10 / 绿灯续行 0x08）保留，不会被误清。")
                            .appFont(12)
                            .foregroundStyle(Theme.dim)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 4)
                    }
                    .padding(.bottom, 4)
                }
                .frame(minHeight: 0, maxHeight: .infinity)

                Divider().overlay(Theme.line)
                if ble.state != .ready {
                    Button {
                        tab = .link
                    } label: {
                        Label("先到「连接」页连接小特盒子", systemImage: "arrow.up.forward.app")
                            .appFont(12, weight: .medium)
                            .foregroundStyle(Theme.warn)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                Button {
                    Task { await engine.allOff() }
                } label: {
                    Text(engine.allOffBusy ? "正在关闭…" : "全部关闭（保留模式位）")
                }
                .buttonStyle(SecondaryButtonStyle())
                .disabled(ble.state != .ready || engine.status == nil || !switchProtocolConfirmed
                          || deviceOperationBusy || otaBusy)
            }
            .frame(maxHeight: .infinity, alignment: .top)
        }
    }

    private func switchRow(_ sw: SwitchItem) -> some View {
        let connected = ble.state == .ready
        let known = connected && engine.status != nil
        let on = known && XTBoxEngine.isSwitchOn(engine.flags, sw.id)
        let unmet = known && (sw.needs != nil) && on
            && !XTBoxEngine.isSwitchOn(engine.flags, sw.needs ?? "")
        let busy = engine.pendingSwitch == sw.id
        return HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Text(sw.label)
                    .appFont(15, weight: .medium)
                    .foregroundStyle(Theme.text)
                    .fixedSize(horizontal: false, vertical: true)
                if sw.specialFw {
                    Text("需固件支持")
                        .appFont(12, weight: .medium)
                        .foregroundStyle(Theme.warn)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Theme.warnBg))
                }
                if !known {
                    Text(engine.isReading ? "正在读取" : "状态未同步")
                        .appFont(12, weight: .medium)
                        .foregroundStyle(Theme.dim)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text(sw.desc)
                    .appFont(12)
                    .foregroundStyle(Theme.dim)
                    .fixedSize(horizontal: false, vertical: true)
                if unmet {
                    Text("⚠ 闸门使能未开，此功能不会生效")
                        .appFont(12)
                        .foregroundStyle(Theme.warn)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button {
                Task { await engine.toggle(sw.id) }
            } label: {
                ZStack {
                    if known {
                        SwitchPill(isOn: on)
                    } else {
                        Capsule()
                            .fill(Theme.lineSoft)
                            .overlay(Text("—").appFont(13, weight: .medium).foregroundStyle(Theme.dim))
                            .frame(width: 44, height: 26)
                    }
                    if busy { ProgressView().tint(Theme.text) }
                }
                .frame(width: 52, height: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!known || !switchProtocolConfirmed || deviceOperationBusy || otaBusy)
            .accessibilityLabel(sw.label)
            .accessibilityValue(!connected ? "未连接，状态未知"
                                : (!known ? (engine.isReading ? "正在读取，状态未知" : "状态未同步，状态未知")
                                   : (on ? "开启" : "关闭")))
            .accessibilityHint(sw.desc)
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 8)
        .background(unmet ? Theme.warnBg.opacity(0.55)
                    : (sw.specialFw ? Theme.card2.opacity(0.6) : Color.clear))
        .clipShape(RoundedRectangle(cornerRadius: 8))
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

    private func preflightKey(_ fw: XTBoxEngine.Firmware) -> String {
        fw.url?.absoluteString ?? fw.id
    }

    private func cachePreflight(_ fw: XTBoxEngine.Firmware) {
        preflightCache[preflightKey(fw)] = calculatePreflight(fw)
    }

    private func preflight(_ fw: XTBoxEngine.Firmware) -> FwPreflight {
        preflightCache[preflightKey(fw)] ?? calculatePreflight(fw)
    }

    // 预检只在载入 / 更换文件时重新算，避免每条 BLE 日志都触发整包 CRC 运算。
    private func calculatePreflight(_ fw: XTBoxEngine.Firmware) -> FwPreflight {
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

    private var otaStatusText: String {
        switch engine.otaState {
        case .idle: return "待刷写"
        case .enteringOTA: return "准备刷写"
        case .flashing: return "刷写中 \(Int(engine.otaProgress * 100))%"
        case .verifying: return "校验中"
        case .rebooting: return "等待重启"
        case .recovering: return "需检查日志"
        }
    }

    /// 固定工作台：三个外框永久占位，仅替换工作区内容；没有滚动或位移转场。
    private var firmwareSection: some View {
        GeometryReader { geometry in
            let compact = geometry.size.height < 600
            VStack(alignment: .leading, spacing: compact ? 8 : 12) {
                if !compact {
                    HStack {
                        Text("选择固件与刷写")
                            .font(.headline)
                            .accessibilityAddTraits(.isHeader)
                        Spacer(minLength: 8)
                        Text(otaStatusText).font(.caption).foregroundStyle(FirmwareInk.secondary)
                    }
                    .frame(height: 28)
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                }

                fwSelectRow(compact: compact)
                    .frame(height: compact ? 44 : 76)

                FirmwareModeControl(selection: Binding(
                    get: { fwChoosing ? "" : fwPane.rawValue },
                    set: { rawValue in
                        if let pane = FirmwarePane(rawValue: rawValue) { fwPane = pane }
                        fwChoosing = false
                    }),
                    titles: FirmwarePane.allCases.map { $0.tabTitle },
                    values: FirmwarePane.allCases.map { $0.rawValue })
                .frame(height: 44)
                .accessibilityLabel("固件详情")

                fwWorkspace
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .layoutPriority(1)

                fwActionBar(compact: compact)
            }
            .padding(compact ? 10 : 16)
            .frame(width: geometry.size.width, height: geometry.size.height, alignment: .top)
            .background(RoundedRectangle(cornerRadius: 16).fill(FirmwareInk.surface))
            .foregroundStyle(FirmwareInk.ink)
            .transaction { transaction in
                transaction.animation = nil
                transaction.disablesAnimations = true
            }
        }
    }

    private func fwSelectRow(compact: Bool) -> some View {
        let sel = engine.selectedFirmware
        return Button {
            scanLocalFirmware()
            fwChoosing.toggle()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "cpu")
                    .font(.system(size: 25, weight: .regular))
                    .foregroundStyle(FirmwareInk.secondary)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 5) {
                    Text(sel.map { fwRowText($0).title } ?? "选择固件")
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(compact ? 1 : 2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier("firmware.selected.title")
                    if !compact {
                        Text(sel.map { "\($0.size.formatted()) 字节 · 点按更换" }
                             ?? "内置固件或本机 .bin 文件")
                            .font(.caption)
                            .foregroundStyle(FirmwareInk.secondary)
                            .lineLimit(1)
                    }
                }
                Image(systemName: fwChoosing ? "xmark" : "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(FirmwareInk.accent)
                    .frame(width: 24)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(FirmwareControlStyle())
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .disabled(otaBusy)
        .accessibilityLabel(sel.map { "当前固件：\(fwRowText($0).title)，更换固件" } ?? "选择固件")
        .accessibilityValue(fwChoosing ? "正在选择" : "已收起")
        .accessibilityIdentifier("firmware.trigger.selection")
    }

    private var fwWorkspace: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(fwChoosing ? "固件库" : fwPane.title)
                    .font(.subheadline.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 4)
                if fwChoosing {
                    Button {
                        fwChoosing = false
                        showPicker = true
                    } label: {
                        Text("导入")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(FirmwareInk.accent)
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(otaBusy)
                    .accessibilityLabel("导入 .bin 文件")
                    .accessibilityIdentifier("firmware.import")
                    Button { fwChoosing = false } label: {
                        Text("完成")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(FirmwareInk.accent)
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("firmware.selection.done")
                } else if fwPane == .options {
                    Button {
                        Task { await engine.unlockWriteChannel() }
                    } label: {
                        Text("解锁通道")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(FirmwareInk.accent)
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(otaBusy || deviceOperationBusy)
                    .accessibilityLabel("解除写通道锁定")
                    .accessibilityIdentifier("firmware.unlock")
                } else if fwPane == .preflight {
                    let pf = engine.selectedFirmware.map { preflight($0) } ?? FwPreflight()
                    Label(pf.verdict, systemImage: pf.ok ? "checkmark.circle.fill" : "info.circle")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(pf.ok ? FirmwareInk.accent : FirmwareInk.signal)
                        .lineLimit(1)
                        .accessibilityIdentifier("firmware.status")
                }
            }
            .frame(height: 44)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)

            Group {
                if fwChoosing {
                    fwSelectionContent
                } else {
                    switch fwPane {
                    case .preflight:
                        FirmwareReadingPages(text: fwPreflightText, fontSize: fwReadingSize,
                                             monospaced: true, page: $fwPreflightPage, key: "preflight")
                    case .notes:
                        FirmwareReadingPages(text: fwNotesText, fontSize: fwReadingSize,
                                             page: $fwNotesPage, key: "notes")
                    case .options:
                        fwOptionsContent
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 6)
        .background(RoundedRectangle(cornerRadius: 12).fill(FirmwareInk.well))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("firmware.workspace.\(fwChoosing ? "selection" : fwPane.rawValue)")
    }

    private var fwPreflightText: String {
        guard let fw = engine.selectedFirmware else {
            return "请先选择内置固件，或导入一个 .bin 文件。\n\n预检在本机离线完成，不需要连接盒子。"
        }
        let pf = preflight(fw)
        let message = engine.otaMessage.isEmpty ? "" : "刷写状态\n\(engine.otaMessage)\n\n"
        return message + "文件名\n\(fw.url?.lastPathComponent ?? fw.label)\n\n"
            + "大小\n\(pf.sizeText)\n\n头长字段\n\(pf.lenText)\n\n"
            + "完整性值\n\(pf.md5Text)\n\nCRC32\n\(pf.crcText)\n\n"
            + "向量表\n\(pf.vectorText)\n\n版本串\n\(pf.verText)\n\n"
            + "预检仅检查文件结构与清单，不代表已经验证车辆适配。"
    }

    private var fwNotesText: String {
        let note = engine.selectedFirmware?.note ?? "暂无固件说明，请先选择固件。"
        return note + "\n\n刷写须知\n"
            + "⚠️ 请注意固件是否正确，选错可能导致盒子变砖\n\n"
            + "我知道刷写有风险：中途断电会停在 bootloader，回退需重刷官方原版。\n\n"
            + "刷写过程中不要锁屏、不要切后台、不要离开 App。刷完盒子会重启并暂时掉线，属正常现象。\n\n"
            + "刷写期间不支持中止 —— 中途断电或退出会写坏固件。请保持前台等它跑完。"
    }

    private var fwOptionsContent: some View {
        GeometryReader { geometry in
            let single = geometry.size.height < 208
            let count = single ? 3 : 2
            let current = min(fwOptionsPage, count - 1)
            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 10) {
                    if current == 0 {
                        fwStepRow("每包重试", value: $engine.flashRetries, range: 1...20,
                                  unit: " 次", key: "retries")
                    }
                    if (!single && current == 0) || (single && current == 1) {
                        fwStepRow("包间延时", value: $engine.flashGapMs, range: 0...500,
                                  unit: " ms", key: "gap")
                    }
                    if current == count - 1 {
                        Text("丢包时延时设为 10–20 ms；重试越多，失败时等待越久。")
                            .font(.footnote)
                            .foregroundStyle(FirmwareInk.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                FirmwarePageControls(page: $fwOptionsPage, count: count, key: "options")
            }
        }
    }

    private func fwStepRow(_ title: String, value: Binding<Int>, range: ClosedRange<Int>,
                           unit: String, key: String) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.subheadline).foregroundStyle(FirmwareInk.secondary)
                Text("\(value.wrappedValue)\(unit)")
                    .font(.subheadline.monospacedDigit().weight(.semibold))
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Stepper(title, value: value, in: range)
                .labelsHidden()
                .fixedSize()
                .disabled(otaBusy)
                .accessibilityLabel(title)
                .accessibilityValue("\(value.wrappedValue)\(unit)")
                .accessibilityIdentifier("firmware.stepper.\(key)")
        }
        .frame(minHeight: 60)
    }

    private func fwActionBar(compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            ProgressView(value: engine.otaProgress)
                .tint(FirmwareInk.accent)
                .frame(height: 4)
                .opacity(otaBusy ? 1 : 0)
                .accessibilityHidden(!otaBusy)
                .accessibilityLabel("固件刷写进度")

            Text("刷写期间不支持中止 —— 中途断电或退出会写坏固件。请保持前台等它跑完。")
                .font(.caption)
                .foregroundStyle(FirmwareInk.signal)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
                .accessibilityIdentifier("firmware.warning")

            Button { flashAgree.toggle() } label: {
                Label("我已核对固件并了解风险", systemImage: flashAgree ? "checkmark.square.fill" : "square")
                    .font(.subheadline)
                    .foregroundStyle(flashAgree ? FirmwareInk.ink : FirmwareInk.secondary)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(otaBusy)
            .accessibilityValue(flashAgree ? "已勾选" : "未勾选")
            .accessibilityIdentifier("firmware.agreement")

            Button { Task { await engine.flash() } } label: {
                Text(otaBusy ? otaStatusText : "开始刷写")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderedProminent)
            .tint(Theme.button)
            .disabled(ble.state != .ready || engine.selectedFirmware == nil
                      || !(engine.selectedFirmware.map { preflight($0).ok } ?? false)
                      || !flashAgree || otaBusy || deviceOperationBusy)
            .accessibilityIdentifier("firmware.start")

            Text(fwBlockReason ?? "已就绪，请确认固件适配后开始。")
                .font(.caption)
                .foregroundStyle(FirmwareInk.secondary)
                .frame(maxWidth: .infinity, minHeight: 30, alignment: .topLeading)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("firmware.blockReason")
        }
        .dynamicTypeSize(...(compact ? DynamicTypeSize.large : DynamicTypeSize.xxxLarge))
    }

    private var fwBlockReason: String? {
        if otaBusy { return "正在刷写，请保持前台并等待完成。" }
        if ble.state != .ready { return "先连上盒子，「开始刷写」才会亮。" }
        if deviceOperationBusy { return "正在同步开关，请等待完成。" }
        guard let fw = engine.selectedFirmware else { return "请先选择固件。" }
        if !preflight(fw).ok { return "预检未通过，请查看预检结果。" }
        if !flashAgree { return "请核对固件并勾选风险确认。" }
        return nil
    }

    private var fwSelectionContent: some View {
        GeometryReader { geometry in
            let rowHeight: CGFloat = 64
            let pageSize = max(1, Int((geometry.size.height - 50) / rowHeight))
            let total = localFirmware.count + fwSections.reduce(0) { $0 + $1.items.count }
            let count = max(1, (total + pageSize - 1) / pageSize)
            let start = min(fwSelectionPage, count - 1) * pageSize
            let bundled = fwSections.flatMap { $0.items }
            VStack(alignment: .leading, spacing: 6) {
                VStack(alignment: .leading, spacing: 0) {
                    if total == 0 {
                        Text("没有内置固件，请导入 .bin 文件。")
                            .font(.subheadline).foregroundStyle(FirmwareInk.secondary)
                    }
                    ForEach(Array(start..<min(start + pageSize, total)), id: \.self) { index in
                        if index < localFirmware.count {
                            let url = localFirmware[index]
                            Button { load(url) } label: {
                                fwChoiceLabel(url.lastPathComponent, detail: "本机文件", selected: engine.selectedFirmware?.url == url)
                            }
                            .accessibilityIdentifier("firmware.local.\(index)")
                        } else {
                            let fw = bundled[index - localFirmware.count]
                            Button {
                                engine.selectBundled(id: fw.id)
                                fwChoosing = false
                                fwPane = .preflight
                            } label: {
                                fwChoiceLabel(fwRowText(fw).title, detail: fwGroupTitle(fw),
                                              selected: engine.selectedFirmware?.id == fw.id)
                            }
                            .accessibilityIdentifier("firmware.choice.\(fw.id)")
                            .accessibilityAddTraits(engine.selectedFirmware?.id == fw.id ? .isSelected : [])
                        }
                    }
                }
                .buttonStyle(.plain)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

                FirmwarePageControls(page: $fwSelectionPage, count: count, key: "selection")
            }
        }
    }

    private func fwChoiceLabel(_ title: String, detail: String, selected: Bool) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.subheadline.weight(.medium)).lineLimit(1)
                Text(detail).font(.caption).foregroundStyle(FirmwareInk.secondary).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(selected ? FirmwareInk.accent : FirmwareInk.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
        .contentShape(Rectangle())
        .foregroundStyle(FirmwareInk.ink)
        .accessibilityElement(children: .combine)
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

    // MARK: 日志

    private var logSection: some View {
        GeometryReader { geometry in
            VStack(spacing: 12) {
                DrawerCard(title: "设备诊断", badge: diagnosticsOpen ? "收起" : "点开查看",
                           isOpen: $diagnosticsOpen) {
                    ScrollView(.vertical, showsIndicators: true) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("设备调试日志")
                                .appFont(13, weight: .semibold)
                                .foregroundStyle(Theme.accent2)
                            row("固件读到的 flags", ble.state == .ready ? String(format: "0x%02X", engine.flags) : "—")
                            row("0x3FD 钩子命中次数", engine.status.map { "\($0.inj3fd)" } ?? "—")
                            row("最后命中层级 b40-42", engine.status.map { "\($0.cnt331)" } ?? "—")
                            row("危险帧累计拦截", "\(engine.dangerBlocked)")
                            Divider().overlay(Theme.line)
                            Text("0x370 EPAS 侦察")
                                .appFont(13, weight: .semibold)
                                .foregroundStyle(Theme.accent2)
                            row("改造固件（隐道）", engine.support == .covert || engine.support == .v5 ? "可用" : "—")
                            row("144/0 隐道分页", engine.channel == .covert ? "当前通道" : "待尝试")
                            row("v5 探针/分页", engine.channel == .v5 ? "当前通道" : "待尝试")
                        }
                        .padding(.bottom, 4)
                    }
                    .frame(height: min(240, geometry.size.height * 0.35))
                }

                Card(title: "日志", badge: "最近 \(min(200, ble.logLines.count)) 条", fillsHeight: true) {
                    VStack(alignment: .leading, spacing: 10) {
                        ScrollViewReader { reader in
                            ScrollView(.vertical, showsIndicators: true) {
                                LazyVStack(alignment: .leading, spacing: 8) {
                                    if ble.logLines.isEmpty {
                                        Text("暂无记录\n\n连接盒子后，这里会逐条记录每一帧收发。")
                                            .appFont(13, design: .monospaced)
                                            .foregroundStyle(Theme.dim)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                    } else {
                                        ForEach(Array(ble.logLines.suffix(200).indices), id: \.self) { i in
                                            Text(ble.logLines[i])
                                                .appFont(12, design: .monospaced)
                                                .foregroundStyle(Theme.textBody)
                                                .fixedSize(horizontal: false, vertical: true)
                                                .frame(maxWidth: .infinity, alignment: .leading)
                                        }
                                    }
                                    Color.clear.frame(height: 1).id("log-tail")
                                }
                                .textSelection(.enabled)
                                .padding(.trailing, 4)
                            }
                            .simultaneousGesture(DragGesture().onChanged { _ in followLog = false })
                            .onAppear { if followLog { reader.scrollTo("log-tail", anchor: .bottom) } }
                            .onChange(of: ble.logLines.last) { _ in
                                if followLog { reader.scrollTo("log-tail", anchor: .bottom) }
                            }
                            .onChange(of: followLog) { follow in
                                if follow { reader.scrollTo("log-tail", anchor: .bottom) }
                            }
                        }
                        .frame(minHeight: 0, maxHeight: .infinity)
                        HStack(spacing: 8) {
                            Button("导出诊断日志") { exportLog() }
                                .buttonStyle(SecondaryButtonStyle())
                            Button { followLog.toggle() } label: {
                                Image(systemName: followLog ? "arrow.down.to.line.circle.fill" : "arrow.down.to.line.circle")
                                    .appFont(20)
                                    .foregroundStyle(followLog ? Theme.accent2 : Theme.dim)
                                    .frame(width: 48, height: 48)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("跟随最新日志")
                            .accessibilityValue(followLog ? "开启" : "关闭")
                        }
                    }
                    .frame(maxHeight: .infinity, alignment: .top)
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height, alignment: .top)
        }
    }

    private func row(_ k: String, _ v: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(k)
                .appFont(12)
                .foregroundStyle(Theme.dim)
                .fixedSize(horizontal: false, vertical: true)
                .layoutPriority(1)
            Text(v)
                .appFont(13, design: .monospaced)
                .foregroundStyle(Theme.textBody)
                .multilineTextAlignment(.trailing)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: 底部 Dock

    private var dock: some View {
        HStack(spacing: 0) {
            ForEach(DockTab.allCases) { t in
                Button {
                    tab = t
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: t.icon).appFont(20)
                        Text(t.title).appFont(12, weight: tab == t ? .semibold : .medium)
                    }
                    .foregroundStyle(tab == t ? Theme.accent2 : Theme.dim)
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(tab == t ? .isSelected : [])
            }
        }
        .background(Theme.card.ignoresSafeArea(edges: .bottom))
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
        let fw = XTBoxEngine.firmware(fromFile: url, data: data)
        engine.selectedFirmware = fw
        fwChoosing = false
        fwPane = .preflight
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
        Group {
            ForEach(ContentView.DockTab.allCases) { tab in
                ContentView(initialTab: tab)
                    .preferredColorScheme(.dark)
                    .previewDevice(PreviewDevice(rawValue: "iPhone 13 Pro Max"))
                    .previewDisplayName("13 Pro Max · \(tab.title)")
            }
            ContentView(initialTab: .switches)
                .preferredColorScheme(.dark)
                .environment(\.dynamicTypeSize, .accessibility3)
                .previewDevice(PreviewDevice(rawValue: "iPhone 13 Pro Max"))
                .previewDisplayName("13 Pro Max · 大字开关")
        }
    }
}
