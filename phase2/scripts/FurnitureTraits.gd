# Phase 2.6 furniture trait derivation. Item-name-driven (was bin-driven).
# Family is implicit per item via ITEM_TO_FAMILY lookup. Color/material/wear
# remain hash-driven via BoxTraits slot lookup.
extends RefCounted

const _BoxTraits = preload("res://scripts/BoxTraits.gd")

const FAMILIES := ["Seating", "Surface", "Storage", "Accent"]

# Spec §4.3 — item_name → family lookup. 26 items (13 small + 13 big tier).
const ITEM_TO_FAMILY := {
    # Seating
    "dining-chair": "Seating",
    "couch": "Seating",
    "single-bed": "Seating",
    "twin-bed": "Seating",
    # Surface
    "side-table": "Surface",
    "coffee-table": "Surface",
    "desk": "Surface",
    "regular-table": "Surface",
    "dinner-table": "Surface",
    "palace-long-table": "Surface",
    # Storage
    "book-stack": "Storage",
    "magazine-stack": "Storage",
    "nightstand": "Storage",
    "bookshelf": "Storage",
    "dresser": "Storage",
    "chest-of-drawers": "Storage",
    "wardrobe": "Storage",
    "armoire": "Storage",
    # Accent
    "plant-pot": "Accent",
    "vase": "Accent",
    "lamp": "Accent",
    "picture-frame": "Accent",
    "floor-plant": "Accent",
    "mannequin": "Accent",
    "suit-of-armor": "Accent",
    "sculpture": "Accent",
}

# 16-entry palettes (slot-indexed).
const PALETTE_PRIMARY_COLOR := [
    "#c49a6c", "#a0734a", "#8b5a2b", "#6b3f1d",
    "#d9b48a", "#b08968", "#8c6a4b", "#5c3a21",
    "#e4c79a", "#c0a27a", "#99815f", "#705539",
    "#eed5b5", "#cfb391", "#a88d6b", "#7d5d3c",
]
const PALETTE_MATERIAL := [
    "oak-light", "oak-dark", "walnut", "mahogany",
    "pine", "beech", "painted-cream", "painted-white",
    "painted-black", "lacquer-red", "wicker", "leather-brown",
    "leather-black", "steel", "brass", "marble",
]
const PALETTE_ACCENT_COLOR := [
    "#5c3a21", "#8b5a2b", "#c49a6c", "#e4c79a",
    "#2d4a2d", "#4d6a4d", "#7a5858", "#9c7a7a",
    "#1f2e4a", "#3d5070", "#c79a6b", "#f3d9a8",
    "#3a1f1f", "#5c3535", "#2a4040", "#4d6660",
]
const PALETTE_WEAR := [
    "pristine", "pristine-shiny", "lightly-scuffed", "lightly-scuffed-pale",
    "lived-in", "lived-in-faded", "worn-edges", "worn-corners",
    "patina", "patina-dark", "faded-uniform", "faded-mottled",
    "water-stained", "ring-stained", "scratched", "polished-worn",
]
const FAMILY_BASE_COLOR := {
    "Seating": "#c49a6c",
    "Surface": "#8b5a2b",
    "Storage": "#5c3a21",
    "Accent":  "#7a8866",
}

# Given canonical + item_name + called, return resolved trait dict.
# Family derives from item; color/material/wear derive from canonical hash.
static func traits_for(canonical: String, item_name: String, called: bool) -> Dictionary:
    var bt := _BoxTraits.new()
    var slots: Array = bt.traits_slots(canonical)
    var family: String = ITEM_TO_FAMILY.get(item_name, "Seating")
    var primary_color: String = PALETTE_PRIMARY_COLOR[int(slots[1])]
    var material: String = PALETTE_MATERIAL[int(slots[2])]
    var accent_color: String = PALETTE_ACCENT_COLOR[int(slots[3])]
    var subtype_index: int = int(slots[4])
    var size_modulation: float = 0.9 + 0.2 * (float(slots[5]) / 15.0)
    var wear: String = "abandoned" if not called else PALETTE_WEAR[int(slots[6])]
    return {
        "family": family,
        "item_name": item_name,
        "primary_color": primary_color,
        "material": material,
        "accent_color": accent_color,
        "subtype_index": subtype_index,
        "size_modulation": size_modulation,
        "wear": wear,
    }
