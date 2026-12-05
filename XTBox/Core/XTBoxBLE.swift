//
//  XTBoxBLE.swift
//  XT盒子
//
//  Web Bluetooth 那一层的原生对应物：设备过滤、GATT 发现、订阅、串行写队列、请求-应答
//

import Foundation
import CoreBluetooth
import Combine

// MARK: - 连接状态

enum XTConnState: Equatable {
    case idle
    case bluetoothOff
    case unauthorized
    case unsupported
    case scanning
    case connecting
    case discovering
    case ready
    case failed(String)

    var text: String {
        switch self {
        case .idle:        return "未连接"
        case .bluetoothOff: return "蓝牙未开启"
        case .unauthorized: return "蓝牙权限被拒绝"
        case .unsupported:  return "本机不支持 BLE"
        case .scanning:     return "正在搜索盒子…"
        case .connecting:   return "正在连接…"
        case .discovering:  return "正在读取服务…"
        case .ready:        return "已连接"
        case let .failed(m): return m
        }
    }
}

// MARK: - 错误

enum XTBLEError: LocalizedError {
    case notReady
    case timeout
    case unexpected(String)
    case writeFailed
    case disconnected

    var errorDescription: String? {
        switch self {
        case .notReady:        return "未连接盒子"
        case .timeout:         return "写入超时，请靠近盒子重试"
        case let .unexpected(m): return m
        case .writeFailed:     return "写入失败"
        case .disconnected:    return "连接已断开"
        }
    }
}

// MARK: - 一次性 continuation

final class XTCont<T> {
    private var cont: CheckedContinuation<T, Error>?

    init(_ c: CheckedContinuation<T, Error>) { cont = c }

    func resume(_ r: Result<T, Error>) {
        guard let c = cont else { return }
        cont = nil
        c.resume(with: r)
    }
}

// MARK: - 串行写队列

final class XTWriteQueue {

    private var items: [(Data, (Result<Void, Error>) -> Void)] = []
    private var currentToken: Int?
    private var tokenSeed = 0
    private(set) var busy = false
    /// 当前在飞 token，供 BLE 回调对齐
    private(set) var lastToken: Int = -1

    func enqueue(_ data: Data, completion: @escaping (Result<Void, Error>) -> Void) {
        items.append((data, completion))
        pump()
    }

    /// 由上层实际写 BLE 时调用，拿到 token
    func nextToken() -> Int? {
        tokenSeed += 1
        currentToken = tokenSeed
        lastToken = tokenSeed
        return currentToken
    }

    func didFinishCurrent(token: Int, result: Result<Void, Error>) {
        guard token == currentToken else { return }
        currentToken = nil
        var cb: ((Result<Void, Error>) -> Void)?
        if !items.isEmpty { cb = items.removeFirst().1 }
        busy = !items.isEmpty
        cb?(result)
        pump()
    }

    func reset(error: Error) {
        let pending = items
        items.removeAll()
        currentToken = nil
        busy = false
        for (_, cb) in pending { cb(.failure(error)) }
    }

    var onNeedSend: ((Data, Int) -> Void)?
    var pendingCount: Int { items.count }

    private func pump() {
        guard currentToken == nil, let head = items.first else { return }
        guard let token = nextToken() else { return }
        busy = true
        onNeedSend?(head.0, token)
    }
}

// MARK: - BLE 主类

final class XTBoxBLE: NSObject, ObservableObject {

    // 对外状态
    @Published private(set) var state: XTConnState = .idle
    @Published private(set) var deviceName: String = ""
    @Published private(set) var firmwareVersion: String = ""
    @Published private(set) var maxWriteLength: Int = 20
    @Published private(set) var logLines: [String] = []
    @Published private(set) var dangerSeenCount: Int = 0
    @Published private(set) var dangerBlockedCount: Int = 0

    /// 隐道（改造固件）是否已确认过
    var covertConfirmed = false

    private var central: CBCentralManager!
    private var peripheral: CBPeripheral?
    private var chars: [String: CBCharacteristic] = [:]
    private var notifyChars: [CBCharacteristic] = []
    private let demux = XTRxDemux()
    private let writeQueue = XTWriteQueue()

    private var waiters: [String: [(id: Int, cb: (Result<[UInt8], Error>) -> Void)]] = [:]
    private var waiterSeed = 0
    private var chunkRemaining: [Data] = []
    private var chunkChar: CBCharacteristic?
    private var chunkToken: Int?
    private var chunkDone: ((Result<Void, Error>) -> Void)?
    private var wantReconnect = false
    private var reconnectTask: Task<Void, Never>?
    private var discoverStart: Date?

    private let serviceData = CBUUID(string: XTO.uuidData)
    private let serviceOTA  = CBUUID(string: XTO.uuidOTA)
    private let serviceNUS  = CBUUID(string: XTO.uuidNUS)

    override init() {
        super.init()
        writeQueue.onNeedSend = { [weak self] data, token in
            self?.write(data, token: token)
        }
        central = CBCentralManager(delegate: self, queue: .main)
    }

    // MARK: 日志

    func log(_ s: String) {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd'T'HH:mm:ss.SSSZZZZZ"
        let line = "[\(f.string(from: Date()))] \(s)"
        logLines.append(line)
        if logLines.count > 800 { logLines.removeFirst(logLines.count - 800) }
    }

    /// 引擎读到版本号后回填，供界面展示
    func updateFirmwareVersion(_ v: String) {
        firmwareVersion = v
    }

    // MARK: 扫描 / 断开

    func startScan() {
        guard central.state == .poweredOn else {
            switch central.state {
            case .poweredOff:    state = .bluetoothOff
            case .unauthorized:  state = .unauthorized
            case .unsupported:   state = .unsupported
            default:             state = .idle
            }
            return
        }
        state = .scanning
        log("开始搜索 XiaoteBox…")
        central.scanForPeripherals(withServices: [serviceData, serviceOTA, serviceNUS],
                                   options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
    }

    func disconnect() {
        wantReconnect = false
        reconnectTask?.cancel()
        if let p = peripheral { central.cancelPeripheralConnection(p) }
        cleanupConnection()
    }

    func wantReconnectAfterOTA() {
        wantReconnect = true
        scheduleReconnect()
    }

    // MARK: 私有：连接

    private func connect(_ p: CBPeripheral) {
        central.stopScan()
        peripheral = p
        p.delegate = self
        state = .connecting
        log("正在连接 \(p.name ?? "盒子")…")
        central.connect(p, options: nil)
    }

    private func cleanupConnection() {
        chars.removeAll()
        notifyChars.removeAll()
        demux.reset()
        writeQueue.reset(error: XTBLEError.disconnected)
        failAllWaiters(XTBLEError.disconnected)
        peripheral = nil
        state = .idle
    }

    private func failAllWaiters(_ e: Error) {
        let all = waiters
        waiters.removeAll()
        for (_, list) in all { for w in list { w.cb(.failure(e)) } }
    }

    private func scheduleReconnect() {
        guard wantReconnect else { return }
        reconnectTask?.cancel()
        reconnectTask = Task { [weak self] in
            guard let self else { return }
            self.log("尝试重新连接…")
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            await MainActor.run { self.startScan() }
        }
    }

    private func finishDiscoveryIfPossible() {
        let need = [XTO.uuidDataWrite, XTO.uuidDataNotify]
        let hasData = need.allSatisfy { chars[$0] != nil }
        let hasOTA  = chars[XTO.uuidOTAWrite] != nil || chars[XTO.uuidNUSRX] != nil
        guard hasData && hasOTA else { return }
        state = .ready
        deviceName = peripheral?.name ?? ""
        log("服务就绪，单次写入上限 \(maxWriteLength) 字节")
    }

    private func preferredWriteChar() -> CBCharacteristic? {
        chars[XTO.uuidOTAWrite] ?? chars[XTO.uuidNUSRX] ?? chars[XTO.uuidDataWrite]
    }

    // MARK: 写

    private func write(_ data: Data, token: Int) {
        guard let p = peripheral, let ch = preferredWriteChar() else {
            writeQueue.didFinishCurrent(token: token, result: .failure(XTBLEError.notReady))
            return
        }
        let type: CBCharacteristicWriteType = ch.properties.contains(.writeWithoutResponse)
            ? .withoutResponse : .withResponse
        if data.count <= maxWriteLength {
            p.writeValue(data, for: ch, type: type)
            if type == .withoutResponse {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) {
                    self.writeQueue.didFinishCurrent(token: token, result: .success(()))
                }
            }
        } else {
            startChunkedWrite(data, token: token, char: ch)
        }
    }

    private func startChunkedWrite(_ data: Data, token: Int, char: CBCharacteristic) {
        let size = max(20, maxWriteLength)
        chunkRemaining = stride(from: 0, to: data.count, by: size).map {
            data.subdata(in: $0..<min($0 + size, data.count))
        }
        chunkChar = char
        chunkToken = token
        chunkDone = nil
        sendNextChunk()
    }

    private func sendNextChunk() {
        guard let p = peripheral, let ch = chunkChar, !chunkRemaining.isEmpty else {
            finishChunks(.success(()))
            return
        }
        let head = chunkRemaining.removeFirst()
        p.writeValue(head, for: ch, type: .withoutResponse)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) { self.sendNextChunk() }
    }

    private func finishChunks(_ result: Result<Void, Error>) {
        let token = chunkToken ?? -1
        chunkToken = nil
        chunkChar = nil
        if let done = chunkDone {
            chunkDone = nil
            done(result)
        }
        writeQueue.didFinishCurrent(token: token, result: result)
    }

    // MARK: 请求-应答

    func request(frame: [UInt8], expect: [(UInt8, UInt8)], timeoutMs: Int = 3000) async throws -> [UInt8] {
        guard state == .ready, peripheral != nil else { throw XTBLEError.notReady }
        let data = Data(frame)
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            writeQueue.enqueue(data) { r in
                cont.resume(with: r)
            }
        }
        return try await awaitReply(expect, timeoutMs: timeoutMs)
    }

    /// 等任一条 expect 应答；超时走同一个 continuation，用 XTCont 防止二次 resume
    private func awaitReply(_ expect: [(UInt8, UInt8)], timeoutMs: Int) async throws -> [UInt8] {
        let pairs = expect.isEmpty ? [(UInt8(0x00), UInt8(0x00))] : expect
        return try await withCheckedThrowingContinuation { (cont: CheckedContinuation<[UInt8], Error>) in
            waiterSeed += 1
            let id = waiterSeed
            let once = XTCont(cont)
            let handler: (Result<[UInt8], Error>) -> Void = { r in once.resume(r) }
            for e in pairs {
                waiters["\(e.0):\(e.1)", default: []].append((id, handler))
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(max(50, timeoutMs))) { [weak self] in
                self?.dropWaiters(id: id)
                once.resume(.failure(XTBLEError.timeout))
            }
        }
    }

    private func dropWaiters(id: Int) {
        for (k, list) in waiters {
            let kept = list.filter { $0.id != id }
            waiters[k] = kept.isEmpty ? nil : kept
        }
    }

    private func resolve(cmd: UInt8, sub: UInt8, payload: [UInt8]) {
        let key = "\(cmd):\(sub)"
        guard var list = waiters[key], !list.isEmpty else { return }
        let head = list.removeFirst()
        waiters[key] = list.isEmpty ? nil : list
        head.cb(.success(payload))
    }

    private func handleNotification(_ data: Data) {
        let bytes = [UInt8](data)
        for frame in demux.feed(bytes) {
            guard let ins = XTFrame.inspect(frame) else { continue }
            log("RX \(frame.map { String(format: "%02X", $0) }.joined(separator: " "))")
            if XTFrame.isDangerousSaveBox(frame) {
                dangerSeenCount += 1
                dangerBlockedCount += 1
                log(String(format: "危险帧守卫拦下 144/0（门控字节 0x%02X）", ins.gateBytes.last ?? 0))
                continue
            }
            if ins.cmd == XTO.Cmd.box.rawValue, ins.sub == 0x00, let gate = ins.gateBytes.last {
                log(String(format: "ℹ️ 144/0 门控字节 0x%02X（照官方逻辑放行）", gate))
            }
            resolve(cmd: ins.cmd, sub: ins.sub, payload: ins.gateBytes)
        }
    }
}

// MARK: - CBCentralManagerDelegate

extension XTBoxBLE: CBCentralManagerDelegate {

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:     state = .idle
        case .poweredOff:    state = .bluetoothOff; log("蓝牙未开启，请在系统设置中打开蓝牙")
        case .unauthorized:  state = .unauthorized; log("未获得蓝牙权限，请在 设置 → 隐私 → 蓝牙 中允许本 App")
        case .unsupported:   state = .unsupported; log("本设备不支持蓝牙低功耗")
        default:             break
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any], rssi RSSI: NSNumber) {
        let name = peripheral.name ?? (advertisementData[CBAdvertisementDataLocalNameKey] as? String) ?? ""
        guard name.hasPrefix("XiaoteBox") || !name.isEmpty else { return }
        log("发现设备 \(name)")
        connect(peripheral)
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        log("已连接，正在发现服务…")
        state = .discovering
        discoverStart = Date()
        peripheral.discoverServices([serviceData, serviceOTA, serviceNUS])
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        state = .failed("连接失败：\(error?.localizedDescription ?? "未知")")
        scheduleReconnect()
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral,
                        error: Error?) {
        log("连接已断开")
        cleanupConnection()
        scheduleReconnect()
    }
}

// MARK: - CBPeripheralDelegate

extension XTBoxBLE: CBPeripheralDelegate {

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        for s in peripheral.services ?? [] {
            peripheral.discoverCharacteristics(nil, for: s)
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService,
                    error: Error?) {
        for c in service.characteristics ?? [] {
            let id = c.uuid.uuidString.lowercased()
            chars[id] = c
            let isNotifyTarget = id == XTO.uuidOTANotify || id == XTO.uuidNUSTX
            if isNotifyTarget || c.properties.contains(.notify) || c.properties.contains(.indicate) {
                notifyChars.append(c)
                peripheral.setNotifyValue(true, for: c)
            }
            if c.properties.contains(.writeWithoutResponse) {
                maxWriteLength = max(maxWriteLength, peripheral.maximumWriteValueLength(for: .withoutResponse))
            }
        }
        finishDiscoveryIfPossible()
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic,
                    error: Error?) {
        guard let d = characteristic.value else { return }
        handleNotification(d)
    }

    func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic,
                    error: Error?) {
        // 有应答写（withResponse）时靠这个回调推进队列；分块写自己管节奏
        guard chunkToken == nil else { return }
        let result: Result<Void, Error>
        if let error = error { result = .failure(error) } else { result = .success(()) }
        writeQueue.didFinishCurrent(token: writeQueue.lastToken, result: result)
    }
}
