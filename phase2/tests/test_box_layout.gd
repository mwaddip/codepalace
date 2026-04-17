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
