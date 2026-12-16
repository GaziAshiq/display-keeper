import Foundation

/// One line of `betterdisplaycli get --connectionMode`, e.g.
/// "1188… - 2560x1440 200.00Hz Fixed 10bit SDR YCbCr 4:2:2 Limited SRGB (6144x4320)".
public struct ConnectionMode: Equatable, Sendable {
    public enum Encoding: Equatable, Sendable { case rgb, ycbcr, unknown }

    public let raw: String
    public let description: String   // the part after "<id> - "
    public let bitsPerComponent: Int?
    public let isHDR: Bool
    public let encoding: Encoding
    public let isFullRange: Bool

    public init?(_ line: String) {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        raw = trimmed
        if let r = trimmed.range(of: " - ") {
            description = String(trimmed[r.upperBound...])
        } else {
            description = trimmed
        }
        let words = description.split(separator: " ").map(String.init)
        bitsPerComponent = words.lazy.compactMap { w in
            w.hasSuffix("bit") ? Int(w.dropLast(3)) : nil
        }.first
        isHDR = words.contains("HDR")
        if words.contains("RGB") { encoding = .rgb }
        else if words.contains("YCbCr") { encoding = .ycbcr }
        else { encoding = .unknown }
        isFullRange = words.contains("Full")
    }

    public var isRGBFull: Bool { encoding == .rgb && isFullRange }
}
