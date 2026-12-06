// Compiles the production Core, Catalog and Engine with a deterministic BLE peer.
// Run from GitHub Actions; this is not part of the iOS application target.
import Foundation
import Combine

enum XTConnState: Equatable { case idle, ready }
enum XTBLEError: LocalizedError {
    case notReady, timeout, disconnected, unexpected(String)
    var errorDescription: String? {
        switch self {
        case .notReady: return "not ready"
        case .timeout: return "timeout"
        case .disconnected: return "disconnected"
        case let .unexpected(text): return text
        }
    }
}

@MainActor
final class XTBoxBLE: ObservableObject {
    @Published var state: XTConnState = .idle
    @Published var dangerBlockedCount = 0
    var firmwareVersion = ""
    var covertConfirmed = false
    var deviceFlags: UInt8 = 0x77
    var rsv: UInt8 = 0
    var pageCount = 4
    var bigEndian = false
    var covertAvailable = true
    var standardAvailable = true
    var failReads = false
    var failSettings = false
    var failWrites = false
    var ignoreWrites = false
    var loseWriteAck = false
    var corruptPage: Int?
    var holdNextPageOne = false
    var heldReply: (CheckedContinuation<[UInt8], Never>, [UInt8])?
    var requests: [[UInt8]] = []
    var writes: [UInt8] = []
    var logs: [String] = []
    let apTime: UInt8 = 5
    let apNumber: UInt8 = 9
    let driversSeat: UInt8 = 2

    func log(_ text: String) { logs.append(text) }
    func updateFirmwareVersion(_ text: String) { firmwareVersion = text }
    func wantReconnectAfterOTA() {}

    private func page(_ index: Int) -> [UInt8] {
        var image = [UInt8](repeating: 0, count: max(4, pageCount) * 12)
        image.replaceSubrange(0..<4, with: bigEndian ? [0x58,0x54,0x34,0x30] : [0x30,0x34,0x54,0x58])
        image[4] = deviceFlags
        image[5] = 0x08
        image[6] = 0x02
        var payload: [UInt8] = [0x58,0x54,UInt8(index),UInt8(pageCount),0x03,rsv]
        payload += image[(index * 12)..<((index + 1) * 12)]
        if corruptPage == index { payload[2] = UInt8((index + 1) % pageCount) }
        return payload
    }

    func request(frame: [UInt8], expect: [(UInt8, UInt8)], timeoutMs: Int = 3000) async throws -> [UInt8] {
        guard state == .ready else { throw XTBLEError.notReady }
        guard let info = XTFrame.inspect(frame), frame.last == info.checksum else {
            throw XTBLEError.unexpected("bad TX frame")
        }
        requests.append(frame)
        let payload = info.gateBytes
        if info.cmd == 0x82, info.sub == 0x00 {
            throw XTBLEError.unexpected("A read must never send a setting probe")
        }
        if info.cmd == 0x72, info.sub == 0x00 {
            guard expect.contains(where: { $0.0 == 0x72 && $0.1 == 0x01 }) else {
                throw XTBLEError.unexpected("wrong version reply key")
            }
            return [0x01] + Array("MCU_V0.1.R4_test".utf8)
        }
        if info.cmd == 0x90, info.sub == 0x01 {
            if failSettings { throw XTBLEError.timeout }
            return [0,0,0xFF,0xFF,apTime,apNumber,0xA0,driversSeat << 6]
        }
        let covertQuery = info.cmd == 0x90 && info.sub == 0 && payload.count == 6 && payload[5] & 0x30 == 0x30
        let standardQuery = info.cmd == 0x82 && info.sub == 2
        if covertQuery || standardQuery {
            if failReads || (covertQuery && !covertAvailable) || (standardQuery && !standardAvailable) {
                throw XTBLEError.timeout
            }
            guard expect.contains(where: { $0.0 == 0x90 && $0.1 == 0 }) else {
                throw XTBLEError.unexpected("standard and covert pages may both reply as 144/0")
            }
            if covertQuery, !failSettings {
                guard payload[2] == apTime, payload[3] == apNumber, (payload[5] >> 6) == driversSeat else {
                    throw XTBLEError.unexpected("query did not preserve settings")
                }
            }
            let index = covertQuery ? Int(payload[5] & 0x03) : Int(payload[0])
            let reply = page(index)
            if holdNextPageOne && index == 1 {
                holdNextPageOne = false
                return await withCheckedContinuation { heldReply = ($0, reply) }
            }
            return reply
        }
        let covertSave = info.cmd == 0x90 && info.sub == 0 && payload.count == 6 && payload[5] & 0x30 == 0x20
        let standardSave = info.cmd == 0x82 && info.sub == 1
        if covertSave || standardSave {
            if failWrites { throw XTBLEError.unexpected("simulated write failure") }
            if covertSave {
                guard payload[2] == apTime, payload[3] == apNumber, (payload[5] >> 6) == driversSeat else {
                    throw XTBLEError.unexpected("save did not preserve settings")
                }
            }
            let flags: UInt8 = covertSave ? ((payload[4] & 0x0F) << 4) | (payload[5] & 0x0F) : payload[0]
            writes.append(flags)
            if !ignoreWrites { deviceFlags = flags }
            if loseWriteAck { throw XTBLEError.timeout }
            return [0x00, flags]
        }
        throw XTBLEError.unexpected("unexpected request")
    }
}

@main
@MainActor
struct SwitchSyncRegression {
    static var assertions = 0
    static func check(_ condition: @autoclosure () -> Bool, _ message: String) throws {
        assertions += 1
        if !condition() { throw XTBLEError.unexpected(message) }
    }
    static func settle(_ condition: () -> Bool) async throws {
        for _ in 0..<10_000 {
            if condition() { return }
            await Task.yield()
        }
        throw XTBLEError.unexpected("async state did not settle")
    }
    static func connected(_ configure: (XTBoxBLE) -> Void = { _ in }) async throws -> (XTBoxBLE, XTBoxEngine) {
        let ble = XTBoxBLE()
        configure(ble)
        let engine = XTBoxEngine(ble: ble)
        ble.state = .ready
        try await settle { engine.status != nil && !engine.isReading }
        return (ble, engine)
    }
    static func main() async throws {
        let keys = ["AP_293","TLSSC_3FD","DND","GOG","GOG_GATE","EAP","SUMMON"]
        let masks: [UInt8] = [1,2,4,8,16,32,64]
        // All byte values: positive/negative flags, independent from selected firmware.
        for raw in 0...255 {
            let flags = UInt8(raw)
            for (index, key) in keys.enumerated() {
                let expected = key == "GOG" ? flags & masks[index] == 0 : flags & masks[index] != 0
                try check(XTBoxEngine.isSwitchOn(flags,key) == expected,"Engine bit table mismatch")
                try check(XTSwitch.flagOn(flags,key) == expected,"Core bit table mismatch")
            }
        }
        // The original failure: arbitrary persisted flags must survive initial pure reads.
        var snapshots = 0
        for flags: UInt8 in [0x00,0x08,0x10,0x18,0x37,0x77,0x7F,0xD5] {
            for rsv: UInt8 in [0,1,3] {
                for big in [false,true] {
                    for covert in [false,true] {
                        for count in [4,5,8] {
                            let (ble, engine) = try await connected {
                                $0.deviceFlags=flags; $0.rsv=rsv; $0.bigEndian=big
                                $0.covertAvailable=covert; $0.pageCount=count
                            }
                            try check(engine.flags == flags && engine.status?.flags == flags,"initial read lost persisted flags")
                            try check(ble.deviceFlags == flags && ble.writes.isEmpty,"initial read changed device state")
                            try check(!ble.requests.contains { $0[2] == 0x82 && $0[3] == 0 },"setting probe sent")
                            try check(engine.channel == (covert ? .covert : .v5),"query fallback selected wrong channel")
                            snapshots += 1
                        }
                    }
                }
            }
        }
        let settings = XTSwitch.Settings([0,0,0,0,5,9,0,0x80])
        try check(settings?.apTime == 5 && settings?.apNumber == 9 && settings?.driversSeat == 2,"settings offsets")
        try check(XTSwitch.Settings([0,0]) == nil,"short settings accepted")
        // Partial/mixed pages must never become a confirmed switch snapshot.
        let sample: [UInt8] = [0x58,0x54,0,4,3,0,0x30,0x34,0x54,0x58,0x77,0,0,0,0,0,0,0]
        guard case let .success(first) = XTSwitch.decodePage(sample) else { fatalError("sample page rejected") }
        try check(XTSwitch.image(from:[first]) == nil,"partial image accepted")
        let mismatch = XTSwitch.Page(ver:3,page:1,pages:5,data:[UInt8](repeating:0,count:12))
        try check(XTSwitch.image(from:[first,mismatch],requiredPageCount:1) == nil,"mixed page totals accepted")
        let conflict = XTSwitch.Page(ver:3,page:0,pages:4,data:[UInt8](repeating:1,count:12))
        try check(XTSwitch.image(from:[first,conflict],requiredPageCount:1) == nil,"conflicting duplicate accepted")
        for rsv: UInt8 in [0,1,3] {
            var payload=sample; payload[5]=rsv
            let rx=XTFrame.build(0x90,0,payload)
            let demux=XTRxDemux()
            let frames=demux.feed(Array(rx.prefix(9))) + demux.feed(Array(rx.dropFirst(9)))
            try check(frames == [rx],"valid split 144/0 RX was lost")
            guard let decoded=XTFrame.inspect(frames[0]), case .success = XTSwitch.decodePage(decoded.gateBytes) else {
                throw XTBLEError.unexpected("valid 144/0 page failed decode")
            }
        }
        // Inverted GOG toggles both ways, with the prerequisite gate enabled only on opening.
        for initial: UInt8 in [0x00,0x08,0x10,0x18,0x77,0x7F] {
            let (ble, engine)=try await connected { $0.deviceFlags=initial }
            let desired = !XTBoxEngine.isSwitchOn(initial,"GOG")
            var expected = desired ? initial & ~UInt8(8) : initial | 8
            if desired { expected |= 16 }
            await engine.toggle("GOG")
            try check(ble.writes == [expected],"GOG inverse toggle wrote wrong bit")
            try check(engine.flags == expected && engine.intentFlags == expected,"GOG readback mismatch")
        }
        for (key, mask) in [("EAP",UInt8(0x20)),("SUMMON",UInt8(0x40))] {
            let (ble, engine)=try await connected { $0.deviceFlags=8 }
            engine.selectedFirmware = XTBoxEngine.Firmware(id:"stock_pending_file",label:"待刷文件",note:"",group:"测试",url:nil,data:[])
            await engine.toggle(key)
            try check(ble.deviceFlags == (8 | mask) && engine.flags == ble.deviceFlags,"special switch incorrectly depends on pending firmware selection")
            await engine.toggle(key)
            try check(ble.deviceFlags == 8 && engine.flags == 8,"special switch did not close by actual readback")
        }
        // Preserve changes made externally since the displayed snapshot; do not flip a fresh bit blindly.
        let (peer, app)=try await connected { $0.deviceFlags=0x28 }
        peer.deviceFlags=0x6A
        await app.toggle("AP_293")
        try check(peer.writes == [0x6B] && app.flags == 0x6B,"write lost externally changed unrelated bits")
        peer.deviceFlags=0x6A
        await app.toggle("AP_293") // display was ON; fresh device already OFF: keep it OFF.
        try check(peer.writes.last == 0x6A,"write inverted the user's intended target after refresh")
        let (ignored, ignoredEngine)=try await connected { $0.deviceFlags=8; $0.ignoreWrites=true }
        await ignoredEngine.toggle("AP_293")
        try check(ignoredEngine.flags == 8 && ignoredEngine.intentFlags == 8,"write intent leaked into actual state")
        try check(ignored.logs.contains { $0.contains("≠") },"mismatched readback not reported")
        let (failed, failedEngine)=try await connected { $0.deviceFlags=8; $0.failWrites=true }
        await failedEngine.toggle("AP_293")
        try check(failedEngine.flags == 8 && failedEngine.intentFlags == 8 && failed.writes.isEmpty,"failed write changed UI state")
        let (noAck, noAckEngine)=try await connected { $0.deviceFlags=8; $0.loseWriteAck=true }
        await noAckEngine.toggle("AP_293")
        try check(noAck.writes == [9] && noAckEngine.flags == 9,"missing ACK skipped actual readback or resent save")
        try check(noAck.logs.contains { $0.contains("回读一致") },"successful no-ACK readback not confirmed")
        let (missing, missingEngine)=try await connected { $0.failSettings=true }
        await missingEngine.toggle("AP_293")
        try check(missing.writes.isEmpty,"covert write guessed unknown settings")
        let (refreshPeer, refreshEngine)=try await connected { $0.deviceFlags=0x77 }
        refreshPeer.failReads=true
        let failedRead = await refreshEngine.readState()
        try check(!failedRead,"failed query reported success")
        try check(refreshEngine.status == nil,"failed query left state confirmed")
        await refreshEngine.toggle("AP_293")
        await refreshEngine.allOff()
        try check(refreshPeer.writes.isEmpty,"unknown state allowed a write")
        refreshPeer.failReads=false
        refreshPeer.corruptPage=1
        let malformedRead = await refreshEngine.readState()
        try check(!malformedRead && refreshEngine.status == nil,"wrong page index became a confirmed snapshot")
        refreshPeer.corruptPage=nil
        refreshPeer.deviceFlags=8
        refreshPeer.state = .idle
        try check(refreshEngine.status == nil,"disconnect left old state confirmed")
        refreshPeer.state = .ready
        try await settle { refreshEngine.status?.flags == 8 && !refreshEngine.isReading }
        try check(refreshEngine.flags == 8,"reconnect reused previous client's state")
        let (offPeer, offEngine)=try await connected { $0.deviceFlags=0x77 }
        await offEngine.allOff()
        try check(offPeer.deviceFlags == (0x77 & 0x18) && offEngine.flags == offPeer.deviceFlags,"allOff changed preserved mode semantics")
        // An old connection's suspended response must not overwrite a new snapshot.
        let delayed=XTBoxBLE(); delayed.holdNextPageOne=true
        let delayedEngine=XTBoxEngine(ble:delayed)
        delayed.state = .ready
        try await settle { delayed.heldReply != nil }
        delayed.state = .idle
        delayed.deviceFlags=8
        delayed.state = .ready
        try await settle { delayedEngine.status?.flags == 8 && !delayedEngine.isReading }
        if let (continuation,payload)=delayed.heldReply {
            delayed.heldReply=nil
            continuation.resume(returning:payload)
        }
        for _ in 0..<20 { await Task.yield() }
        try check(delayedEngine.status?.flags == 8 && delayedEngine.flags == 8,"late old-session reply overwrote new state")
        print("SWITCH_SYNC_REGRESSION_OK snapshots=\(snapshots) assertions=\(assertions) bit_patterns=256")
    }
}
