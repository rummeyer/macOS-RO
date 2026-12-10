import Foundation

public struct ConfigError: Error, CustomStringConvertible, Sendable {
    public let message: String
    public var description: String { message }
}

/// Reads and writes `config.json`.
public enum ConfigStore {
    public static var defaultURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("RO", isDirectory: true)
            .appendingPathComponent("config.json")
    }

    public static func decode(_ data: Data) throws(ConfigError) -> ROConfig {
        do {
            return migrated(try JSONDecoder().decode(ROConfig.self, from: data))
        } catch let error as DecodingError {
            throw ConfigError(message: describe(error, in: data))
        } catch {
            throw ConfigError(message: error.localizedDescription)
        }
    }

    /// Extract commands that 0.9 wrote as defaults: the target unquoted (wrong
    /// directory when it contains a space) and existing files overwritten.
    static let oldExtractDefaults: [String: String] = [
        "ditto -x -k %f %T &R": "tar xkf %f -C %t &R",
        "tar xzf %f -C %T &R": "tar xzkf %f -C %t &R",
        "tar xjf %f -C %T &R": "tar xjkf %f -C %t &R",
        "tar xJf %f -C %T &R": "tar xJkf %f -C %t &R",
        "tar xf %f -C %T &R": "tar xkf %f -C %t &R",
        "7z x %f -o%t &R": "7z x -aos %f -o%t &R",
    ]

    /// Replaces old default commands by the current ones; changed commands stay.
    static func migrated(_ config: ROConfig) -> ROConfig {
        var c = config
        for i in c.archiveTypes.indices {
            if let new = oldExtractDefaults[c.archiveTypes[i].extract] { c.archiveTypes[i].extract = new }
        }
        return c
    }

    public static func encode(_ config: ROConfig) throws -> Data {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        var data = try enc.encode(config)
        data.append(0x0A)
        return data
    }

    public static func load(from url: URL) throws(ConfigError) -> ROConfig {
        let data: Data
        do { data = try Data(contentsOf: url) } catch {
            throw ConfigError(message: "Cannot read \(url.path): \(error.localizedDescription)")
        }
        return try decode(data)
    }

    public static func save(_ config: ROConfig, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try encode(config).write(to: url, options: .atomic)
    }

    /// Loads the config, writing the defaults first if there is no file yet.
    public static func loadOrCreate(at url: URL) throws(ConfigError) -> ROConfig {
        if !FileManager.default.fileExists(atPath: url.path) {
            do { try save(.defaults, to: url) } catch {
                throw ConfigError(message: "Cannot write \(url.path): \(error.localizedDescription)")
            }
        }
        return try load(from: url)
    }

    // MARK: Error text

    static func describe(_ error: DecodingError, in data: Data) -> String {
        func path(_ ctx: DecodingError.Context) -> String {
            let p = ctx.codingPath.map { $0.intValue.map { "[\($0)]" } ?? ".\($0.stringValue)" }.joined()
            return p.isEmpty ? "top level" : String(p.drop { $0 == "." })
        }
        switch error {
        case .dataCorrupted(let ctx):
            if let underlying = ctx.underlyingError as NSError?,
               let offset = underlying.userInfo["NSJSONSerializationErrorIndex"] as? Int {
                let (line, col) = lineColumn(of: offset, in: data)
                return "Invalid JSON at line \(line), column \(col)"
            }
            if let desc = (ctx.underlyingError as NSError?)?.userInfo[NSDebugDescriptionErrorKey] as? String {
                return "Invalid JSON: \(desc)"
            }
            return ctx.codingPath.isEmpty ? "Invalid JSON: \(ctx.debugDescription)"
                : "Invalid value at \(path(ctx)): \(ctx.debugDescription)"
        case .typeMismatch(let type, let ctx):
            return "Wrong type at \(path(ctx)): expected \(type)"
        case .valueNotFound(let type, let ctx):
            return "Missing value at \(path(ctx)): expected \(type)"
        case .keyNotFound(let key, let ctx):
            return "Missing key \"\(key.stringValue)\" at \(path(ctx))"
        @unknown default:
            return "\(error)"
        }
    }

    static func lineColumn(of offset: Int, in data: Data) -> (Int, Int) {
        var line = 1, col = 1
        for byte in data.prefix(offset) {
            if byte == 0x0A { line += 1; col = 1 } else { col += 1 }
        }
        return (line, col)
    }
}
