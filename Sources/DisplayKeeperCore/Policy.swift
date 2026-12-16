import Foundation

/// Per-display settings, read from config.json.
public struct DisplayPolicy: Codable, Equatable, Sendable {
    /// false = never touch this display.
    public var enabled: Bool = true
    /// Bit depths to try, in order. The first one that yields RGB Full wins.
    public var bitDepths: [Int] = [10, 8]

    public init(enabled: Bool = true, bitDepths: [Int] = [10, 8]) {
        self.enabled = enabled
        self.bitDepths = bitDepths
    }
}

public struct Config: Codable, Equatable, Sendable {
    public var defaults: DisplayPolicy = DisplayPolicy()
    /// Keyed by display UUID (or name, as a fallback).
    public var displays: [String: DisplayPolicy] = [:]
    /// Seconds to wait before retrying a display whose switch failed.
    public var failureBackoffSeconds: Double = 600
    /// Safety re-check interval, in case a reconnect event is missed.
    public var safetyCheckSeconds: Double = 60

    public init() {}

    public func policy(uuid: String, name: String) -> DisplayPolicy {
        displays[uuid] ?? displays[name] ?? defaults
    }

    public static func load(from url: URL) -> Config {
        guard let data = try? Data(contentsOf: url) else { return Config() }
        return (try? JSONDecoder().decode(Config.self, from: data)) ?? Config()
    }
}

/// Decides whether a display's current mode should be corrected.
public func shouldFix(_ mode: ConnectionMode) -> Bool {
    // HDR was most likely chosen on purpose: leave it alone.
    if mode.isHDR { return false }
    // Output we can't read (e.g. a BetterDisplay update changed the wording):
    // never act on a guess.
    if mode.encoding == .unknown { return false }
    // Anything that is not RGB Full Range (YCbCr of any kind, or RGB Limited)
    // gives washed-out or soft output on a computer monitor.
    return !mode.isRGBFull
}
