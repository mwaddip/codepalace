# Phase 2.6 furniture identity assignment.
# Maps each function (by canonical) to a tier ("small"|"big") and item_name.
# Pure functions; no Godot nodes.
extends RefCounted

const _BoxTraits = preload("res://scripts/BoxTraits.gd")

# (slot[0] * 16 + slot[1]) % 13. Spec §3.1.
static func _bucket_id(canonical: String) -> int:
    var bt := _BoxTraits.new()
    var slots: Array = bt.traits_slots(canonical)
    return (int(slots[0]) * 16 + int(slots[1])) % 13

# Splits unique_funcs into big-tier (rank >= percentile) and small-tier (rank < percentile).
# Tied bytes share the lowest rank, so equal-bytes functions classify together.
# Returns {"big": Array, "small": Array}.
static func _split_by_threshold(unique_funcs: Array, percentile: float) -> Dictionary:
    var out := {"big": [], "small": []}
    if unique_funcs.is_empty():
        return out
    var sorted = unique_funcs.duplicate()
    sorted.sort_custom(func(a, b): return a.bytes < b.bytes)
    var n: int = sorted.size()
    # Lowest rank per byte value.
    var first_idx: Dictionary = {}
    for i in range(n):
        var b: int = int(sorted[i].bytes)
        if not first_idx.has(b):
            first_idx[b] = i
    for f in sorted:
        var rank: int = int(first_idx[int(f.bytes)])
        var pct: float = (float(rank) / float(n)) * 100.0
        if pct >= percentile:
            out.big.append(f)
        else:
            out.small.append(f)
    return out

# Spec §3.4 — small-tier priority list, rank 1 = top of list.
const SMALL_TIER_PRIORITY := [
    "dining-chair",
    "plant-pot",
    "book-stack",
    "magazine-stack",
    "lamp",
    "vase",
    "picture-frame",
    "side-table",
    "coffee-table",
    "nightstand",
    "desk",
    "bookshelf",
    "floor-plant",
]

# Builds canonical → item_name map using the bucket-rank funnel (spec §3.2-§3.6).
static func _assign_small_tier(small_funcs: Array) -> Dictionary:
    var out: Dictionary = {}
    if small_funcs.is_empty():
        return out
    # Step §3.2 — compute bucket populations.
    var bucket_pop: Dictionary = {}
    for f in small_funcs:
        var b: int = _bucket_id(f.canonical)
        bucket_pop[b] = bucket_pop.get(b, 0) + 1
    # Step §3.3 — rank buckets desc by population, tiebreak by bucket_id asc.
    var ranked: Array = bucket_pop.keys()
    ranked.sort_custom(func(a, b):
        if bucket_pop[a] != bucket_pop[b]:
            return bucket_pop[a] > bucket_pop[b]
        return a < b
    )
    # Step §3.4 — map ranks to priority items.
    var bucket_to_item: Dictionary = {}
    for i in range(ranked.size()):
        if i >= SMALL_TIER_PRIORITY.size():
            break  # underflow safety; can't happen if bucket count <= priority count.
        bucket_to_item[ranked[i]] = SMALL_TIER_PRIORITY[i]
    # Step §3.6 — per-function lookup.
    for f in small_funcs:
        var b: int = _bucket_id(f.canonical)
        if bucket_to_item.has(b):
            out[f.canonical] = bucket_to_item[b]
    return out

# Spec §4.2 — big-tier showpiece pool, indexed by slot[2] % 13.
const BIG_TIER_POOL := [
    "regular-table",
    "dinner-table",
    "palace-long-table",
    "couch",
    "single-bed",
    "twin-bed",
    "dresser",
    "chest-of-drawers",
    "wardrobe",
    "armoire",
    "mannequin",
    "suit-of-armor",
    "sculpture",
]

static func _assign_big_tier(big_funcs: Array) -> Dictionary:
    var out: Dictionary = {}
    if big_funcs.is_empty():
        return out
    var bt := _BoxTraits.new()
    for f in big_funcs:
        var slots: Array = bt.traits_slots(f.canonical)
        var idx: int = int(slots[2]) % BIG_TIER_POOL.size()
        out[f.canonical] = BIG_TIER_POOL[idx]
    return out

# Public entry: assign_for_scene(unique_funcs, threshold_percentile)
# Returns Dictionary[canonical: String] → {tier: "big"|"small", item_name: String}.
# Spec §3, §4.
static func assign_for_scene(unique_funcs: Array, threshold_percentile: float) -> Dictionary:
    var out: Dictionary = {}
    if unique_funcs.is_empty():
        return out
    var split: Dictionary = _split_by_threshold(unique_funcs, threshold_percentile)
    var big_assignment: Dictionary = _assign_big_tier(split.big)
    var small_assignment: Dictionary = _assign_small_tier(split.small)
    for f in split.big:
        out[f.canonical] = {"tier": "big", "item_name": big_assignment[f.canonical]}
    for f in split.small:
        if small_assignment.has(f.canonical):
            out[f.canonical] = {"tier": "small", "item_name": small_assignment[f.canonical]}
    return out
