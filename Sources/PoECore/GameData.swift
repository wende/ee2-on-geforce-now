import Foundation

/// Local spellings for correcting OCR. Pricing and trade filters belong to EE2.
public final class GameData: Sendable {
    private struct Vocabulary: Decodable {
        let bases: [String: String]
        let uniques: [String: [String]]
        let gems, currencies, other, enchants: Set<String>
        let templates: [String]
    }

    private let words: Vocabulary
    private let bases, uniques: [String: String]
    private let longestFirst: [(normalized: String, name: String)]
    private let templates: [String: String]
    private let keysByLength: [Int: [(key: String, slots: Int)]]

    // Older tooltips, including Dionadair, still need to match after a dictionary refresh.
    static let legacyBlock = "Double Stun Threshold while Shield is Raised"

    var uniqueBases: [String: [String]] { words.uniques }
    var gemNames: Set<String> { words.gems }
    var currencyNames: Set<String> { words.currencies }

    public init(directory: URL) throws {
        let file = directory.appendingPathComponent("poe2.json")
        let words = try JSONDecoder().decode(Vocabulary.self, from: Data(contentsOf: file))
        self.words = words
        let names = Set(words.bases.keys).union(words.gems).union(words.currencies).union(words.other)
        func index(_ names: [String]) -> [String: String] {
            Dictionary(names.map { (TextUtil.normalize($0), $0) }, uniquingKeysWith: { first, _ in first })
        }
        bases = index(names.sorted())
        uniques = index(words.uniques.keys.sorted())
        longestFirst = bases.map { (" " + $0.key + " ", $0.value) }.sorted { $0.1.count > $1.1.count }

        // A multi-line modifier is sometimes recognised as just its first row.
        var byKey = [TextUtil.templateKey(Self.legacyBlock): Self.legacyBlock]
        for text in words.templates {
            let key = TextUtil.templateKey(text)
            if !key.isEmpty, byKey[key] == nil { byKey[key] = text }
            if let newline = text.firstIndex(of: "\n") {
                let first = TextUtil.templateKey(String(text[..<newline]))
                if !first.isEmpty, byKey[first] == nil { byKey[first] = text }
            }
        }
        templates = byKey
        keysByLength = Dictionary(grouping: byKey.keys.sorted().map { ($0, $0.filter { $0 == "#" }.count) },
                                  by: { $0.0.count })
    }

    func itemClass(for base: String) -> String? { words.bases[base] }
    func isEnchant(_ template: String) -> Bool { words.enchants.contains(template) }
    func matchBase(_ line: String) -> String? { matchName(line, in: bases) }
    func matchUnique(_ line: String) -> String? { matchName(line, in: uniques) }

    func baseContained(in line: String) -> String? {
        let normalized = " " + TextUtil.normalize(line) + " "
        return longestFirst.first { normalized.contains($0.normalized) }?.name
    }

    private func matchName(_ line: String, in names: [String: String]) -> String? {
        let name = TextUtil.normalize(line)
        if let exact = names[name] { return exact }
        let fixed = name.replacingOccurrences(of: "rn", with: "m").replacingOccurrences(of: "0", with: "o")
            .replacingOccurrences(of: "1", with: "l")
        var best: (String, Double)?
        for variant in fixed == name ? [name] : [name, fixed] {
            if let exact = names[variant] { return exact }
            let tolerance = max(3, variant.count / 5)
            for (key, value) in names where abs(key.count - variant.count) <= tolerance {
                let score = TextUtil.similarity(variant, key)
                if score >= 0.86, score > (best?.1 ?? 0) { best = (value, score) }
            }
        }
        return best?.0
    }

    /// Fuzzy text matching must preserve the number of rolled values.
    func matchStat(_ line: String) -> String? {
        let key = TextUtil.templateKey(TextUtil.clean(line))
        if let hit = templates[key] { return hit }
        for (lower, higher) in TextUtil.inverseWords where key.contains(lower) {
            if let hit = templates[key.replacingOccurrences(of: lower, with: higher)] { return hit }
        }
        let slots = key.filter { $0 == "#" }.count
        let tolerance = max(3, key.count / 6)
        var best: (String, Double)?
        for length in (key.count - tolerance)...(key.count + tolerance) {
            for candidate in keysByLength[length] ?? [] where candidate.slots == slots {
                let score = TextUtil.similarity(key, candidate.key)
                if score > (best?.1 ?? 0.84) { best = (candidate.key, score) }
            }
        }
        return best.flatMap { templates[$0.0] }
    }
}
