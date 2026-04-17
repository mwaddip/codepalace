extends GutTest

var L
const ROOM_H := 8.0  # mirrors PalaceRenderer.gd

func before_each():
    L = load("res://scripts/BoxLayout.gd").new()

# Helper: build a minimal room dict the calibration pass cares about.
func _room(z: float, x: float, dep_bytes_total: float) -> Dictionary:
    var deps: Array = []
    if dep_bytes_total > 0:
        deps.append({"id": "d", "bytes": dep_bytes_total, "sealed": false})
    return {"z_width": z, "x_depth": x, "deps": deps}

func test_calibration_returns_positive_bpv_for_normal_input():
    var rooms = [_room(60, 60, 4_000_000), _room(20, 20, 100_000)]
    var bpv = L.compute_calibration(rooms, 0.75, ROOM_H)
    assert_gt(bpv, 0.0)

func test_calibration_makes_densest_room_fill_to_factor():
    # Room (60×60, 4MB deps) → volume = 60*60*8 = 28800 voxel³, density = 4e6/28800 ≈ 138.9
    # bpv = density / fill_factor ≈ 185.2
    # Total box volume = 4e6 / 185.2 ≈ 21600 voxel³ = 0.75 × 28800 ✓
    var rooms = [_room(60, 60, 4_000_000)]
    var bpv = L.compute_calibration(rooms, 0.75, ROOM_H)
    var room_volume = 60.0 * 60.0 * ROOM_H
    var box_volume = 4_000_000.0 / bpv
    var fill = box_volume / room_volume
    assert_almost_eq(fill, 0.75, 0.001, "densest room should fill to fill_factor exactly")

func test_calibration_picks_highest_density_room_as_anchor():
    # Two rooms with same dep bytes but different floor areas: smaller room is denser.
    var rooms = [
        _room(60, 60, 1_000_000),  # density = 1e6 / 28800 ≈ 34.7
        _room(20, 20, 1_000_000),  # density = 1e6 / 3200 ≈ 312.5  ← denser
    ]
    var bpv = L.compute_calibration(rooms, 0.75, ROOM_H)
    var room_volume_dense = 20.0 * 20.0 * ROOM_H
    var box_volume_dense = 1_000_000.0 / bpv
    var fill_dense = box_volume_dense / room_volume_dense
    assert_almost_eq(fill_dense, 0.75, 0.001,
        "the smaller room (highest density) should be the calibration anchor")

func test_other_rooms_fit_strictly_below_fill_factor():
    var rooms = [
        _room(60, 60, 1_000_000),  # less dense
        _room(20, 20, 1_000_000),  # densest (anchor)
    ]
    var bpv = L.compute_calibration(rooms, 0.75, ROOM_H)
    var loose_room_volume = 60.0 * 60.0 * ROOM_H
    var loose_box_volume = 1_000_000.0 / bpv
    var fill_loose = loose_box_volume / loose_room_volume
    assert_lt(fill_loose, 0.75, "non-anchor rooms must fit strictly below the cap")

func test_no_deps_anywhere_returns_sentinel():
    # Per Unit A postcondition: returns a positive sentinel (1.0) when no room has deps.
    var rooms = [_room(20, 20, 0), _room(40, 40, 0)]
    var bpv = L.compute_calibration(rooms, 0.75, ROOM_H)
    assert_eq(bpv, 1.0)

func test_fill_factor_scales_inversely_with_bpv():
    # Halving fill_factor should double bpv (boxes shrink by half).
    var rooms = [_room(60, 60, 4_000_000)]
    var bpv_75 = L.compute_calibration(rooms, 0.75, ROOM_H)
    var bpv_375 = L.compute_calibration(rooms, 0.375, ROOM_H)
    assert_almost_eq(bpv_375 / bpv_75, 2.0, 0.001,
        "halving fill_factor should double bpv")

func test_summed_dep_bytes_drive_density():
    # Two deps in one room: density uses Σ bytes, not per-dep max.
    var room = {
        "z_width": 60.0, "x_depth": 60.0,
        "deps": [
            {"id": "a", "bytes": 2_000_000, "sealed": false},
            {"id": "b", "bytes": 2_000_000, "sealed": false},
        ],
    }
    var bpv = L.compute_calibration([room], 0.75, ROOM_H)
    var room_volume = 60.0 * 60.0 * ROOM_H
    var total_box_volume = (2_000_000.0 + 2_000_000.0) / bpv
    var fill = total_box_volume / room_volume
    assert_almost_eq(fill, 0.75, 0.001)
