extends GutTest

var L

func before_each():
    L = load("res://scripts/RoomLayout.gd").new()

# Helper: build a scale dict
func _scale(bpv=100, mvpi=1, rhv=8, wpv=2) -> Dictionary:
    return {"bytes_per_voxel": bpv, "min_voxels_per_item": mvpi, "room_height_voxels": rhv, "walking_padding_voxels": wpv}

func test_tiny_room_box_dominates():
    # 1.2KB code + 40MB dep. At bpv=100, rhv=8:
    # function footprints: negligible (all < 100 bytes/voxel, floored to 1)
    # dep footprint: 41943040/100/8 = 52428 voxels
    # Room floor area should be >= box footprint + padding
    var room = {
        "id": "r",
        "code_bytes": 1200,
        "deps": [{"id": "d", "bytes": 41943040, "used_exports": 1, "total_exports": 10, "sealed": false}],
        "functions": [{"id": "f1", "bytes": 720, "called": true}, {"id": "f2", "bytes": 240, "called": true}],
        "doors": []
    }
    var dims = L.compute_dimensions(room, _scale())
    assert_gt(dims.floor_area_voxels, 52000, "box dominates; floor must accommodate it")
    assert_eq(dims.height_voxels, 8)

func test_code_only_room_no_deps():
    # No deps, small functions — room sized by functions + padding
    var room = {
        "id": "r",
        "code_bytes": 1000,
        "deps": [],
        "functions": [{"id": "f", "bytes": 800, "called": true}],
        "doors": []
    }
    var dims = L.compute_dimensions(room, _scale())
    # 800/100/8 = 1 voxel, plus 2x2 padding = small but > 0
    assert_gt(dims.floor_area_voxels, 0)
    assert_lt(dims.floor_area_voxels, 100, "tiny room should have tiny floor")

func test_function_footprint_respects_minimum():
    # A 50-byte function must still occupy >= min_voxels_per_item^2
    var room = {
        "id": "r",
        "code_bytes": 50,
        "deps": [],
        "functions": [{"id": "f", "bytes": 50, "called": true}],
        "doors": []
    }
    var dims = L.compute_dimensions(room, _scale(100, 2))  # min=2
    assert_gte(dims.function_footprints[0], 4, "50-byte function must be >= 2x2=4 voxels with min=2")
