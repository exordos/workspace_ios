// Run from the repository root with: swift scripts/check-localization.swift
import Foundation

typealias Object = [String: Any]

let data = try Data(contentsOf: URL(fileURLWithPath: "Workspace/Localizable.xcstrings"))
guard let catalog = try JSONSerialization.jsonObject(with: data) as? Object,
      catalog["sourceLanguage"] as? String == "en",
      let strings = catalog["strings"] as? [String: Object], !strings.isEmpty else {
    print("Expected a nonempty string catalog with English as the source language.")
    exit(1)
}
var failures = [String]()

func containsCyrillic(_ text: String) -> Bool {
    text.range(of: #"\p{Cyrillic}"#, options: .regularExpression) != nil
}

// Include plural forms and the substitutions embedded in member counts.
func units(in entry: Object) -> [Object] {
    var result = [Object]()
    for (name, value) in entry {
        guard let child = value as? Object else { continue }
        if name == "stringUnit" {
            result.append(child)
        } else {
            result += units(in: child)
        }
    }
    return result
}

let translatable = strings.filter { !$0.key.isEmpty }
for (key, entry) in translatable {
    if containsCyrillic(key) {
        failures.append("Non-English fallback key: \(key)")
    }
    let translations = entry["localizations"] as? [String: Object] ?? [:]
    let english = units(in: translations["en"] ?? [:])
    if english.isEmpty || !english.allSatisfy({ unit in
        guard let value = unit["value"] as? String else { return false }
        return unit["state"] as? String == "translated"
            && !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !containsCyrillic(value)
    }) {
        failures.append("Missing or incomplete English translation: \(key)")
    }
}

for directory in ["Workspace", "DecryptNotificationService"] {
    let files = try FileManager.default.subpathsOfDirectory(atPath: directory)
    for file in files where file.hasSuffix(".swift") {
        let path = "\(directory)/\(file)"
        let source = try String(contentsOfFile: path, encoding: .utf8)
        for (index, line) in source.components(separatedBy: "\n").enumerated() {
            guard !line.trimmingCharacters(in: .whitespaces).hasPrefix("//") else { continue }
            if line.range(of: #""[^"]*\p{Cyrillic}[^"]*""#, options: .regularExpression) != nil {
                failures.append("\(path):\(index + 1): Check hard-coded Russian text")
            }
        }
    }
}

if !failures.isEmpty {
    failures.sorted().forEach { print($0) }
    exit(1)
}
print("English catalog and source checks passed (\(translatable.count) nonempty keys).")
