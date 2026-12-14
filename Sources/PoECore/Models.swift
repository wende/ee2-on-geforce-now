import CoreGraphics
import Foundation

enum Rarity: String, Sendable {
    case normal, magic, rare, unique, currency, gem, unknown
}

/// Text colours used in PoE 2 tooltips. OCR'd lines are classified to the nearest one.
enum TextColor: String, Sendable {
    case white, grey, magic, rare, unique, currency, gem, corrupted, enchant, fractured, desecrated, other

    /// Brightness-independent classification (tooltips can be dimmed mid fade-in or semi-transparent):
    /// saturated colours are compared after normalising to full brightness; greys by brightness.
    /// Reference values were measured from GeForce NOW captures at 4K.
    static func classify(r: Double, g: Double, b: Double) -> TextColor {
        let mx = max(r, g, b), mn = min(r, g, b)
        guard mx >= 40 else { return .other }
        let sat = (mx - mn) / mx
        if sat >= 0.25 {
            let k = 255 / mx
            let (nr, ng, nb) = (r * k, g * k, b * k)
            let refs: [(TextColor, (Double, Double, Double))] = [
                (.rare, (255, 230, 114)), (.unique, (255, 124, 49)), (.unique, (255, 159, 83)),
                (.magic, (155, 152, 255)), (.corrupted, (255, 20, 22)), (.gem, (43, 255, 244)),
                (.desecrated, (232, 139, 255)), (.currency, (255, 240, 200)),
            ]
            var best = TextColor.other, bestDist = Double.infinity
            for (c, ref) in refs {
                let d = pow(nr - ref.0, 2) + pow(ng - ref.1, 2) + pow(nb - ref.2, 2)
                if d < bestDist { bestDist = d; best = c }
            }
            return bestDist < 95 * 95 ? best : .other
        }
        if sat >= 0.12 {
            // Low-chroma: cool = enchant/rune light blue, warm = currency tan.
            return b >= r ? .enchant : .currency
        }
        return mx >= 165 ? .white : .grey
    }
}

struct OCRLine: Sendable, Equatable {
    var text: String
    /// Pixel rect in the captured image, top-left origin.
    var rect: CGRect
    var color: TextColor
    /// Brightness (0-255) of the background behind the text; tooltips sit on a near-black panel.
    var background: Double?

    init(text: String, rect: CGRect = .zero, color: TextColor = .other, background: Double? = nil) {
        self.text = text
        self.rect = rect
        self.color = color
        self.background = background
    }
}

enum ModKind: String, Sendable {
    case explicit, implicit, rune, enchant, fractured, desecrated
}

struct ModLine: Sendable, Equatable {
    var text: String
    var kind: ModKind
}

struct ParsedItem: Sendable {
    var rarity: Rarity = .unknown
    var name: String?
    var baseType: String?
    var itemClass: String?
    var itemLevel: Int?
    var quality: Int?
    var stackSize: Int?
    var maxStackSize: Int?
    var gemLevel: Int?
    var corrupted = false
    var unidentified = false
    var properties: [String: String] = [:]
    /// The "Requires: Level 52, 41 Dex" line as read.
    var requirements: String?
    var mods: [ModLine] = []
    var gemTags: String?
}
