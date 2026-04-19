extends GutTest

const FurnitureLayout = preload("res://scripts/FurnitureLayout.gd")
const FurnitureGrouping = preload("res://scripts/FurnitureGrouping.gd")

func _layout_via_assignment(room: Dictionary, bpv: float, assignment: Dictionary,
                             obstacles: Array, room_h: float, doorways: Array = [],
                             tuning: Dictionary = {}) -> Array:
    var groups = FurnitureGrouping.group_room(room.get("functions", []), assignment)
    var room_dims = Vector2(float(room.x_depth), float(room.z_width))
    return FurnitureLayout.layout_room(groups, bpv, obstacles, room_h, doorways, room_dims, tuning)

# Builds a synthetic assignment map. By default every function becomes a small-tier
# dining-chair; per-canonical overrides take precedence.
# Override shape: {canonical: {"tier": "big"|"small", "item_name": "..."}}.
func _build_assignment(funcs: Array, item_overrides: Dictionary = {}) -> Dictionary:
    var out: Dictionary = {}
    for f in funcs:
        var canonical: String = f.canonical
        if item_overrides.has(canonical):
            var ov = item_overrides[canonical]
            out[canonical] = {"tier": ov.get("tier", "small"), "item_name": ov.item_name}
        else:
            out[canonical] = {"tier": "small", "item_name": "dining-chair"}
    return out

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
    var entries = _layout_via_assignment(room, 10.0, {}, [], 8.0)
    assert_eq(entries.size(), 0)

func test_layout_single_function_in_bounds():
    var funcs = [{"canonical": "foo::a", "bytes": 100, "called": true}]
    var room = {
        "functions": funcs,
        "z_width": 10.0, "x_depth": 10.0,
    }
    var assignment = _build_assignment(funcs, {"foo::a": {"tier": "small", "item_name": "side-table"}})
    var entries = _layout_via_assignment(room, 10.0, assignment, [Rect2(0, 0, 2.0, 10.0)], 8.0)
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
    var assignment = _build_assignment(funcs)
    var entries = _layout_via_assignment(room, 10.0, assignment, [Rect2(0, 0, 2.0, 20.0)], 8.0)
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
    var funcs = [
        {"canonical": "foo::a", "bytes": 100, "called": true},
        {"canonical": "bar::b", "bytes": 200, "called": true},
    ]
    var room = {
        "functions": funcs,
        "z_width": 10.0, "x_depth": 10.0,
    }
    var assignment = _build_assignment(funcs)
    var box_obstacles = [Rect2(0, 0, 2.0, 10.0)]
    var a = _layout_via_assignment(room, 10.0, assignment, box_obstacles, 8.0)
    var b = _layout_via_assignment(room, 10.0, assignment, box_obstacles, 8.0)
    assert_eq(a.size(), b.size())
    for i in range(a.size()):
        assert_eq(a[i]["position"], b[i]["position"])
        assert_eq(a[i]["yaw"], b[i]["yaw"])

func test_layout_uses_empty_corners_behind_shallow_boxes():
    # Room 20x20. Back wall: one deep box at z=[0,4] extending x=[0,8],
    # one shallow box at z=[4,16] extending x=[0,2]. The strip
    # x=[2,8] z=[4,16] should be reachable for furniture.
    # Use distinct dirs so functions scatter rather than cluster.
    var funcs = []
    for i in range(10):
        funcs.append({"canonical": "d%d/f.ts::x" % i, "bytes": 80, "called": true})
    var room = {"functions": funcs, "z_width": 20.0, "x_depth": 20.0}
    var assignment = _build_assignment(funcs)
    var obstacles = [
        Rect2(0.0, 0.0, 8.0, 4.0),
        Rect2(0.0, 4.0, 2.0, 12.0),
    ]
    var entries = _layout_via_assignment(room, 10.0, assignment, obstacles, 8.0)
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
    # Surface item + plant-pot, both small-tier. Plant should land on table.
    var funcs = [
        {"canonical": "src/p.ts::tbl", "bytes": 500, "called": true},
        {"canonical": "src/p.ts::plt", "bytes": 200, "called": true},
    ]
    var assignment = {
        "src/p.ts::tbl": {"tier": "big", "item_name": "dinner-table"},
        "src/p.ts::plt": {"tier": "small", "item_name": "plant-pot"},
    }
    var room = {"functions": funcs, "z_width": 12.0, "x_depth": 12.0}
    var entries = _layout_via_assignment(room, 100.0, assignment, [], 8.0)
    assert_eq(entries.size(), 2)
    var plant_entry: Dictionary; var table_entry: Dictionary
    for e in entries:
        if e.canonical == "src/p.ts::plt":
            plant_entry = e
        else:
            table_entry = e
    assert_true(plant_entry.get("on_host", false), "plant on_host=true when table available")
    assert_almost_eq(float(plant_entry.position.y), float(table_entry.dims.y), 0.001)

func test_vase_attracts_to_tables_too():
    var funcs = [
        {"canonical": "src/v.ts::tbl", "bytes": 500, "called": true},
        {"canonical": "src/v.ts::vs", "bytes": 200, "called": true},
    ]
    var assignment = {
        "src/v.ts::tbl": {"tier": "big", "item_name": "dinner-table"},
        "src/v.ts::vs": {"tier": "small", "item_name": "vase"},
    }
    var room = {"functions": funcs, "z_width": 12.0, "x_depth": 12.0}
    var entries = _layout_via_assignment(room, 100.0, assignment, [], 8.0)
    assert_eq(entries.size(), 2)
    var vase_entry: Dictionary
    for e in entries:
        if e.canonical == "src/v.ts::vs":
            vase_entry = e
    assert_true(vase_entry.get("on_host", false), "vase on_host=true via TABLETOP_ITEMS")

func test_couch_satellite_side_table_is_unclaimed_for_plants():
    # Couch composite includes a side-table satellite. A subsequent plant
    # should be able to land on the side-table (Surface family).
    var funcs = [
        {"canonical": "src/c.ts::cch", "bytes": 5000, "called": true},
        {"canonical": "src/c.ts::st",  "bytes": 200, "called": true},
        {"canonical": "src/c.ts::plt", "bytes": 100, "called": true},
    ]
    var assignment = {
        "src/c.ts::cch": {"tier": "big", "item_name": "couch"},
        "src/c.ts::st":  {"tier": "small", "item_name": "side-table"},
        "src/c.ts::plt": {"tier": "small", "item_name": "plant-pot"},
    }
    var room = {"functions": funcs, "z_width": 12.0, "x_depth": 12.0}
    var entries = _layout_via_assignment(room, 100.0, assignment, [], 8.0)
    var plant_entry: Dictionary
    for e in entries:
        if e.canonical == "src/c.ts::plt":
            plant_entry = e
    assert_true(plant_entry.get("on_host", false),
        "plant should land on side-table satellite of couch composite")

func test_layout_respects_doorway_clearance():
    var funcs = []
    for i in range(6):
        funcs.append({"canonical": "f%d" % i, "bytes": 80, "called": true})
    var room = {"functions": funcs, "z_width": 12.0, "x_depth": 12.0}
    var assignment = _build_assignment(funcs)
    # Doorway rect: front-wall strip at high x, centered along z.
    var door = Rect2(10.0, 4.0, 2.0, 4.0)  # x in [10,12], z in [4,8]
    var entries = _layout_via_assignment(room, 10.0, assignment, [], 8.0, [door])
    for e in entries:
        var ex = e.position.x; var ez = e.position.z
        var overlap_x = (ex < 12.0) and (10.0 < ex + e.footprint.x)
        var overlap_z = (ez < 8.0) and (4.0 < ez + e.footprint.y)
        assert_false(overlap_x and overlap_z,
            "entry at (%f, %f) fp (%f, %f) overlaps doorway" % [ex, ez, e.footprint.x, e.footprint.y])

# -----------------------------------------------------------------------------
# Composite helpers (Task 5)
# -----------------------------------------------------------------------------

func test_chair_reserve_derives_from_max_satellite_dim():
    var satellites = [
        {"dims": Vector3(0.6, 2.0, 0.7)},
        {"dims": Vector3(1.1, 1.3, 0.9)},
    ]
    var reserve = FurnitureLayout._composite_chair_reserve(satellites)
    assert_almost_eq(reserve, 1.25, 0.001)

func test_satellite_positions_dinner_table_chairs():
    # 6 chairs around a dinner-table: 2 long-A + 2 long-B + 1 short_1 + 1 short_2.
    var positions = FurnitureLayout._composite_satellite_positions(
        "dinner-table",
        Vector2(2.5, 1.1),  # anchor dims (x, z)
        0.85,               # chair_reserve
        {"dining-chair": 6}
    )
    assert_eq(positions.size(), 6)
    # Chairs are floor placement.
    for p in positions:
        assert_eq(p.vertical, "floor")
        assert_eq(p.satellite_type, "dining-chair")
    # First two are long-A. Silhouette front = +Z, so chairs at +Z side face -Z
    # (yaw 180) to point toward the anchor.
    assert_eq(positions[0].yaw, 180.0)
    assert_eq(positions[1].yaw, 180.0)

func test_satellite_positions_dinner_table_with_centerpiece():
    # 6 chairs + 1 vase on top.
    var positions = FurnitureLayout._composite_satellite_positions(
        "dinner-table",
        Vector2(2.5, 1.1),
        0.85,
        {"dining-chair": 6, "vase": 1}
    )
    assert_eq(positions.size(), 7)
    var vase_count = 0
    for p in positions:
        if p.satellite_type == "vase":
            vase_count += 1
            assert_eq(p.vertical, "tabletop", "vase should be on tabletop")
    assert_eq(vase_count, 1)

func test_satellite_positions_palace_table_two_centerpieces():
    # 2 vases on top. Positions are in composite-local coords (anchor at cr offset).
    var cr = 0.85
    var positions = FurnitureLayout._composite_satellite_positions(
        "palace-long-table",
        Vector2(4.0, 1.0),
        cr,
        {"vase": 2}
    )
    assert_eq(positions.size(), 2)
    for p in positions:
        assert_eq(p.vertical, "tabletop")
        assert_eq(p.satellite_type, "vase")
    # Sort by x; distributed at cr + 1/3 and cr + 2/3 of long axis.
    var xs = []
    for p in positions:
        xs.append(p.position.x)
    xs.sort()
    assert_almost_eq(xs[0], cr + 4.0 / 3.0, 0.1)
    assert_almost_eq(xs[1], cr + 4.0 * 2.0 / 3.0, 0.1)

func test_satellite_positions_palace_table_one_centerpiece_centered():
    # 1 vase centered at anchor midpoint (anchor spans cr..cr+4 in composite-local).
    var cr = 0.85
    var positions = FurnitureLayout._composite_satellite_positions(
        "palace-long-table",
        Vector2(4.0, 1.0),
        cr,
        {"vase": 1}
    )
    assert_eq(positions.size(), 1)
    assert_almost_eq(positions[0].position.x, cr + 2.0, 0.1, "1 vase at anchor midpoint")

func test_capacity_helper_couch():
    var caps = FurnitureLayout._composite_satellite_capacities("couch")
    assert_eq(caps["side-table"], 1)
    assert_eq(caps["magazine-stack"], 1)

func test_capacity_helper_unknown():
    var caps = FurnitureLayout._composite_satellite_capacities("not-an-anchor")
    assert_eq(caps, {})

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

# -----------------------------------------------------------------------------
# Small-tier size variation (Task 13)
# -----------------------------------------------------------------------------

func test_small_tier_size_variation_zero_uniform():
    # Two small-tier functions, very different bytes. With variation=0,
    # both should render at the same size (uniform small).
    var funcs = [
        {"canonical": "src/u.ts::a", "bytes": 100, "called": true},
        {"canonical": "src/u.ts::b", "bytes": 10000, "called": true},
    ]
    var assignment = {
        "src/u.ts::a": {"tier": "small", "item_name": "vase"},
        "src/u.ts::b": {"tier": "small", "item_name": "vase"},
    }
    var room = {"functions": funcs, "z_width": 12.0, "x_depth": 12.0}
    var entries = _layout_via_assignment(
        room, 100.0, assignment, [], 8.0, [],
        {"small_tier_size_variation": 0.0}
    )
    assert_eq(entries.size(), 2)
    var dims_a: Vector3; var dims_b: Vector3
    for e in entries:
        if e.canonical == "src/u.ts::a": dims_a = e.dims
        else: dims_b = e.dims
    assert_almost_eq(dims_a.x, dims_b.x, 0.001, "variation=0 → uniform x dim")

func test_small_tier_size_variation_one_byte_driven():
    # Same setup but variation=1.0 — sizes should differ by bytes.
    var funcs = [
        {"canonical": "src/u2.ts::a", "bytes": 100, "called": true},
        {"canonical": "src/u2.ts::b", "bytes": 10000, "called": true},
    ]
    var assignment = {
        "src/u2.ts::a": {"tier": "small", "item_name": "vase"},
        "src/u2.ts::b": {"tier": "small", "item_name": "vase"},
    }
    var room = {"functions": funcs, "z_width": 12.0, "x_depth": 12.0}
    var entries = _layout_via_assignment(
        room, 100.0, assignment, [], 8.0, [],
        {"small_tier_size_variation": 1.0}
    )
    assert_eq(entries.size(), 2)
    var dims_a: Vector3; var dims_b: Vector3
    for e in entries:
        if e.canonical == "src/u2.ts::a": dims_a = e.dims
        else: dims_b = e.dims
    assert_true(dims_b.x > dims_a.x * 1.5, "variation=1 → byte-driven size")

func test_couch_alloc_has_u_set_slots():
    var alloc: Dictionary = FurnitureLayout._COMPOSITE_SIDE_ALLOC["couch"]
    var floor_slots: Array = alloc.floor_slots
    var sides_by_type: Dictionary = {}
    for slot in floor_slots:
        var t: String = slot.satellite_type
        sides_by_type[t] = sides_by_type.get(t, 0) + 1
    assert_eq(sides_by_type.get("side-table", 0), 1)
    assert_eq(sides_by_type.get("magazine-stack", 0), 1)
    assert_eq(sides_by_type.get("armchair", 0), 2,
        "couch gets 2 armchair slots on front_u")
    assert_eq(sides_by_type.get("coffee-table", 0), 1,
        "couch gets 1 coffee-table slot on center_u")
    # Sides check.
    var armchair_sides := []
    var coffee_sides := []
    for slot in floor_slots:
        if slot.satellite_type == "armchair":
            armchair_sides.append(slot.side)
        if slot.satellite_type == "coffee-table":
            coffee_sides.append(slot.side)
    assert_eq(armchair_sides.size(), 2)
    for s in armchair_sides:
        assert_eq(s, "front_u")
    assert_eq(coffee_sides.size(), 1)
    assert_eq(coffee_sides[0], "center_u")

func test_single_bed_alloc_has_no_lamp_slots():
    var alloc: Dictionary = FurnitureLayout._COMPOSITE_SIDE_ALLOC["single-bed"]
    var tabletop: Array = alloc.get("tabletop_slots", [])
    for slot in tabletop:
        assert_ne(slot.satellite_type, "lamp",
            "single-bed should have no lamp tabletop slots")
    var floor_slots: Array = alloc.get("floor_slots", [])
    # single-bed keeps its nightstand short_1 slot.
    var types: Array = []
    for slot in floor_slots:
        types.append(slot.satellite_type)
    assert_true(types.has("nightstand"))
    assert_false(types.has("lamp"))

func test_twin_bed_alloc_has_no_lamp_slots():
    var alloc: Dictionary = FurnitureLayout._COMPOSITE_SIDE_ALLOC["twin-bed"]
    var tabletop: Array = alloc.get("tabletop_slots", [])
    for slot in tabletop:
        assert_ne(slot.satellite_type, "lamp",
            "twin-bed should have no lamp tabletop slots")
    var floor_slots: Array = alloc.get("floor_slots", [])
    var count_nightstand := 0
    for slot in floor_slots:
        if slot.satellite_type == "nightstand":
            count_nightstand += 1
        assert_ne(slot.satellite_type, "lamp",
            "twin-bed should have no lamp floor slots")
    assert_eq(count_nightstand, 2, "twin-bed keeps two nightstand slots")

func test_wall_affinity_dict_present():
    var wa = FurnitureLayout._WALL_AFFINITY
    # Wall-seekers
    assert_eq(wa["single-bed"], "wall")
    assert_eq(wa["twin-bed"], "wall")
    assert_eq(wa["desk"], "wall")
    assert_eq(wa["wardrobe"], "wall")
    assert_eq(wa["armoire"], "wall")
    assert_eq(wa["dresser"], "wall")
    assert_eq(wa["chest-of-drawers"], "wall")
    assert_eq(wa["bookshelf"], "wall")
    assert_eq(wa["couch"], "wall")
    # Centre-seekers
    assert_eq(wa["dinner-table"], "center")
    assert_eq(wa["regular-table"], "center")
    assert_eq(wa["palace-long-table"], "center")
    assert_eq(wa["coffee-table"], "center")
    # Any
    assert_eq(wa["side-table"], "any")
    assert_eq(wa["nightstand"], "any")
    assert_eq(wa["small-round-table"], "any")
