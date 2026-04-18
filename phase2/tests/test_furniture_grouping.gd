extends GutTest

const FurnitureGrouping = preload("res://scripts/FurnitureGrouping.gd")
const FT = preload("res://scripts/FurnitureTraits.gd")

func test_enrich_populates_family_bin_itemname():
	# FurnitureTraits.traits_for is deterministic per canonical; probe for a seed
	# that resolves to a Surface item at bin 4.
	var surface_canon := ""
	for i in range(400):
		var c = "probe_surface_%d" % i
		var t = FT.traits_for(c, 4, true)
		if t.family == "Surface":
			surface_canon = c
			break
	assert_ne(surface_canon, "", "need a canonical that resolves to Surface family")

	var functions = [{"canonical": surface_canon, "bytes": 100, "called": true}]
	var bin_map = {surface_canon: 4}
	var members = FurnitureGrouping._enrich(functions, bin_map)
	assert_eq(members.size(), 1)
	var m = members[0]
	assert_eq(m.canonical, surface_canon)
	assert_eq(m.bytes, 100)
	assert_eq(m.called, true)
	assert_eq(m.family, "Surface")
	assert_eq(m.bin, 4)
	assert_eq(m.item_name, "dinner-table")
	assert_true(m.has("size_modulation"))

func test_file_key_splits_on_double_colon():
	assert_eq(FurnitureGrouping._file_key("a/b/c.ts::foo"), "a/b/c.ts")
	assert_eq(FurnitureGrouping._file_key("single"), "single")

func test_dir_key_parent_of_file():
	assert_eq(FurnitureGrouping._dir_key("a/b/c.ts::foo"), "a/b")
	assert_eq(FurnitureGrouping._dir_key("root.ts::foo"), "")

func test_file_kin_groups_same_file():
	var functions = [
		{"canonical": "src/x.ts::a", "bytes": 100, "called": true},
		{"canonical": "src/x.ts::b", "bytes": 100, "called": true},
	]
	var bin_map = {"src/x.ts::a": 0, "src/x.ts::b": 0}
	var groups = FurnitureGrouping.group_room(functions, bin_map)
	assert_eq(groups.size(), 1)
	assert_eq(groups[0].kinship, "file")

func test_dir_kin_promotes_file_singletons():
	var functions = [
		{"canonical": "src/util/a.ts::foo", "bytes": 100, "called": true},
		{"canonical": "src/util/b.ts::bar", "bytes": 100, "called": true},
	]
	var bin_map = {"src/util/a.ts::foo": 0, "src/util/b.ts::bar": 0}
	var groups = FurnitureGrouping.group_room(functions, bin_map)
	assert_eq(groups.size(), 1)
	assert_eq(groups[0].kinship, "dir")

func test_solo_function_is_scatter_none():
	var functions = [{"canonical": "lonely/x.ts::only", "bytes": 50, "called": true}]
	var bin_map = {"lonely/x.ts::only": 0}
	var groups = FurnitureGrouping.group_room(functions, bin_map)
	assert_eq(groups.size(), 1)
	assert_eq(groups[0].tier, "scatter")
	assert_eq(groups[0].kinship, "none")
	assert_eq(groups[0].satellites.size(), 0)

func test_empty_input_yields_empty_output():
	assert_eq(FurnitureGrouping.group_room([], {}), [])

# -----------------------------------------------------------------------------
# Tier-assignment tests (Task 2)
# -----------------------------------------------------------------------------

func _find_canon_starting_with(prefix: String, family: String, bin: int, item: String, skip: int = 0) -> String:
	var found = 0
	for i in range(5000):
		var c = prefix + ("s_%d" % i)
		var t = FT.traits_for(c, bin, true)
		if t.family == family and t.item_name == item:
			if found == skip:
				return c
			found += 1
	return ""

func test_composite_requires_bin4_plus_2_chairs():
	var dt = _find_canon_starting_with("src/f.ts::", "Surface", 4, "dinner-table")
	var ch1 = _find_canon_starting_with("src/f.ts::", "Seating", 1, "dining-chair", 0)
	var ch2 = _find_canon_starting_with("src/f.ts::", "Seating", 1, "dining-chair", 1)
	assert_ne(dt, "")
	assert_ne(ch1, "")
	assert_ne(ch2, "")
	assert_ne(ch1, ch2)

	var functions = [
		{"canonical": dt, "bytes": 1000, "called": true},
		{"canonical": ch1, "bytes": 500, "called": true},
		{"canonical": ch2, "bytes": 500, "called": true},
	]
	var bin_map = {dt: 4, ch1: 1, ch2: 1}
	var groups = FurnitureGrouping.group_room(functions, bin_map)
	assert_eq(groups.size(), 1)
	assert_eq(groups[0].tier, "composite")
	assert_eq(groups[0].kinship, "file")
	assert_eq(groups[0].anchor.canonical, dt)
	assert_eq(groups[0].satellites.size(), 2)

func test_one_chair_plus_table_is_composite_with_min1():
	# After lowering COMPOSITE_SATELLITE_MIN to 1, even a single chair pairs.
	var dt = _find_canon_starting_with("src/g.ts::", "Surface", 4, "dinner-table")
	var ch1 = _find_canon_starting_with("src/g.ts::", "Seating", 1, "dining-chair")
	assert_ne(dt, "")
	assert_ne(ch1, "")

	var functions = [
		{"canonical": dt, "bytes": 1000, "called": true},
		{"canonical": ch1, "bytes": 500, "called": true},
	]
	var bin_map = {dt: 4, ch1: 1}
	var groups = FurnitureGrouping.group_room(functions, bin_map)
	assert_eq(groups.size(), 1)
	assert_eq(groups[0].tier, "composite")
	assert_eq(groups[0].satellites.size(), 1)

func test_desk_plus_one_chair_is_composite():
	# Desk is bin 3 — newly eligible after threshold drop.
	var desk = _find_canon_starting_with("src/dk.ts::", "Surface", 3, "desk")
	var ch = _find_canon_starting_with("src/dk.ts::", "Seating", 1, "dining-chair")
	assert_ne(desk, "")
	assert_ne(ch, "")

	var functions = [
		{"canonical": desk, "bytes": 800, "called": true},
		{"canonical": ch, "bytes": 200, "called": true},
	]
	var bin_map = {desk: 3, ch: 1}
	var groups = FurnitureGrouping.group_room(functions, bin_map)
	assert_eq(groups.size(), 1)
	assert_eq(groups[0].tier, "composite")
	assert_eq(groups[0].anchor.item_name, "desk")
	assert_eq(groups[0].satellites.size(), 1)

func test_largest_surface_chosen_when_storage_is_overall_top():
	# File: dresser (Storage, bin 5, biggest) + desk (Surface, bin 3) + chair (Seating, bin 1).
	# Old algorithm picked dresser as anchor → cluster, no composite.
	# New algorithm: scans for eligible Surface anchor (desk) → composite(desk, chair) + scatter(dresser).
	var dr = _find_canon_starting_with("src/lp.ts::", "Storage", 5, "wardrobe")
	var desk = _find_canon_starting_with("src/lp.ts::", "Surface", 3, "desk")
	var ch = _find_canon_starting_with("src/lp.ts::", "Seating", 1, "dining-chair")
	assert_ne(dr, "")
	assert_ne(desk, "")
	assert_ne(ch, "")

	var functions = [
		{"canonical": dr, "bytes": 5000, "called": true},
		{"canonical": desk, "bytes": 800, "called": true},
		{"canonical": ch, "bytes": 200, "called": true},
	]
	var bin_map = {dr: 5, desk: 3, ch: 1}
	var groups = FurnitureGrouping.group_room(functions, bin_map)
	# Expect 2 groups: composite(desk, ch) + scatter(dresser).
	assert_eq(groups.size(), 2)
	var composite_g: Dictionary
	var scatter_g: Dictionary
	for g in groups:
		if g.tier == "composite":
			composite_g = g
		elif g.tier == "scatter":
			scatter_g = g
	assert_eq(composite_g.anchor.item_name, "desk")
	assert_eq(composite_g.satellites.size(), 1)
	assert_eq(scatter_g.anchor.canonical, dr)

func test_regular_table_bin2_plus_chairs_is_cluster():
	var rt = _find_canon_starting_with("src/h.ts::", "Surface", 2, "regular-table")
	var ch1 = _find_canon_starting_with("src/h.ts::", "Seating", 1, "dining-chair", 0)
	var ch2 = _find_canon_starting_with("src/h.ts::", "Seating", 1, "dining-chair", 1)
	assert_ne(rt, "")
	assert_ne(ch1, "")
	assert_ne(ch2, "")

	var functions = [
		{"canonical": rt, "bytes": 400, "called": true},
		{"canonical": ch1, "bytes": 200, "called": true},
		{"canonical": ch2, "bytes": 200, "called": true},
	]
	var bin_map = {rt: 2, ch1: 1, ch2: 1}
	var groups = FurnitureGrouping.group_room(functions, bin_map)
	assert_eq(groups.size(), 1)
	assert_eq(groups[0].tier, "cluster")

func test_couch_plus_table_is_cluster_not_composite():
	var dt = _find_canon_starting_with("src/i.ts::", "Surface", 4, "dinner-table")
	var co1 = _find_canon_starting_with("src/i.ts::", "Seating", 3, "couch", 0)
	var co2 = _find_canon_starting_with("src/i.ts::", "Seating", 3, "couch", 1)
	assert_ne(dt, "")
	assert_ne(co1, "")
	assert_ne(co2, "")

	var functions = [
		{"canonical": dt, "bytes": 1000, "called": true},
		{"canonical": co1, "bytes": 800, "called": true},
		{"canonical": co2, "bytes": 800, "called": true},
	]
	var bin_map = {dt: 4, co1: 3, co2: 3}
	var groups = FurnitureGrouping.group_room(functions, bin_map)
	assert_eq(groups.size(), 1)
	assert_eq(groups[0].tier, "cluster", "couches are not chair-shaped")

func test_composite_uses_palace_long_table_bin5():
	var pt = _find_canon_starting_with("src/j.ts::", "Surface", 5, "palace-long-table")
	var ch1 = _find_canon_starting_with("src/j.ts::", "Seating", 1, "dining-chair", 0)
	var ch2 = _find_canon_starting_with("src/j.ts::", "Seating", 1, "dining-chair", 1)
	assert_ne(pt, "")
	assert_ne(ch1, "")
	assert_ne(ch2, "")

	var functions = [
		{"canonical": pt, "bytes": 2000, "called": true},
		{"canonical": ch1, "bytes": 300, "called": true},
		{"canonical": ch2, "bytes": 300, "called": true},
	]
	var bin_map = {pt: 5, ch1: 1, ch2: 1}
	var groups = FurnitureGrouping.group_room(functions, bin_map)
	assert_eq(groups.size(), 1)
	assert_eq(groups[0].tier, "composite")
	assert_eq(groups[0].anchor.item_name, "palace-long-table")

func test_armchair_counts_as_chair_shaped():
	var dt = _find_canon_starting_with("src/k.ts::", "Surface", 4, "dinner-table")
	var ar1 = _find_canon_starting_with("src/k.ts::", "Seating", 2, "armchair", 0)
	var ar2 = _find_canon_starting_with("src/k.ts::", "Seating", 2, "armchair", 1)
	assert_ne(dt, "")
	assert_ne(ar1, "")
	assert_ne(ar2, "")

	var functions = [
		{"canonical": dt, "bytes": 1000, "called": true},
		{"canonical": ar1, "bytes": 600, "called": true},
		{"canonical": ar2, "bytes": 600, "called": true},
	]
	var bin_map = {dt: 4, ar1: 2, ar2: 2}
	var groups = FurnitureGrouping.group_room(functions, bin_map)
	assert_eq(groups[0].tier, "composite")

# -----------------------------------------------------------------------------
# Overflow + lossless invariant tests (Task 3)
# -----------------------------------------------------------------------------

func test_overflow_chairs_scatter():
	# palace-long-table capacity = 10. Feed 12 chairs.
	var pt = _find_canon_starting_with("src/m.ts::", "Surface", 5, "palace-long-table")
	assert_ne(pt, "")
	var chairs: Array = []
	for skip in range(12):
		var c = _find_canon_starting_with("src/m.ts::", "Seating", 1, "dining-chair", skip)
		assert_ne(c, "", "probe #%d failed" % skip)
		chairs.append(c)
	assert_eq(chairs.size(), 12)

	var functions = [{"canonical": pt, "bytes": 2000, "called": true}]
	var bin_map = {pt: 5}
	for c in chairs:
		functions.append({"canonical": c, "bytes": 100, "called": true})
		bin_map[c] = 1

	var groups = FurnitureGrouping.group_room(functions, bin_map)
	# 1 composite (10 chairs) + 2 scatter (overflow chairs) = 3 groups.
	assert_eq(groups.size(), 3)
	var composite_count = 0
	var scatter_count = 0
	for g in groups:
		if g.tier == "composite":
			composite_count += 1
			assert_eq(g.satellites.size(), 10)
		elif g.tier == "scatter":
			scatter_count += 1
			assert_eq(g.satellites.size(), 0)
	assert_eq(composite_count, 1)
	assert_eq(scatter_count, 2)

func test_cross_family_kin_clusters_together():
	# Same file: dresser (Storage) + chair (Seating) + regular-table (Surface bin 2).
	# No composite eligibility → cluster with all 3.
	var dr = _find_canon_starting_with("src/n.ts::", "Storage", 3, "dresser")
	var ch = _find_canon_starting_with("src/n.ts::", "Seating", 1, "dining-chair")
	var rt = _find_canon_starting_with("src/n.ts::", "Surface", 2, "regular-table")
	assert_ne(dr, "")
	assert_ne(ch, "")
	assert_ne(rt, "")

	var functions = [
		{"canonical": dr, "bytes": 500, "called": true},
		{"canonical": ch, "bytes": 200, "called": true},
		{"canonical": rt, "bytes": 300, "called": true},
	]
	var bin_map = {dr: 3, ch: 1, rt: 2}
	var groups = FurnitureGrouping.group_room(functions, bin_map)
	assert_eq(groups.size(), 1)
	assert_eq(groups[0].tier, "cluster")
	assert_eq(groups[0].satellites.size(), 2)

func test_lossless_roundtrip():
	var functions: Array = []
	var bin_map: Dictionary = {}
	for i in range(20):
		var c = "src/mix.ts::f_%d" % i
		functions.append({"canonical": c, "bytes": 100 + i * 10, "called": i % 2 == 0})
		bin_map[c] = i % 6
	var groups = FurnitureGrouping.group_room(functions, bin_map)
	var total_members = 0
	var seen: Dictionary = {}
	for g in groups:
		total_members += 1 + g.satellites.size()
		assert_false(seen.has(g.anchor.canonical), "anchor canonical duplicated across groups")
		seen[g.anchor.canonical] = true
		for s in g.satellites:
			assert_false(seen.has(s.canonical), "satellite canonical duplicated")
			seen[s.canonical] = true
	assert_eq(total_members, functions.size(), "lossless: sum of members == input size")

func test_composite_invariants():
	var chair_items = ["dining-chair", "folding-chair", "armchair"]
	var functions: Array = []
	var bin_map: Dictionary = {}
	var pt = _find_canon_starting_with("src/inv.ts::", "Surface", 5, "palace-long-table")
	functions.append({"canonical": pt, "bytes": 2000, "called": true})
	bin_map[pt] = 5
	for skip in range(5):
		var c = _find_canon_starting_with("src/inv.ts::", "Seating", 1, "dining-chair", skip)
		assert_ne(c, "")
		functions.append({"canonical": c, "bytes": 100, "called": true})
		bin_map[c] = 1

	var groups = FurnitureGrouping.group_room(functions, bin_map)
	for g in groups:
		if g.tier == "composite":
			assert_eq(g.anchor.family, "Surface")
			assert_true(g.anchor.bin >= 4)
			assert_true(g.satellites.size() >= 2)
			for s in g.satellites:
				assert_true(chair_items.has(s.item_name),
					"non-chair %s in composite" % s.item_name)
