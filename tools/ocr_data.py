#!/usr/bin/env python3
"""Build the offline OCR dictionary from the PoE 2 item, stat and RePoE snapshots."""
import json
from pathlib import Path
import sys

ITEM_CLASSES = {
    "Body Armour": "Body Armours", "Helmet": "Helmets", "Gloves": "Gloves",
    "Boots": "Boots", "Shield": "Shields", "Buckler": "Bucklers",
    "TowerShield": "Shields", "Targe": "Shields", "CrestShield": "Shields",
    "Focus": "Foci", "Quiver": "Quivers",
    "Amulet": "Amulets", "Ring": "Rings", "Belt": "Belts",
    "One Hand Mace": "One Hand Maces", "Two Hand Mace": "Two Hand Maces",
    "Warstaff": "Quarterstaves", "Spear": "Spears", "Bow": "Bows",
    "Crossbow": "Crossbows", "Talisman": "Talismans",
    "One Hand Sword": "One Hand Swords", "Two Hand Sword": "Two Hand Swords",
    "Dagger": "Daggers", "One Hand Axe": "One Hand Axes", "Two Hand Axe": "Two Hand Axes",
    "Flail": "Flails", "Claw": "Claws", "Staff": "Staves",
    "Wand": "Wands", "Sceptre": "Sceptres",
    "Jewel": "Jewels", "LifeFlask": "Life Flasks", "ManaFlask": "Mana Flasks",
    "UtilityFlask": "Charms", "Relic": "Relics",
    "Map": "Waystones", "TowerAugmentation": "Tablet",
    "Active Skill Gem": "Skill Gems", "Support Skill Gem": "Support Gems",
    "Meta Skill Gem": "Meta Gems",
}


def vocabulary(bases, items, stats):
    uniques, names, gems, currencies = {}, set(), set(), set()
    for group in items["result"]:
        for entry in group["entries"]:
            base = entry["type"]
            if entry.get("name") and (entry.get("flags") or {}).get("unique"):
                uniques.setdefault(entry["name"], []).append(base)
            if not entry.get("name"):
                names.add(base)
            if group["id"] == "gem":
                gems.add(base)
            if group["id"] == "currency":
                currencies.add(base)

    # Keep one spelling per template. The same stat can appear under many trade IDs.
    templates, enchants, runes = {}, set(), set()
    for group in stats["result"]:
        if group["id"] == "pseudo":
            continue
        for entry in group["entries"]:
            text = entry["text"].replace(" (Local)", "").replace("(Local)", "")
            templates[text] = None
            if group["id"] == "enchant":
                enchants.add(text)
            if group["id"] == "rune":
                runes.add(text)

    return dict(bases=bases, uniques=uniques, gems=sorted(gems), currencies=sorted(currencies),
                other=sorted(names - bases.keys() - gems - currencies),
                templates=list(templates), enchants=sorted(enchants - runes))


if __name__ == "__main__":
    items, stats, repoe = (json.loads(Path(p).read_text()) for p in sys.argv[1:])
    names = {e["type"] for group in items["result"] for e in group["entries"]}
    bases = {}
    for item in repoe.values():
        item_class = ITEM_CLASSES.get(item.get("item_class"))
        name = item.get("name")
        if item_class and name in names and item.get("release_state") != "unreleased":
            bases.setdefault(name, item_class)
    print(json.dumps(vocabulary(bases, items, stats), indent=1, ensure_ascii=False, sort_keys=True))
