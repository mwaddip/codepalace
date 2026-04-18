# Phase 2.5 furniture trait derivation. Mirrors BoxTraits structure.
# Given a function's canonical identity, size bin, and called status,
# returns a resolved trait dictionary used by FurnitureMesh.
extends RefCounted

const _BoxTraits = preload("res://scripts/BoxTraits.gd")

const FAMILIES := ["Seating", "Surface", "Storage", "Accent"]

# 4 families × 6 size bins = 24 items (spec §4.1).
const ITEMS := {
    "Seating":  ["folding-chair", "dining-chair", "armchair",
                 "couch", "single-bed", "twin-bed"],
    "Surface":  ["small-round-table", "side-table", "regular-table",
                 "desk", "dinner-table", "palace-long-table"],
    "Storage":  ["magazine-rack", "nightstand", "chest-of-drawers",
                 "dresser", "armoire", "wardrobe"],
    "Accent":   ["plant-pot", "potted-plant", "floor-plant",
                 "mannequin", "suit-of-armor", "sculpture"],
}

# 16-entry palettes (slot-indexed). Colors as hex strings; renderer
# converts to Color at mesh-build time.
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

# Family base color for placeholder meshes (§4.6).
const FAMILY_BASE_COLOR := {
    "Seating": "#c49a6c",  # warm tan
    "Surface": "#8b5a2b",  # cool wood brown
    "Storage": "#5c3a21",  # dark oak
    "Accent":  "#7a8866",  # olive/sage green
}

# Given canonical + bin + called, return a resolved trait dict (§9).
# Creates a transient BoxTraits instance to reuse the SHA-256 slot hash
# without duplicating the logic; fast enough for per-function calls.
static func traits_for(canonical: String, bin: int, called: bool) -> Dictionary:
    assert(bin >= 0 and bin <= 5, "bin must be in [0, 5]")
    var bt := _BoxTraits.new()
    var slots: Array = bt.traits_slots(canonical)
    var family_idx: int = slots[0] % FAMILIES.size()
    var family: String = FAMILIES[family_idx]
    var item_name: String = ITEMS[family][bin]
    var primary_color: String = PALETTE_PRIMARY_COLOR[slots[1]]
    var material: String = PALETTE_MATERIAL[slots[2]]
    var accent_color: String = PALETTE_ACCENT_COLOR[slots[3]]
    var subtype_index: int = slots[4]
    var size_modulation: float = 0.9 + 0.2 * (float(slots[5]) / 15.0)
    var wear: String = "abandoned" if not called else PALETTE_WEAR[slots[6]]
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
