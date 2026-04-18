extends GutTest

const FurnitureGrouping = preload("res://scripts/FurnitureGrouping.gd")
const FT = preload("res://scripts/FurnitureTraits.gd")

func _build_assignment(funcs: Array, item_overrides: Dictionary = {}) -> Dictionary:
    # Builds a synthetic assignment map: defaults to "dining-chair"/"small"
    # but specific canonicals can be overridden.
    var out: Dictionary = {}
    for f in funcs:
        var canonical: String = f.canonical
        if item_overrides.has(canonical):
            var ov = item_overrides[canonical]
            out[canonical] = {"tier": ov.get("tier", "small"), "item_name": ov.item_name}
        else:
            out[canonical] = {"tier": "small", "item_name": "dining-chair"}
    return out

func test_host_whitelist_constant_present():
    assert_true(FurnitureGrouping.HOST_WHITELIST.has("dining-chair"))
    assert_true(FurnitureGrouping.HOST_WHITELIST["dining-chair"].has("dinner-table"))
    assert_true(FurnitureGrouping.HOST_WHITELIST["plant-pot"].has("dinner-table"))
    assert_true(FurnitureGrouping.HOST_WHITELIST["plant-pot"].has("side-table"))

func test_capacity_constant_present():
    assert_true(FurnitureGrouping.CAPACITY.has("dinner-table"))
    assert_eq(FurnitureGrouping.CAPACITY["dinner-table"]["dining-chair"], 6)
    assert_eq(FurnitureGrouping.CAPACITY["palace-long-table"]["plant-pot"], 2)

func test_group_room_takes_assignment_not_bin_map():
    var funcs = [
        {"canonical": "src/x.ts::a", "bytes": 100, "called": true},
    ]
    var assignment = _build_assignment(funcs)
    var groups = FurnitureGrouping.group_room(funcs, assignment)
    assert_eq(groups.size(), 1)
    var m = groups[0].anchor
    assert_eq(m.canonical, "src/x.ts::a")
    assert_eq(m.item_name, "dining-chair")
    assert_eq(m.family, "Seating")
    assert_false(m.has("bin"), "Member should no longer have bin field")
