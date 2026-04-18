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
