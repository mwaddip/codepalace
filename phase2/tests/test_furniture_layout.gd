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
