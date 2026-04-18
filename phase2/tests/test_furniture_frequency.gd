extends GutTest

const FurnitureFrequency = preload("res://scripts/FurnitureFrequency.gd")

func test_bucket_id_deterministic():
    var a = FurnitureFrequency._bucket_id("src/foo.ts::bar")
    var b = FurnitureFrequency._bucket_id("src/foo.ts::bar")
    assert_eq(a, b, "same canonical → same bucket")

func test_bucket_id_within_range():
    for i in range(50):
        var c = "probe_%d" % i
        var b = FurnitureFrequency._bucket_id(c)
        assert_true(b >= 0 and b <= 12, "bucket %d out of [0, 12]" % b)

func test_bucket_id_distribution_spreads():
    # With 130 distinct canonicals, expect at least 8 distinct buckets used.
    var seen: Dictionary = {}
    for i in range(130):
        seen[FurnitureFrequency._bucket_id("c_%d" % i)] = true
    assert_true(seen.size() >= 8, "got %d buckets, expected >= 8" % seen.size())

func test_threshold_split_default_90_pct():
    # 10 functions with bytes 1..10 → top 10% (rank ≥ 90th pct) = bytes 10.
    var funcs = []
    for i in range(1, 11):
        funcs.append({"canonical": "f_%d" % i, "bytes": i})
    var split = FurnitureFrequency._split_by_threshold(funcs, 90.0)
    assert_eq(split.big.size(), 1, "top 10% of 10 = 1 function")
    assert_eq(split.small.size(), 9)
    assert_eq(split.big[0].canonical, "f_10")

func test_threshold_split_zero_means_all_big():
    var funcs = [
        {"canonical": "a", "bytes": 1},
        {"canonical": "b", "bytes": 2},
    ]
    var split = FurnitureFrequency._split_by_threshold(funcs, 0.0)
    assert_eq(split.big.size(), 2)
    assert_eq(split.small.size(), 0)

func test_threshold_split_hundred_means_all_small():
    var funcs = [
        {"canonical": "a", "bytes": 1},
        {"canonical": "b", "bytes": 2},
    ]
    var split = FurnitureFrequency._split_by_threshold(funcs, 100.0)
    assert_eq(split.big.size(), 0)
    assert_eq(split.small.size(), 2)

func test_threshold_split_ties_classified_together():
    # Three functions with bytes 1, 1, 1 → all same percentile.
    # At threshold 50, all three either go big together or small together.
    var funcs = [
        {"canonical": "a", "bytes": 1},
        {"canonical": "b", "bytes": 1},
        {"canonical": "c", "bytes": 1},
    ]
    var split = FurnitureFrequency._split_by_threshold(funcs, 50.0)
    var total = split.big.size() + split.small.size()
    assert_eq(total, 3)
    # Implementation: lowest-rank-of-equal-bytes drives the comparison, so all
    # three are at percentile 0/3 = 0 → 0 < 50 → all small.
    assert_eq(split.small.size(), 3)

func test_threshold_split_empty_input():
    var split = FurnitureFrequency._split_by_threshold([], 90.0)
    assert_eq(split.big.size(), 0)
    assert_eq(split.small.size(), 0)
