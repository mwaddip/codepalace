extends GutTest

const FurnitureLayout = preload("res://scripts/FurnitureLayout.gd")
const FurnitureGrouping = preload("res://scripts/FurnitureGrouping.gd")

# Returns Array[FurnitureUnit] from layout_room.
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

# Helper: extract every non-dropped member's footprint + world centre as flat
# entries for collision checks across units.
func _footprints_from_units(units: Array) -> Array:
    var out: Array = []
    for u in units:
        if u.get("dropped", false): continue
        # Use unit-level world_footprint anchored at unit.root_position.
        var cx: float = u.root_position.x
        var cz: float = u.root_position.z
        var fp: Vector2 = u.world_footprint
        out.append({
            "x": cx - fp.x / 2.0, "z": cz - fp.y / 2.0,
            "w": fp.x, "d": fp.y,
        })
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
    for r in rooms:
        var vol = r["z_width"] * r["x_depth"] * ROOM_H
        var total: float = 0.0
        for f in r["functions"]:
            total += f["bytes"] / bpv
        assert_true(total <= fill * vol + 0.001,
            "room total_vol %f > fill x room_vol %f" % [total, fill * vol])

func test_calibration_multi_room_chooses_densest():
    var rooms = [
        {"functions": [{"bytes": 100}], "z_width": 10.0, "x_depth": 10.0},
        {"functions": [{"bytes": 10000}, {"bytes": 5000}], "z_width": 10.0, "x_depth": 10.0},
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
    var units = _layout_via_assignment(room, 10.0, {}, [], 8.0)
    assert_eq(units.size(), 0)

func test_layout_single_function_in_bounds():
    var funcs = [{"canonical": "foo::a", "bytes": 100, "called": true}]
    var room = {
        "functions": funcs,
        "z_width": 10.0, "x_depth": 10.0,
    }
    var assignment = _build_assignment(funcs, {"foo::a": {"tier": "small", "item_name": "side-table"}})
    var units = _layout_via_assignment(room, 10.0, assignment, [Rect2(0, 0, 2.0, 10.0)], 8.0)
    assert_eq(units.size(), 1)
    var u: Dictionary = units[0]
    assert_true(u.has("root_position"))
    assert_true(u.has("root_yaw"))
    assert_true(u.has("world_footprint"))
    assert_eq(u.members.size(), 1)
    var m: Dictionary = u.members[0]
    assert_true(m.has("canonical"))
    assert_true(m.has("dims"))
    assert_true(m.has("called"))

func test_layout_no_overlap():
    # Distinct dirs ensure 5 separate scatter units (not clustered).
    var funcs = []
    for i in range(5):
        funcs.append({"canonical": "d%d/f.ts::x" % i, "bytes": 80, "called": true})
    var room = {"functions": funcs, "z_width": 20.0, "x_depth": 20.0}
    var assignment = _build_assignment(funcs)
    var units = _layout_via_assignment(room, 10.0, assignment, [Rect2(0, 0, 2.0, 20.0)], 8.0)
    assert_eq(units.size(), 5)
    var fps := _footprints_from_units(units)
    for i in range(fps.size()):
        for j in range(i + 1, fps.size()):
            var a: Dictionary = fps[i]; var b: Dictionary = fps[j]
            var overlap_x: bool = (a.x < b.x + b.w) and (b.x < a.x + a.w)
            var overlap_z: bool = (a.z < b.z + b.d) and (b.z < a.z + a.d)
            assert_false(overlap_x and overlap_z,
                "units %d and %d overlap" % [i, j])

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
        assert_eq(a[i].root_position, b[i].root_position)
        assert_eq(a[i].root_yaw, b[i].root_yaw)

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
    var units = _layout_via_assignment(room, 10.0, assignment, obstacles, 8.0)
    var saw_in_corner := false
    for u in units:
        if u.get("dropped", false): continue
        var cx: float = u.root_position.x
        var cz: float = u.root_position.z
        var fp: Vector2 = u.world_footprint
        if cx - fp.x / 2.0 > 2.0 and cx + fp.x / 2.0 < 8.0 \
                and cz - fp.y / 2.0 > 4.0 and cz + fp.y / 2.0 < 16.0:
            saw_in_corner = true
            break
    assert_true(saw_in_corner,
        "at least one furniture item should land in the corner behind the shallow box")

func test_plant_without_composite_scatters_on_floor():
    # Standalone plant function — no file-kin surface host — should scatter on
    # the floor (no attract post-pass any more).
    var funcs = [{"canonical": "A.ts::plant", "bytes": 100, "called": true}]
    var room = {"functions": funcs, "z_width": 10.0, "x_depth": 10.0}
    var assignment = _build_assignment(funcs, {
        "A.ts::plant": {"tier": "small", "item_name": "plant-pot"},
    })
    var units = _layout_via_assignment(room, 10.0, assignment, [], 8.0)
    assert_eq(units.size(), 1)
    assert_eq(units[0].members.size(), 1)
    assert_eq(units[0].members[0].vertical, "floor",
        "standalone plant scatters on floor, not on a tabletop")

func test_plant_kin_with_table_goes_on_tabletop():
    # When plant is file-kin with a table, composite places it on the tabletop.
    var funcs = [
        {"canonical": "src/p.ts::tbl", "bytes": 500, "called": true},
        {"canonical": "src/p.ts::plt", "bytes": 200, "called": true},
    ]
    var assignment = {
        "src/p.ts::tbl": {"tier": "big", "item_name": "dinner-table"},
        "src/p.ts::plt": {"tier": "small", "item_name": "plant-pot"},
    }
    var room = {"functions": funcs, "z_width": 12.0, "x_depth": 12.0}
    var units = _layout_via_assignment(room, 100.0, assignment, [], 8.0)
    assert_eq(units.size(), 1, "composite unit emitted")
    var u: Dictionary = units[0]
    assert_eq(u.members.size(), 2, "anchor + plant satellite")
    var plant_m: Dictionary = {}
    var table_m: Dictionary = {}
    for m in u.members:
        if m.canonical == "src/p.ts::plt": plant_m = m
        else: table_m = m
    assert_false(plant_m.is_empty())
    assert_eq(plant_m.vertical, "tabletop", "plant on tabletop")
    assert_almost_eq(float(plant_m.local_offset.y), float(table_m.dims.y), 0.001)

func test_layout_respects_doorway_clearance():
    var funcs = []
    for i in range(6):
        funcs.append({"canonical": "f%d" % i, "bytes": 80, "called": true})
    var room = {"functions": funcs, "z_width": 12.0, "x_depth": 12.0}
    var assignment = _build_assignment(funcs)
    # Doorway rect: front-wall strip at high x, centered along z.
    var door = Rect2(10.0, 4.0, 2.0, 4.0)  # x in [10,12], z in [4,8]
    var units = _layout_via_assignment(room, 10.0, assignment, [], 8.0, [door])
    for u in units:
        if u.get("dropped", false): continue
        var cx: float = u.root_position.x
        var cz: float = u.root_position.z
        var fp: Vector2 = u.world_footprint
        var ex: float = cx - fp.x / 2.0
        var ez: float = cz - fp.y / 2.0
        var overlap_x: bool = (ex < 12.0) and (10.0 < ex + fp.x)
        var overlap_z: bool = (ez < 8.0) and (4.0 < ez + fp.y)
        assert_false(overlap_x and overlap_z,
            "unit at (%f, %f) fp (%f, %f) overlaps doorway" % [cx, cz, fp.x, fp.y])

# -----------------------------------------------------------------------------
# Composite placement — unit shape
# -----------------------------------------------------------------------------

func test_composite_emits_unit_with_shared_composite_id():
    var anchor = {
        "canonical": "src/x.ts::table",
        "bytes": 1000, "called": true,
        "family": "Surface", "item_name": "dinner-table",
        "size_modulation": 1.0,
    }
    var sats: Array = []
    for i in range(3):
        sats.append({
            "canonical": "src/x.ts::ch%d" % i,
            "bytes": 200, "called": true,
            "family": "Seating", "item_name": "dining-chair",
            "size_modulation": 1.0,
        })
    var group = {
        "tier": "composite",
        "kinship": "file",
        "anchor": anchor,
        "satellites": sats,
    }
    var units = FurnitureLayout.layout_room([group], 100.0, [], 8.0, [], Vector2(20.0, 20.0))
    assert_eq(units.size(), 1, "one unit for one composite group")
    var u: Dictionary = units[0]
    assert_eq(u.members.size(), 4, "N+1 members for N=3 composite satellites")

    var expected_id = "composite:" + anchor.canonical
    for m in u.members:
        assert_eq(m.get("composite_id", ""), expected_id,
            "every composite member has composite_id = 'composite:' + anchor.canonical")

func test_composite_respects_box_obstacles():
    var anchor = {
        "canonical": "src/y.ts::t",
        "bytes": 1000, "called": true,
        "family": "Surface", "item_name": "dinner-table",
        "size_modulation": 1.0,
    }
    var chairs: Array = []
    for i in range(2):
        chairs.append({
            "canonical": "src/y.ts::c%d" % i,
            "bytes": 200, "called": true,
            "family": "Seating", "item_name": "dining-chair",
            "size_modulation": 1.0,
        })
    var group = {"tier": "composite", "kinship": "file", "anchor": anchor, "satellites": chairs}
    var box_obstacles = [Rect2(0, 0, 7.0, 20.0)]
    var units = FurnitureLayout.layout_room([group], 100.0, box_obstacles, 8.0, [], Vector2(20.0, 20.0))
    # Composite either placed (1 unit, non-dropped) or dropped.
    assert_eq(units.size(), 1)
    var u: Dictionary = units[0]
    if not u.get("dropped", false):
        # Unit footprint should not overlap box obstacle.
        var cx: float = u.root_position.x
        var cz: float = u.root_position.z
        var fp: Vector2 = u.world_footprint
        var ex: float = cx - fp.x / 2.0
        var ez: float = cz - fp.y / 2.0
        var overlap_x: bool = (ex < 7.0) and (0.0 < ex + fp.x)
        var overlap_z: bool = (ez < 20.0) and (0.0 < ez + fp.y)
        assert_false(overlap_x and overlap_z, "composite must not overlap box obstacle")

# -----------------------------------------------------------------------------
# Cluster placement — unit shape
# -----------------------------------------------------------------------------

func test_cluster_satellites_land_near_anchor():
    var anchor = {
        "canonical": "src/c.ts::a",
        "bytes": 1000, "called": true,
        "family": "Storage", "item_name": "dresser",
        "size_modulation": 1.0,
    }
    var s1 = {
        "canonical": "src/c.ts::b",
        "bytes": 300, "called": true,
        "family": "Seating", "item_name": "armchair",
        "size_modulation": 1.0,
    }
    var s2 = {
        "canonical": "src/c.ts::c",
        "bytes": 200, "called": true,
        "family": "Surface", "item_name": "side-table",
        "size_modulation": 1.0,
    }
    var group = {"tier": "cluster", "kinship": "file", "anchor": anchor, "satellites": [s1, s2]}
    var tuning = {"cluster_bias_strength": 0.7, "cluster_bias_radius_factor": 2.5}
    var units = FurnitureLayout.layout_room(
        [group], 100.0, [], 8.0, [], Vector2(25.0, 25.0), tuning
    )
    assert_eq(units.size(), 1, "one unit for one cluster group")
    var u: Dictionary = units[0]
    assert_eq(u.members.size(), 3)
    var anchor_m: Dictionary = u.members[0]
    assert_eq(anchor_m.role, "anchor")
    var max_fp: float = max(anchor_m.dims.x, anchor_m.dims.z)
    var bias_radius: float = 2.5 * max_fp
    for i in range(1, u.members.size()):
        var s: Dictionary = u.members[i]
        var off := Vector2(s.local_offset.x, s.local_offset.z)
        assert_true(off.length() <= bias_radius * 1.5,
            "satellite %s offset length %f (bias_radius %f)" %
            [s.canonical, off.length(), bias_radius])

# -----------------------------------------------------------------------------
# Small-tier size variation
# -----------------------------------------------------------------------------

func test_small_tier_size_variation_zero_uniform():
    var funcs = [
        {"canonical": "src/u.ts::a", "bytes": 100, "called": true},
        {"canonical": "src/u.ts::b", "bytes": 10000, "called": true},
    ]
    var assignment = {
        "src/u.ts::a": {"tier": "small", "item_name": "vase"},
        "src/u.ts::b": {"tier": "small", "item_name": "vase"},
    }
    var room = {"functions": funcs, "z_width": 12.0, "x_depth": 12.0}
    var units = _layout_via_assignment(
        room, 100.0, assignment, [], 8.0, [],
        {"small_tier_size_variation": 0.0}
    )
    # Two vases — either both scatter (2 units), or file-kin may emit cluster/composite.
    # For this bytes threshold they're likely scatter. Collect all member dims by canonical.
    var dims_a: Vector3; var dims_b: Vector3
    for u in units:
        for m in u.members:
            if m.canonical == "src/u.ts::a": dims_a = m.dims
            elif m.canonical == "src/u.ts::b": dims_b = m.dims
    assert_almost_eq(dims_a.x, dims_b.x, 0.001, "variation=0 → uniform x dim")

func test_small_tier_size_variation_one_byte_driven():
    var funcs = [
        {"canonical": "src/u2.ts::a", "bytes": 100, "called": true},
        {"canonical": "src/u2.ts::b", "bytes": 10000, "called": true},
    ]
    var assignment = {
        "src/u2.ts::a": {"tier": "small", "item_name": "vase"},
        "src/u2.ts::b": {"tier": "small", "item_name": "vase"},
    }
    var room = {"functions": funcs, "z_width": 12.0, "x_depth": 12.0}
    var units = _layout_via_assignment(
        room, 100.0, assignment, [], 8.0, [],
        {"small_tier_size_variation": 1.0}
    )
    var dims_a: Vector3; var dims_b: Vector3
    for u in units:
        for m in u.members:
            if m.canonical == "src/u2.ts::a": dims_a = m.dims
            elif m.canonical == "src/u2.ts::b": dims_b = m.dims
    assert_true(dims_b.x > dims_a.x * 1.5, "variation=1 → byte-driven size")

# -----------------------------------------------------------------------------
# Config (ALLOC + WALL_AFFINITY)
# -----------------------------------------------------------------------------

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
