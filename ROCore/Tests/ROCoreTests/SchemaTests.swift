import Foundation
import Testing
@testable import ROCore

/// Keeps RO/Resources/config.schema.json in step with the Codable types.
@Suite struct SchemaTests {
    static let schemaURL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().appendingPathComponent("RO/Resources/config.schema.json")

    /// Walks a value against a (small subset of) JSON Schema; returns problems.
    func check(_ value: Any, _ schema: [String: Any], _ path: String) -> [String] {
        if let options = schema["oneOf"] as? [[String: Any]] {
            return options.contains { check(value, $0, path).isEmpty } ? [] : ["\(path): matches no option"]
        }
        if let e = schema["enum"] as? [Any] {
            return e.contains { "\($0)" == "\(value)" } ? [] : ["\(path): \(value) not in enum"]
        }
        var problems: [String] = []
        if let obj = value as? [String: Any] {
            let props = schema["properties"] as? [String: Any] ?? [:]
            for (k, v) in obj {
                guard let sub = props[k] as? [String: Any] else { problems.append("\(path).\(k): not in schema"); continue }
                problems += check(v, sub, "\(path).\(k)")
            }
        } else if let arr = value as? [Any], let items = schema["items"] as? [String: Any] {
            for (i, v) in arr.enumerated() { problems += check(v, items, "\(path)[\(i)]") }
        }
        return problems
    }

    @Test func defaultsMatchSchema() throws {
        let schema = try JSONSerialization.jsonObject(with: Data(contentsOf: Self.schemaURL)) as! [String: Any]
        var config = ROConfig.defaults
        // Exercise optional and rarely set fields too.
        config.general.theme = .retro
        config.general.language = .de
        config.banks[0][0] = nil
        config.hotKeys.append(HotKey(key: "ctrl+opt+t", command: "open -a Terminal", global: true))
        let json = try JSONSerialization.jsonObject(with: ConfigStore.encode(config))
        #expect(check(json, schema, "config") == [])
        #expect(config.schema == nil || ROConfig.defaults.schema == "./config.schema.json")
    }

    @Test func schemaListsAllFunctions() throws {
        let text = try String(contentsOf: Self.schemaURL, encoding: .utf8)
        for f in ROFunction.allCases { #expect(text.contains("\"\(f.rawValue)\""), "\(f.rawValue)") }
    }
}
