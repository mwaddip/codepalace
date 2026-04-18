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
