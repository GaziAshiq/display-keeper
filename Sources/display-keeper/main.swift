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

// All checks run on one serial queue, so state below is only touched there.
let queue = DispatchQueue(label: "fix")
nonisolated(unsafe) var enforceGeneration = 0

/// After a reconnect, wake or startup, macOS may reset the color mode, and it
/// can take a while to settle. Enforce RGB Full a few times over ~30 s.
/// A newer event restarts the window (one reconnect fires several events).
nonisolated func openEnforceWindow(reason: String) {
    queue.async {
        enforceGeneration += 1
        let gen = enforceGeneration
        logger.debug("enforce window: \(reason, privacy: .public)")
        for delay in [3.0, 12.0, 30.0] {
            queue.asyncAfter(deadline: .now() + delay) {
                if gen == enforceGeneration { fixer.checkAll(.enforce) }
            }
        }
    }
}

/// Outside the window: never change a display, only note what it's in.
nonisolated func observe(reason: String) {
    queue.async { logger.debug("observe: \(reason, privacy: .public)"); fixer.checkAll(.observe) }
}

if CommandLine.arguments.contains("--once") {
    let results = fixer.checkAll()
    for (uuid, r) in results { print(uuid, r) }
    exit(0)
}

// 1. Any display reconfiguration (connect, wake, resolution or HiDPI change)
//    is when macOS may reset the color mode. Changing only the color mode by
//    hand (in BetterDisplay or System Settings) fires no such event, so it is
//    not undone. Tested: a HiDPI toggle resets to YCbCr without an add flag.
CGDisplayRegisterReconfigurationCallback({ _, flags, _ in
    if flags.contains(.beginConfigurationFlag) { return }
    openEnforceWindow(reason: "reconfiguration \(flags.rawValue)")
}, nil)

// 2. Mac or screens woke up.
let ws = NSWorkspace.shared.notificationCenter
for name in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification] {
    ws.addObserver(forName: name, object: nil, queue: .main) { _ in
        openEnforceWindow(reason: "wake")
    }
}

// 3. Periodic check: logs a non-RGB-Full display once, never changes it.
let safety = Timer(timeInterval: config.safetyCheckSeconds, repeats: true) { _ in
    observe(reason: "periodic")
}
RunLoop.main.add(safety, forMode: .common)

logger.notice("display-keeper 1.1 started")
openEnforceWindow(reason: "startup")
NSApplication.shared.setActivationPolicy(.prohibited)
NSApplication.shared.run()
