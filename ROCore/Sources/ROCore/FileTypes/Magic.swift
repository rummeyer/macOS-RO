import Foundation

/// RO's "Hex" file signature: ASCII with `?` as a one-byte wildcard
/// (`GIF8?a`, `??????JFIF`), or `$` followed by hex digits with `??` as
/// wildcard (`$424D`, `$????2D6C68??2D`). Matched at the start of the file.
public struct Magic: Sendable, Equatable {
    /// nil = any byte.
    public let bytes: [UInt8?]

    public init?(_ text: String) {
        guard !text.isEmpty else { return nil }
        if text.hasPrefix("$") {
            let hex = Array(text.dropFirst())
            guard hex.count % 2 == 0, !hex.isEmpty else { return nil }
            var out: [UInt8?] = []
            for i in stride(from: 0, to: hex.count, by: 2) {
                let pair = String(hex[i...i + 1])
                if pair == "??" { out.append(nil); continue }
                guard let b = UInt8(pair, radix: 16) else { return nil }
                out.append(b)
            }
            bytes = out
        } else {
            bytes = Array(text.utf8).map { $0 == UInt8(ascii: "?") ? nil : $0 }
        }
    }

    public var length: Int { bytes.count }

    public func matches(_ data: Data) -> Bool {
        guard data.count >= bytes.count else { return false }
        for (i, b) in bytes.enumerated() {
            if let b, data[data.startIndex + i] != b { return false }
        }
        return true
    }
}
