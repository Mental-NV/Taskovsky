import Foundation

/// Offline picker inventory. All order and matching decisions live outside the Mac controls.
public struct ListIconCatalog: Sendable {
    public struct Icon: Decodable, Identifiable, Sendable {
        public let glyph: String
        public let label: String
        public let tones: [String]?
        fileprivate let group: String?
        fileprivate let keywords: String
        public var id: String { glyph }
    }

    public struct Group: Identifiable, Sendable {
        public let id: String
        public let icons: [Icon]
    }

    public static let shared: ListIconCatalog? = {
        // The signed Mac app carries the data in Contents/Resources. SwiftPM
        // and simulator test hosts use their module resource bundle.
        let bundle = Bundle.main.bundleURL.pathExtension == "app" &&
            Bundle.main.bundleIdentifier == "local.taskovsky.mac" ? Bundle.main : Bundle.module
        guard let url = bundle.url(forResource: "catalog", withExtension: "json", subdirectory: "ListIcons"),
              let data = try? Data(contentsOf: url),
              let icons = try? JSONDecoder().decode([Icon].self, from: data) else { return nil }
        return ListIconCatalog(icons)
    }()

    public let groups: [Group]
    private let byGlyph: [String: Icon]
    private let ordered: [Icon]
    private static let suggestions = [
        "work": "💼 🖥️ 💻 📅 📝 📂 📎 🎯",
        "study": "📚 📝 📖 📑 ✏️ 👨‍🏫 👩‍🏫 🎓",
        "life": "🏡 🏠 🍽️ 🛋️ 🛒 🌞 👚 🍀",
        "health": "🏃‍♀️ 🧘‍♂️ 💪 🍎 🍊 🩺 💧 💉",
        "travel": "✈️ 🌍 🎒 🏞️ 📸 ⛷️ 🏖️ 🌅",
        "entertainment": "🎮 🎬 🎧 🎤 🎶 🎲 🎡 🎨"
    ]

    private init(_ icons: [Icon]) {
        ordered = icons
        byGlyph = Dictionary(uniqueKeysWithValues: icons.map { ($0.glyph, $0) })
        let grouped = Dictionary(grouping: icons, by: \.group)
        var seen = Set<String>()
        groups = icons.compactMap { icon in
            guard let key = icon.group, seen.insert(key).inserted, let rows = grouped[key] else { return nil }
            return Group(id: key, icons: rows)
        }
    }

    public func icon(_ glyph: String) -> Icon? { byGlyph[glyph] }

    public func search(_ input: String) -> [Icon] {
        let query = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return [] }
        if let direct = icon(query) { return [direct] }
        if let preset = Self.suggestions[query.lowercased()] {
            return preset.split(separator: " ").compactMap { icon(String($0)) }
        }
        let words = query.lowercased().split(separator: " ").map { (word: Substring) in
            (String(word), word.count < 3 && word.allSatisfy { $0.isASCII && $0.isLetter })
        }
        return ordered.filter { entry in
            let keywords = entry.keywords
            return words.allSatisfy { word, short in
                guard let match = keywords.range(of: word, options: .caseInsensitive) else { return false }
                if !short || match.lowerBound == keywords.startIndex { return true }
                let previous = keywords[keywords.index(before: match.lowerBound)]
                return previous == "," || previous == " "
            }
        }
    }

    public func recent(_ saved: [String]) -> [Icon] {
        var seen = Set<String>()
        return Array(saved.compactMap { seen.insert($0).inserted ? icon($0) : nil }.prefix(12))
    }

    public func random() -> Icon? { groups.randomElement()?.icons.randomElement() }
}
