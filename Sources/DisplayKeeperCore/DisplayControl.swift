import Foundation

public struct DisplayInfo: Equatable, Sendable {
    public let uuid: String
    public let name: String
    public init(uuid: String, name: String) { self.uuid = uuid; self.name = name }
}

/// What the fixer needs from BetterDisplay. A protocol so tests can fake it.
public protocol DisplayControl: Sendable {
    /// nil = BetterDisplay could not be reached (not running, or CLI missing).
    func listDisplays() -> [DisplayInfo]?
    func currentMode(uuid: String) -> ConnectionMode?
    func setRGBFull(uuid: String, bitDepth: Int)
}

/// Real implementation backed by betterdisplaycli.
public struct BetterDisplayCLI: DisplayControl {
    public let path: String
    public init(path: String = "/opt/homebrew/bin/betterdisplaycli") { self.path = path }

    func run(_ args: [String]) -> String? {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        let out = Pipe()
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return nil }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        guard p.terminationStatus == 0 else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public func listDisplays() -> [DisplayInfo]? {
        guard let text = run(["get", "--identifiers"]) else { return nil }
        return Self.parseIdentifiers(text)
    }

    /// The CLI prints `{...},{...}` (not a JSON array), so wrap it first.
    public static func parseIdentifiers(_ text: String) -> [DisplayInfo] {
        let wrapped = "[" + text.trimmingCharacters(in: .whitespacesAndNewlines) + "]"
        guard let data = wrapped.data(using: .utf8),
              let items = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]]
        else { return [] }
        return items.compactMap { item in
            guard item["deviceType"] as? String == "Display",
                  let uuid = item["UUID"] as? String else { return nil }
            return DisplayInfo(uuid: uuid, name: item["name"] as? String ?? uuid)
        }
    }

    public func currentMode(uuid: String) -> ConnectionMode? {
        run(["get", "--UUID=\(uuid)", "--connectionMode"]).flatMap(ConnectionMode.init)
    }

    public func setRGBFull(uuid: String, bitDepth: Int) {
        _ = run(["set", "--UUID=\(uuid)",
                 "--connectionMode=bpc:\(bitDepth)+range:full+encoding:rgb"])
    }
}
