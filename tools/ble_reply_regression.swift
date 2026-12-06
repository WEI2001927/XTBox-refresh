// Links production BLE without creating CBCentralManager or requiring hardware.
import Foundation

@main
struct BLEReplyRegression {
    static func check(_ condition: @autoclosure () -> Bool, _ message: String) throws {
        if !condition() { throw XTBLEError.unexpected(message) }
    }
    static func main() async throws {
        let queue = XTWriteQueue()
        var sent: [(Data,String,Int)] = []
        var completed: [String] = []
        queue.onNeedSend = { data,route,token in
            let name: String
            switch route { case .data: name="data"; case .ota: name="ota" }
            sent.append((data,name,token))
        }
        queue.enqueue(Data([1]),route:.data) { result in
            if case .success = result { completed.append("first") }
        }
        queue.enqueue(Data([2]),route:.ota) { result in
            if case .success = result { completed.append("second") }
        }
        try check(sent.count == 1 && queue.pendingCount == 2 && queue.busy,"queue did not serialize")
        let first = sent[0].2
        queue.didFinishCurrent(token:first+100,result:.success(()))
        try check(sent.count == 1 && completed.isEmpty,"unknown token completed current write")
        queue.didFinishCurrent(token:first,result:.success(()))
        try check(sent.count == 2 && sent[0].1 == "data" && sent[1].1 == "ota","queue changed routing")
        try check(sent[0].0 == Data([1]) && sent[1].0 == Data([2]),"queue changed frame bytes")
        let second = sent[1].2
        queue.didFinishCurrent(token:first,result:.success(()))
        try check(queue.pendingCount == 1 && completed == ["first"],"stale callback consumed new write")
        queue.didFinishCurrent(token:second,result:.success(()))
        try check(completed == ["first","second"] && !queue.busy && queue.pendingCount == 0,"queue completion mismatch")
        var failures = 0
        for value: UInt8 in [3,4] {
            queue.enqueue(Data([value])) { result in
                if case .failure = result { failures += 1 }
            }
        }
        let stale = sent.last!.2
        queue.reset(error:XTBLEError.disconnected)
        try check(failures == 2 && queue.pendingCount == 0 && !queue.busy,"disconnect did not fail all queued writes")
        queue.enqueue(Data([5]),route:.data) { _ in completed.append("new-session") }
        let fresh = sent.last!.2
        queue.didFinishCurrent(token:stale,result:.success(()))
        try check(queue.pendingCount == 1,"old session callback consumed new request")
        queue.didFinishCurrent(token:fresh,result:.success(()))
        try check(completed.last == "new-session" && !queue.busy,"new session queue did not recover")
        let value: Int = try await withCheckedThrowingContinuation { continuation in
            let once = XTCont(continuation)
            once.resume(.success(42))
            once.resume(.failure(XTBLEError.timeout))
            once.resume(.success(99))
        }
        try check(value == 42,"success continuation resumed more than once")
        do {
            let _: Int = try await withCheckedThrowingContinuation { continuation in
                let once = XTCont(continuation)
                once.resume(.failure(XTBLEError.timeout))
                once.resume(.success(99))
                once.resume(.failure(XTBLEError.disconnected))
            }
            throw XTBLEError.unexpected("failed continuation reported success")
        } catch XTBLEError.timeout {}
        print("BLE_REPLY_REGRESSION_OK routing serialization disconnect stale_tokens exact_once")
    }
}
