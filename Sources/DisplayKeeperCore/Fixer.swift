import Foundation

/// How a check treats a display that isn't on RGB Full.
public enum CheckMode: Sendable {
    /// Switch it to RGB Full. Used right after a reconnect, wake or startup,
    /// which is when macOS itself changes the mode.
    case enforce
    /// Leave it alone and log it once. Used at all other times, so a mode the
    /// user picked by hand (in BetterDisplay or System Settings) is kept.
    case observe
}

public enum FixOutcome: Equatable, Sendable {
    case alreadyFine, skippedDisabled, skippedBackoff, noMode, unrecognized, leftAlone
    case fixed(from: String, to: String)
    case failed(from: String)
}

/// Checks every display and switches any non-RGB-Full SDR display to RGB Full.
public final class Fixer: @unchecked Sendable {
    let control: DisplayControl
    let config: Config
    let settleDelay: TimeInterval
    let verifyAttempts: Int
    let now: () -> Date
    let log: (String) -> Void
    private var lastFailure: [String: Date] = [:]
    private var reportedUnknown: Set<String> = []
    private var betterDisplayReachable = true
    private var reportedLeftAlone: [String: String] = [:]   // uuid -> mode.raw
    private let lock = NSLock()

    public init(control: DisplayControl, config: Config, settleDelay: TimeInterval = 1, verifyAttempts: Int = 8,
                now: @escaping () -> Date = Date.init, log: @escaping (String) -> Void = { _ in }) {
        self.control = control; self.config = config; self.settleDelay = settleDelay; self.verifyAttempts = verifyAttempts
        self.now = now; self.log = log
    }

    @discardableResult
    public func checkAll(_ mode: CheckMode = .enforce) -> [String: FixOutcome] {
        lock.lock(); defer { lock.unlock() }
        var results: [String: FixOutcome] = [:]
        guard let displays = control.listDisplays() else {
            if betterDisplayReachable {
                log("BetterDisplay is not reachable (is it running, with CLI integration on?); waiting")
                betterDisplayReachable = false
            }
            return results
        }
        if !betterDisplayReachable {
            log("BetterDisplay is reachable again")
            betterDisplayReachable = true
        }
        for d in displays {
            let r = check(d, mode)
            results[d.uuid] = r
            switch r {
            case let .fixed(from, to): log("\(d.name): fixed \(from) -> \(to)")
            case let .failed(from): log("\(d.name): could not switch from \(from); retrying after backoff")
            default: break
            }
        }
        return results
    }

    func check(_ d: DisplayInfo, _ checkMode: CheckMode) -> FixOutcome {
        let policy = config.policy(uuid: d.uuid, name: d.name)
        guard policy.enabled else { return .skippedDisabled }
        guard let mode = control.currentMode(uuid: d.uuid) else { return .noMode }
        if mode.encoding == .unknown {
            if reportedUnknown.insert(d.uuid + mode.raw).inserted {
                log("\(d.name): unrecognized mode, leaving it alone: \(mode.raw)")
            }
            return .unrecognized
        }
        guard shouldFix(mode) else {
            reportedLeftAlone[d.uuid] = nil
            return .alreadyFine
        }
        if checkMode == .observe {
            if reportedLeftAlone[d.uuid] != mode.raw {
                reportedLeftAlone[d.uuid] = mode.raw
                log("\(d.name): in \(mode.description), no reconnect or wake since; treating it as your choice and leaving it")
            }
            return .leftAlone
        }
        if let t = lastFailure[d.uuid], now().timeIntervalSince(t) < config.failureBackoffSeconds {
            return .skippedBackoff
        }
        for bpc in policy.bitDepths {
            control.setRGBFull(uuid: d.uuid, bitDepth: bpc)
            // The switch takes a few seconds to show up; poll instead of reading once.
            for _ in 0..<verifyAttempts {
                if settleDelay > 0 { Thread.sleep(forTimeInterval: settleDelay) }
                if let new = control.currentMode(uuid: d.uuid), new.isRGBFull {
                    lastFailure[d.uuid] = nil
                    reportedLeftAlone[d.uuid] = nil
                    return .fixed(from: mode.description, to: new.description)
                }
            }
        }
        lastFailure[d.uuid] = now()
        return .failed(from: mode.description)
    }
}
