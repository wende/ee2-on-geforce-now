import XCTest
@testable import PoECore

final class ItemTextTests: XCTestCase {
    var formatter: ItemTextFormatter { ItemTextFormatter(data: TestData.gameData) }

    func testRareBoots() {
        var lines = TestData.lines("""
        Gale Stride
        Bound Sandals
        --------
        Quality: +20% (augmented)
        Evasion Rating: 134
        Requires: Level 52, 41 Dex
        Item Level: 79
        --------
        +97(90-99) to maximum Life
        +38% to Fire Resistance
        30% increased Movement Speed
        """)
        lines[0].color = .rare; lines[1].color = .rare
        let text = formatter.format(TestData.parser.parse(lines))
        XCTAssertEqual(text, """
        Item Class: Boots
        Rarity: Rare
        Gale Stride
        Bound Sandals
        --------
        Quality: +20%
        Evasion Rating: 134
        --------
        Requires: Level 52, 41 Dex
        --------
        Item Level: 79
        --------
        +97 to maximum Life
        +38% to Fire Resistance
        30% increased Movement Speed

        """)
    }

    func testImplicitsAndCorrupted() {
        let text = formatter.format(TestData.parser.parse(TestData.lines("""
        Storm Loop
        Gold Ring
        --------
        Item Level: 80
        --------
        12% increased Rarity of Items found
        --------
        +60 to maximum Life
        --------
        Corrupted
        """, color: .rare)))
        XCTAssertNotNil(text)
        XCTAssertTrue(text!.contains("Item Class: Rings\nRarity: Rare\nStorm Loop\nGold Ring\n"))
        XCTAssertTrue(text!.contains("--------\n12% increased Rarity of Items found (implicit)\n--------\n+60 to maximum Life\n"))
        XCTAssertTrue(text!.hasSuffix("--------\nCorrupted\n"))
    }

    func testStoneOfLazhwar() throws {
        // Normal hover, without advanced roll ranges. The last two lines have
        // a fixed numeric threshold and the inverse of the trade stat "Recover".
        let item = TestData.parser.parse(TestData.lines("""
        STONE OF LAZHWAR
        LAPIS AMULET
        --------
        AMULET
        REQUIRES: LEVEL 8
        --------
        +10 TO INTELLIGENCE
        --------
        +80 TO MAXIMUM MANA
        19% INCREASED CAST SPEED
        22% INCREASED MANA COST EFFICIENCY
        +5% TO BLOCK CHANCE PER 10% OF MAXIMUM MANA YOU HAVE
        LOSE 10% OF YOUR MAXIMUM MANA WHEN YOU BLOCK
        """))
        let ee2 = ItemTextFormatter(data: TestData.gameData, style: .advanced)
        XCTAssertTrue(ee2.recognizes(item))
        XCTAssertEqual(ee2.format(item), """
        Item Class: Amulets
        Rarity: Unique
        Stone of Lazhwar
        Lapis Amulet
        --------
        Requires: Level 8
        --------
        { Implicit Modifier }
        +10 to Intelligence
        --------
        { Unique Modifier }
        +80 to maximum Mana
        { Unique Modifier }
        19% increased Cast Speed
        { Unique Modifier }
        22% increased Mana Cost Efficiency
        { Unique Modifier }
        +5% to Block chance per 10% of maximum Mana you have
        { Unique Modifier }
        Lose 10% of your maximum Mana when you Block

        """)
        let plain = try XCTUnwrap(formatter.format(item))
        XCTAssertTrue(plain.contains("+10 to Intelligence (implicit)"))
        XCTAssertTrue(plain.hasSuffix("Lose 10% of your maximum Mana when you Block\n"))
        XCTAssertEqual(formatter.canonicalText("RECOVER 4% OF YOUR MAXIMUM MANA WHEN YOU BLOCK"),
                       "Recover 4% of your maximum Mana when you Block")
    }

    func testOCRTyposFixedFromTemplate() {
        XCTAssertEqual(formatter.canonicalText("+97 to maxirnum Life"), "+97 to maximum Life")
        XCTAssertEqual(formatter.canonicalText("+38% to Fire Resistanse"), "+38% to Fire Resistance")
        // Opposite-wording lines match the other stat's template but keep their own word.
        XCTAssertEqual(formatter.canonicalText("10% reduced Movement Speed"), "10% reduced Movement Speed")
        XCTAssertEqual(formatter.canonicalText("16% REDUCED ATTRIBUTE REQUIREMENTS"), "16% reduced Attribute Requirements")
        // Unknown lines pass through.
        XCTAssertEqual(formatter.canonicalText("Something nobody wrote"), "Something nobody wrote")
    }

    func testSmallCapsRequirements() {
        XCTAssertEqual(formatter.requirementsLine("REQUIRES: LEVEL 52, 41 DEX"), "Requires: Level 52, 41 Dex")
    }

    func testRollSignsAndEnchantment() throws {
        XCTAssertEqual(formatter.canonicalText("+114 to maximum Life"), "+114 to maximum Life")
        XCTAssertEqual(formatter.canonicalText("+ 140 TO MAXIMUM MANA"), "+140 to maximum Mana")
        var lines = TestData.lines("""
        Victory Smasher
        Shrine Sceptre
        --------
        16% reduced Attribute Requirements
        15% increased Spirit
        """, color: .rare)
        for i in lines.indices.suffix(2) { lines[i].color = .enchant }
        let text = try XCTUnwrap(formatter.format(TestData.parser.parse(lines)))
        XCTAssertTrue(text.contains("16% reduced Attribute Requirements (enchant)\n--------\n15% increased Spirit (rune)"))
    }

    func testRuneDamageStaysSeparateFromPropertiesAndExplicitDamage() throws {
        var lines = TestData.lines("""
        Fate Hoof
        Primal Talisman
        --------
        Cold Damage: 6-10
        --------
        Adds 6 to 10 Cold Damage
        --------
        Adds 2 to 6 Physical Damage
        """, color: .rare)
        lines[5].color = .enchant
        let item = TestData.parser.parse(lines)
        let ee2 = ItemTextFormatter(data: TestData.gameData, style: .advanced)
        for format in [formatter, ee2] {
            let text = try XCTUnwrap(format.format(item))
            XCTAssertTrue(text.contains("Cold Damage: 6-10\n--------\nAdds 6 to 10 Cold Damage (rune)\n--------\n"))
            XCTAssertTrue(text.hasSuffix("Adds 2 to 6 Physical Damage\n"))
        }
    }

    func testRuneAndGrantedSkillHaveSeparateEE2Sections() throws {
        var item = TestData.parser.parse(TestData.lines("Victory Smasher\nShrine Sceptre", color: .rare))
        item.mods = [
            ModLine(text: "15% increased Spirit", kind: .rune),
            ModLine(text: "Grants Skill: Level 18 Purity of Fire", kind: .implicit),
            ModLine(text: "+140 to maximum Mana", kind: .explicit)
        ]
        let ee2 = ItemTextFormatter(data: TestData.gameData, style: .advanced)
        XCTAssertTrue(try XCTUnwrap(ee2.format(item)).hasSuffix("""
        15% increased Spirit (rune)
        --------
        Grants Skill: Level 18 Purity of Fire
        --------
        { Modifier }
        +140 to maximum Mana

        """))
        XCTAssertTrue(try XCTUnwrap(formatter.format(item)).contains("Purity of Fire (implicit)"))
    }

    func testCurrency() {
        let text = formatter.format(TestData.parser.parse(TestData.lines("""
        Exalted Orb
        --------
        Stack Size: 7/20
        """, color: .currency)))
        XCTAssertEqual(text, "Item Class: Stackable Currency\nRarity: Currency\nExalted Orb\n--------\nStack Size: 7/20\n")
    }

    func testUnknownGivesNil() {
        XCTAssertNil(formatter.format(ParsedItem()))
    }

    func testEE2SkillGemLevelAfterTags() throws {
        let f = ItemTextFormatter(data: TestData.gameData, style: .advanced)
        let item = TestData.parser.parse(TestData.lines("""
        Fireball
        --------
        Spell, Projectile, AoE, Fire
        Level: 11
        Requires 270 Glory to use
        """, color: .gem))
        let text = try XCTUnwrap(f.format(item))
        XCTAssertTrue(text.contains("--------\nSpell, Projectile, AoE, Fire\nLevel: 11\n"))
        XCTAssertFalse(text.contains("Glory"))
    }

    func testUnidentifiedTierPreserved() throws {
        let f = ItemTextFormatter(data: TestData.gameData, style: .advanced)
        var item = TestData.parser.parse(TestData.lines("""
        Noble Tower Shield
        --------
        UNIDENTIFIED (TIER 5)
        """, color: .magic))
        XCTAssertTrue(try XCTUnwrap(f.format(item)).hasSuffix("--------\nUnidentified (Tier 5)\n"))
        item.properties.removeValue(forKey: "Unidentified Tier")
        XCTAssertTrue(try XCTUnwrap(f.format(item)).hasSuffix("--------\nUnidentified\n"))
    }

    func testDamagedDecimalRollRangePreservesValue() {
        let item = TestData.parser.parse(TestData.lines("""
        Gale Stride
        Bound Sandals
        --------
        8.4(6.19) LIFE REGENERATION PER SECOND
        """, color: .rare))
        XCTAssertEqual(item.mods.first?.text, "8.4 LIFE REGENERATION PER SECOND")
    }

    /// A real GeForce NOW capture, end to end: OCR, parse, format.
    func testRealCaptureRareGloves() throws {
        let url = TestData.root.appendingPathComponent("Fixtures/screens/inv_rare_gloves.jpg")
        let img = try XCTUnwrap(TestData.loadImage(url))
        XCTAssertEqual(try formatter.read(image: img, cursor: CGPoint(x: 517, y: 760)), """
        Item Class: Gloves
        Rarity: Rare
        Brood Talons
        Intricate Gloves
        --------
        Quality: +20%
        Energy Shield: 68
        --------
        Requires: Level 33, 42 Int
        --------
        +18% to Lightning Resistance
        +30 to maximum Energy Shield
        Adds 11 to 15 Fire damage to Attacks
        +61 to maximum Life
        +7% to Cold Resistance
        +21% to Lightning Resistance
        Gain 9 Life per enemy killed

        """)
    }

    /// Exiled Exchange 2 only reads mods that sit under a "{ … Modifier }" line.
    func testAdvancedStyleForExiledExchange() {
        let f = ItemTextFormatter(data: TestData.gameData, style: .advanced)
        let blocking = "Double Stun Threshold while Shield is Raised"
        XCTAssertEqual(f.canonicalText(blocking), "Stun Threshold is Doubled while Blocking")
        XCTAssertEqual(formatter.canonicalText(blocking), blocking)
        var item = ParsedItem()
        item.rarity = .rare
        item.name = "Storm Loop"
        item.baseType = "Gold Ring"
        item.mods = [
            ModLine(text: "Allocates Easy Target", kind: .rune),
            ModLine(text: "+12% to Fire Resistance", kind: .rune),
            ModLine(text: "12% increased Rarity of Items found", kind: .implicit),
            ModLine(text: "+60 to maximum Life", kind: .explicit),
            ModLine(text: "+20% to Cold Resistance", kind: .fractured),
        ]
        XCTAssertEqual(f.format(item), """
        Item Class: Rings
        Rarity: Rare
        Storm Loop
        Gold Ring
        --------
        Allocates Easy Target (enchant)
        --------
        +12% to Fire Resistance (rune)
        --------
        { Implicit Modifier }
        12% increased Rarity of Items found
        --------
        { Modifier }
        +60 to maximum Life
        { Modifier }
        +20% to Cold Resistance (fractured)

        """)
        item.rarity = .unique
        item.mods = [ModLine(text: "+60 to maximum Life", kind: .explicit)]
        XCTAssertTrue(f.format(item)!.hasSuffix("--------\n{ Unique Modifier }\n+60 to maximum Life\n"))
    }

    func testAnointCopiedAsEnchant() {
        XCTAssertEqual(formatter.modText(ModLine(text: "Allocates Easy Target", kind: .rune)),
                       "Allocates Easy Target (enchant)")
        XCTAssertEqual(formatter.modText(ModLine(text: "+12% to Fire Resistance", kind: .rune)),
                       "+12% to Fire Resistance (rune)")
    }
}
