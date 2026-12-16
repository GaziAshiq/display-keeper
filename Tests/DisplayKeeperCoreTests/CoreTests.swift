import Foundation
import Testing
@testable import DisplayKeeperCore

let ycbcr = "118 - 2560x1440 200.00Hz Fixed 10bit SDR YCbCr 4:2:2 Limited SRGB (6144x4320)"
let rgb10 = "118 - 2560x1440 200.00Hz Fixed 10bit SDR RGB Full SRGB (6144x4320)"
let rgb8  = "118 - 2560x1440 240.00Hz Fixed 8bit SDR RGB Full SRGB (6144x4320)"
let rgbLimited = "234 - 1920x1080 100.05Hz Fixed 8bit SDR RGB Limited SRGB (5120x4320)"
let hdr = "999 - 2560x1440 200.00Hz Fixed 10bit HDR YCbCr 4:2:2 Limited PQ (6144x4320)"

@Test func parsesMode() throws {
    let m = try #require(ConnectionMode(ycbcr))
    #expect(m.bitsPerComponent == 10)
    #expect(m.encoding == .ycbcr)
    #expect(!m.isFullRange && !m.isHDR)
    #expect(m.description.hasPrefix("2560x1440"))
}

@Test func policyDecisions() {
    #expect(shouldFix(ConnectionMode(ycbcr)!))
    #expect(shouldFix(ConnectionMode(rgbLimited)!))
    #expect(!shouldFix(ConnectionMode(rgb10)!))
    #expect(!shouldFix(ConnectionMode(hdr)!))
}

@Test func parsesIdentifiers() {
    let text = #"""
    {"UUID":"A","deviceType":"Display","name":"One"},{"deviceType":"DisplayGroup","name":"G"}
    """#
    #expect(BetterDisplayCLI.parseIdentifiers(text) == [DisplayInfo(uuid: "A", name: "One")])
}

final class FakeControl: DisplayControl, @unchecked Sendable {
    var modes: [String: String]
    /// Mode each bit depth produces when set; nil = switch has no effect.
    var results: [Int: String]
    var setCalls: [Int] = []
    init(modes: [String: String], results: [Int: String]) { self.modes = modes; self.results = results }
    func listDisplays() -> [DisplayInfo]? { modes.keys.sorted().map { DisplayInfo(uuid: $0, name: $0) } }
    func currentMode(uuid: String) -> ConnectionMode? { modes[uuid].flatMap(ConnectionMode.init) }
    func setRGBFull(uuid: String, bitDepth: Int) {
        setCalls.append(bitDepth)
        if let r = results[bitDepth] { modes[uuid] = r }
    }
}

@Test func fixesWithPreferredDepth() {
    let c = FakeControl(modes: ["A": ycbcr], results: [10: rgb10])
    let r = Fixer(control: c, config: Config(), settleDelay: 0).checkAll()
    #expect(c.setCalls == [10])
    if case .fixed = r["A"] {} else { Issue.record("expected fixed, got \(String(describing: r["A"]))") }
}

@Test func fallsBackTo8Bit() {
    let c = FakeControl(modes: ["A": ycbcr], results: [8: rgb8])
    _ = Fixer(control: c, config: Config(), settleDelay: 0).checkAll()
    #expect(c.setCalls == [10, 8])
}

@Test func backsOffAfterFailure() {
    let c = FakeControl(modes: ["A": ycbcr], results: [:])
    var clock = Date(timeIntervalSince1970: 0)
    let f = Fixer(control: c, config: Config(), settleDelay: 0, now: { clock })
    #expect(f.checkAll()["A"] == .failed(from: ConnectionMode(ycbcr)!.description))
    clock += 60
    #expect(f.checkAll()["A"] == .skippedBackoff)
    clock += 600
    #expect(f.checkAll()["A"] == .failed(from: ConnectionMode(ycbcr)!.description))
}

@Test func respectsDisabledAndHDR() {
    var cfg = Config()
    cfg.displays["A"] = DisplayPolicy(enabled: false)
    let c = FakeControl(modes: ["A": ycbcr, "B": hdr], results: [10: rgb10])
    let r = Fixer(control: c, config: cfg, settleDelay: 0).checkAll()
    #expect(r["A"] == .skippedDisabled)
    #expect(r["B"] == .alreadyFine)
    #expect(c.setCalls.isEmpty)
}

/// Regression: the mode only reads as changed a few polls after the switch.
final class SlowControl: DisplayControl, @unchecked Sendable {
    var reads = 0
    func listDisplays() -> [DisplayInfo]? { [DisplayInfo(uuid: "A", name: "A")] }
    func currentMode(uuid: String) -> ConnectionMode? {
        reads += 1
        return ConnectionMode(reads > 3 ? rgb10 : ycbcr)
    }
    func setRGBFull(uuid: String, bitDepth: Int) {}
}

@Test func waitsForSlowSwitch() {
    let r = Fixer(control: SlowControl(), config: Config(), settleDelay: 0).checkAll()
    if case .fixed = r["A"] {} else { Issue.record("expected fixed, got \(String(describing: r["A"]))") }
}

@Test func leavesUnrecognizedModeAlone() {
    var logs: [String] = []
    let c = FakeControl(modes: ["A": "1 - 2560x1440 200Hz 10bit SDR SomeNewFormat Full"], results: [10: rgb10])
    let f = Fixer(control: c, config: Config(), settleDelay: 0, log: { logs.append($0) })
    #expect(f.checkAll()["A"] == .unrecognized)
    _ = f.checkAll()
    #expect(c.setCalls.isEmpty)
    #expect(logs.count == 1)   // logged once, not every check
}

final class OfflineControl: DisplayControl, @unchecked Sendable {
    var online = false
    func listDisplays() -> [DisplayInfo]? { online ? [] : nil }
    func currentMode(uuid: String) -> ConnectionMode? { nil }
    func setRGBFull(uuid: String, bitDepth: Int) {}
}

@Test func logsBetterDisplayOutageOnce() {
    var logs: [String] = []
    let c = OfflineControl()
    let f = Fixer(control: c, config: Config(), settleDelay: 0, log: { logs.append($0) })
    f.checkAll(); f.checkAll(); f.checkAll()
    #expect(logs.count == 1)
    c.online = true
    f.checkAll()
    #expect(logs.count == 2 && logs[1].contains("reachable again"))
}

@Test func observeLeavesManualChoiceAlone() {
    var logs: [String] = []
    let c = FakeControl(modes: ["A": rgbLimited], results: [10: rgb10, 8: rgb8])
    let f = Fixer(control: c, config: Config(), settleDelay: 0, log: { logs.append($0) })
    #expect(f.checkAll(.observe)["A"] == .leftAlone)
    #expect(f.checkAll(.observe)["A"] == .leftAlone)
    #expect(c.setCalls.isEmpty)
    #expect(logs.count == 1)            // logged once per mode, not every check
    c.modes["A"] = ycbcr                 // user picks another non-RGB-Full mode
    _ = f.checkAll(.observe)
    #expect(logs.count == 2)
}

@Test func enforceAfterReconnectStillFixes() {
    let c = FakeControl(modes: ["A": rgbLimited], results: [10: rgb10])
    let f = Fixer(control: c, config: Config(), settleDelay: 0)
    _ = f.checkAll(.observe)
    if case .fixed = f.checkAll(.enforce)["A"] {} else { Issue.record("expected fixed after reconnect") }
}
