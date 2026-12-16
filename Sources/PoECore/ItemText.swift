import CoreGraphics
import Foundation

/// Rebuilds the text the game puts on the clipboard with Ctrl+C, from an OCR'd tooltip, so it can be pasted
/// into Path of Building (or anything else that reads that format). Mod lines are rewritten from the matching
/// trade stat template, which fixes OCR typos in the words while keeping the rolled numbers.
public struct ItemTextFormatter: Sendable {
    /// plain: the game's Ctrl+C text (what Path of Building reads).
    /// advanced: the Ctrl+Alt+C layout, where every mod sits under a "{ … Modifier }" line. Exiled Exchange 2 only
    /// reads mods in that layout. OCR can't tell prefixes from suffixes, so random mods get a bare "{ Modifier }".
    public enum Style: Sendable { case plain, advanced }

    let data: GameData
    let style: Style

    public init(data: GameData, style: Style = .plain) {
        self.data = data
        self.style = style
    }

    /// Validate names against the OCR dictionary before sending text to EE2 or
    /// replacing the clipboard. A coloured heading alone isn't an item.
    public func read(image: CGImage, cursor: CGPoint?) throws -> String? {
        let lines = try TooltipReader.read(image: image, cursor: cursor)
        let item = ItemParser(data: data).parse(lines)
        guard recognizes(item) else { return nil }
        return format(item)
    }

    func recognizes(_ item: ParsedItem) -> Bool {
        switch item.rarity {
        case .unknown: return false
        case .unique: return item.name.flatMap { data.uniqueBases[$0] } != nil
        case .rare, .magic, .normal: return item.itemClass != nil
        case .currency, .gem: return item.name.flatMap { data.matchBase($0) } != nil
        }
    }

    static let separator = ItemParser.separator

    /// Property lines in the order the game shows them. Quality, item level and stack size have their own fields.
    static let propertyOrder = [
        "Waystone Tier", "Item Quantity", "Item Rarity", "Monster Pack Size", "Revives Available", "Area Level",
        "Block Chance", "Chance to Block", "Armour", "Evasion Rating", "Energy Shield", "Ward", "Runic Ward",
        "Physical Damage", "Elemental Damage", "Fire Damage", "Cold Damage", "Lightning Damage", "Chaos Damage",
        "Critical Hit Chance", "Attacks per Second", "Reload Time", "Spirit", "Radius", "Limit", "Lasts", "Consumes",
        "Currently has", "Cost", "Cast Time",
    ]

    /// nil when the tooltip wasn't recognised as an item.
    func format(_ item: ParsedItem) -> String? {
        guard item.rarity != .unknown else { return nil }
        var sections: [[String]] = []

        var header: [String] = []
        if let c = item.itemClass ?? item.baseType.flatMap(data.itemClass(for:)) { header.append("Item Class: \(c)") }
        header.append("Rarity: \(item.rarity.rawValue.capitalized)")
        switch item.rarity {
        case .rare, .unique:
            if let n = item.name { header.append(n) }
            if let b = item.baseType, b != item.name { header.append(b) }
        case .magic, .currency:
            header.append(item.name ?? item.baseType ?? "")
        case .normal, .gem:
            header.append(item.baseType ?? item.name ?? "")
        case .unknown:
            break
        }
        sections.append(header.filter { !$0.isEmpty })

        var props: [String] = []
        if let l = item.gemLevel {
            // EE2 reads the level from the second property line of a skill or meta gem.
            // Preserve the actual skill type / tags seen between the name and level.
            if let tags = item.gemTags,
               tags.contains(where: \.isLetter), !tags.contains(":"), !tags.contains(where: \.isNumber) {
                props.append(TextUtil.clean(tags))
            }
            props.append("Level: \(l)")
        }
        if let s = item.stackSize { props.append("Stack Size: \(s)" + (item.maxStackSize.map { "/\($0)" } ?? "")) }
        if let q = item.quality { props.append("Quality: +\(q)%") }
        let byKey = Dictionary(item.properties.map { (TextUtil.normalize($0.key), ($0.key, $0.value)) }, uniquingKeysWith: { a, _ in a })
        var used = Set<String>()
        for label in Self.propertyOrder {
            let k = TextUtil.normalize(label)
            if let (_, v) = byKey[k] { props.append("\(label): \(v)"); used.insert(k) }
        }
        for (k, (label, v)) in byKey.sorted(by: { $0.key < $1.key }) where !used.contains(k) {
            if ["quality", "level", "stack size", "item level", "unidentified tier", "requires"].contains(k) { continue }
            props.append("\(label): \(v)")
        }
        sections.append(props)

        if let r = item.requirements { sections.append([requirementsLine(r)]) }
        if let il = item.itemLevel { sections.append(["Item Level: \(il)"]) }

        // EE2 recognises granted skills by the first line of their own section.
        // Wrapping one in an implicit/explicit header leaves it without a trade ID.
        let skills = item.mods.filter {
            style == .advanced && ($0.kind == .implicit || $0.kind == .explicit) &&
                $0.text.lowercased().hasPrefix("grants skill:")
        }
        let mods = item.mods.filter { !skills.contains($0) }
        let isEnchant: (ModLine) -> Bool = { $0.kind == .enchant || ($0.kind == .rune && Self.isAnoint($0.text)) }
        let enchants = mods.filter(isEnchant)
        let runes = mods.filter { $0.kind == .rune && !isEnchant($0) }
        let implicits = mods.filter { $0.kind == .implicit }
        let explicits = mods.filter { ![.enchant, .rune, .implicit].contains($0.kind) }
        let render = { (mod: ModLine) in modText(mod, rarity: item.rarity) }
        sections.append(enchants.map(render))
        sections.append(runes.map(render))
        sections += skills.map { [canonicalText($0.text)] }
        sections.append(implicits.map(render))
        sections.append(explicits.map(render))

        if item.unidentified {
            let tier = item.properties["Unidentified Tier"].map { " (Tier \($0))" } ?? ""
            sections.append(["Unidentified" + tier])
        }
        if item.corrupted { sections.append(["Corrupted"]) }

        return sections.filter { !$0.isEmpty }.map { $0.joined(separator: "\n") }
            .joined(separator: "\n\(Self.separator)\n") + "\n"
    }

    /// Restore the casing of requirements rendered in small caps.
    func requirementsLine(_ raw: String) -> String {
        var rest = TextUtil.clean(raw)
        if let r = rest.range(of: "requires", options: [.caseInsensitive, .anchored]) { rest = String(rest[r.upperBound...]) }
        rest = rest.trimmingCharacters(in: CharacterSet(charactersIn: ": "))
        let letters = rest.filter(\.isLetter)
        if !letters.isEmpty, letters.allSatisfy(\.isUppercase) {
            rest = rest.lowercased().split(separator: " ", omittingEmptySubsequences: false)
                .map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined(separator: " ")
        }
        return "Requires: " + rest
    }

    private static let numberRegex = try! NSRegularExpression(pattern: #"(?:[+\-] *)?\d+(?:[.,]\d+)?"#)

    /// The mod line with its words taken from the trade stat template (OCR typos fixed) and its numbers, signs
    /// included, from the tooltip. Falls back to the OCR text when the template can't be filled safely.
    func canonicalText(_ raw: String) -> String {
        let text = TextUtil.clean(raw)
        guard let stat = data.matchStat(text) else { return text }
        if style == .advanced, stat == GameData.legacyBlock {
            return "Stun Threshold is Doubled while Blocking"
        }
        var template = stat.replacingOccurrences(of: " \n", with: "\n")
        // Keep the direction of the roll, e.g. "Lose" and "Recover" share a trade stat.
        let lowerKey = TextUtil.templateKey(text)
        for (own, other) in TextUtil.inverseWords
        where lowerKey.contains(own) && !template.lowercased().contains(own) {
            guard let r = template.range(of: other, options: .caseInsensitive) else { return text }
            let word = template[r].first?.isUppercase == true ? own.prefix(1).uppercased() + own.dropFirst() : own
            template.replaceSubrange(r, with: word)
        }
        let ns = text as NSString
        let tokens = Self.numberRegex.matches(in: text, range: NSRange(location: 0, length: ns.length)).map { ns.substring(with: $0.range) }
        // Fixed numbers also occupy a position in the OCR text, e.g. "#% to Block
        // chance per 10% of maximum Mana you have". Preserve both numbers in order.
        template = Self.numberRegex.stringByReplacingMatches(
            in: template, range: NSRange(template.startIndex..., in: template), withTemplate: "#")
        let slots = template.filter { $0 == "#" }.count
        guard slots == tokens.count, template.components(separatedBy: "\n").count == text.components(separatedBy: "\n").count
        else { return text }
        var out = "", i = 0
        for ch in template {
            guard ch == "#" else { out.append(ch); continue }
            let token = tokens[i].replacingOccurrences(of: " ", with: "")
            // Templates can include a sign already. Keep the actual roll's sign once.
            if (out.last == "+" || out.last == "-") && (token.first == "+" || token.first == "-") {
                out.removeLast()
            }
            out += token
            i += 1
        }
        return out
    }

    static func isAnoint(_ text: String) -> Bool { text.lowercased().hasPrefix("allocates ") }

    func modText(_ mod: ModLine, rarity: Rarity = .rare) -> String {
        let text = canonicalText(mod.text)
        func tagged(_ tag: String) -> String {
            text.split(separator: "\n").map { "\($0) (\(tag))" }.joined(separator: "\n")
        }
        switch mod.kind {
        // Anoints share the rune colour but the game copies them as enchants.
        case .rune: return tagged(Self.isAnoint(text) ? "enchant" : "rune")
        case .enchant: return tagged("enchant")
        case .implicit: return style == .advanced ? "{ Implicit Modifier }\n" + text : tagged("implicit")
        case .fractured, .desecrated, .explicit:
            let body = mod.kind == .explicit ? text : tagged(mod.kind.rawValue)
            guard style == .advanced else { return body }
            return (rarity == .unique ? "{ Unique Modifier }\n" : "{ Modifier }\n") + body
        }
    }
}
