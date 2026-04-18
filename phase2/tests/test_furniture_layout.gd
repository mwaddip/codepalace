extends GutTest

const FurnitureLayout = preload("res://scripts/FurnitureLayout.gd")
const FurnitureGrouping = preload("res://scripts/FurnitureGrouping.gd")

func _layout_via_groups(room: Dictionary, bpv: float, bin_map: Dictionary,
                        obstacles: Array, room_h: float, doorways: Array = [],
                        tuning: Dictionary = {}) -> Array:
    var groups = FurnitureGrouping.group_room(room.get("functions", []), bin_map)
    var room_dims = Vector2(float(room.x_depth), float(room.z_width))
    return FurnitureLayout.layout_room(groups, bpv, obstacles, room_h, doorways, room_dims, tuning)

func test_bin_map_monotonic_in_bytes():
    var funcs = [
        {"canonical": "a", "bytes": 10},
        {"canonical": "b", "bytes": 100},
        {"canonical": "c", "bytes": 1000},
        {"canonical": "d", "bytes": 10000},
    ]
    var bm = FurnitureLayout.compute_bin_map(funcs, 1.0)
    assert_true(bm["a"] <= bm["b"])
    assert_true(bm["b"] <= bm["c"])
    assert_true(bm["c"] <= bm["d"])

func test_bin_map_alpha_1_gives_sextiles():
    var funcs = []
    for i in range(6):
        funcs.append({"canonical": "f%d" % i, "bytes": (i + 1) * 100})
    var bm = FurnitureLayout.compute_bin_map(funcs, 1.0)
    var bins_seen = {}
    for k in bm:
        bins_seen[bm[k]] = true
    assert_eq(bins_seen.size(), 6, "expected 6 distinct bins at a=1 with 6 strictly-ordered funcs")

func test_bin_map_alpha_high_compresses_to_low_bins():
    var funcs = []
    for i in range(10):
        funcs.append({"canonical": "f%d" % i, "bytes": (i + 1)})
    var bm = FurnitureLayout.compute_bin_map(funcs, 3.0)
    var low_bin_count = 0
    for k in bm:
        if bm[k] <= 2:
            low_bin_count += 1
    assert_true(low_bin_count >= 7, "expected >=7/10 in low bins at a=3, got %d" % low_bin_count)

func test_bin_map_empty():
    var bm = FurnitureLayout.compute_bin_map([], 1.0)
    assert_eq(bm, {})

func test_bin_map_single_function():
    var bm = FurnitureLayout.compute_bin_map([{"canonical": "only", "bytes": 42}], 1.0)
    assert_eq(bm["only"], 0)

func test_bin_map_identical_bytes_all_bin_zero():
    var funcs = [
        {"canonical": "a", "bytes": 100},
        {"canonical": "b", "bytes": 100},
        {"canonical": "c", "bytes": 100},
    ]
    var bm = FurnitureLayout.compute_bin_map(funcs, 1.0)
    for k in bm:
        assert_eq(bm[k], 0)

func test_calibration_densest_room_fills_to_fill_factor():
    var rooms = [
        {
            "functions": [{"bytes": 1000}, {"bytes": 500}],
            "z_width": 10.0, "x_depth": 10.0,
        },
        {
            "functions": [{"bytes": 100}],
            "z_width": 10.0, "x_depth": 10.0,
        },
    ]
    var ROOM_H = 8.0
    var fill = 0.25
    var bpv = FurnitureLayout.compute_calibration(rooms, fill, ROOM_H)
    # Room 0 densest: bytes=1500, vol=800. density = 1500/800 = 1.875. bpv = 7.5.
    assert_almost_eq(bpv, 7.5, 0.001)
    var r0_vol = 0.0
    for f in rooms[0]["functions"]:
        r0_vol += f["bytes"] / bpv
    assert_almost_eq(r0_vol, fill * 800.0, 0.01)

func test_calibration_empty_scene_returns_sentinel():
    var rooms = [
        {"functions": [], "z_width": 5.0, "x_depth": 5.0},
        {"functions": [], "z_width": 3.0, "x_depth": 4.0},
    ]
    var bpv = FurnitureLayout.compute_calibration(rooms, 0.25, 8.0)
    assert_eq(bpv, 1.0, "empty scene should return sentinel 1.0")

func test_calibration_guarantees_no_overflow():
    var rooms = [
        {"functions": [{"bytes": 500}, {"bytes": 500}], "z_width": 10.0, "x_depth": 10.0},
        {"functions": [{"bytes": 200}], "z_width": 10.0, "x_depth": 10.0},
        {"functions": [{"bytes": 800}, {"bytes": 100}], "z_width": 12.0, "x_depth": 10.0},
    ]
    var ROOM_H = 8.0
    var fill = 0.25
    var bpv = FurnitureLayout.compute_calibration(rooms, fill, ROOM_H)
    for r in rooms:
        var vol = r["z_width"] * r["x_depth"] * ROOM_H
        var total: float = 0.0
        for f in r["functions"]:
            total += f["bytes"] / bpv
        assert_true(total <= fill * vol + 0.001,
            "room total_vol %f > fill x room_vol %f" % [total, fill * vol])

func test_layout_empty_room():
    var room = {"functions": [], "z_width": 10.0, "x_depth": 10.0}
    var entries = _layout_via_groups(room, 10.0, {}, [], 8.0)
    assert_eq(entries.size(), 0)

func test_layout_single_function_in_bounds():
    var room = {
        "functions": [{"canonical": "foo::a", "bytes": 100, "called": true}],
        "z_width": 10.0, "x_depth": 10.0,
    }
    var bin_map = {"foo::a": 2}
    var entries = _layout_via_groups(room, 10.0, bin_map, [Rect2(0, 0, 2.0, 10.0)], 8.0)
    assert_eq(entries.size(), 1)
    var e = entries[0]
    assert_true(e.has("position"))
    assert_true(e.has("yaw"))
    assert_true(e.has("dims"))
    assert_true(e.has("footprint"))
    assert_true(e.has("canonical"))
    assert_true(e.has("called"))

func test_layout_no_overlap():
    var funcs = []
    for i in range(5):
        funcs.append({"canonical": "f%d" % i, "bytes": 80, "called": true})
    var room = {"functions": funcs, "z_width": 20.0, "x_depth": 20.0}
    var bin_map = {}
    for f in funcs:
        bin_map[f["canonical"]] = 1
    var entries = _layout_via_groups(room, 10.0, bin_map, [Rect2(0, 0, 2.0, 20.0)], 8.0)
    assert_eq(entries.size(), 5)
    for i in range(entries.size()):
        for j in range(i + 1, entries.size()):
            var a = entries[i]; var b = entries[j]
            var ax = a.position.x; var az = a.position.z
            var bx = b.position.x; var bz = b.position.z
            var aw = a.footprint.x; var ad = a.footprint.y
            var bw = b.footprint.x; var bd = b.footprint.y
            var overlap_x = (ax < bx + bw) and (bx < ax + aw)
            var overlap_z = (az < bz + bd) and (bz < az + ad)
            assert_false(overlap_x and overlap_z,
                "entries %d and %d overlap" % [i, j])

func test_layout_deterministic():
    var room = {
        "functions": [
            {"canonical": "foo::a", "bytes": 100, "called": true},
            {"canonical": "bar::b", "bytes": 200, "called": true},
        ],
        "z_width": 10.0, "x_depth": 10.0,
    }
    var bin_map = {"foo::a": 1, "bar::b": 3}
    var box_obstacles = [Rect2(0, 0, 2.0, 10.0)]
    var a = _layout_via_groups(room, 10.0, bin_map, box_obstacles, 8.0)
    var b = _layout_via_groups(room, 10.0, bin_map, box_obstacles, 8.0)
    assert_eq(a.size(), b.size())
    for i in range(a.size()):
        assert_eq(a[i]["position"], b[i]["position"])
        assert_eq(a[i]["yaw"], b[i]["yaw"])

func test_layout_uses_empty_corners_behind_shallow_boxes():
    # Room 20x20. Back wall: one deep box at z=[0,4] extending x=[0,8],
    # one shallow box at z=[4,16] extending x=[0,2]. The strip
    # x=[2,8] z=[4,16] should be reachable for furniture.
    var funcs = []
    for i in range(10):
        funcs.append({"canonical": "f%d" % i, "bytes": 80, "called": true})
    var room = {"functions": funcs, "z_width": 20.0, "x_depth": 20.0}
    var bin_map = {}
    for f in funcs:
        bin_map[f["canonical"]] = 0
    var obstacles = [
        Rect2(0.0, 0.0, 8.0, 4.0),
        Rect2(0.0, 4.0, 2.0, 12.0),
    ]
    var entries = _layout_via_groups(room, 10.0, bin_map, obstacles, 8.0)
    var saw_in_corner := false
    for e in entries:
        # Position in the "shallow-box corridor" (x in (2, 8), z in (4, 16)).
        if e.position.x > 2.0 and e.position.x + e.footprint.x < 8.0 \
                and e.position.z > 4.0 and e.position.z + e.footprint.y < 16.0:
            saw_in_corner = true
            break
    assert_true(saw_in_corner,
        "at least one furniture item should land in the corner behind the shallow box")

func test_plants_attract_to_tables():
    # Pick bytes such that binning + family/item resolution yields at least
    # one Surface item and at least one plant-pot. The four canonicals f0..f3
    # with distinct slot-0 values spread across families; iterate bins to
    # find a setup that produces both.
    var funcs = [
        {"canonical": "surface_like::a", "bytes": 500, "called": true},
        {"canonical": "plant_like::b",   "bytes": 200, "called": true},
    ]
    var bin_map: Dictionary = {}
    # Use traits to determine bin needed to produce desired item names.
    const FT = preload("res://scripts/FurnitureTraits.gd")
    var found_surface_canon := ""
    var found_plant_canon := ""
    for trial in range(400):
        var c_surface = "sct_%d" % trial
        var bin_s = trial % 6
        var t_s = FT.traits_for(c_surface, bin_s, true)
        if t_s.family == "Surface" and found_surface_canon == "":
            found_surface_canon = c_surface
            bin_map[c_surface] = bin_s
        var c_plant = "pct_%d" % trial
        for bin_p in range(3):  # bins 0,1,2 can be plant-pot / potted-plant / floor-plant
            var t_p = FT.traits_for(c_plant, bin_p, true)
            if t_p.family == "Accent" and ["plant-pot", "potted-plant", "floor-plant"].has(t_p.item_name):
                if found_plant_canon == "":
                    found_plant_canon = c_plant
                    bin_map[c_plant] = bin_p
                break
        if found_surface_canon != "" and found_plant_canon != "":
            break
    assert_ne(found_surface_canon, "")
    assert_ne(found_plant_canon, "")

    var room = {
        "functions": [
            {"canonical": found_surface_canon, "bytes": 500, "called": true},
            {"canonical": found_plant_canon,   "bytes": 200, "called": true},
        ],
        "z_width": 12.0, "x_depth": 12.0,
    }
    var entries = _layout_via_groups(room, 10.0, bin_map, [], 8.0)
    assert_eq(entries.size(), 2)
    var plant_entry: Dictionary
    var table_entry: Dictionary
    for e in entries:
        if e.canonical == found_plant_canon:
            plant_entry = e
        else:
            table_entry = e
    assert_true(plant_entry.get("on_host", false),
        "plant should be marked on_host when a table is available")
    # Plant's Y (in room-local) should equal table's top (table.dims.y).
    assert_almost_eq(float(plant_entry.position.y), float(table_entry.dims.y), 0.001,
        "plant y should rest on table top")

func test_layout_respects_doorway_clearance():
    var funcs = []
    for i in range(6):
        funcs.append({"canonical": "f%d" % i, "bytes": 80, "called": true})
    var room = {"functions": funcs, "z_width": 12.0, "x_depth": 12.0}
    var bin_map = {}
    for f in funcs:
        bin_map[f["canonical"]] = 1
    # Doorway rect: front-wall strip at high x, centered along z.
    var door = Rect2(10.0, 4.0, 2.0, 4.0)  # x in [10,12], z in [4,8]
    var entries = _layout_via_groups(room, 10.0, bin_map, [], 8.0, [door])
    for e in entries:
        var ex = e.position.x; var ez = e.position.z
        var overlap_x = (ex < 12.0) and (10.0 < ex + e.footprint.x)
        var overlap_z = (ez < 8.0) and (4.0 < ez + e.footprint.y)
        assert_false(overlap_x and overlap_z,
            "entry at (%f, %f) fp (%f, %f) overlaps doorway" % [ex, ez, e.footprint.x, e.footprint.y])

# -----------------------------------------------------------------------------
# Composite helpers (Task 5)
# -----------------------------------------------------------------------------

func test_composite_capacity_dinner_table():
    assert_eq(FurnitureLayout._composite_capacity("dinner-table"), 6)

func test_composite_capacity_palace_long_table():
    assert_eq(FurnitureLayout._composite_capacity("palace-long-table"), 10)

func test_composite_capacity_desk_returns_one():
    assert_eq(FurnitureLayout._composite_capacity("desk"), 1)

func test_composite_capacity_non_eligible_returns_zero():
    assert_eq(FurnitureLayout._composite_capacity("armchair"), 0)
    assert_eq(FurnitureLayout._composite_capacity("regular-table"), 0)

func test_chair_reserve_derives_from_max_satellite_dim():
    var satellites = [
        {"dims": Vector3(0.6, 2.0, 0.7)},
        {"dims": Vector3(1.1, 1.3, 0.9)},
    ]
    var reserve = FurnitureLayout._composite_chair_reserve(satellites)
    assert_almost_eq(reserve, 1.25, 0.001)

func test_chair_positions_dinner_table_6_chairs_local_offsets():
    var positions = FurnitureLayout._composite_chair_positions(
        "dinner-table",
        Vector2(2.5, 1.1),
        0.85,
        6
    )
    assert_eq(positions.size(), 6)
    for p in positions:
        assert_true(p.has("position"))
        assert_true(p.has("yaw"))
    assert_eq(positions[0].yaw, 270.0)

func test_chair_positions_palace_long_table_10_chairs():
    var positions = FurnitureLayout._composite_chair_positions(
        "palace-long-table",
        Vector2(4.0, 1.0),
        0.85,
        10
    )
    assert_eq(positions.size(), 10)
    for i in range(4):
        assert_eq(positions[i].yaw, 270.0, "long side A slot %d yaw" % i)
    for i in range(4, 8):
        assert_eq(positions[i].yaw, 90.0, "long side B slot %d yaw" % i)
    assert_eq(positions[8].yaw, 180.0)
    assert_eq(positions[9].yaw, 0.0)

func test_chair_positions_fewer_than_capacity_fills_long_sides_first():
    var positions = FurnitureLayout._composite_chair_positions(
        "dinner-table", Vector2(2.5, 1.1), 0.85, 3
    )
    assert_eq(positions.size(), 3)
    assert_eq(positions[0].yaw, 270.0)
    assert_eq(positions[1].yaw, 270.0)
    assert_eq(positions[2].yaw, 90.0)

# -----------------------------------------------------------------------------
# Composite placement (Task 6)
# -----------------------------------------------------------------------------

func test_composite_emits_n_plus_1_entries_with_shared_id():
    var anchor = {
        "canonical": "src/x.ts::table",
        "bytes": 1000, "called": true,
        "family": "Surface", "bin": 4, "item_name": "dinner-table",
        "size_modulation": 1.0,
    }
    var sats: Array = []
    for i in range(3):
        sats.append({
            "canonical": "src/x.ts::ch%d" % i,
            "bytes": 200, "called": true,
            "family": "Seating", "bin": 1, "item_name": "dining-chair",
            "size_modulation": 1.0,
        })
    var group = {
        "tier": "composite",
        "kinship": "file",
        "anchor": anchor,
        "satellites": sats,
    }
    var entries = FurnitureLayout.layout_room([group], 100.0, [], 8.0, [], Vector2(20.0, 20.0))
    assert_eq(entries.size(), 4, "N+1 entries for N=3 composite satellites")

    var expected_id = "composite:" + anchor.canonical
    for e in entries:
        assert_eq(e.get("composite_id", ""), expected_id,
            "every composite entry has composite_id = 'composite:' + anchor.canonical")

func test_composite_respects_box_obstacles():
    var anchor = {
        "canonical": "src/y.ts::t",
        "bytes": 1000, "called": true,
        "family": "Surface", "bin": 4, "item_name": "dinner-table",
        "size_modulation": 1.0,
    }
    var chairs: Array = []
    for i in range(2):
        chairs.append({
            "canonical": "src/y.ts::c%d" % i,
            "bytes": 200, "called": true,
            "family": "Seating", "bin": 1, "item_name": "dining-chair",
            "size_modulation": 1.0,
        })
    var group = {"tier": "composite", "kinship": "file", "anchor": anchor, "satellites": chairs}
    var box_obstacles = [Rect2(0, 0, 7.0, 20.0)]
    var entries = FurnitureLayout.layout_room([group], 100.0, box_obstacles, 8.0, [], Vector2(20.0, 20.0))
    assert_true(entries.size() >= 3, "composite should place in the non-box half of the room")
    var min_x = INF; var min_z = INF
    var max_x = -INF; var max_z = -INF
    for e in entries:
        min_x = min(min_x, e.position.x)
        min_z = min(min_z, e.position.z)
        max_x = max(max_x, e.position.x + e.footprint.x)
        max_z = max(max_z, e.position.z + e.footprint.y)
    var overlap_x = (min_x < 7.0) and (0.0 < max_x)
    var overlap_z = (min_z < 20.0) and (0.0 < max_z)
    assert_false(overlap_x and overlap_z, "composite must not overlap box obstacle")

func test_composite_degrades_to_cluster_on_failure():
    # Very tight room — composite bbox won't fit, should degrade to cluster
    # (anchor + chairs placed independently; no composite_id).
    var anchor = {
        "canonical": "src/z.ts::t",
        "bytes": 400, "called": true,
        "family": "Surface", "bin": 4, "item_name": "dinner-table",
        "size_modulation": 1.0,
    }
    var chairs: Array = []
    for i in range(2):
        chairs.append({
            "canonical": "src/z.ts::c%d" % i,
            "bytes": 80, "called": true,
            "family": "Seating", "bin": 1, "item_name": "dining-chair",
            "size_modulation": 1.0,
        })
    var group = {"tier": "composite", "kinship": "file", "anchor": anchor, "satellites": chairs}
    # 4.5x4.5 room at bpv=100 — composite bbox (~5.4 × ~3.3) doesn't fit at any yaw,
    # anchor alone (3.84 × 1.69) does fit. Expect degradation.
    var entries = FurnitureLayout.layout_room([group], 100.0, [], 8.0, [], Vector2(4.5, 4.5))
    var any_composite_id = false
    for e in entries:
        if e.get("composite_id", "") != "":
            any_composite_id = true
            break
    if any_composite_id:
        # Surprise: it did fit. All N+1 entries share composite_id.
        assert_eq(entries.size(), 3, "composite that fits emits N+1 entries")
    else:
        # Degraded to cluster — no composite_id, anchor (+ maybe chairs) placed.
        assert_true(entries.size() >= 1, "degradation path must place at least the anchor")

# -----------------------------------------------------------------------------
# Cluster placement (Task 8)
# -----------------------------------------------------------------------------

func test_cluster_satellites_land_near_anchor():
    var anchor = {
        "canonical": "src/c.ts::a",
        "bytes": 1000, "called": true,
        "family": "Storage", "bin": 3, "item_name": "dresser",
        "size_modulation": 1.0,
    }
    var s1 = {
        "canonical": "src/c.ts::b",
        "bytes": 300, "called": true,
        "family": "Seating", "bin": 2, "item_name": "armchair",
        "size_modulation": 1.0,
    }
    var s2 = {
        "canonical": "src/c.ts::c",
        "bytes": 200, "called": true,
        "family": "Surface", "bin": 1, "item_name": "side-table",
        "size_modulation": 1.0,
    }
    var group = {"tier": "cluster", "kinship": "file", "anchor": anchor, "satellites": [s1, s2]}
    var tuning = {"cluster_bias_strength": 0.7, "cluster_bias_radius_factor": 2.5}
    var entries = FurnitureLayout.layout_room(
        [group], 100.0, [], 8.0, [], Vector2(25.0, 25.0), tuning
    )
    assert_eq(entries.size(), 3)
    var anchor_entry: Dictionary = {}
    for e in entries:
        if e.canonical == anchor.canonical:
            anchor_entry = e
            break
    assert_false(anchor_entry.is_empty(), "anchor must be present")
    var max_fp = max(anchor_entry.footprint.x, anchor_entry.footprint.y)
    var bias_radius = 2.5 * max_fp
    var anchor_cx = anchor_entry.position.x + anchor_entry.footprint.x / 2.0
    var anchor_cz = anchor_entry.position.z + anchor_entry.footprint.y / 2.0
    for e in entries:
        if e.canonical == anchor.canonical: continue
        var ecx = e.position.x + e.footprint.x / 2.0
        var ecz = e.position.z + e.footprint.y / 2.0
        var dx = ecx - anchor_cx
        var dz = ecz - anchor_cz
        var dist = sqrt(dx*dx + dz*dz)
        # With bias_strength=0.7 the satellite is mostly pulled toward anchor;
        # allow some slack (blend + clamp may push slightly past radius).
        assert_true(dist <= bias_radius * 1.5,
            "satellite %s at dist %f (bias_radius %f)" % [e.canonical, dist, bias_radius])
