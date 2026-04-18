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

func test_chair_plus_dinner_table_in_same_file_composes():
    var funcs = [
        {"canonical": "src/x.ts::tbl", "bytes": 5000, "called": true},
        {"canonical": "src/x.ts::ch1", "bytes": 100, "called": true},
        {"canonical": "src/x.ts::ch2", "bytes": 100, "called": true},
    ]
    var assignment = _build_assignment(funcs, {
        "src/x.ts::tbl": {"tier": "big", "item_name": "dinner-table"},
        "src/x.ts::ch1": {"tier": "small", "item_name": "dining-chair"},
        "src/x.ts::ch2": {"tier": "small", "item_name": "dining-chair"},
    })
    var groups = FurnitureGrouping.group_room(funcs, assignment)
    assert_eq(groups.size(), 1)
    assert_eq(groups[0].tier, "composite")
    assert_eq(groups[0].anchor.item_name, "dinner-table")
    assert_eq(groups[0].satellites.size(), 2)

func test_satellite_without_compatible_anchor_clusters():
    # File has 2 chairs but no chair-host (no Surface anchor in whitelist).
    var funcs = [
        {"canonical": "src/y.ts::ch1", "bytes": 100, "called": true},
        {"canonical": "src/y.ts::ch2", "bytes": 100, "called": true},
    ]
    var assignment = _build_assignment(funcs)  # both default to dining-chair
    var groups = FurnitureGrouping.group_room(funcs, assignment)
    assert_eq(groups.size(), 1)
    assert_eq(groups[0].tier, "cluster")

func test_host_whitelist_enforced_lamp_not_on_dinner_table():
    # File has lamp + dinner-table. Lamp's host whitelist excludes dinner-table
    # (it lives on side surfaces only). So no composite forms.
    var funcs = [
        {"canonical": "src/z.ts::lamp", "bytes": 100, "called": true},
        {"canonical": "src/z.ts::tbl", "bytes": 5000, "called": true},
    ]
    var assignment = _build_assignment(funcs, {
        "src/z.ts::lamp": {"tier": "small", "item_name": "lamp"},
        "src/z.ts::tbl": {"tier": "big", "item_name": "dinner-table"},
    })
    var groups = FurnitureGrouping.group_room(funcs, assignment)
    # No composite: dinner-table can't host lamp; lamp can't be hosted by anything else here.
    # Falls back to cluster.
    assert_eq(groups.size(), 1)
    assert_eq(groups[0].tier, "cluster")

func test_couch_plus_side_table_plus_magazine_composites():
    # Couch hosts both side-table and magazine-stack as satellites (2 different types).
    var funcs = [
        {"canonical": "src/lr.ts::couch", "bytes": 5000, "called": true},
        {"canonical": "src/lr.ts::st", "bytes": 100, "called": true},
        {"canonical": "src/lr.ts::ms", "bytes": 100, "called": true},
    ]
    var assignment = _build_assignment(funcs, {
        "src/lr.ts::couch": {"tier": "big", "item_name": "couch"},
        "src/lr.ts::st": {"tier": "small", "item_name": "side-table"},
        "src/lr.ts::ms": {"tier": "small", "item_name": "magazine-stack"},
    })
    var groups = FurnitureGrouping.group_room(funcs, assignment)
    assert_eq(groups.size(), 1)
    assert_eq(groups[0].tier, "composite")
    assert_eq(groups[0].anchor.item_name, "couch")
    assert_eq(groups[0].satellites.size(), 2)

func test_overflow_chairs_scatter():
    # palace-long-table capacity = 10. Feed 12 chairs.
    var funcs = [{"canonical": "src/o.ts::tbl", "bytes": 5000, "called": true}]
    var overrides = {"src/o.ts::tbl": {"tier": "big", "item_name": "palace-long-table"}}
    for i in range(12):
        var c = "src/o.ts::ch_%d" % i
        funcs.append({"canonical": c, "bytes": 100, "called": true})
        overrides[c] = {"tier": "small", "item_name": "dining-chair"}
    var assignment = _build_assignment(funcs, overrides)
    var groups = FurnitureGrouping.group_room(funcs, assignment)
    var composite_count = 0
    var scatter_count = 0
    for g in groups:
        if g.tier == "composite":
            composite_count += 1
            assert_eq(g.satellites.size(), 10)
        elif g.tier == "scatter":
            scatter_count += 1
    assert_eq(composite_count, 1)
    assert_eq(scatter_count, 2)

func test_dual_role_side_table_picks_couch_over_own_satellites():
    # File has couch + side-table + vase.
    # side-table is dual-role (anchor for vase, satellite for couch).
    # Spec: bigger anchor wins, so couch wins, side-table becomes its satellite,
    # vase becomes scatter (couch doesn't host vase per CAPACITY table).
    var funcs = [
        {"canonical": "src/dr.ts::cch", "bytes": 5000, "called": true},
        {"canonical": "src/dr.ts::st", "bytes": 200, "called": true},
        {"canonical": "src/dr.ts::vs", "bytes": 50, "called": true},
    ]
    var assignment = _build_assignment(funcs, {
        "src/dr.ts::cch": {"tier": "big", "item_name": "couch"},
        "src/dr.ts::st":  {"tier": "small", "item_name": "side-table"},
        "src/dr.ts::vs":  {"tier": "small", "item_name": "vase"},
    })
    var groups = FurnitureGrouping.group_room(funcs, assignment)
    var composite_count = 0
    var scatter_count = 0
    for g in groups:
        if g.tier == "composite":
            composite_count += 1
            assert_eq(g.anchor.item_name, "couch")
            # side-table is satellite of couch.
            var has_st = false
            for s in g.satellites:
                if s.item_name == "side-table":
                    has_st = true
            assert_true(has_st)
        elif g.tier == "scatter":
            scatter_count += 1
            assert_eq(g.anchor.item_name, "vase")
    assert_eq(composite_count, 1)
    assert_eq(scatter_count, 1)

func test_lossless_roundtrip_after_composite():
    var funcs = []
    var overrides = {}
    for i in range(20):
        var c = "src/mix.ts::f_%d" % i
        funcs.append({"canonical": c, "bytes": 100 + i, "called": i % 2 == 0})
        # Distribute among items to vary composability.
        var items = ["dining-chair", "vase", "side-table", "lamp", "magazine-stack",
                     "dinner-table", "couch", "single-bed", "nightstand"]
        overrides[c] = {"tier": "small", "item_name": items[i % items.size()]}
    var assignment = _build_assignment(funcs, overrides)
    var groups = FurnitureGrouping.group_room(funcs, assignment)
    var seen: Dictionary = {}
    var total = 0
    for g in groups:
        total += 1 + g.satellites.size()
        seen[g.anchor.canonical] = true
        for s in g.satellites:
            assert_false(seen.has(s.canonical), "satellite %s duplicated" % s.canonical)
            seen[s.canonical] = true
    assert_eq(total, funcs.size(), "lossless: total members == input")
