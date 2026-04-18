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
