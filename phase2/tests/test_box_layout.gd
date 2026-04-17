extends GutTest

var L

const ROOM_H := 8.0
const CEILING_CLEARANCE := 0.4
const WALL_PADDING := 0.2

func before_each():
    L = load("res://scripts/BoxLayout.gd").new()

# Cube ratio (slot 4 default).
func _cube() -> Vector3:
    return Vector3(1.0, 1.0, 1.0)

func test_small_cube_keeps_cube_proportions():
    # 27 voxel³ at cube ratio = 3×3×3.
    var dims = L.compute_box_dims(27.0, _cube(), ROOM_H, CEILING_CLEARANCE, 100.0, WALL_PADDING)
    assert_almost_eq(dims.x, 3.0, 0.001)
    assert_almost_eq(dims.y, 3.0, 0.001)
    assert_almost_eq(dims.z, 3.0, 0.001)

func test_volume_preserved_when_no_clamping():
    var dims = L.compute_box_dims(125.0, _cube(), ROOM_H, CEILING_CLEARANCE, 100.0, WALL_PADDING)
    assert_almost_eq(dims.x * dims.y * dims.z, 125.0, 0.01)

func test_height_clamps_at_ceiling_minus_clearance():
    # Volume = 1000 → cube would be 10×10×10. Ceiling cap = 8 - 0.4 = 7.6. Height should clamp.
    var dims = L.compute_box_dims(1000.0, _cube(), ROOM_H, CEILING_CLEARANCE, 100.0, WALL_PADDING)
    assert_almost_eq(dims.z, 7.6, 0.001, "height must clamp to ROOM_H - CEILING_CLEARANCE")

func test_clamped_height_redistributes_volume_to_floor():
    # Volume = 1000, height clamped to 7.6, so footprint = 1000/7.6 ≈ 131.6 voxel².
    # Cube ratio means width = depth = sqrt(131.6) ≈ 11.47.
    var dims = L.compute_box_dims(1000.0, _cube(), ROOM_H, CEILING_CLEARANCE, 100.0, WALL_PADDING)
    assert_almost_eq(dims.x * dims.y * dims.z, 1000.0, 0.01,
        "volume must be preserved after height clamp")
    assert_almost_eq(dims.x, dims.y, 0.001,
        "cube ratio implies width == depth even after flatten")

func test_pancake_aspect_stays_flat_at_small_volume():
    # flat-pancake-1 ratio (1.6, 1.6, 0.39): even small volume should stay short and wide.
    var pancake = Vector3(1.6, 1.6, 0.39)
    var dims = L.compute_box_dims(8.0, pancake, ROOM_H, CEILING_CLEARANCE, 100.0, WALL_PADDING)
    assert_lt(dims.z, dims.x, "pancake should be shorter than wide even when small")
    assert_almost_eq(dims.x * dims.y * dims.z, 8.0, 0.01)

func test_long_aspect_stays_long_at_small_volume():
    # long-low ratio (1.8, 0.75, 0.74): width should be largest.
    var long_low = Vector3(1.8, 0.75, 0.74)
    var dims = L.compute_box_dims(20.0, long_low, ROOM_H, CEILING_CLEARANCE, 100.0, WALL_PADDING)
    assert_gt(dims.x, dims.y, "long-low: width > depth")
    assert_gt(dims.x, dims.z, "long-low: width > height")

func test_width_clamps_to_wall_length_when_box_too_wide():
    # Wall length only 5 voxels; cube of volume 1000 wants 10 wide.
    var dims = L.compute_box_dims(1000.0, _cube(), ROOM_H, CEILING_CLEARANCE, 5.0, WALL_PADDING)
    assert_lte(dims.x, 5.0 - WALL_PADDING * 2.0,
        "width must respect back_wall_length - 2*wall_padding")
    assert_almost_eq(dims.x * dims.y * dims.z, 1000.0, 0.01,
        "volume preserved through both clamps")

func test_zero_volume_returns_zero_dims():
    var dims = L.compute_box_dims(0.0, _cube(), ROOM_H, CEILING_CLEARANCE, 100.0, WALL_PADDING)
    assert_almost_eq(dims.x, 0.0, 0.001)
    assert_almost_eq(dims.y, 0.0, 0.001)
    assert_almost_eq(dims.z, 0.0, 0.001)

# --- layout_room (wall packing) ---

func _room_with_deps(z_width: float, x_depth: float, deps: Array) -> Dictionary:
    return {"z_width": z_width, "x_depth": x_depth, "deps": deps}

func test_empty_deps_returns_empty_layout():
    var room = _room_with_deps(20, 20, [])
    var layouts = L.layout_room(room, 100.0, ROOM_H, CEILING_CLEARANCE, WALL_PADDING)
    assert_eq(layouts.size(), 0)

func test_one_dep_returns_one_layout():
    var room = _room_with_deps(20, 20, [{"id": "d", "bytes": 1000, "sealed": false}])
    var layouts = L.layout_room(room, 100.0, ROOM_H, CEILING_CLEARANCE, WALL_PADDING)
    assert_eq(layouts.size(), 1)

func test_layouts_sorted_bytes_descending():
    var deps = [
        {"id": "small",  "bytes":  1000, "sealed": false},
        {"id": "big",    "bytes": 50000, "sealed": false},
        {"id": "medium", "bytes": 10000, "sealed": false},
    ]
    var room = _room_with_deps(60, 60, deps)
    var layouts = L.layout_room(room, 100.0, ROOM_H, CEILING_CLEARANCE, WALL_PADDING)
    assert_eq(layouts[0].dep.id, "big")
    assert_eq(layouts[1].dep.id, "medium")
    assert_eq(layouts[2].dep.id, "small")

func test_layout_entry_has_position_dims_dep_keys():
    var room = _room_with_deps(20, 20, [{"id": "d", "bytes": 1000, "sealed": false}])
    var layouts = L.layout_room(room, 100.0, ROOM_H, CEILING_CLEARANCE, WALL_PADDING)
    var l = layouts[0]
    assert_true(l.has("position"), "layout must carry position")
    assert_true(l.has("dims"),     "layout must carry dims")
    assert_true(l.has("dep"),      "layout must carry the source dep dict")

func test_first_box_sits_at_back_wall_left_corner():
    var room = _room_with_deps(60, 60, [{"id": "d", "bytes": 1000, "sealed": false}])
    var layouts = L.layout_room(room, 100.0, ROOM_H, CEILING_CLEARANCE, WALL_PADDING)
    var p = layouts[0].position
    assert_almost_eq(p.z, WALL_PADDING, 0.001, "first box hugs the left wall (with padding)")
    assert_almost_eq(p.x, WALL_PADDING, 0.001, "first box hugs the back wall (with padding)")

func test_boxes_pack_left_to_right_in_first_row():
    var deps = [
        {"id": "a", "bytes": 1000, "sealed": false},
        {"id": "b", "bytes":  900, "sealed": false},
    ]
    var room = _room_with_deps(60, 60, deps)
    var layouts = L.layout_room(room, 100.0, ROOM_H, CEILING_CLEARANCE, WALL_PADDING)
    # Both should be in row 0 (back_offset == WALL_PADDING).
    assert_almost_eq(layouts[0].position.x, WALL_PADDING, 0.001)
    assert_almost_eq(layouts[1].position.x, WALL_PADDING, 0.001)
    # Second box's z > first box's z by approximately the first box's width.
    assert_gt(layouts[1].position.z, layouts[0].position.z)

func test_overflow_starts_second_row_in_front():
    var deps = []
    for i in range(20):
        deps.append({"id": "d%d" % i, "bytes": 100, "sealed": false})
    var room = _room_with_deps(5.0, 60.0, deps)  # narrow room (short back wall)
    var layouts = L.layout_room(room, 1.0, ROOM_H, CEILING_CLEARANCE, WALL_PADDING)
    var rows := {}
    for l in layouts:
        var key = "%.2f" % l.position.x
        rows[key] = true
    assert_gt(rows.size(), 1, "overflow should produce >1 distinct back_offset row")

func test_no_two_boxes_overlap():
    var deps = []
    for i in range(8):
        deps.append({"id": "d%d" % i, "bytes": 500, "sealed": false})
    var room = _room_with_deps(60, 60, deps)
    var layouts = L.layout_room(room, 10.0, ROOM_H, CEILING_CLEARANCE, WALL_PADDING)
    for i in range(layouts.size()):
        for j in range(i + 1, layouts.size()):
            assert_false(_overlap_xz(layouts[i], layouts[j]),
                "boxes %d and %d overlap" % [i, j])

func _overlap_xz(a: Dictionary, b: Dictionary) -> bool:
    # Allow a sub-voxel epsilon to absorb f32-vs-f64 round-trip noise
    # introduced by storing positions in Vector3 (single-precision in
    # standard Godot builds). Touching faces are separated, not overlapping.
    const EPS := 0.001
    var ax0 = a.position.x; var ax1 = a.position.x + a.dims.y  # dims.y is depth
    var az0 = a.position.z; var az1 = a.position.z + a.dims.x  # dims.x is width
    var bx0 = b.position.x; var bx1 = b.position.x + b.dims.y
    var bz0 = b.position.z; var bz1 = b.position.z + b.dims.x
    var sep_x = ax1 <= bx0 + EPS or bx1 <= ax0 + EPS
    var sep_z = az1 <= bz0 + EPS or bz1 <= az0 + EPS
    return not (sep_x or sep_z)

func test_all_boxes_within_room_footprint():
    var deps = []
    for i in range(8):
        deps.append({"id": "d%d" % i, "bytes": 500, "sealed": false})
    var room = _room_with_deps(40, 40, deps)
    var layouts = L.layout_room(room, 10.0, ROOM_H, CEILING_CLEARANCE, WALL_PADDING)
    for l in layouts:
        var z0 = l.position.z; var z1 = z0 + l.dims.x  # width along wall = z direction
        var x0 = l.position.x; var x1 = x0 + l.dims.y  # depth into room = x direction
        var y1 = l.dims.z  # height
        assert_gte(z0, 0.0)
        assert_lte(z1, 40.0 + 0.001)
        assert_gte(x0, 0.0)
        assert_lte(x1, 40.0 + 0.001)
        assert_lte(y1, ROOM_H + 0.001)
