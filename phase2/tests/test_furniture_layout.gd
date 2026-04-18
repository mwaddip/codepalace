extends GutTest

const FurnitureLayout = preload("res://scripts/FurnitureLayout.gd")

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
