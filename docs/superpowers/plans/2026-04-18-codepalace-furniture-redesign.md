# Furniture System Redesign Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the hash → (family, bin) → item rule with a two-tier system: above a tunable percentile threshold, functions become showpiece "obstacles"; below, functions land in 13 hash-driven buckets, ranked by population per-scene, then assigned items by walking a real-house-frequency-ordered priority list.

**Architecture:** New `FurnitureFrequency.gd` module computes a scene-wide `canonical → {tier, item_name}` assignment map. `FurnitureTraits` rewritten to take `item_name` instead of `bin`. `FurnitureLayout` and `FurnitureGrouping` rewired to consume the assignment, with composability rules expanded to per-anchor capacities and per-satellite host whitelists. Bins disappear entirely. Two new HUD dials, one removed.

**Tech Stack:** Godot 4.3 / GDScript, GUT test framework. Existing `BoxTraits` provides the SHA-256 slot hash.

**Spec:** `docs/superpowers/specs/2026-04-18-codepalace-furniture-redesign-design.md`.

---

## File Structure

**New:**
- `phase2/scripts/FurnitureFrequency.gd` — pure-functions module. Responsibilities: bucket_id hashing, threshold splitting, small-tier rank funnel, big-tier hash-pick, public `assign_for_scene` orchestrator.
- `phase2/tests/test_furniture_frequency.gd` — GUT tests for the new module.

**Rewritten / heavily modified:**
- `phase2/scripts/FurnitureTraits.gd` — signature change: `traits_for(canonical, item_name, called)` (no more `bin`). New `ITEM_TO_FAMILY` lookup. Color/material/wear slots stay.
- `phase2/scripts/FurnitureLayout.gd` — `compute_bin_map` deleted; `ASPECTS` extended; `PLANT_ITEMS` renamed `TABLETOP_ITEMS` and shrunk; `_COMPOSITE_SIDE_ALLOC` expanded to 11 anchors with new schema; `_composite_chair_positions` renamed to `_composite_satellite_positions` and generalized; `_place_composite` extended to register Surface satellites as unclaimed tables.
- `phase2/scripts/FurnitureGrouping.gd` — `CHAIR_ITEMS` constant replaced by `HOST_WHITELIST` + `CAPACITY` tables; tier-assignment algorithm rewritten as greedy-best-anchor across kin members; `bin_map` parameter replaced by assignment map.
- `phase2/scripts/PalaceRenderer.gd` — call `FurnitureFrequency.assign_for_scene`, thread map through; delete `_function_bin_map` / `_size_alpha`; add `_large_threshold` + `_small_tier_size_variation` + their HUD dials + handlers; remove `size α` dial.

**Modified test files:**
- `phase2/tests/test_furniture_layout.gd` — delete bin-map tests; update `_layout_via_groups` helper signature; rewrite chair-position tests for the generalized satellite-position helper.
- `phase2/tests/test_furniture_grouping.gd` — drop bin-based test setup; new tests for HOST_WHITELIST enforcement, dual-role item one-role-only behavior, multi-anchor composability.
- `phase2/tests/test_furniture_traits.gd` — rewrite for new signature.

**Untouched:**
- `phase2/scripts/FurnitureMesh.gd` — `build_placeholder` is item-name-agnostic (dispatches by family color + dims). New items render automatically once added to `ASPECTS` and `ITEM_TO_FAMILY`.
- Scene.json schema and analyzer.
- `FurnitureLayout.compute_calibration`, `_place_scatter`, `_place_cluster`, `_rect_collides`, `_seeds_from_canonical`.
- `FurnitureGrouping.group_room` partition logic (file-kin > dir-kin).

---

## Data Shapes

Pin these exactly across tasks.

```gdscript
# Output of FurnitureFrequency.assign_for_scene:
Assignment = Dictionary  # canonical: String → {tier: String, item_name: String}
# tier ∈ {"small", "big"}; item_name from spec §3.4 or §4.2.

# Member (enriched function in FurnitureGrouping):
Member = {
    canonical: String,
    bytes: int,
    called: bool,
    family: String,        # "Seating" | "Surface" | "Storage" | "Accent"
    item_name: String,     # e.g. "dining-chair"
    tier: String,          # "small" | "big"
    size_modulation: float,
}
# bin field is GONE.

# Group (output of FurnitureGrouping.group_room):
Group = {
    tier: String,          # "composite" | "cluster" | "scatter"
    kinship: String,       # "file" | "dir" | "none"
    anchor: Member,
    satellites: Array,     # of Member; [] for scatter
}
# Same as today's Group shape.

# Entry (output of FurnitureLayout.layout_room):
Entry = {
    position: Vector3,
    yaw: float,
    dims: Vector3,
    footprint: Vector2,
    canonical: String,
    traits_input: String,
    called: bool,
    on_host: bool,
    composite_id: String,  # optional; present iff member of a composite
}
# Same as today's Entry shape.
```

---

## Vocabulary Constants (referenced by multiple tasks)

```gdscript
# Small-tier priority list (FurnitureFrequency.PRIORITY_LIST).
const SMALL_TIER_PRIORITY := [
    "dining-chair",
    "plant-pot",
    "book-stack",
    "magazine-stack",
    "lamp",
    "vase",
    "picture-frame",
    "side-table",
    "coffee-table",
    "nightstand",
    "desk",
    "bookshelf",
    "floor-plant",
]  # 13 items, rank 1..13.

# Big-tier showpiece pool (FurnitureFrequency.BIG_TIER_POOL), indexed by slot[2] % 13.
const BIG_TIER_POOL := [
    "regular-table",      # 0
    "dinner-table",       # 1
    "palace-long-table",  # 2
    "couch",              # 3
    "single-bed",         # 4
    "twin-bed",           # 5
    "dresser",            # 6
    "chest-of-drawers",   # 7
    "wardrobe",           # 8
    "armoire",            # 9
    "mannequin",          # 10
    "suit-of-armor",      # 11
    "sculpture",          # 12
]

# Item → family lookup (FurnitureTraits.ITEM_TO_FAMILY).
const ITEM_TO_FAMILY := {
    # Seating
    "dining-chair": "Seating",
    "couch": "Seating",
    "single-bed": "Seating",
    "twin-bed": "Seating",
    # Surface
    "side-table": "Surface",
    "coffee-table": "Surface",
    "desk": "Surface",
    "regular-table": "Surface",
    "dinner-table": "Surface",
    "palace-long-table": "Surface",
    # Storage
    "book-stack": "Storage",
    "magazine-stack": "Storage",
    "nightstand": "Storage",
    "bookshelf": "Storage",
    "dresser": "Storage",
    "chest-of-drawers": "Storage",
    "wardrobe": "Storage",
    "armoire": "Storage",
    # Accent
    "plant-pot": "Accent",
    "vase": "Accent",
    "lamp": "Accent",
    "picture-frame": "Accent",
    "floor-plant": "Accent",
    "mannequin": "Accent",
    "suit-of-armor": "Accent",
    "sculpture": "Accent",
}
# 26 items total (13 small + 13 big).
```

---

## Task 1: FurnitureFrequency — bucket_id helper

**Files:**
- Create: `phase2/scripts/FurnitureFrequency.gd`
- Create: `phase2/tests/test_furniture_frequency.gd`

- [ ] **Step 1: Write failing tests**

Create `phase2/tests/test_furniture_frequency.gd`:

```gdscript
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
```

- [ ] **Step 2: Run tests to verify they fail**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
    -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
```

Expected: failures because `FurnitureFrequency.gd` doesn't exist (preload returns null → all tests skipped/failed).

- [ ] **Step 3: Implement minimal module**

Create `phase2/scripts/FurnitureFrequency.gd`:

```gdscript
# Phase 2.6 furniture identity assignment.
# Maps each function (by canonical) to a tier ("small"|"big") and item_name.
# Pure functions; no Godot nodes.
extends RefCounted

const _BoxTraits = preload("res://scripts/BoxTraits.gd")

# (slot[0] * 16 + slot[1]) % 13. Spec §3.1.
static func _bucket_id(canonical: String) -> int:
    var bt := _BoxTraits.new()
    var slots: Array = bt.traits_slots(canonical)
    return (int(slots[0]) * 16 + int(slots[1])) % 13
```

- [ ] **Step 4: Run tests to verify they pass**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
    -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
```

Expected: 3 new tests pass; existing tests unchanged.

- [ ] **Step 5: Commit**

```bash
cd /home/mwaddip/projects/codepalace
git add phase2/scripts/FurnitureFrequency.gd phase2/tests/test_furniture_frequency.gd
git commit -m "$(cat <<'EOF'
phase2: FurnitureFrequency — bucket_id helper

Hash-driven bucket assignment via (slot[0] * 16 + slot[1]) % 13.
Deterministic per canonical, spreads across 13 buckets with low
modulo bias.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 2: FurnitureFrequency — threshold split

**Files:**
- Modify: `phase2/scripts/FurnitureFrequency.gd` — add `_split_by_threshold`.
- Modify: `phase2/tests/test_furniture_frequency.gd`.

- [ ] **Step 1: Write failing tests**

Append to `phase2/tests/test_furniture_frequency.gd`:

```gdscript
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
```

- [ ] **Step 2: Run tests to verify they fail**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
    -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
```

Expected: parse error or test failures because `_split_by_threshold` doesn't exist.

- [ ] **Step 3: Implement**

Append to `phase2/scripts/FurnitureFrequency.gd`:

```gdscript
# Splits unique_funcs into big-tier (rank >= percentile) and small-tier (rank < percentile).
# Tied bytes share the lowest rank, so equal-bytes functions classify together.
# Returns {"big": Array, "small": Array}.
static func _split_by_threshold(unique_funcs: Array, percentile: float) -> Dictionary:
    var out := {"big": [], "small": []}
    if unique_funcs.is_empty():
        return out
    var sorted = unique_funcs.duplicate()
    sorted.sort_custom(func(a, b): return a.bytes < b.bytes)
    var n: int = sorted.size()
    # Lowest rank per byte value.
    var first_idx: Dictionary = {}
    for i in range(n):
        var b: int = int(sorted[i].bytes)
        if not first_idx.has(b):
            first_idx[b] = i
    for f in sorted:
        var rank: int = int(first_idx[int(f.bytes)])
        var pct: float = (float(rank) / float(n)) * 100.0
        if pct >= percentile:
            out.big.append(f)
        else:
            out.small.append(f)
    return out
```

- [ ] **Step 4: Run tests to verify they pass**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
    -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
```

Expected: all 5 new tests pass.

- [ ] **Step 5: Commit**

```bash
git add phase2/scripts/FurnitureFrequency.gd phase2/tests/test_furniture_frequency.gd
git commit -m "$(cat <<'EOF'
phase2: FurnitureFrequency — threshold split

Splits unique_funcs into big-tier (rank >= percentile) and small-tier.
Ties share the lowest rank so equal-bytes functions classify
together. Edge cases: 0 → all big, 100 → all small.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 3: FurnitureFrequency — small-tier rank funnel

**Files:**
- Modify: `phase2/scripts/FurnitureFrequency.gd` — add `SMALL_TIER_PRIORITY`, `_assign_small_tier`.
- Modify: `phase2/tests/test_furniture_frequency.gd`.

- [ ] **Step 1: Write failing tests**

Append to `phase2/tests/test_furniture_frequency.gd`:

```gdscript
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
```

- [ ] **Step 2: Run tests to verify they fail**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
    -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
```

Expected: failures — `SMALL_TIER_PRIORITY` and `_assign_small_tier` don't exist yet.

- [ ] **Step 3: Implement**

Append to `phase2/scripts/FurnitureFrequency.gd`:

```gdscript
# Spec §3.4 — small-tier priority list, rank 1 = top of list.
const SMALL_TIER_PRIORITY := [
    "dining-chair",
    "plant-pot",
    "book-stack",
    "magazine-stack",
    "lamp",
    "vase",
    "picture-frame",
    "side-table",
    "coffee-table",
    "nightstand",
    "desk",
    "bookshelf",
    "floor-plant",
]

# Builds canonical → item_name map using the bucket-rank funnel (spec §3.2-§3.6).
static func _assign_small_tier(small_funcs: Array) -> Dictionary:
    var out: Dictionary = {}
    if small_funcs.is_empty():
        return out
    # Step §3.2 — compute bucket populations.
    var bucket_pop: Dictionary = {}
    for f in small_funcs:
        var b: int = _bucket_id(f.canonical)
        bucket_pop[b] = bucket_pop.get(b, 0) + 1
    # Step §3.3 — rank buckets desc by population, tiebreak by bucket_id asc.
    var ranked: Array = bucket_pop.keys()
    ranked.sort_custom(func(a, b):
        if bucket_pop[a] != bucket_pop[b]:
            return bucket_pop[a] > bucket_pop[b]
        return a < b
    )
    # Step §3.4 — map ranks to priority items.
    var bucket_to_item: Dictionary = {}
    for i in range(ranked.size()):
        if i >= SMALL_TIER_PRIORITY.size():
            break  # underflow safety; can't happen if bucket count <= priority count.
        bucket_to_item[ranked[i]] = SMALL_TIER_PRIORITY[i]
    # Step §3.6 — per-function lookup.
    for f in small_funcs:
        var b: int = _bucket_id(f.canonical)
        if bucket_to_item.has(b):
            out[f.canonical] = bucket_to_item[b]
    return out
```

- [ ] **Step 4: Run tests to verify they pass**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
    -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
```

Expected: all 4 new tests pass.

- [ ] **Step 5: Commit**

```bash
git add phase2/scripts/FurnitureFrequency.gd phase2/tests/test_furniture_frequency.gd
git commit -m "$(cat <<'EOF'
phase2: FurnitureFrequency — small-tier rank funnel

Counts bucket populations per scene, ranks buckets descending,
walks SMALL_TIER_PRIORITY in rank order. Underflow tail-drop:
only top-K priority items appear when K buckets are populated.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 4: FurnitureFrequency — big-tier hash-pick

**Files:**
- Modify: `phase2/scripts/FurnitureFrequency.gd` — add `BIG_TIER_POOL`, `_assign_big_tier`.
- Modify: `phase2/tests/test_furniture_frequency.gd`.

- [ ] **Step 1: Write failing tests**

Append to `phase2/tests/test_furniture_frequency.gd`:

```gdscript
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
```

- [ ] **Step 2: Run tests to verify they fail**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
    -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
```

Expected: failures — `BIG_TIER_POOL` and `_assign_big_tier` don't exist.

- [ ] **Step 3: Implement**

Append to `phase2/scripts/FurnitureFrequency.gd`:

```gdscript
# Spec §4.2 — big-tier showpiece pool, indexed by slot[2] % 13.
const BIG_TIER_POOL := [
    "regular-table",
    "dinner-table",
    "palace-long-table",
    "couch",
    "single-bed",
    "twin-bed",
    "dresser",
    "chest-of-drawers",
    "wardrobe",
    "armoire",
    "mannequin",
    "suit-of-armor",
    "sculpture",
]

static func _assign_big_tier(big_funcs: Array) -> Dictionary:
    var out: Dictionary = {}
    if big_funcs.is_empty():
        return out
    var bt := _BoxTraits.new()
    for f in big_funcs:
        var slots: Array = bt.traits_slots(f.canonical)
        var idx: int = int(slots[2]) % BIG_TIER_POOL.size()
        out[f.canonical] = BIG_TIER_POOL[idx]
    return out
```

- [ ] **Step 4: Run tests to verify they pass**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
    -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
```

Expected: all 4 new tests pass.

- [ ] **Step 5: Commit**

```bash
git add phase2/scripts/FurnitureFrequency.gd phase2/tests/test_furniture_frequency.gd
git commit -m "$(cat <<'EOF'
phase2: FurnitureFrequency — big-tier hash-pick

Uses slot[2] % 13 as showpiece index into the fixed BIG_TIER_POOL.
Independent of small-tier bucket distribution (which uses slot[0],
slot[1]).

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 5: FurnitureFrequency — public assign_for_scene orchestrator

**Files:**
- Modify: `phase2/scripts/FurnitureFrequency.gd` — add `assign_for_scene`.
- Modify: `phase2/tests/test_furniture_frequency.gd`.

- [ ] **Step 1: Write failing tests**

Append to `phase2/tests/test_furniture_frequency.gd`:

```gdscript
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
```

- [ ] **Step 2: Run tests to verify they fail**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
    -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
```

Expected: failures — `assign_for_scene` doesn't exist.

- [ ] **Step 3: Implement**

Append to `phase2/scripts/FurnitureFrequency.gd`:

```gdscript
# Public entry: assign_for_scene(unique_funcs, threshold_percentile)
# Returns Dictionary[canonical: String] → {tier: "big"|"small", item_name: String}.
# Spec §3, §4.
static func assign_for_scene(unique_funcs: Array, threshold_percentile: float) -> Dictionary:
    var out: Dictionary = {}
    if unique_funcs.is_empty():
        return out
    var split: Dictionary = _split_by_threshold(unique_funcs, threshold_percentile)
    var big_assignment: Dictionary = _assign_big_tier(split.big)
    var small_assignment: Dictionary = _assign_small_tier(split.small)
    for f in split.big:
        out[f.canonical] = {"tier": "big", "item_name": big_assignment[f.canonical]}
    for f in split.small:
        if small_assignment.has(f.canonical):
            out[f.canonical] = {"tier": "small", "item_name": small_assignment[f.canonical]}
    return out
```

- [ ] **Step 4: Run tests to verify they pass**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
    -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
```

Expected: all 3 new tests pass; `FurnitureFrequency` is complete.

- [ ] **Step 5: Commit**

```bash
git add phase2/scripts/FurnitureFrequency.gd phase2/tests/test_furniture_frequency.gd
git commit -m "$(cat <<'EOF'
phase2: FurnitureFrequency — public assign_for_scene orchestrator

Combines threshold split, big-tier hash-pick, and small-tier rank
funnel into the public entry. Returns canonical → {tier, item_name}
covering every input function.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 6: FurnitureTraits — rewrite for item_name input

**Files:**
- Rewrite: `phase2/scripts/FurnitureTraits.gd`.
- Rewrite: `phase2/tests/test_furniture_traits.gd`.

- [ ] **Step 1: Write the new tests (replacing existing)**

Overwrite `phase2/tests/test_furniture_traits.gd` with:

```gdscript
extends GutTest

const FurnitureTraits = preload("res://scripts/FurnitureTraits.gd")

func test_traits_for_returns_family_from_item():
    var t = FurnitureTraits.traits_for("any_canonical", "dining-chair", true)
    assert_eq(t.family, "Seating")
    var t2 = FurnitureTraits.traits_for("any_canonical", "vase", true)
    assert_eq(t2.family, "Accent")
    var t3 = FurnitureTraits.traits_for("any_canonical", "bookshelf", true)
    assert_eq(t3.family, "Storage")
    var t4 = FurnitureTraits.traits_for("any_canonical", "dinner-table", true)
    assert_eq(t4.family, "Surface")

func test_traits_for_includes_item_name():
    var t = FurnitureTraits.traits_for("c", "lamp", true)
    assert_eq(t.item_name, "lamp")

func test_traits_for_color_material_wear_hash_driven():
    var t1 = FurnitureTraits.traits_for("canonical_a", "vase", true)
    var t2 = FurnitureTraits.traits_for("canonical_a", "vase", true)
    # Same canonical → same color, material, wear (deterministic).
    assert_eq(t1.primary_color, t2.primary_color)
    assert_eq(t1.material, t2.material)
    assert_eq(t1.wear, t2.wear)

func test_traits_for_uncalled_marks_abandoned():
    var t = FurnitureTraits.traits_for("c", "vase", false)
    assert_eq(t.wear, "abandoned")

func test_traits_for_size_modulation_in_range():
    var t = FurnitureTraits.traits_for("canon", "lamp", true)
    assert_true(t.size_modulation >= 0.9 and t.size_modulation <= 1.1)

func test_traits_for_unknown_item_falls_back_to_seating():
    # Defensive: an item not in ITEM_TO_FAMILY should not crash.
    var t = FurnitureTraits.traits_for("c", "nonexistent-item", true)
    assert_true(t.has("family"))

func test_item_to_family_covers_all_26_items():
    # Sanity: all small-tier and big-tier items resolve.
    var SMALL = ["dining-chair", "plant-pot", "book-stack", "magazine-stack", "lamp",
                 "vase", "picture-frame", "side-table", "coffee-table", "nightstand",
                 "desk", "bookshelf", "floor-plant"]
    var BIG = ["regular-table", "dinner-table", "palace-long-table", "couch",
               "single-bed", "twin-bed", "dresser", "chest-of-drawers", "wardrobe",
               "armoire", "mannequin", "suit-of-armor", "sculpture"]
    for item in SMALL + BIG:
        assert_true(FurnitureTraits.ITEM_TO_FAMILY.has(item),
            "item '%s' missing from ITEM_TO_FAMILY" % item)
```

- [ ] **Step 2: Run tests to verify they fail**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
    -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
```

Expected: tests fail because the new signature doesn't exist (current `traits_for` takes `bin: int`, not `item_name: String`).

- [ ] **Step 3: Rewrite `FurnitureTraits.gd`**

Overwrite `phase2/scripts/FurnitureTraits.gd` with:

```gdscript
# Phase 2.6 furniture trait derivation. Item-name-driven (was bin-driven).
# Family is implicit per item via ITEM_TO_FAMILY lookup. Color/material/wear
# remain hash-driven via BoxTraits slot lookup.
extends RefCounted

const _BoxTraits = preload("res://scripts/BoxTraits.gd")

const FAMILIES := ["Seating", "Surface", "Storage", "Accent"]

# Spec §4.3 — item_name → family lookup. 26 items (13 small + 13 big tier).
const ITEM_TO_FAMILY := {
    # Seating
    "dining-chair": "Seating",
    "couch": "Seating",
    "single-bed": "Seating",
    "twin-bed": "Seating",
    # Surface
    "side-table": "Surface",
    "coffee-table": "Surface",
    "desk": "Surface",
    "regular-table": "Surface",
    "dinner-table": "Surface",
    "palace-long-table": "Surface",
    # Storage
    "book-stack": "Storage",
    "magazine-stack": "Storage",
    "nightstand": "Storage",
    "bookshelf": "Storage",
    "dresser": "Storage",
    "chest-of-drawers": "Storage",
    "wardrobe": "Storage",
    "armoire": "Storage",
    # Accent
    "plant-pot": "Accent",
    "vase": "Accent",
    "lamp": "Accent",
    "picture-frame": "Accent",
    "floor-plant": "Accent",
    "mannequin": "Accent",
    "suit-of-armor": "Accent",
    "sculpture": "Accent",
}

# 16-entry palettes (slot-indexed).
const PALETTE_PRIMARY_COLOR := [
    "#c49a6c", "#a0734a", "#8b5a2b", "#6b3f1d",
    "#d9b48a", "#b08968", "#8c6a4b", "#5c3a21",
    "#e4c79a", "#c0a27a", "#99815f", "#705539",
    "#eed5b5", "#cfb391", "#a88d6b", "#7d5d3c",
]
const PALETTE_MATERIAL := [
    "oak-light", "oak-dark", "walnut", "mahogany",
    "pine", "beech", "painted-cream", "painted-white",
    "painted-black", "lacquer-red", "wicker", "leather-brown",
    "leather-black", "steel", "brass", "marble",
]
const PALETTE_ACCENT_COLOR := [
    "#5c3a21", "#8b5a2b", "#c49a6c", "#e4c79a",
    "#2d4a2d", "#4d6a4d", "#7a5858", "#9c7a7a",
    "#1f2e4a", "#3d5070", "#c79a6b", "#f3d9a8",
    "#3a1f1f", "#5c3535", "#2a4040", "#4d6660",
]
const PALETTE_WEAR := [
    "pristine", "pristine-shiny", "lightly-scuffed", "lightly-scuffed-pale",
    "lived-in", "lived-in-faded", "worn-edges", "worn-corners",
    "patina", "patina-dark", "faded-uniform", "faded-mottled",
    "water-stained", "ring-stained", "scratched", "polished-worn",
]
const FAMILY_BASE_COLOR := {
    "Seating": "#c49a6c",
    "Surface": "#8b5a2b",
    "Storage": "#5c3a21",
    "Accent":  "#7a8866",
}

# Given canonical + item_name + called, return resolved trait dict.
# Family derives from item; color/material/wear derive from canonical hash.
static func traits_for(canonical: String, item_name: String, called: bool) -> Dictionary:
    var bt := _BoxTraits.new()
    var slots: Array = bt.traits_slots(canonical)
    var family: String = ITEM_TO_FAMILY.get(item_name, "Seating")
    var primary_color: String = PALETTE_PRIMARY_COLOR[int(slots[1])]
    var material: String = PALETTE_MATERIAL[int(slots[2])]
    var accent_color: String = PALETTE_ACCENT_COLOR[int(slots[3])]
    var subtype_index: int = int(slots[4])
    var size_modulation: float = 0.9 + 0.2 * (float(slots[5]) / 15.0)
    var wear: String = "abandoned" if not called else PALETTE_WEAR[int(slots[6])]
    return {
        "family": family,
        "item_name": item_name,
        "primary_color": primary_color,
        "material": material,
        "accent_color": accent_color,
        "subtype_index": subtype_index,
        "size_modulation": size_modulation,
        "wear": wear,
    }
```

- [ ] **Step 4: Run new traits tests**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
    -s addons/gut/gut_cmdln.gd -gdir=res://tests/test_furniture_traits.gd -gexit
```

Expected: all 7 new tests pass.

Then run the full suite:

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
    -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
```

Expected: many failures elsewhere (FurnitureGrouping uses old `traits_for(canonical, bin, called)` signature; FurnitureLayout's enrichment uses bin too). These get fixed in subsequent tasks. For now, traits tests should pass.

- [ ] **Step 5: Commit**

```bash
git add phase2/scripts/FurnitureTraits.gd phase2/tests/test_furniture_traits.gd
git commit -m "$(cat <<'EOF'
phase2: FurnitureTraits — rewrite for item_name input

Signature changes from traits_for(canonical, bin, called) to
traits_for(canonical, item_name, called). Family derives from item
via ITEM_TO_FAMILY lookup (26 items: 13 small + 13 big-tier).
Color/material/wear remain hash-driven.

Downstream consumers in FurnitureGrouping + FurnitureLayout fail
this commit; they're fixed in tasks 7-11.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 7: FurnitureLayout — ASPECTS expansion + delete bin code + TABLETOP_ITEMS

**Files:**
- Modify: `phase2/scripts/FurnitureLayout.gd`.
- Modify: `phase2/tests/test_furniture_layout.gd`.

- [ ] **Step 1: Update tests (delete bin tests, update plant test)**

In `phase2/tests/test_furniture_layout.gd`:

Delete these tests entirely:
- `test_bin_map_monotonic_in_bytes`
- `test_bin_map_alpha_1_gives_sextiles`
- `test_bin_map_alpha_high_compresses_to_low_bins`
- `test_bin_map_empty`
- `test_bin_map_single_function`
- `test_bin_map_identical_bytes_all_bin_zero`

The `test_plants_attract_to_tables` test currently uses `FurnitureTraits.traits_for(c, bin, true)` — needs migration but that comes in later tasks. For Task 7, just leave a TODO marker (we'll fix in Task 11):

Find the existing `test_plants_attract_to_tables` and replace with this stub (will be fully rewritten in Task 11):

```gdscript
func test_plants_attract_to_tables():
    pending("rewrites in Task 11 — needs assignment-map-aware setup")
```

(Use GUT's `pending()` to mark a test as pending without failing the suite.)

- [ ] **Step 2: Delete `compute_bin_map` from `FurnitureLayout.gd`**

In `phase2/scripts/FurnitureLayout.gd`, delete lines 6-39 (the entire "Unit A — Size-bin calibration" section including the comment block and the `compute_bin_map` function).

- [ ] **Step 3: Add 7 new items to `ASPECTS`**

In `phase2/scripts/FurnitureLayout.gd`, find `const ASPECTS := { ... }` and add these entries (anywhere within the dict, but stylistically grouped by type):

```gdscript
const ASPECTS := {
    "folding-chair":      Vector3(0.6, 2.8, 0.6),
    "dining-chair":       Vector3(0.7, 2.0, 0.7),
    "armchair":           Vector3(1.2, 1.3, 1.1),
    "couch":              Vector3(2.5, 0.8, 1.0),
    "single-bed":         Vector3(1.0, 0.5, 2.1),
    "twin-bed":           Vector3(1.4, 0.5, 2.1),
    "small-round-table":  Vector3(1.0, 1.0, 1.0),
    "side-table":         Vector3(0.8, 1.6, 0.8),
    "regular-table":      Vector3(1.6, 0.6, 1.1),
    "desk":               Vector3(1.8, 0.6, 1.0),
    "dinner-table":       Vector3(2.5, 0.4, 1.1),
    "palace-long-table":  Vector3(4.0, 0.3, 1.0),
    "magazine-rack":      Vector3(0.7, 2.0, 0.7),
    "nightstand":         Vector3(0.7, 1.8, 0.8),
    "chest-of-drawers":   Vector3(1.2, 1.1, 0.8),
    "dresser":            Vector3(1.6, 0.8, 0.9),
    "armoire":            Vector3(1.3, 1.2, 0.8),
    "wardrobe":           Vector3(1.4, 1.0, 0.8),
    "plant-pot":          Vector3(0.8, 1.6, 0.8),
    "potted-plant":       Vector3(1.0, 1.0, 1.0),
    "floor-plant":        Vector3(1.0, 1.0, 1.0),
    "mannequin":          Vector3(0.5, 4.0, 0.5),
    "suit-of-armor":      Vector3(0.7, 2.9, 0.7),
    "sculpture":          Vector3(1.2, 1.2, 1.2),
    # New items for phase 2.6 redesign:
    "vase":               Vector3(0.4, 0.8, 0.4),
    "lamp":               Vector3(0.4, 1.6, 0.4),
    "magazine-stack":     Vector3(0.6, 0.4, 0.4),
    "book-stack":         Vector3(0.5, 0.6, 0.4),
    "picture-frame":      Vector3(0.6, 0.8, 0.1),
    "coffee-table":       Vector3(1.4, 0.5, 0.9),
    "bookshelf":          Vector3(1.0, 2.5, 0.4),
}
```

- [ ] **Step 4: Rename `PLANT_ITEMS` → `TABLETOP_ITEMS` and update content**

Find:
```gdscript
const PLANT_ITEMS := ["plant-pot", "potted-plant", "floor-plant"]

static func _is_plant_item(item_name: String) -> bool:
    return PLANT_ITEMS.has(item_name)
```

Replace with:
```gdscript
# Items that attract to tabletops via the post-pass instead of scattering.
# floor-plant is standalone (always scatters); potted-plant gone in 2.6.
const TABLETOP_ITEMS := ["plant-pot", "vase"]

static func _is_tabletop_item(item_name: String) -> bool:
    return TABLETOP_ITEMS.has(item_name)
```

Find every other use of `_is_plant_item` in the file and replace with `_is_tabletop_item`. (There should be 3-4 call sites.)

- [ ] **Step 5: Run tests**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
    -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
```

Expected: layout tests pass except for those failing on grouping/enrichment (which still use old bin-based traits_for). Frequency tests + traits tests still pass. Bin-map tests are gone.

- [ ] **Step 6: Commit**

```bash
git add phase2/scripts/FurnitureLayout.gd phase2/tests/test_furniture_layout.gd
git commit -m "$(cat <<'EOF'
phase2: FurnitureLayout — ASPECTS expansion + delete bin code

Adds 7 new item aspects (vase, lamp, magazine-stack, book-stack,
picture-frame, coffee-table, bookshelf). Deletes compute_bin_map
and its tests. Renames PLANT_ITEMS → TABLETOP_ITEMS (now just
[plant-pot, vase]; floor-plant standalone, potted-plant gone).

Test_plants_attract_to_tables marked pending — rewrites in Task 11.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 8: FurnitureGrouping — HOST_WHITELIST + CAPACITY constants + assignment plumbing

**Files:**
- Modify: `phase2/scripts/FurnitureGrouping.gd` — replace `CHAIR_ITEMS`/`COMPOSITE_*` with new tables; change `group_room` signature to take assignment instead of bin_map; rewrite `_enrich`.
- Modify: `phase2/tests/test_furniture_grouping.gd` — port helpers to new signatures.

- [ ] **Step 1: Write the new constant + signature tests**

Insert near the top of `phase2/tests/test_furniture_grouping.gd`, replacing the helper area:

```gdscript
extends GutTest

const FurnitureGrouping = preload("res://scripts/FurnitureGrouping.gd")
const FT = preload("res://scripts/FurnitureTraits.gd")

func _build_assignment(funcs: Array, item_overrides: Dictionary = {}) -> Dictionary:
    # Builds a synthetic assignment map: defaults to "dining-chair"/"small"
    # but specific canonicals can be overridden.
    var out: Dictionary = {}
    for f in funcs:
        var canonical: String = f.canonical
        if item_overrides.has(canonical):
            var ov = item_overrides[canonical]
            out[canonical] = {"tier": ov.get("tier", "small"), "item_name": ov.item_name}
        else:
            out[canonical] = {"tier": "small", "item_name": "dining-chair"}
    return out

func test_host_whitelist_constant_present():
    assert_true(FurnitureGrouping.HOST_WHITELIST.has("dining-chair"))
    assert_true(FurnitureGrouping.HOST_WHITELIST["dining-chair"].has("dinner-table"))
    assert_true(FurnitureGrouping.HOST_WHITELIST["plant-pot"].has("dinner-table"))
    assert_true(FurnitureGrouping.HOST_WHITELIST["plant-pot"].has("side-table"))

func test_capacity_constant_present():
    assert_true(FurnitureGrouping.CAPACITY.has("dinner-table"))
    assert_eq(FurnitureGrouping.CAPACITY["dinner-table"]["dining-chair"], 6)
    assert_eq(FurnitureGrouping.CAPACITY["palace-long-table"]["plant-pot"], 2)

func test_group_room_takes_assignment_not_bin_map():
    var funcs = [
        {"canonical": "src/x.ts::a", "bytes": 100, "called": true},
    ]
    var assignment = _build_assignment(funcs)
    var groups = FurnitureGrouping.group_room(funcs, assignment)
    assert_eq(groups.size(), 1)
    var m = groups[0].anchor
    assert_eq(m.canonical, "src/x.ts::a")
    assert_eq(m.item_name, "dining-chair")
    assert_eq(m.family, "Seating")
    assert_false(m.has("bin"), "Member should no longer have bin field")
```

Then delete every other test currently in the file (we'll rewrite the meaningful ones in Task 9 once the algorithm is in place). Use a find-and-delete pass to remove everything below `test_group_room_takes_assignment_not_bin_map`.

- [ ] **Step 2: Run tests to verify they fail**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
    -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
```

Expected: failures — `HOST_WHITELIST`, `CAPACITY` don't exist; `group_room` still takes bin_map.

- [ ] **Step 3: Rewrite `FurnitureGrouping.gd` constants and signature**

Replace the current content of `phase2/scripts/FurnitureGrouping.gd` with:

```gdscript
# Phase 2.6 function grouping. Pure functions; no Godot nodes touched.
# Consumes per-room {canonical, bytes, called} + assignment map, emits
# Array[Group]. Composability rules driven by HOST_WHITELIST + CAPACITY tables.
extends RefCounted

const _FurnitureTraits = preload("res://scripts/FurnitureTraits.gd")

# Spec §5.2 — per-satellite host whitelist.
const HOST_WHITELIST := {
    "dining-chair":   ["desk", "regular-table", "dinner-table", "palace-long-table"],
    "plant-pot":      ["side-table", "coffee-table", "nightstand", "desk", "bookshelf",
                       "regular-table", "dinner-table", "palace-long-table"],
    "vase":           ["side-table", "coffee-table", "nightstand", "desk", "bookshelf",
                       "regular-table", "dinner-table", "palace-long-table"],
    "book-stack":     ["bookshelf", "side-table", "nightstand", "coffee-table"],
    "magazine-stack": ["side-table", "coffee-table", "couch"],
    "lamp":           ["side-table", "nightstand", "desk"],
    "picture-frame":  ["side-table", "nightstand"],
    "side-table":     ["couch"],
    "nightstand":     ["single-bed", "twin-bed"],
}

# Spec §5.1 — per-anchor capacity table. Each anchor lists how many of each
# satellite type it can host. Missing keys = 0.
const CAPACITY := {
    "desk":              {"dining-chair": 1, "lamp": 1, "plant-pot": 1, "vase": 1},
    "side-table":        {"vase": 1, "plant-pot": 1, "lamp": 1, "picture-frame": 1, "book-stack": 1},
    "coffee-table":      {"vase": 1, "plant-pot": 1, "magazine-stack": 1, "book-stack": 1},
    "nightstand":        {"lamp": 1, "picture-frame": 1, "plant-pot": 1, "vase": 1, "book-stack": 1},
    "bookshelf":         {"book-stack": 4, "plant-pot": 1, "vase": 1},
    "regular-table":     {"dining-chair": 4, "vase": 1, "plant-pot": 1},
    "dinner-table":      {"dining-chair": 6, "vase": 1, "plant-pot": 1},
    "palace-long-table": {"dining-chair": 10, "vase": 2, "plant-pot": 2},
    "couch":             {"side-table": 1, "magazine-stack": 1},
    "single-bed":        {"nightstand": 1, "lamp": 1},
    "twin-bed":          {"nightstand": 2, "lamp": 2},
}

# Anchor priority for tiebreaking: bigger anchors preferred. Higher number = preferred.
const ANCHOR_PRIORITY := {
    "side-table": 1, "coffee-table": 1, "nightstand": 1, "desk": 1, "bookshelf": 1,
    "couch": 5, "single-bed": 5, "twin-bed": 5,
    "regular-table": 5, "dinner-table": 5, "palace-long-table": 6,
}

# group_room(functions, assignment) -> Array[Group]
# Pre: every fn has {canonical, bytes, called}; assignment covers all canonicals.
# Post: union of anchor + satellites == input functions (lossless, no dups).
static func group_room(functions: Array, assignment: Dictionary) -> Array:
    if functions.is_empty():
        return []
    var members = _enrich(functions, assignment)
    var groups: Array = []

    # Pass 1 — file-kin partition.
    var by_file: Dictionary = {}
    for m in members:
        var key = _file_key(m.canonical)
        if not by_file.has(key):
            by_file[key] = []
        by_file[key].append(m)

    var unassigned: Array = []
    for key in by_file:
        var part: Array = by_file[key]
        if part.size() >= 2:
            groups.append_array(_groups_from_partition(part, "file"))
        else:
            unassigned.append_array(part)

    # Pass 2 — dir-kin partition on leftover singletons.
    var by_dir: Dictionary = {}
    for m in unassigned:
        var key = _dir_key(m.canonical)
        if not by_dir.has(key):
            by_dir[key] = []
        by_dir[key].append(m)

    var still_unassigned: Array = []
    for key in by_dir:
        var part: Array = by_dir[key]
        if part.size() >= 2:
            groups.append_array(_groups_from_partition(part, "dir"))
        else:
            still_unassigned.append_array(part)

    # Pass 3 — scatter singletons.
    for m in still_unassigned:
        groups.append(_scatter_group(m))

    return groups

# -----------------------------------------------------------------------------
# Helpers
# -----------------------------------------------------------------------------

static func _enrich(functions: Array, assignment: Dictionary) -> Array:
    var out: Array = []
    for fn in functions:
        var canonical: String = fn.canonical
        var ass: Dictionary = assignment.get(canonical, {"tier": "small", "item_name": "dining-chair"})
        var item_name: String = ass.item_name
        var tier: String = ass.tier
        var traits: Dictionary = _FurnitureTraits.traits_for(canonical, item_name, bool(fn.called))
        out.append({
            "canonical": canonical,
            "bytes": int(fn.bytes),
            "called": bool(fn.called),
            "family": traits.family,
            "item_name": item_name,
            "tier": tier,
            "size_modulation": float(traits.size_modulation),
        })
    return out

static func _file_key(canonical: String) -> String:
    var idx = canonical.rfind("::")
    return canonical.substr(0, idx) if idx >= 0 else canonical

static func _dir_key(canonical: String) -> String:
    var file_key = _file_key(canonical)
    var idx = file_key.rfind("/")
    return file_key.substr(0, idx) if idx >= 0 else ""

static func _scatter_group(m: Dictionary) -> Dictionary:
    return {
        "tier": "scatter",
        "kinship": "none",
        "anchor": m,
        "satellites": [],
    }

# Stub for Task 8 — emits cluster always. Task 9 adds composite logic.
static func _groups_from_partition(partition: Array, kinship: String) -> Array:
    var part = partition.duplicate()
    part.sort_custom(func(a, b): return a.bytes > b.bytes)
    var top = part[0]
    var sats: Array = []
    for i in range(1, part.size()):
        sats.append(part[i])
    return [{
        "tier": "cluster",
        "kinship": kinship,
        "anchor": top,
        "satellites": sats,
    }]
```

- [ ] **Step 4: Run tests**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
    -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
```

Expected: 4 grouping tests pass. Layout tests still failing (uses old bin_map plumbing — fixed in Task 11). Frequency + traits tests pass.

- [ ] **Step 5: Commit**

```bash
git add phase2/scripts/FurnitureGrouping.gd phase2/tests/test_furniture_grouping.gd
git commit -m "$(cat <<'EOF'
phase2: FurnitureGrouping — assignment + HOST_WHITELIST + CAPACITY

group_room signature takes assignment map (canonical → {tier,
item_name}) instead of bin_map. Enrichment derives family from
ITEM_TO_FAMILY via FurnitureTraits.traits_for. New constants:
HOST_WHITELIST (per-satellite) + CAPACITY (per-anchor + per-
satellite-type) + ANCHOR_PRIORITY (tiebreak).

Tier-assignment algorithm still stub (always cluster) — Task 9
replaces with composite-aware greedy match.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 9: FurnitureGrouping — composite tier algorithm (greedy best-anchor)

**Files:**
- Modify: `phase2/scripts/FurnitureGrouping.gd` — replace `_groups_from_partition` body.
- Modify: `phase2/tests/test_furniture_grouping.gd` — add composite tests.

- [ ] **Step 1: Write failing tests**

Append to `phase2/tests/test_furniture_grouping.gd`:

```gdscript
func test_chair_plus_dinner_table_in_same_file_composes():
    var funcs = [
        {"canonical": "src/x.ts::tbl", "bytes": 5000, "called": true},
        {"canonical": "src/x.ts::ch1", "bytes": 100, "called": true},
        {"canonical": "src/x.ts::ch2", "bytes": 100, "called": true},
    ]
    var assignment = _build_assignment(funcs, {
        "src/x.ts::tbl": {"tier": "big", "item_name": "dinner-table"},
        "src/x.ts::ch1": {"tier": "small", "item_name": "dining-chair"},
        "src/x.ts::ch2": {"tier": "small", "item_name": "dining-chair"},
    })
    var groups = FurnitureGrouping.group_room(funcs, assignment)
    assert_eq(groups.size(), 1)
    assert_eq(groups[0].tier, "composite")
    assert_eq(groups[0].anchor.item_name, "dinner-table")
    assert_eq(groups[0].satellites.size(), 2)

func test_satellite_without_compatible_anchor_clusters():
    # File has 2 chairs but no chair-host (no Surface anchor in whitelist).
    var funcs = [
        {"canonical": "src/y.ts::ch1", "bytes": 100, "called": true},
        {"canonical": "src/y.ts::ch2", "bytes": 100, "called": true},
    ]
    var assignment = _build_assignment(funcs)  # both default to dining-chair
    var groups = FurnitureGrouping.group_room(funcs, assignment)
    assert_eq(groups.size(), 1)
    assert_eq(groups[0].tier, "cluster")

func test_host_whitelist_enforced_lamp_not_on_dinner_table():
    # File has lamp + dinner-table. Lamp's host whitelist excludes dinner-table
    # (it lives on side surfaces only). So no composite forms.
    var funcs = [
        {"canonical": "src/z.ts::lamp", "bytes": 100, "called": true},
        {"canonical": "src/z.ts::tbl", "bytes": 5000, "called": true},
    ]
    var assignment = _build_assignment(funcs, {
        "src/z.ts::lamp": {"tier": "small", "item_name": "lamp"},
        "src/z.ts::tbl": {"tier": "big", "item_name": "dinner-table"},
    })
    var groups = FurnitureGrouping.group_room(funcs, assignment)
    # No composite: dinner-table can't host lamp; lamp can't be hosted by anything else here.
    # Falls back to cluster.
    assert_eq(groups.size(), 1)
    assert_eq(groups[0].tier, "cluster")

func test_couch_plus_side_table_plus_magazine_composites():
    # Couch hosts both side-table and magazine-stack as satellites (2 different types).
    var funcs = [
        {"canonical": "src/lr.ts::couch", "bytes": 5000, "called": true},
        {"canonical": "src/lr.ts::st", "bytes": 100, "called": true},
        {"canonical": "src/lr.ts::ms", "bytes": 100, "called": true},
    ]
    var assignment = _build_assignment(funcs, {
        "src/lr.ts::couch": {"tier": "big", "item_name": "couch"},
        "src/lr.ts::st": {"tier": "small", "item_name": "side-table"},
        "src/lr.ts::ms": {"tier": "small", "item_name": "magazine-stack"},
    })
    var groups = FurnitureGrouping.group_room(funcs, assignment)
    assert_eq(groups.size(), 1)
    assert_eq(groups[0].tier, "composite")
    assert_eq(groups[0].anchor.item_name, "couch")
    assert_eq(groups[0].satellites.size(), 2)

func test_overflow_chairs_scatter():
    # palace-long-table capacity = 10. Feed 12 chairs.
    var funcs = [{"canonical": "src/o.ts::tbl", "bytes": 5000, "called": true}]
    var overrides = {"src/o.ts::tbl": {"tier": "big", "item_name": "palace-long-table"}}
    for i in range(12):
        var c = "src/o.ts::ch_%d" % i
        funcs.append({"canonical": c, "bytes": 100, "called": true})
        overrides[c] = {"tier": "small", "item_name": "dining-chair"}
    var assignment = _build_assignment(funcs, overrides)
    var groups = FurnitureGrouping.group_room(funcs, assignment)
    var composite_count = 0
    var scatter_count = 0
    for g in groups:
        if g.tier == "composite":
            composite_count += 1
            assert_eq(g.satellites.size(), 10)
        elif g.tier == "scatter":
            scatter_count += 1
    assert_eq(composite_count, 1)
    assert_eq(scatter_count, 2)

func test_dual_role_side_table_picks_couch_over_own_satellites():
    # File has couch + side-table + vase.
    # side-table is dual-role (anchor for vase, satellite for couch).
    # Spec: bigger anchor wins, so couch wins, side-table becomes its satellite,
    # vase becomes scatter (couch doesn't host vase per CAPACITY table).
    var funcs = [
        {"canonical": "src/dr.ts::cch", "bytes": 5000, "called": true},
        {"canonical": "src/dr.ts::st", "bytes": 200, "called": true},
        {"canonical": "src/dr.ts::vs", "bytes": 50, "called": true},
    ]
    var assignment = _build_assignment(funcs, {
        "src/dr.ts::cch": {"tier": "big", "item_name": "couch"},
        "src/dr.ts::st":  {"tier": "small", "item_name": "side-table"},
        "src/dr.ts::vs":  {"tier": "small", "item_name": "vase"},
    })
    var groups = FurnitureGrouping.group_room(funcs, assignment)
    var composite_count = 0
    var scatter_count = 0
    for g in groups:
        if g.tier == "composite":
            composite_count += 1
            assert_eq(g.anchor.item_name, "couch")
            # side-table is satellite of couch.
            var has_st = false
            for s in g.satellites:
                if s.item_name == "side-table":
                    has_st = true
            assert_true(has_st)
        elif g.tier == "scatter":
            scatter_count += 1
            assert_eq(g.anchor.item_name, "vase")
    assert_eq(composite_count, 1)
    assert_eq(scatter_count, 1)

func test_lossless_roundtrip_after_composite():
    var funcs = []
    var overrides = {}
    for i in range(20):
        var c = "src/mix.ts::f_%d" % i
        funcs.append({"canonical": c, "bytes": 100 + i, "called": i % 2 == 0})
        # Distribute among items to vary composability.
        var items = ["dining-chair", "vase", "side-table", "lamp", "magazine-stack",
                     "dinner-table", "couch", "single-bed", "nightstand"]
        overrides[c] = {"tier": "small", "item_name": items[i % items.size()]}
    var assignment = _build_assignment(funcs, overrides)
    var groups = FurnitureGrouping.group_room(funcs, assignment)
    var seen: Dictionary = {}
    var total = 0
    for g in groups:
        total += 1 + g.satellites.size()
        seen[g.anchor.canonical] = true
        for s in g.satellites:
            assert_false(seen.has(s.canonical), "satellite %s duplicated" % s.canonical)
            seen[s.canonical] = true
    assert_eq(total, funcs.size(), "lossless: total members == input")
```

- [ ] **Step 2: Run tests to verify they fail**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
    -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
```

Expected: composite tests fail — current `_groups_from_partition` always returns cluster.

- [ ] **Step 3: Implement greedy best-anchor algorithm**

Replace the stub `_groups_from_partition` in `FurnitureGrouping.gd` with:

```gdscript
# Spec §5.3 — greedy best-anchor composite eligibility.
# For each potential anchor in the kin-group, count how many compatible
# satellite members exist. Pick the (anchor, satellites) combination that
# maximises consumed satellite count; tiebreak by anchor priority (bigger
# preferred). If no composite is possible, fall back to cluster.
static func _groups_from_partition(partition: Array, kinship: String) -> Array:
    var part = partition.duplicate()
    part.sort_custom(func(a, b): return a.bytes > b.bytes)

    # Find every potential anchor in the kin-group + the satellites it could host.
    # An anchor is any member whose item_name appears as a key in CAPACITY.
    # A satellite is compatible if (a) HOST_WHITELIST[satellite.item].has(anchor.item)
    # AND (b) CAPACITY[anchor.item][satellite.item] >= 1.
    var best_anchor: Dictionary
    var best_satellites: Array = []
    var best_score: int = 0
    var best_priority: int = -1

    for candidate_anchor in part:
        if not CAPACITY.has(candidate_anchor.item_name):
            continue
        var caps: Dictionary = CAPACITY[candidate_anchor.item_name]
        var per_type_count: Dictionary = {}  # satellite item_name → count
        var collected: Array = []
        for m in part:
            if m == candidate_anchor:
                continue
            if not HOST_WHITELIST.has(m.item_name):
                continue
            if not HOST_WHITELIST[m.item_name].has(candidate_anchor.item_name):
                continue
            if not caps.has(m.item_name):
                continue
            var taken: int = per_type_count.get(m.item_name, 0)
            if taken >= int(caps[m.item_name]):
                continue
            collected.append(m)
            per_type_count[m.item_name] = taken + 1
        if collected.is_empty():
            continue
        var score: int = collected.size()
        var priority: int = int(ANCHOR_PRIORITY.get(candidate_anchor.item_name, 0))
        if score > best_score or (score == best_score and priority > best_priority):
            best_anchor = candidate_anchor
            best_satellites = collected
            best_score = score
            best_priority = priority

    var out: Array = []
    if best_score > 0:
        out.append({
            "tier": "composite",
            "kinship": kinship,
            "anchor": best_anchor,
            "satellites": best_satellites,
        })
        # Anything not in the composite scatters as singletons.
        for m in part:
            if m == best_anchor:
                continue
            if best_satellites.has(m):
                continue
            out.append(_scatter_group(m))
    else:
        # No composite: cluster as before. Anchor = byte-largest.
        var top: Dictionary = part[0]
        var sats: Array = []
        for m in part:
            if m == top:
                continue
            sats.append(m)
        out.append({
            "tier": "cluster",
            "kinship": kinship,
            "anchor": top,
            "satellites": sats,
        })
    return out
```

- [ ] **Step 4: Run tests to verify they pass**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
    -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
```

Expected: all grouping tests pass. Layout tests still failing on enrichment / signature mismatch — fixed in Task 11.

- [ ] **Step 5: Commit**

```bash
git add phase2/scripts/FurnitureGrouping.gd phase2/tests/test_furniture_grouping.gd
git commit -m "$(cat <<'EOF'
phase2: FurnitureGrouping — composite tier algorithm

Greedy best-anchor: scans every CAPACITY-eligible member as
candidate anchor, counts compatible satellites per HOST_WHITELIST,
picks the combination that maximises consumed satellites; ties
broken by ANCHOR_PRIORITY (bigger preferred). Non-anchor non-
satellite members scatter. Bin gate gone.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 10: FurnitureLayout — generalize composite slot system

**Files:**
- Modify: `phase2/scripts/FurnitureLayout.gd` — extend `_COMPOSITE_SIDE_ALLOC` schema with vertical placement; rename `_composite_chair_positions` → `_composite_satellite_positions`; populate full anchor table.
- Modify: `phase2/tests/test_furniture_layout.gd` — rewrite chair-position tests against new helper.

- [ ] **Step 1: Write failing tests**

In `phase2/tests/test_furniture_layout.gd`, find these existing tests and update / replace:

```gdscript
func test_satellite_positions_dinner_table_chairs():
    # 6 chairs around a dinner-table: 2 long-A + 2 long-B + 1 short_1 + 1 short_2.
    var positions = FurnitureLayout._composite_satellite_positions(
        "dinner-table",
        Vector2(2.5, 1.1),  # anchor dims (x, z)
        0.85,               # chair_reserve
        {"dining-chair": 6}
    )
    assert_eq(positions.size(), 6)
    # Chairs are floor placement.
    for p in positions:
        assert_eq(p.vertical, "floor")
        assert_eq(p.satellite_type, "dining-chair")
    # First two are long-A (yaw 270).
    assert_eq(positions[0].yaw, 270.0)
    assert_eq(positions[1].yaw, 270.0)

func test_satellite_positions_dinner_table_with_centerpiece():
    # 6 chairs + 1 vase on top.
    var positions = FurnitureLayout._composite_satellite_positions(
        "dinner-table",
        Vector2(2.5, 1.1),
        0.85,
        {"dining-chair": 6, "vase": 1}
    )
    assert_eq(positions.size(), 7)
    var vase_count = 0
    for p in positions:
        if p.satellite_type == "vase":
            vase_count += 1
            assert_eq(p.vertical, "tabletop", "vase should be on tabletop")
    assert_eq(vase_count, 1)

func test_satellite_positions_palace_table_two_centerpieces():
    # 0 chairs + 2 vases on top — distributed at 1/3 and 2/3 of long axis.
    var positions = FurnitureLayout._composite_satellite_positions(
        "palace-long-table",
        Vector2(4.0, 1.0),
        0.85,
        {"vase": 2}
    )
    assert_eq(positions.size(), 2)
    for p in positions:
        assert_eq(p.vertical, "tabletop")
        assert_eq(p.satellite_type, "vase")
    # Sort by x so we can check positions.
    var xs = []
    for p in positions:
        xs.append(p.position.x)
    xs.sort()
    # Distributed evenly along the long (x) axis: positions ~1/3 and 2/3.
    assert_almost_eq(xs[0], 4.0 / 3.0, 0.1)
    assert_almost_eq(xs[1], 4.0 * 2.0 / 3.0, 0.1)

func test_satellite_positions_palace_table_one_centerpiece_centered():
    var positions = FurnitureLayout._composite_satellite_positions(
        "palace-long-table",
        Vector2(4.0, 1.0),
        0.85,
        {"vase": 1}
    )
    assert_eq(positions.size(), 1)
    assert_almost_eq(positions[0].position.x, 2.0, 0.1, "1 vase centered at long axis midpoint")

func test_capacity_helper_couch():
    var caps = FurnitureLayout._composite_satellite_capacities("couch")
    assert_eq(caps["side-table"], 1)
    assert_eq(caps["magazine-stack"], 1)

func test_capacity_helper_unknown():
    var caps = FurnitureLayout._composite_satellite_capacities("not-an-anchor")
    assert_eq(caps, {})
```

Delete the older `test_chair_positions_*` tests (replaced by the above). Also delete `test_composite_capacity_*` tests — replaced by `test_capacity_helper_*`.

- [ ] **Step 2: Run tests to verify they fail**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
    -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
```

Expected: parse error or test failures — `_composite_satellite_positions` and `_composite_satellite_capacities` don't exist.

- [ ] **Step 3: Replace `_COMPOSITE_SIDE_ALLOC` and helpers**

In `phase2/scripts/FurnitureLayout.gd`, replace the existing `_COMPOSITE_SIDE_ALLOC`, `_composite_capacity`, `_composite_chair_reserve`, `_composite_chair_positions` block with:

```gdscript
# Spec §5.5 — per-anchor slot allocation. Each slot specifies:
#   type: "satellite_type" (e.g. "dining-chair"), or "any-tabletop" for
#         multi-type tabletop pools.
#   side: "long_a" | "long_b" | "short_1" | "short_2" | "centre"
#   slot: 0-indexed position within that side
#   vertical: "floor" | "tabletop"
#
# Tabletop slots support up to `max_count` items distributed via i/(N+1)
# along the chosen axis. Floor slots are individual chair positions.
const _COMPOSITE_SIDE_ALLOC := {
    "desk": {
        "floor_slots": [
            {"side": "long_a", "satellite_type": "dining-chair", "slot": 0},
        ],
        "tabletop_slots": [
            {"side": "centre", "axis": "x", "satellite_type": "any", "max_count": 1},
        ],
    },
    "side-table": {
        "floor_slots": [],
        "tabletop_slots": [
            {"side": "centre", "axis": "x", "satellite_type": "any", "max_count": 1},
        ],
    },
    "coffee-table": {
        "floor_slots": [],
        "tabletop_slots": [
            {"side": "centre", "axis": "x", "satellite_type": "any", "max_count": 3},
        ],
    },
    "nightstand": {
        "floor_slots": [],
        "tabletop_slots": [
            {"side": "centre", "axis": "x", "satellite_type": "any", "max_count": 2},
        ],
    },
    "bookshelf": {
        "floor_slots": [],
        "tabletop_slots": [
            {"side": "centre", "axis": "x", "satellite_type": "any", "max_count": 4},
        ],
    },
    "regular-table": {
        "floor_slots": [
            {"side": "long_a", "satellite_type": "dining-chair", "slot": 0},
            {"side": "long_a", "satellite_type": "dining-chair", "slot": 1},
            {"side": "long_b", "satellite_type": "dining-chair", "slot": 0},
            {"side": "long_b", "satellite_type": "dining-chair", "slot": 1},
        ],
        "tabletop_slots": [
            {"side": "centre", "axis": "x", "satellite_type": "any", "max_count": 1},
        ],
    },
    "dinner-table": {
        "floor_slots": [
            {"side": "long_a", "satellite_type": "dining-chair", "slot": 0},
            {"side": "long_a", "satellite_type": "dining-chair", "slot": 1},
            {"side": "long_b", "satellite_type": "dining-chair", "slot": 0},
            {"side": "long_b", "satellite_type": "dining-chair", "slot": 1},
            {"side": "short_1", "satellite_type": "dining-chair", "slot": 0},
            {"side": "short_2", "satellite_type": "dining-chair", "slot": 0},
        ],
        "tabletop_slots": [
            {"side": "centre", "axis": "x", "satellite_type": "any", "max_count": 1},
        ],
    },
    "palace-long-table": {
        "floor_slots": [
            {"side": "long_a", "satellite_type": "dining-chair", "slot": 0},
            {"side": "long_a", "satellite_type": "dining-chair", "slot": 1},
            {"side": "long_a", "satellite_type": "dining-chair", "slot": 2},
            {"side": "long_a", "satellite_type": "dining-chair", "slot": 3},
            {"side": "long_b", "satellite_type": "dining-chair", "slot": 0},
            {"side": "long_b", "satellite_type": "dining-chair", "slot": 1},
            {"side": "long_b", "satellite_type": "dining-chair", "slot": 2},
            {"side": "long_b", "satellite_type": "dining-chair", "slot": 3},
            {"side": "short_1", "satellite_type": "dining-chair", "slot": 0},
            {"side": "short_2", "satellite_type": "dining-chair", "slot": 0},
        ],
        "tabletop_slots": [
            {"side": "centre", "axis": "x", "satellite_type": "any", "max_count": 2},
        ],
    },
    "couch": {
        "floor_slots": [
            {"side": "short_1", "satellite_type": "side-table", "slot": 0},
            {"side": "short_2", "satellite_type": "magazine-stack", "slot": 0},
        ],
        "tabletop_slots": [],
    },
    "single-bed": {
        "floor_slots": [
            {"side": "short_1", "satellite_type": "nightstand", "slot": 0},
        ],
        "tabletop_slots": [
            # Lamp lands on the nightstand satellite once it's emitted; for
            # composite emission we just list lamp at side=short_1 floor too.
            # Simpler model: lamp is a separate floor entry. Skip nesting.
            {"side": "short_1", "axis": "x", "satellite_type": "lamp", "max_count": 1},
        ],
    },
    "twin-bed": {
        "floor_slots": [
            {"side": "short_1", "satellite_type": "nightstand", "slot": 0},
            {"side": "short_2", "satellite_type": "nightstand", "slot": 0},
        ],
        "tabletop_slots": [
            {"side": "short_1", "axis": "x", "satellite_type": "lamp", "max_count": 1},
            {"side": "short_2", "axis": "x", "satellite_type": "lamp", "max_count": 1},
        ],
    },
}

# Returns capacities dict for an anchor: satellite_item → max count.
# Combines floor_slots and tabletop_slots.
static func _composite_satellite_capacities(item_name: String) -> Dictionary:
    var out: Dictionary = {}
    if not _COMPOSITE_SIDE_ALLOC.has(item_name):
        return out
    var alloc: Dictionary = _COMPOSITE_SIDE_ALLOC[item_name]
    for slot in alloc.get("floor_slots", []):
        var t: String = slot.satellite_type
        out[t] = out.get(t, 0) + 1
    for ts in alloc.get("tabletop_slots", []):
        var t2: String = ts.satellite_type
        if t2 == "any":
            # "any" tabletop — declare under the umbrella key.
            # Consumed by HOST_WHITELIST-side check (FurnitureGrouping decides).
            # Here, expose the slot count under a synthetic "tabletop_any" key
            # for upstream reference; concrete satellite check happens during
            # group composition.
            out["tabletop_any"] = out.get("tabletop_any", 0) + int(ts.max_count)
        else:
            out[t2] = out.get(t2, 0) + int(ts.max_count)
    return out

# CHAIR_MARGIN = perimeter buffer around chair slots for the composite bbox.
const CHAIR_MARGIN: float = 0.15

# Spec §5.5 — chair_reserve unchanged from prior.
static func _composite_chair_reserve(satellites: Array) -> float:
    var max_dim: float = 0.0
    for s in satellites:
        var d: Vector3 = s.dims
        max_dim = max(max_dim, max(d.x, d.z))
    return max_dim + CHAIR_MARGIN

# satellite_positions(anchor_item, anchor_dims, chair_reserve, satellite_counts)
# satellite_counts: {item_name: int} (e.g. {"dining-chair": 6, "vase": 1})
# Returns Array[{position: Vector2, yaw: float, vertical: String, satellite_type: String}].
static func _composite_satellite_positions(
    anchor_item: String, anchor_dims: Vector2, chair_reserve: float,
    satellite_counts: Dictionary
) -> Array:
    var out: Array = []
    if not _COMPOSITE_SIDE_ALLOC.has(anchor_item):
        return out
    var alloc: Dictionary = _COMPOSITE_SIDE_ALLOC[anchor_item]
    var anchor_x: float = anchor_dims.x
    var anchor_z: float = anchor_dims.y
    var cr: float = chair_reserve

    # Group floor slots by (side, satellite_type) for evenly-distributed placement.
    var floor_by_side: Dictionary = {}  # (side+type) → list of slot dicts
    for slot in alloc.get("floor_slots", []):
        var key = "%s|%s" % [slot.side, slot.satellite_type]
        if not floor_by_side.has(key):
            floor_by_side[key] = []
        floor_by_side[key].append(slot)

    # Process each grouped side: place up to satellite_counts[type] from this side.
    var taken_per_type: Dictionary = {}
    for key in floor_by_side:
        var slots_arr: Array = floor_by_side[key]
        var first: Dictionary = slots_arr[0]
        var sat_type: String = first.satellite_type
        var to_place: int = min(slots_arr.size(),
            int(satellite_counts.get(sat_type, 0)) - int(taken_per_type.get(sat_type, 0)))
        if to_place <= 0:
            continue
        for i in range(to_place):
            var pos: Vector2
            var yaw: float = 0.0
            match first.side:
                "long_a":
                    var cx = cr + float(i + 1) / float(slots_arr.size() + 1) * anchor_x
                    pos = Vector2(cx - cr / 2.0, cr + anchor_z)
                    yaw = 270.0
                "long_b":
                    var cx2 = cr + float(i + 1) / float(slots_arr.size() + 1) * anchor_x
                    pos = Vector2(cx2 - cr / 2.0, 0.0)
                    yaw = 90.0
                "short_1":
                    var cz = cr + float(i + 1) / float(slots_arr.size() + 1) * anchor_z
                    pos = Vector2(cr + anchor_x, cz - cr / 2.0)
                    yaw = 180.0
                "short_2":
                    var cz2 = cr + float(i + 1) / float(slots_arr.size() + 1) * anchor_z
                    pos = Vector2(0.0, cz2 - cr / 2.0)
                    yaw = 0.0
            out.append({
                "position": pos,
                "yaw": yaw,
                "vertical": "floor",
                "satellite_type": sat_type,
            })
            taken_per_type[sat_type] = int(taken_per_type.get(sat_type, 0)) + 1

    # Tabletop slots — distribute along the configured axis at i/(N+1).
    for ts in alloc.get("tabletop_slots", []):
        var pool_type: String = ts.satellite_type
        # If pool_type == "any", iterate through all satellites that aren't already placed.
        # Caller is responsible for ensuring satellite_counts includes only items
        # this anchor can host (per HOST_WHITELIST).
        # We'll emit per-counted-item up to max_count.
        var max_n: int = int(ts.max_count)
        # Collect remaining satellite items eligible for this tabletop slot.
        var remaining: Array = []
        for item_name in satellite_counts:
            if pool_type != "any" and item_name != pool_type:
                continue
            var remaining_count: int = int(satellite_counts[item_name]) - int(taken_per_type.get(item_name, 0))
            for _i in range(remaining_count):
                remaining.append(item_name)
        if remaining.is_empty():
            continue
        var n_to_place: int = min(remaining.size(), max_n)
        for i in range(n_to_place):
            var item: String = remaining[i]
            var pos2: Vector2
            if ts.axis == "x":
                var cx3 = cr + float(i + 1) / float(n_to_place + 1) * anchor_x
                pos2 = Vector2(cx3, cr + anchor_z / 2.0)
            else:  # axis == "z"
                var cz3 = cr + float(i + 1) / float(n_to_place + 1) * anchor_z
                pos2 = Vector2(cr + anchor_x / 2.0, cz3)
            out.append({
                "position": pos2,
                "yaw": 0.0,
                "vertical": "tabletop",
                "satellite_type": item,
            })
            taken_per_type[item] = int(taken_per_type.get(item, 0)) + 1
    return out
```

- [ ] **Step 4: Run tests to verify they pass**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
    -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
```

Expected: new helper tests pass. Other layout tests still failing on `_place_composite` referencing the old `_composite_chair_positions` — fixed in Task 11.

- [ ] **Step 5: Commit**

```bash
git add phase2/scripts/FurnitureLayout.gd phase2/tests/test_furniture_layout.gd
git commit -m "$(cat <<'EOF'
phase2: FurnitureLayout — generalize composite slot system

Replaces _COMPOSITE_SIDE_ALLOC schema with floor_slots + tabletop_slots
per anchor. Renames _composite_chair_positions → _composite_satellite_positions
generalized over any satellite type. Adds _composite_satellite_capacities
helper that aggregates counts per satellite item across floor + tabletop slots.

Tabletop slots support max_count items distributed via i/(N+1) along the
configured axis; chair slots remain at floor with side-specific yaw.

_place_composite still references old chair-position helper — fixed in Task 11.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 11: FurnitureLayout — _place_composite rewrite + Surface satellites unclaimed

**Files:**
- Modify: `phase2/scripts/FurnitureLayout.gd` — rewrite `_place_composite` to use new helpers + add Surface satellites to `unclaimed_tables`.
- Modify: `phase2/tests/test_furniture_layout.gd` — update existing composite tests; bring back `test_plants_attract_to_tables` with new setup.

- [ ] **Step 1: Update `_layout_via_groups` helper signature**

In `phase2/tests/test_furniture_layout.gd`, replace:

```gdscript
func _layout_via_groups(room: Dictionary, bpv: float, bin_map: Dictionary,
                        obstacles: Array, room_h: float, doorways: Array = [],
                        tuning: Dictionary = {}) -> Array:
    var groups = FurnitureGrouping.group_room(room.get("functions", []), bin_map)
    var room_dims = Vector2(float(room.x_depth), float(room.z_width))
    return FurnitureLayout.layout_room(groups, bpv, obstacles, room_h, doorways, room_dims, tuning)
```

with:

```gdscript
const _FurnitureFrequency = preload("res://scripts/FurnitureFrequency.gd")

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
```

Then go through every existing layout test and rewrite calls from `_layout_via_groups(room, bpv, bin_map, ...)` to `_layout_via_assignment(room, bpv, assignment, ...)`. For the call sites where `bin_map` was synthetic, use `_build_assignment(funcs)` (with optional item overrides as needed).

Specifically update:
- `test_layout_empty_room` — pass `_build_assignment([])`
- `test_layout_single_function_in_bounds` — pass `_build_assignment(funcs, {"foo::a": {"tier": "small", "item_name": "side-table"}})` so the function renders as something concrete.
- `test_layout_no_overlap`, `test_layout_deterministic`, `test_layout_uses_empty_corners_behind_shallow_boxes`, `test_layout_respects_doorway_clearance` — use `_build_assignment(funcs)` (defaults to dining-chair, which works for these no-composite tests).

For `test_plants_attract_to_tables`, replace the entire test body with:

```gdscript
func test_plants_attract_to_tables():
    # Surface item + plant-pot, both small-tier. Plant should land on table.
    var funcs = [
        {"canonical": "src/p.ts::tbl", "bytes": 500, "called": true},
        {"canonical": "src/p.ts::plt", "bytes": 200, "called": true},
    ]
    var assignment = {
        "src/p.ts::tbl": {"tier": "big", "item_name": "dinner-table"},
        "src/p.ts::plt": {"tier": "small", "item_name": "plant-pot"},
    }
    var room = {"functions": funcs, "z_width": 12.0, "x_depth": 12.0}
    var entries = _layout_via_assignment(room, 100.0, assignment, [], 8.0)
    assert_eq(entries.size(), 2)
    var plant_entry: Dictionary; var table_entry: Dictionary
    for e in entries:
        if e.canonical == "src/p.ts::plt":
            plant_entry = e
        else:
            table_entry = e
    assert_true(plant_entry.get("on_host", false), "plant on_host=true when table available")
    assert_almost_eq(float(plant_entry.position.y), float(table_entry.dims.y), 0.001)

func test_vase_attracts_to_tables_too():
    var funcs = [
        {"canonical": "src/v.ts::tbl", "bytes": 500, "called": true},
        {"canonical": "src/v.ts::vs", "bytes": 200, "called": true},
    ]
    var assignment = {
        "src/v.ts::tbl": {"tier": "big", "item_name": "dinner-table"},
        "src/v.ts::vs": {"tier": "small", "item_name": "vase"},
    }
    var room = {"functions": funcs, "z_width": 12.0, "x_depth": 12.0}
    var entries = _layout_via_assignment(room, 100.0, assignment, [], 8.0)
    assert_eq(entries.size(), 2)
    var vase_entry: Dictionary
    for e in entries:
        if e.canonical == "src/v.ts::vs":
            vase_entry = e
    assert_true(vase_entry.get("on_host", false), "vase on_host=true via TABLETOP_ITEMS")
```

Add a test for composite Surface satellites being unclaimed:

```gdscript
func test_couch_satellite_side_table_is_unclaimed_for_plants():
    # Couch composite includes a side-table satellite. A subsequent plant
    # should be able to land on the side-table (Surface family).
    var funcs = [
        {"canonical": "src/c.ts::cch", "bytes": 5000, "called": true},
        {"canonical": "src/c.ts::st",  "bytes": 200, "called": true},
        {"canonical": "src/c.ts::plt", "bytes": 100, "called": true},
    ]
    var assignment = {
        "src/c.ts::cch": {"tier": "big", "item_name": "couch"},
        "src/c.ts::st":  {"tier": "small", "item_name": "side-table"},
        "src/c.ts::plt": {"tier": "small", "item_name": "plant-pot"},
    }
    var room = {"functions": funcs, "z_width": 12.0, "x_depth": 12.0}
    var entries = _layout_via_assignment(room, 100.0, assignment, [], 8.0)
    var plant_entry: Dictionary
    for e in entries:
        if e.canonical == "src/c.ts::plt":
            plant_entry = e
    assert_true(plant_entry.get("on_host", false),
        "plant should land on side-table satellite of couch composite")
```

- [ ] **Step 2: Run tests to verify they fail**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
    -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
```

Expected: failures — `_place_composite` still uses old chair-position helper; Surface satellites not added to unclaimed_tables.

- [ ] **Step 3: Rewrite `_place_composite`**

In `phase2/scripts/FurnitureLayout.gd`, replace the existing `_place_composite` function with:

```gdscript
# Composite placement (spec §5.5). Emits N+1 entries sharing composite_id.
# Anchor + each satellite written to entries; Surface satellites + the anchor
# itself are added to unclaimed_tables (so plants can later attract).
# Falls back to cluster on placement failure.
static func _place_composite(
    g: Dictionary, bpv: float, entries: Array, unclaimed_tables: Array,
    forbidden: Array, room_h: float, room_dims: Vector2, tuning: Dictionary
) -> void:
    var anchor: Dictionary = g.anchor
    var satellites: Array = g.satellites

    var anchor_dims: Vector3 = _compute_dims(
        float(anchor.bytes), anchor.item_name, bpv, float(anchor.size_modulation)
    )
    if anchor_dims.y > room_h - 0.4:
        anchor_dims.y = room_h - 0.4

    # Per-satellite dims (before yaw).
    var sat_dims: Array = []
    for s in satellites:
        var d: Vector3 = _compute_dims(float(s.bytes), s.item_name, bpv, float(s.size_modulation))
        if d.y > room_h - 0.4:
            d.y = room_h - 0.4
        sat_dims.append(d)
    var chair_reserve: float = _composite_chair_reserve(_satellites_with_dims(satellites, sat_dims))
    var bbox_x: float = anchor_dims.x + 2.0 * chair_reserve
    var bbox_z: float = anchor_dims.z + 2.0 * chair_reserve

    # Composite yaw from anchor canonical hash.
    var seeds = _seeds_from_canonical(anchor.canonical)
    var x_seed = seeds[0]; var z_seed = seeds[1]; var yaw_seed = seeds[2]
    var yaw_idx: int = int(floor(yaw_seed * 4.0))
    var yaw: float = float(yaw_idx) * 90.0
    var fp_x: float = bbox_x if yaw_idx % 2 == 0 else bbox_z
    var fp_z: float = bbox_z if yaw_idx % 2 == 0 else bbox_x

    var avail_x_min = WALL_PADDING
    var avail_x_max = room_dims.x - WALL_PADDING
    var avail_z_min = WALL_PADDING
    var avail_z_max = room_dims.y - WALL_PADDING

    var placed: bool = false
    var composite_min_x: float = 0.0
    var composite_min_z: float = 0.0
    for retry in range(MAX_RETRIES):
        var avail_x_range = max(0.0, avail_x_max - avail_x_min - fp_x)
        var avail_z_range = max(0.0, avail_z_max - avail_z_min - fp_z)
        if avail_x_range <= 0.0 or avail_z_range <= 0.0:
            break
        var px = avail_x_min + x_seed * avail_x_range
        var pz = avail_z_min + z_seed * avail_z_range
        if not _rect_collides(px, pz, fp_x, fp_z, entries, forbidden):
            composite_min_x = px
            composite_min_z = pz
            placed = true
            break
        var r = _retry_seeds(x_seed, z_seed, retry)
        x_seed = r[0]; z_seed = r[1]

    if not placed:
        # Fallback: cluster.
        var fallback_group := {
            "tier": "cluster",
            "kinship": g.kinship,
            "anchor": anchor,
            "satellites": satellites,
        }
        _place_cluster(fallback_group, bpv, entries, unclaimed_tables, forbidden, room_h, room_dims, tuning)
        return

    var composite_id: String = "composite:" + anchor.canonical

    # Emit anchor entry.
    var anchor_local := Vector2(chair_reserve, chair_reserve)
    var anchor_rot_corner = _rotate_footprint_local(
        anchor_local, Vector2(anchor_dims.x, anchor_dims.z), yaw_idx, bbox_x, bbox_z)
    var anchor_world_pos = Vector3(
        composite_min_x + anchor_rot_corner.x, 0.0, composite_min_z + anchor_rot_corner.y)
    var anchor_fp_x = anchor_dims.x if yaw_idx % 2 == 0 else anchor_dims.z
    var anchor_fp_z = anchor_dims.z if yaw_idx % 2 == 0 else anchor_dims.x
    entries.append({
        "position": anchor_world_pos,
        "yaw": yaw,
        "dims": anchor_dims,
        "footprint": Vector2(anchor_fp_x, anchor_fp_z),
        "canonical": anchor.canonical,
        "traits_input": anchor.canonical,
        "called": anchor.called,
        "on_host": false,
        "composite_id": composite_id,
    })
    if anchor.family == "Surface":
        unclaimed_tables.append(entries.size() - 1)

    # Build satellite_counts dict for the helper.
    var sat_counts: Dictionary = {}
    for s in satellites:
        sat_counts[s.item_name] = sat_counts.get(s.item_name, 0) + 1
    var slot_positions: Array = _composite_satellite_positions(
        anchor.item_name, Vector2(anchor_dims.x, anchor_dims.z), chair_reserve, sat_counts)

    # Emit satellites by walking slot_positions in order.
    # Per slot, find the first un-emitted satellite of the matching type.
    var emitted_indices: Dictionary = {}  # satellites array index → bool
    for i in range(slot_positions.size()):
        var cp: Dictionary = slot_positions[i]
        var sat_idx: int = -1
        for si in range(satellites.size()):
            if emitted_indices.has(si):
                continue
            if satellites[si].item_name != cp.satellite_type:
                continue
            sat_idx = si
            break
        if sat_idx < 0:
            continue
        emitted_indices[sat_idx] = true
        var sat: Dictionary = satellites[sat_idx]
        var sdims: Vector3 = sat_dims[sat_idx]

        var cly: int = int(cp.yaw)
        var chair_slot_fp_x: float
        var chair_slot_fp_z: float
        if cly % 180 == 0:
            chair_slot_fp_x = sdims.x
            chair_slot_fp_z = sdims.z
        else:
            chair_slot_fp_x = sdims.z
            chair_slot_fp_z = sdims.x

        var chair_local := Vector2(
            cp.position.x - chair_slot_fp_x / 2.0,
            cp.position.y - chair_slot_fp_z / 2.0,
        )
        var chair_rot_corner = _rotate_footprint_local(
            chair_local, Vector2(chair_slot_fp_x, chair_slot_fp_z), yaw_idx, bbox_x, bbox_z)

        # Vertical: floor → y=0; tabletop → y=anchor_dims.y.
        var sat_y: float = 0.0 if cp.vertical == "floor" else float(anchor_dims.y)
        var chair_world = Vector3(
            composite_min_x + chair_rot_corner.x, sat_y, composite_min_z + chair_rot_corner.y)
        var chair_world_yaw: float = fposmod(yaw + cp.yaw, 360.0)

        var world_fp_x: float
        var world_fp_z: float
        if yaw_idx % 2 == 0:
            world_fp_x = chair_slot_fp_x
            world_fp_z = chair_slot_fp_z
        else:
            world_fp_x = chair_slot_fp_z
            world_fp_z = chair_slot_fp_x

        entries.append({
            "position": chair_world,
            "yaw": chair_world_yaw,
            "dims": sdims,
            "footprint": Vector2(world_fp_x, world_fp_z),
            "canonical": sat.canonical,
            "traits_input": sat.canonical,
            "called": sat.called,
            "on_host": cp.vertical == "tabletop",
            "composite_id": composite_id,
        })
        if sat.family == "Surface" and cp.vertical == "floor":
            # Surface satellites placed on floor (e.g. side-table next to couch)
            # become unclaimed for later plants. Tabletop satellites are already
            # on a host so they don't add new tables.
            unclaimed_tables.append(entries.size() - 1)

# Helper: zip satellites with their pre-computed dims for chair_reserve calc.
static func _satellites_with_dims(satellites: Array, dims_arr: Array) -> Array:
    var out: Array = []
    for i in range(satellites.size()):
        out.append({"dims": dims_arr[i]})
    return out
```

- [ ] **Step 4: Run tests to verify they pass**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
    -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
```

Expected: layout tests pass. Plant tests pass with vase extension. Surface satellite test passes.

- [ ] **Step 5: Commit**

```bash
git add phase2/scripts/FurnitureLayout.gd phase2/tests/test_furniture_layout.gd
git commit -m "$(cat <<'EOF'
phase2: FurnitureLayout — _place_composite uses generalized slot system

Rewrites _place_composite to dispatch via _composite_satellite_positions
(per-satellite-type slots) instead of the chair-only helper. Tabletop
satellites get y=anchor.dims.y and on_host=true. Surface satellites
placed on the floor (e.g., side-table next to couch) join
unclaimed_tables so subsequent plants/vases can attract to them.

Tests migrate from bin_map → assignment-map helper. Vase added to
plant-attract verification; new test for composite Surface satellites
acting as plant hosts.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 12: PalaceRenderer — wire FurnitureFrequency + new HUD dials

**Files:**
- Modify: `phase2/scripts/PalaceRenderer.gd`.

- [ ] **Step 1: Add new state vars + remove obsolete ones**

In `phase2/scripts/PalaceRenderer.gd`, find:

```gdscript
const FURNITURE_FILL_FACTOR_DEFAULT: float = 0.11
const SIZE_ALPHA_DEFAULT: float = 1.0

var _furniture_fill_factor: float = FURNITURE_FILL_FACTOR_DEFAULT
var _size_alpha: float = SIZE_ALPHA_DEFAULT
var _furniture_bpv: float = 1.0
var _function_bin_map: Dictionary = {}
```

Replace with:

```gdscript
const FURNITURE_FILL_FACTOR_DEFAULT: float = 0.11
const LARGE_THRESHOLD_DEFAULT: float = 90.0

var _furniture_fill_factor: float = FURNITURE_FILL_FACTOR_DEFAULT
var _large_threshold: float = LARGE_THRESHOLD_DEFAULT
var _small_tier_size_variation: float = 0.0
var _furniture_bpv: float = 1.0
var _furniture_assignment: Dictionary = {}
```

Find and remove the `_size_alpha_value_label` declaration:
```gdscript
var _size_alpha_value_label: Label
```

Add new label declarations near the existing `_perspective_value_label`:
```gdscript
var _large_threshold_value_label: Label
var _stsv_value_label: Label
```

- [ ] **Step 2: Add FurnitureFrequency preload**

Find the existing furniture preloads:
```gdscript
const _FurnitureLayout   = preload("res://scripts/FurnitureLayout.gd")
const _FurnitureGrouping = preload("res://scripts/FurnitureGrouping.gd")
const _FurnitureTraits   = preload("res://scripts/FurnitureTraits.gd")
const _FurnitureMesh     = preload("res://scripts/FurnitureMesh.gd")
```

Add:
```gdscript
const _FurnitureFrequency = preload("res://scripts/FurnitureFrequency.gd")
```

- [ ] **Step 3: Replace `compute_bin_map` call site**

Find (around line 168):
```gdscript
_function_bin_map = _FurnitureLayout.compute_bin_map(unique_funcs, _size_alpha)
```

Replace with:
```gdscript
_furniture_assignment = _FurnitureFrequency.assign_for_scene(unique_funcs, _large_threshold)
```

- [ ] **Step 4: Update grouping/layout call site**

Find the `_populate_room_furniture` body, specifically:
```gdscript
var groups: Array = _FurnitureGrouping.group_room(room.get("functions", []), _function_bin_map)
```

Replace with:
```gdscript
var groups: Array = _FurnitureGrouping.group_room(room.get("functions", []), _furniture_assignment)
```

The composite_enable remap further down stays the same.

- [ ] **Step 5: Replace `size α` HUD row with new dials**

Find (around line 325):
```gdscript
_size_alpha_value_label = _add_knob_row(vbox, "size α", _size_alpha, 0.3, 3.0, 0.05, _on_size_alpha_changed)
```

Replace with:
```gdscript
_large_threshold_value_label = _add_knob_row(vbox, "large threshold", _large_threshold, 0.0, 100.0, 1.0, _on_large_threshold_changed)
_stsv_value_label = _add_knob_row(vbox, "small-tier size var", _small_tier_size_variation, 0.0, 1.0, 0.05, _on_stsv_changed)
```

- [ ] **Step 6: Replace handler functions**

Find:
```gdscript
func _on_size_alpha_changed(v: float) -> void:
    _size_alpha = v
    _size_alpha_value_label.text = "%.2f" % v
    _rebuild_palace()
```

Replace with:

```gdscript
func _on_large_threshold_changed(v: float) -> void:
    _large_threshold = v
    _large_threshold_value_label.text = "%.0f" % v
    _rebuild_palace()

func _on_stsv_changed(v: float) -> void:
    _small_tier_size_variation = v
    _stsv_value_label.text = "%.2f" % v
    _rebuild_palace()
```

- [ ] **Step 7: Smoke-test the renderer**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 --quit-after 3 2>&1 | grep -E "ERROR|SCRIPT ERROR" | head -10
```

Expected: clean output, no script errors.

- [ ] **Step 8: Commit**

```bash
git add phase2/scripts/PalaceRenderer.gd
git commit -m "$(cat <<'EOF'
phase2: PalaceRenderer — wire FurnitureFrequency + HUD redesign

Replaces _function_bin_map with _furniture_assignment via
FurnitureFrequency.assign_for_scene. Removes size α dial (bin-curve
knob is obsolete). Adds large threshold dial (default 90, percentile
cutoff for big-tier) and small-tier size var dial (default 0,
controls byte-influence on small-tier sizes — applied in next task).

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 13: Small-tier size variation logic

**Files:**
- Modify: `phase2/scripts/FurnitureLayout.gd` — `_compute_dims` accepts a tier-aware variation factor; `layout_room` extracts it from `tuning`.
- Modify: `phase2/scripts/PalaceRenderer.gd` — pass `small_tier_size_variation` into the `tuning` dict.

- [ ] **Step 1: Write failing test**

Append to `phase2/tests/test_furniture_layout.gd`:

```gdscript
func test_small_tier_size_variation_zero_uniform():
    # Two small-tier functions, very different bytes. With variation=0,
    # both should render at the same size (uniform small).
    var funcs = [
        {"canonical": "src/u.ts::a", "bytes": 100, "called": true},
        {"canonical": "src/u.ts::b", "bytes": 10000, "called": true},
    ]
    var assignment = {
        "src/u.ts::a": {"tier": "small", "item_name": "vase"},
        "src/u.ts::b": {"tier": "small", "item_name": "vase"},
    }
    var room = {"functions": funcs, "z_width": 12.0, "x_depth": 12.0}
    var entries = _layout_via_assignment(
        room, 100.0, assignment, [], 8.0, [],
        {"small_tier_size_variation": 0.0}
    )
    assert_eq(entries.size(), 2)
    var dims_a: Vector3; var dims_b: Vector3
    for e in entries:
        if e.canonical == "src/u.ts::a": dims_a = e.dims
        else: dims_b = e.dims
    assert_almost_eq(dims_a.x, dims_b.x, 0.001, "variation=0 → uniform x dim")

func test_small_tier_size_variation_one_byte_driven():
    # Same setup but variation=1.0 — sizes should differ by bytes.
    var funcs = [
        {"canonical": "src/u2.ts::a", "bytes": 100, "called": true},
        {"canonical": "src/u2.ts::b", "bytes": 10000, "called": true},
    ]
    var assignment = {
        "src/u2.ts::a": {"tier": "small", "item_name": "vase"},
        "src/u2.ts::b": {"tier": "small", "item_name": "vase"},
    }
    var room = {"functions": funcs, "z_width": 12.0, "x_depth": 12.0}
    var entries = _layout_via_assignment(
        room, 100.0, assignment, [], 8.0, [],
        {"small_tier_size_variation": 1.0}
    )
    assert_eq(entries.size(), 2)
    var dims_a: Vector3; var dims_b: Vector3
    for e in entries:
        if e.canonical == "src/u2.ts::a": dims_a = e.dims
        else: dims_b = e.dims
    assert_true(dims_b.x > dims_a.x * 1.5, "variation=1 → byte-driven size")
```

- [ ] **Step 2: Implement variation logic in FurnitureLayout**

In `phase2/scripts/FurnitureLayout.gd`, find `_compute_dims`:

```gdscript
static func _compute_dims(bytes: float, item_name: String, bpv: float, size_modulation: float) -> Vector3:
    var vol = (bytes / bpv) * size_modulation
    ...
```

Replace with a tier-aware variant by adding three parameters:

```gdscript
# tier: "small" or "big". variation: [0,1] for small-tier (ignored for big).
# small_tier_base_volume: scene-wide constant (computed once per layout_room call).
# variation 0 → uniform small-tier sizes; 1 → fully byte-driven (legacy behavior).
static func _compute_dims_tiered(bytes: float, item_name: String, bpv: float,
                                  size_modulation: float, tier: String,
                                  small_tier_size_variation: float,
                                  small_tier_base_volume: float) -> Vector3:
    var vol: float
    if tier == "big":
        vol = (bytes / bpv) * size_modulation
    else:
        var byte_driven: float = (bytes / bpv) * size_modulation
        var uniform: float = small_tier_base_volume * size_modulation
        vol = lerp(uniform, byte_driven, small_tier_size_variation)
    var aspect: Vector3 = ASPECTS.get(item_name, Vector3(1, 1, 1))
    var prod: float = aspect.x * aspect.y * aspect.z
    if prod <= 0.0:
        aspect = Vector3(1, 1, 1)
        prod = 1.0
    var norm: float = pow(prod, 1.0 / 3.0)
    var a := Vector3(aspect.x / norm, aspect.y / norm, aspect.z / norm)
    var s: float = pow(max(vol, 0.001), 1.0 / 3.0)
    return Vector3(s * a.x, s * a.y, s * a.z)
```

Delete the old `_compute_dims` function entirely. Update every call site in `_place_scatter`, `_place_composite`, `_place_cluster_satellite`, `_place_plant` to use `_compute_dims_tiered`. Each call site must pass:
- `tier`: read from the Member dict (`m.tier` for satellites/anchors, `g.anchor.tier` for composite anchors).
- `small_tier_size_variation`: from the `tuning` dict (default 0.0).
- `small_tier_base_volume`: precomputed at the top of `layout_room` (see below).

This means each `_place_*` helper signature grows to accept `(stsv: float, stbv: float)` so it can pass them to `_compute_dims_tiered`.

For the `small_tier_base_volume` value: pick **half the average byte size** of the small-tier pool, measured per scene. This needs to be precomputed in `layout_room`. Add at the top of `layout_room`:

```gdscript
# Pre-compute small-tier base volume from input groups.
# All members across groups; average bytes among tier="small".
var small_byte_total: float = 0.0
var small_byte_count: int = 0
for g in groups:
    if g.anchor.tier == "small":
        small_byte_total += float(g.anchor.bytes); small_byte_count += 1
    for s in g.satellites:
        if s.tier == "small":
            small_byte_total += float(s.bytes); small_byte_count += 1
var small_avg_bytes: float = (small_byte_total / float(max(small_byte_count, 1))) * 0.5
var small_tier_base_volume: float = small_avg_bytes / bpv
var stsv: float = float(tuning.get("small_tier_size_variation", 0.0))
```

Then thread `stsv` and `small_tier_base_volume` into all `_compute_dims_tiered` calls. (Each `_place_*` function gets two new parameters.)

- [ ] **Step 3: Pass `small_tier_size_variation` from PalaceRenderer**

In `phase2/scripts/PalaceRenderer.gd`, find the existing `tuning` dict construction in `_populate_room_furniture`:

```gdscript
var tuning: Dictionary = {
    "cluster_bias_strength": _cluster_bias_strength,
    "cluster_bias_radius_factor": _cluster_bias_radius_factor,
}
```

Replace with:

```gdscript
var tuning: Dictionary = {
    "cluster_bias_strength": _cluster_bias_strength,
    "cluster_bias_radius_factor": _cluster_bias_radius_factor,
    "small_tier_size_variation": _small_tier_size_variation,
}
```

- [ ] **Step 4: Run tests to verify they pass**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
    -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
```

Expected: all tests pass, including the two new variation tests.

- [ ] **Step 5: Smoke-test scenes**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 --quit-after 3 2>&1 | grep -iE "warning|error" | head -20
```

Expected: clean output (no new warnings beyond pre-existing dropped-after-retries).

- [ ] **Step 6: Commit**

```bash
git add phase2/scripts/FurnitureLayout.gd phase2/scripts/PalaceRenderer.gd phase2/tests/test_furniture_layout.gd
git commit -m "$(cat <<'EOF'
phase2: small-tier size variation logic

_compute_dims_tiered: big-tier sizes stay byte-driven; small-tier
sizes lerp between a uniform base (half scene's average small-tier
bytes) and byte-driven via the small_tier_size_variation knob.
Default 0 → uniform small-tier; 1 → fully byte-driven.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 14: Integration verification + docs

**Files:**
- Verify: full test suite, both scenes smoke-test.
- Modify: `SESSION_CONTEXT.md`, `phase2/HANDOFF.md`.
- Create: `~/.claude/projects/-home-mwaddip-projects-codepalace/memory/project_furniture_redesign_shipped.md` + update `MEMORY.md`.

- [ ] **Step 1: Run full test suite**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
    -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit 2>&1 | tail -10
```

Expected: all passing (≥ 110 tests).

```bash
cd /home/mwaddip/projects/codepalace/analyzers/ts && npm test 2>&1 | tail -5
```

Expected: 64 analyzer tests pass.

- [ ] **Step 2: Smoke-test cardano scene**

```bash
sed -i 's|opnet-scene.json|cardano-scene.json|' /home/mwaddip/projects/codepalace/phase2/scripts/PalaceRenderer.gd
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 --quit-after 5 2>&1 | grep -iE "composite|warning" | head -10
```

Expected: a few composite-related lines (composites visibly forming); no new push_warnings beyond pre-existing.

- [ ] **Step 3: Smoke-test opnet scene**

```bash
sed -i 's|cardano-scene.json|opnet-scene.json|' /home/mwaddip/projects/codepalace/phase2/scripts/PalaceRenderer.gd
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 --quit-after 5 2>&1 | grep -iE "composite|warning" | head -10
```

Expected: more composites firing in opnet (larger scene). No new warnings.

Verify the SCENE_JSON_PATH is back to `opnet-scene.json` (the project default) — `git diff phase2/scripts/PalaceRenderer.gd` should show no scene-path change.

- [ ] **Step 4: Update SESSION_CONTEXT.md**

Append to `SESSION_CONTEXT.md` after the existing Phase 2.5+ section:

```markdown
### Phase 2.6 — furniture system redesign (SHIPPED 2026-04-18 late)

- **`FurnitureFrequency.gd`** new module: per-scene `canonical → {tier, item_name}` assignment via two-tier model. Above the threshold percentile, functions become showpiece "obstacles" (hash-pick from a 13-item BIG_TIER_POOL); below, functions land in 13 hash-driven buckets, ranked by population per-scene, then assigned items by walking SMALL_TIER_PRIORITY (chairs are common, tables less so, etc.).
- **Bins gone entirely.** `compute_bin_map` deleted, `_function_bin_map` replaced by `_furniture_assignment`. The `traits_for(canonical, item_name, called)` signature drops `bin`.
- **Composability expanded.** `HOST_WHITELIST` (per-satellite) + `CAPACITY` (per-anchor + per-satellite) tables in `FurnitureGrouping.gd`. Greedy best-anchor: scans every CAPACITY-eligible member, picks the (anchor, satellites) combination that maximises consumed satellites; ties broken by ANCHOR_PRIORITY.
- **`_COMPOSITE_SIDE_ALLOC` schema redesigned.** Per-anchor `floor_slots` + `tabletop_slots`. `_composite_chair_positions` → `_composite_satellite_positions` generalized. Tabletop slots support `max_count` items distributed via `i/(N+1)` along the configured axis. Composite Surface satellites added to `unclaimed_tables` so plants can attract to e.g. a side-table next to a couch.
- **Vase added to TABLETOP_ITEMS.** `PLANT_ITEMS` renamed; floor-plant standalone.
- **HUD changes.** Added `large threshold` (default 90) and `small-tier size var` (default 0). Removed `size α`.
- 26 distinct items across small + big tiers. Rendering uses `FurnitureMesh.build_placeholder` (item-name-agnostic) — no new mesh code needed.

**Test counts after redesign:** 64 analyzer + ~135 GUT (490+ asserts). All green.

Spec: `docs/superpowers/specs/2026-04-18-codepalace-furniture-redesign-design.md`.
Plan: `docs/superpowers/plans/2026-04-18-codepalace-furniture-redesign.md`.
```

- [ ] **Step 5: Update phase2/HANDOFF.md**

Replace contents with:

```markdown
# Phase 2.6 handoff — furniture redesign shipped; pick next thread

Phase 2.6 furniture system redesign landed. Two-tier model (above threshold = showpieces, below = scenery via population funnel), per-anchor CAPACITY + per-satellite HOST_WHITELIST composability, generalised tabletop satellite placement. Full state in `project_furniture_redesign_shipped.md` and `SESSION_CONTEXT.md`.

**Next: pick a thread.** User directs at session start. Likely candidates:

- **Wall-hugging.** Storage items (dresser, wardrobe, chest-of-drawers, armoire) and beds prefer wall-adjacent placement. Currently scatter is uniform.
- **Corner preference.** Sculptures, mannequins, suits-of-armor bias toward room corners.
- **Module clustering.** Beyond pairs, all same-file functions visibly cluster within a room.
- **Orientation logic.** Couches face open sight lines, beds face walls (outside composites too).
- **Density feedback.** Visualise dropped items.
- **Silhouette meshes** (phase 2.5.1) — 26 per-item primitive compositions replacing `FurnitureMesh.build_placeholder`. The user mentioned they wanted to focus on "actual furniture designs" after this redesign — this is that thread.
- **Reorderable priority list HUD** — drag-and-drop UI for the user to tune `SMALL_TIER_PRIORITY` order live.

**Working conventions (unchanged):**
- User runs Godot with hot-reload (`-e` then F5); don't ask to restart.
- HUD dials > commit-and-observe for visual iteration.
- Preserve camera state on rebuilds.
- `Array[Rect2]` obstacles concatenate into `forbidden`.
- Commits follow `phase2: <topic>` or `phase2.6: <topic>`.
- Decoration must encode a real function (`feedback_data_driven_placement.md`).

**Anchor points:**
- `phase2/scripts/FurnitureFrequency.gd::assign_for_scene` — per-scene assignment.
- `phase2/scripts/FurnitureGrouping.gd::_groups_from_partition` — composite eligibility.
- `phase2/scripts/FurnitureLayout.gd::_place_composite` — composite layout.
- `phase2/scripts/FurnitureLayout.gd::_COMPOSITE_SIDE_ALLOC` — slot allocations per anchor.
- `phase2/scripts/PalaceRenderer.gd::_populate_room_furniture` — world-coord transform.
- Tests: `phase2/tests/test_furniture_frequency.gd` (NEW), `test_furniture_grouping.gd`, `test_furniture_layout.gd`.

Start by asking which thread to pursue, or propose your own based on what you see in the rendered scenes.
```

- [ ] **Step 6: Create memory entry**

Create `~/.claude/projects/-home-mwaddip-projects-codepalace/memory/project_furniture_redesign_shipped.md`:

```markdown
---
name: Phase 2.6 furniture redesign shipped
description: Two-tier furniture identity (threshold percentile = big/small split) with population-funnel small-tier item assignment; bins removed entirely
type: project
---

Phase 2.6 furniture system redesign shipped 2026-04-18.

**What landed:**
- New module `FurnitureFrequency.gd` computes `canonical → {tier, item_name}` per scene.
- Two-tier model: above threshold percentile (default 90) → big-tier showpieces (hash-pick from 13-item BIG_TIER_POOL); below → small-tier scenery via 13-bucket population funnel mapped to SMALL_TIER_PRIORITY.
- Bins removed. `compute_bin_map` deleted. `traits_for(canonical, item_name, called)` is the new signature.
- 26 distinct items across small + big tiers. Plant + vase as "any-Surface" satellites.
- Per-anchor CAPACITY + per-satellite HOST_WHITELIST drive composability; greedy best-anchor algorithm picks the combination that maximises consumed satellites.
- Generalised tabletop satellite placement via `_composite_satellite_positions` (replaces chair-only helper).
- HUD: `large threshold` (default 90) + `small-tier size var` (default 0); `size α` removed.

**Why:**
The previous hash → (family, bin) → item rule produced unrealistic distributions (50 plant-pots, 50 folding-chairs, 5 normal tables). Real houses have many chairs, fewer tables. The bucket-population funnel makes the visualization match real-house frequency without losing per-canonical determinism: a function's bucket is hash-driven, but the bucket's *population rank within the scene* drives item assignment.

**How to apply:**
- Per-scene assignment means same canonical may render as different items in different scenes (e.g., chair in cardano, side-table in opnet). Acceptable — each scene visualizes its own bloat character.
- Adding new items: extend `SMALL_TIER_PRIORITY` or `BIG_TIER_POOL`, `ITEM_TO_FAMILY`, `ASPECTS`, and (for anchors/satellites) `HOST_WHITELIST`/`CAPACITY`/`_COMPOSITE_SIDE_ALLOC`.
- Reorderable priority list HUD is deferred — current order is fixed in code.
- Silhouette meshes (phase 2.5.1) is the next likely thread per user comment about wanting "actual furniture designs."

Spec: `docs/superpowers/specs/2026-04-18-codepalace-furniture-redesign-design.md`.
Plan: `docs/superpowers/plans/2026-04-18-codepalace-furniture-redesign.md`.
```

Append to `~/.claude/projects/-home-mwaddip-projects-codepalace/memory/MEMORY.md`:

```markdown
- [Phase 2.6 furniture redesign shipped](project_furniture_redesign_shipped.md) — two-tier (threshold-driven big/small split) with population-funnel small-tier item assignment; bins removed
```

- [ ] **Step 7: Commit docs**

```bash
cd /home/mwaddip/projects/codepalace
git add SESSION_CONTEXT.md phase2/HANDOFF.md
git commit -m "$(cat <<'EOF'
phase2.6: session context + handoff for furniture redesign shipped

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

- [ ] **Step 8: Final verification**

```bash
cd /home/mwaddip/projects/codepalace
~/.local/bin/godot --headless --path phase2 \
    -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit 2>&1 | tail -8
cd analyzers/ts && npm test 2>&1 | tail -5
```

Expected: both green.

Report to user: "Phase 2.6 furniture redesign shipped. <N> GUT + 64 analyzer tests green. Hot-reload Godot to see the new vocabulary — small functions as scenery (chairs, plants, side-tables), big functions as showpiece obstacles (statues, beds, palace tables). `large threshold` slider controls the split; `small-tier size var` controls byte-influence on small items."

---

## Acceptance Criteria

Lifted from spec §10. Verify all before calling this plan done:

- [ ] Both cardano and opnet scenes render without any new push_warnings under default thresholds.
- [ ] At default threshold (90), small-tier scenery dominates rooms; big-tier showpieces are sparse and distinct.
- [ ] Composites visibly fire — at least one each of: dinner-table + chairs, desk + chair, side-table + plant-pot, couch + side-table, bed + nightstand. (Check by inspection of the rendered scene.)
- [ ] Threshold slider produces a clear visual A/B between scenery-heavy (90+) and obstacle-heavy (50-).
- [ ] Same canonical renders as the same item across rebuilds in the same scene; may differ across scenes.
- [ ] All tests from §8 of the spec green; existing tests pruned for deleted concepts (bins).
- [ ] No regressions in room sizing, box placement, plant-attract-to-tables, camera controls, doorway clearance.
