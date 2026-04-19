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

func test_overflow_chairs_kin_cluster():
    # palace-long-table capacity = 10. Feed 12 same-file chairs.
    # Post-redistribution: 10 at palace, 2 overflow stay in a same-file
    # kin-cluster (improvement — file-mates highlight together later).
    var funcs = [{"canonical": "src/o.ts::tbl", "bytes": 5000, "called": true}]
    var overrides = {"src/o.ts::tbl": {"tier": "big", "item_name": "palace-long-table"}}
    for i in range(12):
        var c = "src/o.ts::ch_%d" % i
        funcs.append({"canonical": c, "bytes": 100, "called": true})
        overrides[c] = {"tier": "small", "item_name": "dining-chair"}
    var assignment = _build_assignment(funcs, overrides)
    var groups = FurnitureGrouping.group_room(funcs, assignment)
    var composite_chairs = 0
    var leftover_chairs = 0
    for g in groups:
        if g.tier == "composite" and g.anchor.item_name == "palace-long-table":
            assert_eq(g.satellites.size(), 10)
            for s in g.satellites:
                if s.item_name == "dining-chair":
                    composite_chairs += 1
        elif g.anchor.item_name == "dining-chair":
            leftover_chairs += 1  # anchor
            for s in g.satellites:
                if s.item_name == "dining-chair":
                    leftover_chairs += 1
    assert_eq(composite_chairs, 10)
    assert_eq(leftover_chairs, 2, "2 overflow chairs in a leftover kin-group")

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

func test_kin_key_set_in_enrich():
    var funcs = [{"canonical": "src/foo/bar.ts::baz", "bytes": 100, "called": true}]
    var assignment = _build_assignment(funcs)
    var groups = FurnitureGrouping.group_room(funcs, assignment)
    assert_eq(groups.size(), 1)
    assert_eq(groups[0].anchor.kin_key, "src/foo/bar.ts")

func test_cross_kin_chair_joins_dinner_table():
    # File A: dinner-table alone. File B: 3 chairs. Expect composite(table, 3 chairs).
    var funcs = [
        {"canonical": "src/a.ts::tbl", "bytes": 5000, "called": true},
        {"canonical": "src/b.ts::ch1", "bytes": 100, "called": true},
        {"canonical": "src/b.ts::ch2", "bytes": 100, "called": true},
        {"canonical": "src/b.ts::ch3", "bytes": 100, "called": true},
    ]
    var assignment = _build_assignment(funcs, {
        "src/a.ts::tbl": {"tier": "big", "item_name": "dinner-table"},
        "src/b.ts::ch1": {"tier": "small", "item_name": "dining-chair"},
        "src/b.ts::ch2": {"tier": "small", "item_name": "dining-chair"},
        "src/b.ts::ch3": {"tier": "small", "item_name": "dining-chair"},
    })
    var groups = FurnitureGrouping.group_room(funcs, assignment)
    var composite_count = 0
    var total_chair_sats = 0
    for g in groups:
        if g.tier == "composite" and g.anchor.item_name == "dinner-table":
            composite_count += 1
            for s in g.satellites:
                if s.item_name == "dining-chair":
                    total_chair_sats += 1
    assert_eq(composite_count, 1)
    assert_eq(total_chair_sats, 3)

func test_cross_kin_chair_prefers_palace_over_desk():
    # Palace (priority 6, cap 10) + desk (priority 1, cap 1) + 5 chairs elsewhere.
    # All 5 chairs should go to palace; desk stays scatter.
    var funcs = [
        {"canonical": "src/p.ts::pt", "bytes": 8000, "called": true},
        {"canonical": "src/d.ts::dk", "bytes": 600, "called": true},
    ]
    var overrides = {
        "src/p.ts::pt": {"tier": "big", "item_name": "palace-long-table"},
        "src/d.ts::dk": {"tier": "small", "item_name": "desk"},
    }
    for i in range(5):
        var c = "src/c.ts::ch_%d" % i
        funcs.append({"canonical": c, "bytes": 100, "called": true})
        overrides[c] = {"tier": "small", "item_name": "dining-chair"}
    var assignment = _build_assignment(funcs, overrides)
    var groups = FurnitureGrouping.group_room(funcs, assignment)
    var palace_sats = 0
    var desk_is_scatter = false
    for g in groups:
        if g.anchor.item_name == "palace-long-table":
            palace_sats = g.satellites.size()
        if g.anchor.item_name == "desk":
            desk_is_scatter = g.tier == "scatter"
    assert_eq(palace_sats, 5, "all 5 chairs should land at palace")
    assert_true(desk_is_scatter, "desk unused, stays scatter")

func test_cross_kin_chair_overflow_leftover_kin_groups():
    # Dinner-table (cap 6) + 10 chairs from file B. 6 seated, 4 leftover
    # cluster together (file-kin).
    var funcs = [{"canonical": "src/a.ts::tbl", "bytes": 5000, "called": true}]
    var overrides = {"src/a.ts::tbl": {"tier": "big", "item_name": "dinner-table"}}
    for i in range(10):
        var c = "src/b.ts::ch_%d" % i
        funcs.append({"canonical": c, "bytes": 100, "called": true})
        overrides[c] = {"tier": "small", "item_name": "dining-chair"}
    var assignment = _build_assignment(funcs, overrides)
    var groups = FurnitureGrouping.group_room(funcs, assignment)
    var composite_chairs = 0
    var leftover_chairs = 0
    for g in groups:
        if g.tier == "composite" and g.anchor.item_name == "dinner-table":
            for s in g.satellites:
                if s.item_name == "dining-chair":
                    composite_chairs += 1
        elif g.anchor.item_name == "dining-chair":
            leftover_chairs += 1  # anchor
            for s in g.satellites:
                if s.item_name == "dining-chair":
                    leftover_chairs += 1
    assert_eq(composite_chairs, 6)
    assert_eq(leftover_chairs, 4)

func test_cross_kin_preserves_chair_kin_key():
    # Chair migrated to cross-file table retains its original kin_key.
    var funcs = [
        {"canonical": "src/a.ts::tbl", "bytes": 5000, "called": true},
        {"canonical": "src/b.ts::ch1", "bytes": 100, "called": true},
    ]
    var assignment = _build_assignment(funcs, {
        "src/a.ts::tbl": {"tier": "big", "item_name": "dinner-table"},
        "src/b.ts::ch1": {"tier": "small", "item_name": "dining-chair"},
    })
    var groups = FurnitureGrouping.group_room(funcs, assignment)
    for g in groups:
        if g.tier == "composite":
            assert_eq(g.anchor.kin_key, "src/a.ts")
            for s in g.satellites:
                if s.canonical == "src/b.ts::ch1":
                    assert_eq(s.kin_key, "src/b.ts",
                        "migrated chair keeps its file-B kin_key")

func test_cross_kin_augments_existing_same_file_composite():
    # File A already has dinner-table + 2 same-file chairs (in-kin composite).
    # File B has 3 more chairs. Expect augmented composite with all 5 chairs.
    var funcs = [
        {"canonical": "src/a.ts::tbl", "bytes": 5000, "called": true},
        {"canonical": "src/a.ts::aa", "bytes": 100, "called": true},
        {"canonical": "src/a.ts::ab", "bytes": 100, "called": true},
        {"canonical": "src/b.ts::bc1", "bytes": 100, "called": true},
        {"canonical": "src/b.ts::bc2", "bytes": 100, "called": true},
        {"canonical": "src/b.ts::bc3", "bytes": 100, "called": true},
    ]
    var overrides = {
        "src/a.ts::tbl": {"tier": "big", "item_name": "dinner-table"},
    }
    for c in ["src/a.ts::aa", "src/a.ts::ab", "src/b.ts::bc1", "src/b.ts::bc2", "src/b.ts::bc3"]:
        overrides[c] = {"tier": "small", "item_name": "dining-chair"}
    var assignment = _build_assignment(funcs, overrides)
    var groups = FurnitureGrouping.group_room(funcs, assignment)
    var chair_sats = 0
    for g in groups:
        if g.tier == "composite" and g.anchor.item_name == "dinner-table":
            for s in g.satellites:
                if s.item_name == "dining-chair":
                    chair_sats += 1
    assert_eq(chair_sats, 5, "all 5 chairs seated")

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

func test_lamp_no_longer_satellite_of_any_host():
    # Lamp is now a floor-standalone item. It should not appear in HOST_WHITELIST.
    assert_false(FurnitureGrouping.HOST_WHITELIST.has("lamp"),
        "lamp should not be a satellite type any more")
    # No anchor's CAPACITY should include lamp.
    for anchor_name in FurnitureGrouping.CAPACITY:
        var caps: Dictionary = FurnitureGrouping.CAPACITY[anchor_name]
        assert_false(caps.has("lamp"),
            "CAPACITY[%s] should not list lamp" % anchor_name)

func test_armchair_is_satellite_of_couch():
    assert_true(FurnitureGrouping.HOST_WHITELIST.has("armchair"))
    assert_true(FurnitureGrouping.HOST_WHITELIST["armchair"].has("couch"))
    assert_eq(FurnitureGrouping.CAPACITY["couch"]["armchair"], 2)

func test_coffee_table_is_satellite_of_couch():
    assert_true(FurnitureGrouping.HOST_WHITELIST.has("coffee-table"))
    assert_true(FurnitureGrouping.HOST_WHITELIST["coffee-table"].has("couch"))
    assert_eq(FurnitureGrouping.CAPACITY["couch"]["coffee-table"], 1)

func test_cross_kin_plant_pulled_into_empty_tabletop_slot():
    # File A has a dining-table (chairs kin-composites into place).
    # File B has a plant-pot (no surface kin, scatters by default).
    # Cross-kin redistribution pulls the plant into the table's tabletop.
    var funcs = [
        {"canonical": "A.ts::tbl", "bytes": 5000, "called": true},
        {"canonical": "A.ts::ch1", "bytes": 100, "called": true},
        {"canonical": "A.ts::ch2", "bytes": 100, "called": true},
        {"canonical": "B.ts::plant", "bytes": 150, "called": true},
    ]
    var assignment = _build_assignment(funcs, {
        "A.ts::tbl":   {"tier": "big",   "item_name": "dinner-table"},
        "A.ts::ch1":   {"tier": "small", "item_name": "dining-chair"},
        "A.ts::ch2":   {"tier": "small", "item_name": "dining-chair"},
        "B.ts::plant": {"tier": "small", "item_name": "plant-pot"},
    })
    var groups = FurnitureGrouping.group_room(funcs, assignment)
    # Expect 1 composite (table + chairs + plant). Plant pulled across kin.
    var composites := []
    for g in groups:
        if g.tier == "composite": composites.append(g)
    assert_eq(composites.size(), 1)
    var composite = composites[0]
    var plant_found := false
    for s in composite.satellites:
        if s.item_name == "plant-pot":
            plant_found = true
            assert_eq(s.kin_key, "B.ts", "cross-kin plant retains original kin_key")
    assert_true(plant_found)

func test_cross_kin_armchair_pulled_into_couch_front_u():
    var funcs = [
        {"canonical": "A.ts::sofa", "bytes": 5000, "called": true},
        {"canonical": "B.ts::a1",   "bytes": 400, "called": true},
        {"canonical": "C.ts::a2",   "bytes": 400, "called": true},
    ]
    var assignment = _build_assignment(funcs, {
        "A.ts::sofa": {"tier": "big",   "item_name": "couch"},
        "B.ts::a1":   {"tier": "small", "item_name": "armchair"},
        "C.ts::a2":   {"tier": "small", "item_name": "armchair"},
    })
    var groups = FurnitureGrouping.group_room(funcs, assignment)
    var composites := []
    for g in groups:
        if g.tier == "composite": composites.append(g)
    # Couch alone has no file-kin satellites → it starts as scatter, then the
    # cross-kin pass pulls both armchairs in.
    assert_eq(composites.size(), 1)
    assert_eq(composites[0].anchor.item_name, "couch")
    var n_armchairs := 0
    for s in composites[0].satellites:
        if s.item_name == "armchair": n_armchairs += 1
    assert_eq(n_armchairs, 2, "both armchairs cross-kin pulled into couch")

func test_lone_coffee_table_pulled_into_couch_center_u():
    var funcs = [
        {"canonical": "A.ts::sofa", "bytes": 5000, "called": true},
        {"canonical": "B.ts::ct",   "bytes": 1500, "called": true},
    ]
    var assignment = _build_assignment(funcs, {
        "A.ts::sofa": {"tier": "big", "item_name": "couch"},
        "B.ts::ct":   {"tier": "big", "item_name": "coffee-table"},
    })
    var groups = FurnitureGrouping.group_room(funcs, assignment)
    var composites := []
    for g in groups:
        if g.tier == "composite": composites.append(g)
    # Couch + coffee-table → composite with coffee-table as center_u satellite.
    assert_eq(composites.size(), 1)
    var couch_c = composites[0]
    var ct_found := false
    for s in couch_c.satellites:
        if s.item_name == "coffee-table": ct_found = true
    assert_true(ct_found, "lone coffee-table pulled into couch's composite")

func test_coffee_table_with_own_composite_not_pulled():
    # Coffee-table with its own file-kin plant forms its own composite.
    # Cross-kin pass should NOT steal it for the couch.
    # (The couch is a singleton — stays scatter naturally; the point is the
    # coffee-table composite survives intact.)
    var funcs = [
        {"canonical": "A.ts::sofa", "bytes": 5000, "called": true},
        {"canonical": "B.ts::ct",   "bytes": 1500, "called": true},
        {"canonical": "B.ts::plant","bytes": 100,  "called": true},
    ]
    var assignment = _build_assignment(funcs, {
        "A.ts::sofa":  {"tier": "big",   "item_name": "couch"},
        "B.ts::ct":    {"tier": "big",   "item_name": "coffee-table"},
        "B.ts::plant": {"tier": "small", "item_name": "plant-pot"},
    })
    var groups = FurnitureGrouping.group_room(funcs, assignment)
    # Find the couch group (any tier) and the coffee-table composite.
    var couch_group: Dictionary = {}
    var ct_composite: Dictionary = {}
    for g in groups:
        if g.anchor.item_name == "couch": couch_group = g
        if g.anchor.item_name == "coffee-table" and g.tier == "composite":
            ct_composite = g
    assert_false(couch_group.is_empty(), "couch group present")
    assert_false(ct_composite.is_empty(),
        "coffee-table remains composite (not stolen)")
    # Couch does NOT have a coffee-table satellite (ct-composite preserved).
    for s in couch_group.satellites:
        assert_ne(s.item_name, "coffee-table",
            "lone couch did not steal coffee-table away from its own composite")
    # Coffee-table composite keeps the plant.
    var plant_present := false
    for s in ct_composite.satellites:
        if s.item_name == "plant-pot": plant_present = true
    assert_true(plant_present, "coffee-table composite keeps its plant satellite")

func test_cross_kin_book_stack_pulled_into_bookshelf_tabletop():
    var funcs = [
        {"canonical": "A.ts::shelf", "bytes": 5000, "called": true},
        {"canonical": "B.ts::bs",    "bytes": 200, "called": true},
    ]
    var assignment = _build_assignment(funcs, {
        "A.ts::shelf": {"tier": "big",   "item_name": "bookshelf"},
        "B.ts::bs":    {"tier": "small", "item_name": "book-stack"},
    })
    var groups = FurnitureGrouping.group_room(funcs, assignment)
    # Shelf alone can't composite (needs ≥ 2 file-kin); becomes scatter or
    # cluster. But cross-kin pulls book-stack into its tabletop_slots,
    # upgrading it to composite.
    var composites := []
    for g in groups:
        if g.tier == "composite": composites.append(g)
    assert_eq(composites.size(), 1)
    var found_bs := false
    for s in composites[0].satellites:
        if s.item_name == "book-stack": found_bs = true
    assert_true(found_bs, "book-stack cross-kin pulled to bookshelf")
