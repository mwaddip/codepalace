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
