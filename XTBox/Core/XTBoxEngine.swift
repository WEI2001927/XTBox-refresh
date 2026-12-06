//
//  XTBoxEngine.swift
//  小特盒子2.0
//
//  业务层：能力判定 / 开关读写 / OTA 状态机 / 固件清单
//

import Foundation
import Combine

final class XTBoxEngine: ObservableObject {

    // MARK: 能力

    enum Support: String {
        case unknown
        case v5          // 新版 0x82 标准通道
        case covert      // 144/0 隐道
        case none
    }

    enum Channel: String {
        case none
        case v5
        case covert
    }

    // MARK: 固件

    /// 默认预选固件：稳定版·表盘兼容（保留官方版本号 1.1.49、支持官方表盘、已实车验证）
    static let defaultFirmwareID = "mcu_1.1.49_dialcompat"

    struct Firmware: Identifiable, Equatable {
        let id: String
        let label: String
        let note: String
        let group: String
        let url: URL?
        let data: [UInt8]
        var size: Int { data.count }
        var crcHex: String { String(format: "%08X", XTCrc32.compute(data)) }
        /// 固件头 0x25A..0x269 的 16 个 ASCII 十六进制字符（整包 MD5[8:24] 大写）
        var md5t: String {
            guard data.count >= 0x26A else { return "—" }
            return String(bytes: data[0x25A..<0x26A], encoding: .ascii) ?? "—"
        }
        var version: String {
            guard let head = String(bytes: data[0..<min(0x400, data.count)], encoding: .ascii) else { return "—" }
            guard let r = head.range(of: "MCU_") else { return "—" }
            let tail = head[r.lowerBound...].prefix(28)
            return String(tail.prefix { $0.isLetter || $0.isNumber || $0 == "_" || $0 == "." })
        }
    }

    // MARK: 对外状态

    var ble: XTBoxBLE? { didSet { bind() } }

    @Published private(set) var support: Support = .unknown
    @Published private(set) var isR3b = false
    @Published private(set) var isVr4 = false
    @Published private(set) var channel: Channel = .none

    @Published var flags: UInt8 = 0
    @Published var intentFlags: UInt8 = 0
    @Published private(set) var status: XTSwitch.Status?

    @Published private(set) var pendingSwitch: String?
    @Published private(set) var allOffBusy = false
    @Published private(set) var isReading = false
    @Published private(set) var readStage = "读取开关状态"

    /// 刷写参数，对齐镜像站「4 · 刷写」的每包重试 / 包间延时
    @Published var flashRetries: Int = 8
    @Published var flashGapMs: Int = 0

    @Published private(set) var otaState: XTO.OtaState = .idle
    @Published private(set) var otaProgress: Double = 0
    @Published private(set) var otaMessage = ""

    @Published private(set) var dangerBlocked = 0
    @Published private(set) var r79Unlocked = false

    @Published var selectedFirmware: Firmware?

    /// 随 App 打包的 12 个固件（Resources/Firmware/），启动后按目录读入
    @Published private(set) var bundledVerified = 0   // 长度/CRC32/md5t 三项都对得上的个数
    @Published private(set) var bundledFirmware: [Firmware] = []
    @Published private(set) var bundledLoaded = false

    private var bag = Set<AnyCancellable>()
    private var rebootWatchdog: Task<Void, Never>?

    init(ble: XTBoxBLE? = nil) {
        self.ble = ble
        bind()
    }

    private func bind() {
        bag.removeAll()
        guard let ble else { return }
        ble.$state
            .removeDuplicates()
            .sink { [weak self] st in
                guard let self else { return }
                if st == .ready {
                    let wasWaitingForReboot = self.otaState == .rebooting
                    Task {
                        await self.readState()
                        if wasWaitingForReboot, self.otaState == .rebooting,
                           self.ble?.state == .ready {
                            self.rebootWatchdog?.cancel()
                            self.setOtaState(.idle, "小特盒子已重新连接")
                            self.ble?.log("小特盒子已重新连接，刷写锁定已解除")
                        }
                    }
                }
            }
            .store(in: &bag)

        ble.$dangerBlockedCount
            .assign(to: &$dangerBlocked)
    }

    // MARK: 读状态

    func readState() async {
        guard let ble, ble.state == .ready else { return }
        isReading = true
        defer { isReading = false }

        // 先要一次版本串（0x72/0x00），拿不到也不影响后面读开关
        readStage = "正在校验固件版本"
        if let payload = try? await ble.request(frame: XTOTA.versionFrame(type: [0]),
                                                expect: [(0x72, 0x00)],
                                                timeoutMs: 1500) {
            let text = String(bytes: payload.filter { (0x20...0x7E).contains($0) }, encoding: .ascii)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !text.isEmpty { ble.updateFirmwareVersion(text) }
        }
        firmwareVersionCheck(ble.firmwareVersion)

        if await readViaV5() { return }
        readStage = "尝试隐道 / 标准通道…"
        _ = await readViaLegacy(covertFirst: true)
    }

    private func firmwareVersionCheck(_ v: String) {
        isR3b = XTSwitch.isVr3b(v)
        isVr4 = XTSwitch.isVr4(v)
    }

    private func readViaV5() async -> Bool {
        guard let ble else { return false }
        readStage = "尝试 v5 探针…"
        do {
            _ = try await ble.request(frame: XTSwitch.buildProbeSet(flags: [flags]),
                                      expect: [(0x82, 0x00), (0x82, 0x02)])
        } catch {
            return false
        }
        var pages: [XTSwitch.Page?] = []
        pageLoop: for p in 0..<XTO.swPagesMax {
            do {
                let payload = try await ble.request(frame: XTSwitch.buildQuery(page: [UInt8(p)]),
                                                   expect: [(0x82, 0x02)])
                switch XTSwitch.decodePage(payload) {
                case let .success(pg):
                    pages.append(pg)
                    if pages.count >= pg.pages { break pageLoop }
                case let .failure(err):
                    ble.log("页帧被拒：\(err.localizedDescription)")
                    break
                }
            } catch {
                break pageLoop
            }
        }
        guard let img = XTSwitch.image(from: pages), let st = XTSwitch.decodeStatus(img) else { return false }
        apply(st, channel: .v5)
        ble.log(String(format: "v5 读取成功，flags=0x%02X", st.flags))
        ble.log(String(format: "%@ 读取成功，flags=0x%02X", channel.rawValue, st.flags))
        return true
    }

    private func readViaLegacy(covertFirst: Bool) async -> Bool {
        guard let ble else { return false }
        var pages: [XTSwitch.Page?] = []
        let total = covertFirst ? 4 : XTO.swPages
        legacyLoop: for p in 0..<total {
            let frame = covertFirst
                ? XTSwitch.buildCovertQuery(apTime: [1], apNumber: [1], driversSeat: [0], page: [UInt8(p)])
                : XTSwitch.buildQuery(page: [UInt8(p)])
            do {
                let payload = try await ble.request(frame: frame, expect: [(0x90, 0x00), (0x82, 0x02)])
                if XTSwitch.looksLikeXD(payload),
                   let txt = String(bytes: payload, encoding: .ascii) {
                    ble.log("识别到 XD 健康串（\(txt)）")
                }
                switch XTSwitch.decodePage(payload) {
                case let .success(pg):
                    pages.append(pg)
                case let .failure(err):
                    ble.log("页帧被拒：\(err.localizedDescription)")
                }
            } catch {
                break legacyLoop
            }
        }
        guard let img = XTSwitch.image(from: pages), let st = XTSwitch.decodeStatus(img) else {
            readStage = "状态读取失败：该固件可能不含自定义开关协议"
            support = .none
            return false
        }
        support = .covert
        ble.covertConfirmed = true
        apply(st, channel: .covert)
        ble.log(String(format: "%@ 读取成功，flags=0x%02X", channel.rawValue, st.flags))
        return true
    }

    private func apply(_ st: XTSwitch.Status, channel ch: Channel) {
        channel = ch
        status = st
        flags = st.flags
        intentFlags = st.flags
        support = ch == .v5 ? .v5 : .covert
        r79Unlocked = st.diagPatched
        readStage = "读取完成"
    }

    // MARK: 写开关

    private func sendFlags(_ f: UInt8) async throws {
        guard let ble else { throw XTBLEError.notReady }
        let frame: [UInt8]
        if channel == .v5 {
            frame = XTSwitch.buildSet(flags: [f])
        } else {
            frame = XTSwitch.buildCovertSave(apTime: [1], apNumber: [1], driversSeat: [0], flags: [f])
        }
        _ = try await ble.request(frame: frame, expect: [(0x82, 0x01), (0x90, 0x00)])
    }

    // MARK: 开关位映射（对齐镜像站 lib/xtbox-protocol.js 的 FLAG 表）

    static func flagMask(_ key: String) -> UInt8? {
        switch key {
        case "AP_293":    return XTO.flag293      // 0x01
        case "TLSSC_3FD": return XTO.flag3FD      // 0x02
        case "DND":       return XTO.flagDND      // 0x04
        case "GOG":       return XTO.flag3FDB38   // 0x08 反向位：清 0 才是开
        case "GOG_GATE":  return XTO.flagHWY      // 0x10 绿灯续行的前置闸门
        case "EAP":       return XTO.flagUSRegions // 0x20 EAP 层级注入 / 自动泊车总闸
        case "SUMMON":    return XTO.flagR79      // 0x40 召唤解锁
        default:          return nil
        }
    }

    /// 反向位只有 GOG 一个：位清 0 表示"开"
    static func isInverted(_ key: String) -> Bool { key == "GOG" }

    static func isSwitchOn(_ flags: UInt8, _ key: String) -> Bool {
        guard let mask = flagMask(key) else { return false }
        return isInverted(key) ? (flags & mask) == 0 : (flags & mask) != 0
    }

    // MARK: 写开关

    private var swBusy = false
    private var swWant: UInt8?

    /// 串行化写入：连点多个开关只会按"最新意图"重写一次，
    /// 避免两次写并发打同一个 flags 字节、后写回读把前一次报成不一致（镜像站同样处理）。
    private func applySwitches(_ target: UInt8) async {
        swWant = target
        if swBusy { return }
        swBusy = true
        defer { swBusy = false }
        while let want = swWant {
            swWant = nil
            do {
                try await sendFlags(want)
                try? await Task.sleep(nanoseconds: 400_000_000)   // 给盒子留落盘时间再回读
                await readState()
                if flags == want {
                    ble?.log(String(format: "回读一致 ✓ flags=0x%02X", flags))
                } else {
                    ble?.log(String(format: "回读 0x%02X ≠ 期望 0x%02X（该固件可能不支持这一位）", flags, want))
                }
            } catch {
                ble?.log("写开关失败：\(error.localizedDescription)")
            }
        }
    }

    func toggle(_ id: String) async {
        guard let mask = Self.flagMask(id) else { return }
        let inverted = Self.isInverted(id)
        var f = intentFlags
        let on = inverted ? (f & mask) == 0 : (f & mask) != 0
        f = on ? (f & ~mask) : (f | mask)
        // 镜像站的便利处理：主动打开绿灯续行时，顺带把闸门使能打开，否则等于白开
        if id == "GOG" && !on { f |= XTO.flagHWY }
        intentFlags = f
        pendingSwitch = id
        await applySwitches(f)
        pendingSwitch = nil
    }

    func allOff() async {
        guard !allOffBusy else { return }
        allOffBusy = true
        defer { allOffBusy = false }
        // 只留模式位：GOG_GATE(0x10) + GOG(0x08)。GOG 是反向位，置 1 才是关，
        // 所以"关掉绿灯续行"要把它置 1；闸门使能留着不误清。
        let keep = UInt8(XTO.flagHWY | XTO.flag3FDB38)
        let f = UInt8(flags & keep)
        intentFlags = f
        await applySwitches(f)
        ble?.log("全部关闭完成（保留模式位）")
    }

    func setR79Flag(_ bit: UInt8, on: Bool) async {
        var f = intentFlags
        if on { f |= bit } else { f &= ~bit }
        intentFlags = f
        await applySwitches(f)
    }

    /// 解除写通道锁定（中断后复位 OTA 状态，不发帧）
    func unlockWriteChannel() async {
        setOtaState(.idle, "")
        otaProgress = 0
        r79Unlocked = true
        ble?.log("用户手动解除")
        ble?.log("🔓 已解除写通道锁定")
    }

    // MARK: OTA

    private func setOtaState(_ s: XTO.OtaState, _ msg: String) {
        otaState = s
        if !msg.isEmpty { otaMessage = msg }
        if s == .idle { otaProgress = 0 }
    }

    func flash() async {
        guard let ble, let fw = selectedFirmware else { return }
        guard ble.state == .ready else {
            ble.log("未连接盒子，刷写按钮已锁定。")
            return
        }
        guard fw.size > 0 else { ble.log("所选文件是空的（0 字节）"); return }
        guard fw.size <= XTO.maxFirmwareBytes else {
            ble.log(String(format: "固件过大（%.2f MB），协议上限 16 MB，已中止", Double(fw.size) / 1_048_576.0))
            return
        }
        guard fw.md5t != "—" else { ble.log("固件头缺少 md5t，bootloader 会拒收第二段"); return }

        ble.log("用户发起固件更新")
        let info = XTCrc32.info(fw.data)

        do {
            // ① 进入升级模式
            setOtaState(.enteringOTA, "进入升级模式…")
            let type: [UInt8] = [0]
            _ = try await ble.request(frame: XTOTA.versionFrame(type: type),
                                      expect: [(0x72, 0x00)], timeoutMs: 5000)
            ble.log("bootloader 已确认")

            // ② 写信息帧（CRC 从这里开始算）
            setOtaState(.flashing, "发送固件信息…")
            _ = try await ble.request(frame: XTOTA.infoFrame(type: type, info: info),
                                      expect: [(0x72, 0x02)], timeoutMs: 5000)

            // ③ 逐包发送
            let pk = info.packetLength
            let total = info.totalNumber
            let retries = min(20, max(1, flashRetries))
            let gapMs = min(500, max(0, flashGapMs))
            for seq in 0..<total {
                let start = seq * pk
                let chunk = Array(fw.data[start..<min(start + pk, fw.data.count)])
                var ok = false
                for attempt in 1...retries {
                    if !XTFrame.otaFrameAllowed(cmd: 0x72, state: otaState) { break }
                    do {
                        let payload = try await ble.request(frame: XTOTA.dataFrame(type: type, seq: seq, chunk: chunk),
                                                            expect: [(0x72, 0x03)], timeoutMs: 4000)
                        if payload.count >= 1, payload[0] == 0x00 || payload[0] == 0x01 { ok = true }
                        if ok { break }
                    } catch {
                        ble.log("包 #\(seq + 1) 第 \(attempt) 次失败：\(error.localizedDescription)")
                    }
                }
                guard ok else {
                    setOtaState(.recovering, "包 #\(seq + 1) 连续 \(retries) 次失败，已中止")
                    ble.log("❌ 更新失败：包 #\(seq + 1) 连续 \(retries) 次失败")
                    return
                }
                if gapMs > 0, seq + 1 < total {
                    try? await Task.sleep(nanoseconds: UInt64(gapMs) * 1_000_000)
                }
                otaProgress = Double(seq + 1) / Double(total)
                if seq % 16 == 0 {
                    otaMessage = "已发送 \(seq + 1)/\(total) 包，每包都等盒子确认后才发下一包，整包约 1–3 分钟。别锁屏。"
                }
            }
            ble.log("数据包已发完")

            // ④ 等校验 + 重启
            setOtaState(.verifying, "等待盒子校验…")
            do {
                let tail = try await ble.request(frame: XTOTA.resultFrame(),
                                                 expect: [(0x72, 0x04)], timeoutMs: 12000)
                if let echo = XTOTA.crcFromResult(tail), echo != info.crcData {
                    setOtaState(.recovering, "固件 CRC32 与清单不符，已中止")
                    ble.log(String(format: "固件 CRC32 与清单不符，已中止（盒子回传 0x%08X / 本地 0x%08X）",
                                   echo, info.crcData))
                    return
                }
            } catch {
                ble.log("收尾应答异常，按重启处理：\(error.localizedDescription)")
            }
            setOtaState(.rebooting, "数据包已发完，等待重启")
            ble.log("✅ 固件更新完成，盒子将自动重启")
            scheduleRebootWatchdog()
        } catch {
            setOtaState(.recovering, "固件更新失败")
            ble.log("❌ 更新失败：\(error.localizedDescription)")
        }
    }

    private func scheduleRebootWatchdog() {
        rebootWatchdog?.cancel()
        rebootWatchdog = Task { [weak self] in
            guard let self else { return }
            try? await Task.sleep(nanoseconds: 180_000_000_000)   // 180s
            await MainActor.run {
                guard self.otaState == .rebooting else { return }
                self.setOtaState(.recovering, "等待重启超时")
                self.ble?.log("⚠️ 等待盒子重启超时；确认盒子正常后可手动解除锁定")
            }
        }
    }

    // MARK: 固件载入

    /// 读包内固件；每个都跟清单里的 size / CRC32 / md5t 对一遍，对不上就报警（防止打包串包）
    func loadBundledFirmware() {
        guard !bundledLoaded else { return }
        bundledLoaded = true
        var out: [Firmware] = []
        var verified = 0
        for meta in XTFirmwareCatalog.all {
            guard let bytes = XTFirmwareCatalog.data(for: meta) else {
                ble?.log("⚠️ 包内缺少固件：\(meta.file)")
                continue
            }
            let fw = Firmware(id: meta.id, label: meta.label, note: meta.note, group: meta.group,
                              url: XTFirmwareCatalog.fileURL(for: meta), data: bytes)
            var ok = true
            if fw.size != meta.size {
                ble?.log("⚠️ \(meta.file) 长度不符：包内 \(meta.size) / 实测 \(fw.size)")
                ok = false
            } else if fw.crcHex != meta.crcHex {
                ble?.log("⚠️ \(meta.file) CRC32 不符：清单 \(meta.crcHex) / 实测 \(fw.crcHex)")
                ok = false
            } else if fw.md5t != meta.md5t {
                ble?.log("⚠️ \(meta.file) md5t 不符：清单 \(meta.md5t) / 固件头 \(fw.md5t)")
                ok = false
            }
            if ok { verified += 1 }
            out.append(fw)
        }
        bundledFirmware = out
        bundledVerified = verified
        if out.isEmpty {
            ble?.log("⚠️ 内置固件一个都没读到，请用「从文件选择」导入 .bin")
        } else {
            var totalBytes = 0
            for fw in out { totalBytes += fw.size }
            ble?.log("内置固件已载入 \(out.count) 个（\(totalBytes) 字节）· 校验通过 \(verified)/\(out.count)")
        }

        // 预选一个稳的：稳定版·表盘兼容（保留官方版本号 1.1.49，已实车验证）。
        // 用户没手动选过时才会这样，避免覆盖他自己的选择。
        if selectedFirmware == nil,
           let def = out.first(where: { $0.id == Self.defaultFirmwareID }) {
            selectedFirmware = def
            ble?.log("默认已选：\(def.group) · \(def.label)")
            ble?.log("  \(def.size) 字节 · CRC \(def.crcHex) · md5t \(def.md5t)（可在固件页换）")
        }
    }

    func selectBundled(id: String) {
        loadBundledFirmware()
        guard let fw = bundledFirmware.first(where: { $0.id == id }) else {
            ble?.log("内置固件里没有 \(id)")
            return
        }
        guard fw.size > 0 else { ble?.log("\(fw.label) 是空文件"); return }
        selectedFirmware = fw
        ble?.log("已选择内置固件：\(fw.group) · \(fw.label)")
        ble?.log("  \(fw.size) 字节 · CRC \(fw.crcHex) · md5t \(fw.md5t)")
    }

    static func firmware(fromFile url: URL, data: Data) -> Firmware {
        let bytes = [UInt8](data)
        let name = url.deletingPathExtension().lastPathComponent
        let label: String
        if bytes.count < 47_000 {
            label = "⚠️ 文件只有 \(bytes.count) 字节，不像 MCU 固件（正常约 47–54 KB），确认没选错？"
        } else {
            label = name
        }
        return Firmware(id: url.lastPathComponent, label: label, note: "", group: "外部文件",
                        url: url, data: bytes)
    }
}
