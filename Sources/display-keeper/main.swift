import AppKit
import CoreGraphics
import OSLog
import DisplayKeeperCore

let logger = Logger(subsystem: "com.ashiq.display-keeper", category: "fix")
let configURL = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent(".config/display-keeper/config.json")
let config = Config.load(from: configURL)
let fixer = Fixer(control: BetterDisplayCLI(), config: config, log: { msg in
    logger.notice("\(msg, privacy: .public)")
})

// Work happens off the main thread; events are coalesced so a burst of
// reconfiguration callbacks (one reconnect fires several) runs one check.
let queue = DispatchQueue(label: "fix")
nonisolated(unsafe) var pending: DispatchWorkItem?
nonisolated func scheduleCheck(after delay: TimeInterval, reason: String) {
    DispatchQueue.main.async { MainActor.assumeIsolated {
        pending?.cancel()
        let item = DispatchWorkItem { logger.debug("check: \(reason, privacy: .public)"); fixer.checkAll() }
        pending = item
        queue.asyncAfter(deadline: .now() + delay, execute: item)
    } }
}

if CommandLine.arguments.contains("--once") {
    let results = fixer.checkAll()
    for (uuid, r) in results { print(uuid, r) }
    exit(0)
}

// 1. Display connected / removed / mode changed.
CGDisplayRegisterReconfigurationCallback({ _, flags, _ in
    if flags.contains(.beginConfigurationFlag) { return }
    scheduleCheck(after: 3, reason: "reconfiguration")
}, nil)

// 2. Mac or screens woke up.
let ws = NSWorkspace.shared.notificationCenter
for name in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification] {
    ws.addObserver(forName: name, object: nil, queue: .main) { _ in
        scheduleCheck(after: 4, reason: "wake")
    }
}

// 3. Safety net in case an event is missed.
let safety = Timer(timeInterval: config.safetyCheckSeconds, repeats: true) { _ in
    scheduleCheck(after: 0, reason: "safety")
}
RunLoop.main.add(safety, forMode: .common)

logger.notice("display-keeper started")
scheduleCheck(after: 2, reason: "startup")
NSApplication.shared.setActivationPolicy(.prohibited)
NSApplication.shared.run()
