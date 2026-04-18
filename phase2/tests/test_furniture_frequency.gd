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

func test_assign_small_tier_most_populous_bucket_gets_priority_1():
    # Build a synthetic scene where bucket 0 has many members, others few.
    # With low modulo bias, we have to forcibly populate by canonical choice.
    # Easier: assert the highest-population canonical maps to dining-chair.
    var funcs: Array = []
    var bucket_counts: Dictionary = {}
    for i in range(200):
        var c = "f_%d" % i
        funcs.append({"canonical": c, "bytes": 100})
        var b = FurnitureFrequency._bucket_id(c)
        bucket_counts[b] = bucket_counts.get(b, 0) + 1
    # Find the bucket id with the highest population.
    var best_bucket = -1; var best_count = 0
    for k in bucket_counts:
        if bucket_counts[k] > best_count:
            best_count = bucket_counts[k]
            best_bucket = k
    # Run the assignment.
    var assignment = FurnitureFrequency._assign_small_tier(funcs)
    # Pick a canonical from the best bucket — its assigned item must be dining-chair.
    for f in funcs:
        if FurnitureFrequency._bucket_id(f.canonical) == best_bucket:
            assert_eq(assignment[f.canonical], "dining-chair",
                "best bucket should get priority-1 item")
            break

func test_assign_small_tier_underflow_drops_tail():
    # Only 3 distinct buckets populated → only top-3 priority items appear.
    # Force this by picking canonicals all hashing to a few buckets.
    var canonicals: Array = []
    var bucket_groups: Dictionary = {}
    for i in range(2000):
        var c = "underflow_probe_%d" % i
        var b = FurnitureFrequency._bucket_id(c)
        if not bucket_groups.has(b):
            bucket_groups[b] = []
        if bucket_groups[b].size() < 3:
            bucket_groups[b].append(c)
        if bucket_groups.size() >= 3 and bucket_groups.values().all(func(arr): return arr.size() >= 1):
            break
    var keys = bucket_groups.keys()
    keys.sort()
    var picked_buckets = keys.slice(0, 3)
    var funcs: Array = []
    for bk in picked_buckets:
        for canon in bucket_groups[bk]:
            funcs.append({"canonical": canon, "bytes": 100})
    var assignment = FurnitureFrequency._assign_small_tier(funcs)
    # Only top-3 priority items should be assigned across the funcs.
    var assigned_items: Dictionary = {}
    for f in funcs:
        assigned_items[assignment[f.canonical]] = true
    for item in assigned_items:
        var idx = FurnitureFrequency.SMALL_TIER_PRIORITY.find(item)
        assert_true(idx >= 0 and idx < 3,
            "underflow: item '%s' (rank %d) should not appear when only 3 buckets populated" % [item, idx + 1])

func test_assign_small_tier_same_bucket_same_item():
    # All funcs in the same bucket should get the same item.
    var funcs: Array = []
    # Find 5 canonicals that all hash to the same bucket.
    var bucket_groups: Dictionary = {}
    for i in range(2000):
        var c = "samebucket_%d" % i
        var b = FurnitureFrequency._bucket_id(c)
        if not bucket_groups.has(b):
            bucket_groups[b] = []
        bucket_groups[b].append(c)
        if bucket_groups[b].size() >= 5:
            for canon in bucket_groups[b]:
                funcs.append({"canonical": canon, "bytes": 100})
            break
    assert_eq(funcs.size(), 5)
    var assignment = FurnitureFrequency._assign_small_tier(funcs)
    var first_item = assignment[funcs[0].canonical]
    for f in funcs:
        assert_eq(assignment[f.canonical], first_item, "same bucket → same item")

func test_assign_small_tier_empty():
    var assignment = FurnitureFrequency._assign_small_tier([])
    assert_eq(assignment, {})

func test_assign_big_tier_deterministic():
    var funcs = [{"canonical": "src/big.ts::a", "bytes": 9999}]
    var a = FurnitureFrequency._assign_big_tier(funcs)
    var b = FurnitureFrequency._assign_big_tier(funcs)
    assert_eq(a["src/big.ts::a"], b["src/big.ts::a"])

func test_assign_big_tier_uses_pool():
    var funcs = []
    for i in range(50):
        funcs.append({"canonical": "big_%d" % i, "bytes": 9999})
    var assignment = FurnitureFrequency._assign_big_tier(funcs)
    for f in funcs:
        assert_true(FurnitureFrequency.BIG_TIER_POOL.has(assignment[f.canonical]),
            "item '%s' not in BIG_TIER_POOL" % assignment[f.canonical])

func test_assign_big_tier_distribution_spreads():
    var funcs = []
    for i in range(200):
        funcs.append({"canonical": "spread_%d" % i, "bytes": 9999})
    var assignment = FurnitureFrequency._assign_big_tier(funcs)
    var seen: Dictionary = {}
    for f in funcs:
        seen[assignment[f.canonical]] = true
    assert_true(seen.size() >= 8, "expected >= 8 distinct big-tier items, got %d" % seen.size())

func test_assign_big_tier_empty():
    assert_eq(FurnitureFrequency._assign_big_tier([]), {})

func test_assign_for_scene_combines_tiers():
    var funcs = []
    for i in range(20):
        funcs.append({"canonical": "f_%d" % i, "bytes": i})
    # Threshold 90% → top 10% (2 functions) big-tier.
    var assignment = FurnitureFrequency.assign_for_scene(funcs, 90.0)
    var big_count = 0; var small_count = 0
    for c in assignment:
        if assignment[c].tier == "big":
            big_count += 1
        elif assignment[c].tier == "small":
            small_count += 1
    assert_eq(big_count, 2)
    assert_eq(small_count, 18)
    # Big-tier items come from BIG_TIER_POOL.
    for c in assignment:
        if assignment[c].tier == "big":
            assert_true(FurnitureFrequency.BIG_TIER_POOL.has(assignment[c].item_name))
        else:
            assert_true(FurnitureFrequency.SMALL_TIER_PRIORITY.has(assignment[c].item_name))

func test_assign_for_scene_per_scene_independence():
    # Same canonical may get different items in different scenes — bucket
    # population determines rank, which differs per scene.
    var scene_a = []
    var scene_b = []
    for i in range(50):
        var c = "shared_%d" % i
        scene_a.append({"canonical": c, "bytes": 100})
    for i in range(10):  # different population → potentially different ranks
        var c = "shared_%d" % i
        scene_b.append({"canonical": c, "bytes": 100})
    var ass_a = FurnitureFrequency.assign_for_scene(scene_a, 100.0)  # all small-tier
    var ass_b = FurnitureFrequency.assign_for_scene(scene_b, 100.0)
    # Both should have all 50 / 10 functions assigned.
    assert_eq(ass_a.size(), 50)
    assert_eq(ass_b.size(), 10)

func test_assign_for_scene_empty():
    assert_eq(FurnitureFrequency.assign_for_scene([], 90.0), {})
