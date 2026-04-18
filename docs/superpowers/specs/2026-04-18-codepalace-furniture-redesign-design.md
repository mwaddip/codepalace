# CodePalace — Furniture System Redesign

**Date:** 2026-04-18
**Status:** Design complete, awaiting review.
**Supersedes:** none directly. Significantly redesigns the trait + item-assignment layer of the phase 2.5 furniture system (`2026-04-18-codepalace-furniture-design.md`); preserves the placement and grouping pipeline introduced by phase 2.5 and 2.5+ (`2026-04-18-codepalace-natural-pairs-design.md`).

---

## 1. Problem

The current furniture system maps each function to one of 24 (family × bin) cells via SHA-256 hash. The output: 50 plant-pots, 50 folding-chairs, 5 normal tables, scattered uniformly. That distribution doesn't match how a real house looks (chairs vastly outnumber tables, but the current scenes have it backwards) and the natural-pairs composite mechanic struggles to fire because the hash so rarely lands a Surface bin-≥4 item next to a chair-shaped Seating peer in the same file.

The goal of CodePalace is to make code bloat visceral. The fix: **separate "this is bloated" from "this is what it looks like."** Visual size encodes bytes; furniture *type* encodes "what's common in a house." Above a threshold percentile, functions become showpieces (statues, beds, palace-tables) — the obstacles, the bloat. Below the threshold, functions become scenery (chairs, plants, side-tables, lamps) — pretty, ordered, invisible. The scenery is dense the way it would be in a real house: lots of chairs, some tables, a few bookshelves.

Non-goals (explicit holds):
- Scene.json schema changes — none. All redesign work happens renderer-side.
- Analyzer changes — none.
- Reorderable priority list HUD — fixed in code initially; HUD reorder is its own design problem deferred to a follow-up.
- Reusing the bin-curve knob (`size α`) — bins disappear entirely.

---

## 2. Architecture overview

The grouping + placement pipeline (`FurnitureGrouping` → `FurnitureLayout`) stays. The trait + item-assignment layer changes substantially.

```
PalaceRenderer._build_palace
    │
    ▼
unique_funcs (existing)
    │
    ▼
FurnitureFrequency.assign_for_scene()    ← NEW MODULE
    │ (threshold percentile, bucket populations, rank → item map)
    ▼
canonical → {tier, item_name} map
    │
    ▼
FurnitureGrouping.group_room()           ← rewritten (composability rules)
    │
    ▼
Array[Group]
    │
    ▼
FurnitureLayout.layout_room()            ← extended (per-anchor satellite positions)
    │
    ▼
Array[Entry]
    │
    ▼
PalaceRenderer._populate_room_furniture()
```

**New module:** `FurnitureFrequency.gd` — pure-functions module. Computes the scene-wide assignment map per rebuild.

**Heavily modified:** `FurnitureTraits.gd`, `FurnitureGrouping.gd`, `FurnitureLayout.gd`, `FurnitureMesh.gd`, `PalaceRenderer.gd`.

**Untouched:** scene.json schema, analyzer pipeline, `FurnitureLayout.compute_calibration`, `FurnitureLayout._place_scatter`, `FurnitureLayout._place_cluster`, `FurnitureGrouping.group_room` partition logic (file-kin > dir-kin), HUD panel infrastructure.

---

## 3. Bucket → item funnel (small-tier)

Each below-threshold function is assigned a small-tier item via a four-step funnel.

### 3.1 Hash → bucket

```
bucket_id = (slot[0] * 16 + slot[1]) % 13
```

13 buckets, 256 possible hash combinations, low modulo bias. Slot indices come from the existing `BoxTraits.traits_slots(canonical)`. Deterministic — same canonical always lands in the same bucket regardless of scene.

### 3.2 Compute bucket populations per scene

Walk all small-tier functions (those at byte-rank below the threshold percentile — see §4). For each, increment a counter at its `bucket_id`. Result: `bucket_populations: Dictionary[int, int]` with at most 13 entries (some may be absent if no function lands there).

### 3.3 Rank buckets by population

Sort `(bucket_id, count)` pairs by count descending. Ties broken by `bucket_id` ascending for determinism.

### 3.4 Map ranks → priority list items

Walk the ranked list in order; assign the next item from the priority list to each bucket. Priority list (default order, configurable in code):

| Priority | Item | Family | Role |
|---------|------|--------|------|
| 1 | dining-chair | Seating | satellite |
| 2 | plant-pot | Accent | satellite (any-Surface) |
| 3 | book-stack | Storage | satellite |
| 4 | magazine-stack | Storage | satellite |
| 5 | lamp | Accent | satellite (side-surface) |
| 6 | vase | Accent | satellite (any-Surface) |
| 7 | picture-frame | Accent | satellite (small-surface) |
| 8 | side-table | Surface | small-anchor |
| 9 | coffee-table | Surface | small-anchor |
| 10 | nightstand | Storage | small-anchor |
| 11 | desk | Surface | small-anchor (chair host) |
| 12 | bookshelf | Storage | small-anchor (book-stack host) |
| 13 | floor-plant | Accent | standalone |

### 3.5 Underflow

If only K < 13 buckets are populated, the bottom 13-K priority items don't appear that scene. High-priority items effectively guaranteed (any non-trivial scene populates most buckets via SHA-256 hash distribution).

### 3.6 Per-function lookup

Build `canonical → item_name` from bucket assignments. A small-tier function's item is its bucket's assigned item.

---

## 4. Threshold + big-tier vocabulary

### 4.1 The threshold dial

A HUD slider [0, 100], default **90**. The slider value is the percentile cutoff: a function with byte rank ≥ slider% of all functions is big-tier; below is small-tier.

- **0** = cutoff at 0th percentile → every function big-tier (no small-tier funnel applied)
- **100** = cutoff at 100th percentile → no function big-tier (no showpieces; everything goes through the funnel)
- **90** = top 10% are big-tier

Computed scene-wide per rebuild.

**Tiebreak:** equal-bytes functions all classify the same way. Use the lowest rank of the byte value as the threshold, so any function whose byte value's lowest rank is ≥ threshold is big-tier.

### 4.2 Big-tier item assignment

No funnel. Straight hash-pick from the showpiece pool:

```
showpiece_index = slot[2] % 13
```

13 showpiece items, each with a fixed index:

| index | Item | Family | Role |
|-------|------|--------|------|
| 0 | regular-table | Surface | anchor (4 chairs + 1 plant/vase centre) |
| 1 | dinner-table | Surface | anchor (6 chairs + 1 plant/vase centre) |
| 2 | palace-long-table | Surface | anchor (10 chairs + 2 plant/vase distributed) |
| 3 | couch | Seating | anchor (1-2 side-table/magazine-stack) |
| 4 | single-bed | Seating | anchor (1 nightstand + 1 lamp) |
| 5 | twin-bed | Seating | anchor (2 nightstands + 2 lamps) |
| 6 | dresser | Storage | standalone showpiece |
| 7 | chest-of-drawers | Storage | standalone showpiece |
| 8 | wardrobe | Storage | standalone showpiece |
| 9 | armoire | Storage | standalone showpiece |
| 10 | mannequin | Accent | standalone showpiece |
| 11 | suit-of-armor | Accent | standalone showpiece |
| 12 | sculpture | Accent | standalone showpiece |

5 anchors + 7 standalone showpieces + 1 satellite-style for sculpture. Roughly: ~3 of every 13 big-tier functions become a "table" of some kind, ~4 of 13 become storage, ~3 of 13 become beds/couches, ~3 of 13 become art/decoration.

**Why slot[2]?** Slot 0 + slot 1 are bucket-driver for small-tier. Slot 2 is fresh entropy — no correlation between which bucket a function would have landed in (if it were small-tier) and which showpiece it gets (when it's big-tier). Keeps the two distributions independent.

**No frequency-rank for big-tier.** Showpieces are scarce by design. With ~10% of functions being big-tier and 13 item types, scenes naturally get a few of each — variety is itself the visual story.

### 4.3 Family is implicit

The new `FurnitureTraits.gd` hardcodes a static `ITEM_TO_FAMILY` lookup. The slot-0-is-family rule dies. Bins die. The `traits_for(canonical, item_name, called)` signature loses `bin`, gains `item_name` from the assignment map.

---

## 5. Composability rules

The current "table + chairs" composite expands to per-anchor satellite-type capacities and per-satellite host whitelists.

### 5.1 Per-anchor capacity table

What each anchor can hold:

| Anchor | Tier | Slot allocation per satellite type |
|--------|------|-----------------------------------|
| desk | small | 1 chair (front), 1 lamp/plant-pot/vase (top) |
| side-table | small | 1 vase/plant-pot/lamp/picture-frame (top) |
| coffee-table | small | 2-3 vase/plant-pot/magazine-stack/book-stack (top, distributed) |
| nightstand | small | 1 lamp/picture-frame (top), 1 plant-pot/vase (top) |
| bookshelf | small | 4 book-stacks (shelves) |
| regular-table | big | 4 chairs (sides), 1 vase/plant-pot (centre) |
| dinner-table | big | 6 chairs (sides), 1 vase/plant-pot (centre) |
| palace-long-table | big | 10 chairs (sides), 2 vase/plant-pot (distributed along long axis at 1/3 and 2/3; 1 item centres at 1/2) |
| couch | big | 1 side-table (one end), 1 magazine-stack (other end) |
| single-bed | big | 1 nightstand (one side), 1 lamp on it |
| twin-bed | big | 2 nightstands (both sides), 1 lamp each |

### 5.2 Per-satellite host whitelist

What each satellite can sit on:

| Satellite | Eligible hosts |
|-----------|---------------|
| dining-chair | desk, regular-table, dinner-table, palace-long-table |
| plant-pot | any Surface (small or big) |
| vase | any Surface |
| book-stack | bookshelf, side-table, nightstand, coffee-table |
| magazine-stack | side-table, coffee-table, couch |
| lamp | side-table, nightstand, desk |
| picture-frame | side-table, nightstand |
| side-table | couch (also a small-anchor for its own satellites — see dual-role note) |
| nightstand | single-bed, twin-bed (also a small-anchor for its own satellites) |

Both encoded as static `const` dicts in `FurnitureGrouping.gd`. Single source of truth.

**Dual-role items.** A few items appear as both anchors (in §5.1) and satellites (in §5.2). When a kin-group selects a composite, each item picks **one** role for that composite — never both at once. A side-table chosen as couch's satellite cannot simultaneously anchor a lamp; a side-table chosen as anchor of its own composite (lamp on top) cannot simultaneously be a couch satellite. The grouping algorithm picks the (anchor, satellites) combination that maximises consumed satellites globally for the kin-group; ties broken by preferring the bigger anchor (big-tier > small-tier; within tier, by capacity).

### 5.3 Grouping algorithm changes

Per-kin-group composite eligibility:

```
For each kin-group:
  satellites_by_anchor = {}  # anchor_item → list of compatible satellite members
  for m in members:
    if m.item_name is in any anchor's host_whitelist:
      for each anchor_item in HOST_WHITELIST[m.item_name]:
        if any group member has anchor_item:
          satellites_by_anchor[anchor_item].append(m)

  # Score eligible (anchor, satellites) combinations.
  # Pick the combination that maximises (satellites consumed) for that anchor.
  # Anchor wins ties by priority: bigger anchor preferred over smaller, big-tier over small-tier.

  if a winning composite exists with ≥1 satellite:
    emit composite(anchor, satellites_taken[:CAPACITY[anchor_item]])
    leftover = members - {anchor} - satellites_taken
    process leftover via existing scatter/cluster logic
  else:
    emit cluster (existing logic)
```

The bin gate is gone entirely. Composites form whenever a kin-group contains a host + at least one satellite that lists that host in its whitelist.

### 5.4 Plant-attract-to-tables extension

The existing plant-attract post-pass (`_place_plant`) widens to include **vase**. Both items sit on any unclaimed Surface entry — small-tier or big-tier, scatter-placed or composite-placed (as anchor *or* as Surface satellite of a bigger composite, e.g. a side-table satellite of a couch is still a usable Surface for a vase to land on). The constant `PLANT_ITEMS` is renamed `TABLETOP_ITEMS` and contains exactly `["plant-pot", "vase"]` — `floor-plant` is standalone (always scatters), and `potted-plant` is gone from the new vocabulary entirely.

The post-pass `unclaimed_tables` list extends: any composite entry whose `family == "Surface"` is a candidate, not just composite anchors. Implementation: `_place_composite` appends to `unclaimed_tables` for *every* Surface-family entry it emits (anchor + Surface satellites alike).

### 5.5 Composite placement extension

`FurnitureLayout._composite_chair_positions` becomes `_composite_satellite_positions` — generalised per-satellite-type slot allocation. The `_COMPOSITE_SIDE_ALLOC` dictionary entry per anchor expands:

```gdscript
const _COMPOSITE_SIDE_ALLOC := {
    "desk": {
        "slots": [
            {"type": "chair", "side": "long_a", "slot": 0},
            {"type": "tabletop", "side": "centre", "slot": 0, "items": ["lamp", "plant-pot", "vase"]},
        ],
    },
    "palace-long-table": {
        "slots": [
            # 10 chair slots distributed across long sides + short ends
            ...
            {"type": "tabletop", "side": "centre", "slot": 0, "items": ["plant-pot", "vase"], "max_count": 2},
        ],
    },
    ...
}
```

**Vertical placement:** chair slots place at floor (Y=0); tabletop slots place at anchor.dims.y (top of anchor).

**Tabletop multi-item layout:** uses the same `i/(N+1)` formula along the anchor's longer axis. 2 items → positions at 1/3 and 2/3. 1 item → centred at 1/2. Capacity declared via `max_count` per tabletop slot.

### 5.6 Cluster placement (unchanged)

Same biased-seed mechanic when no composite forms. Existing cluster code path handles all non-composite groups.

---

## 6. HUD knobs

Two new dials added to the existing furniture panel:

| Dial | Range | Default | Effect |
|------|-------|---------|--------|
| `large threshold` | [0, 100] | 90 | percentile cutoff for big-tier classification |
| `small-tier size variation` | [0.0, 1.0] | 0.0 | 0 = uniform small-tier sizes; 1 = full byte-driven sizing within small-tier |

**Removed dial:** `size α` (was a bin-curve knob; bins are gone).

Existing dials kept as-is: `furniture fill`, `cluster bias`, `cluster radius`, `composites on`, `LOG_SIDE_K`, `LOG_SIDE_P`, `bytes/voxel`, `fill_factor`, `box gap`, label scales, `door clear`, `perspective`.

A function's render size becomes:

```
if function is big-tier:
    size = bytes-driven (existing _compute_dims, scaled by furniture_bpv)
else (small-tier):
    base_size = (furniture_bpv-derived constant — uniform small)
    if size_variation > 0:
        size = base_size * lerp(1.0, byte_factor, size_variation)
    else:
        size = base_size
```

`base_size` derives once per scene from the calibration loop — guarantees small-tier items don't overflow rooms even at variation=0.

---

## 7. Migration impact

### 7.1 Survives intact

- `FurnitureLayout.compute_calibration` — still drives `furniture_bpv`.
- `FurnitureLayout._place_scatter` / `_rect_collides` / `_seeds_from_canonical` / retry loop.
- `FurnitureLayout._place_cluster` — biased-seed cluster placement unchanged.
- `FurnitureLayout._place_plant` — extends to vase via `TABLETOP_ITEMS` widening; `unclaimed_tables` post-pass now considers composite Surface satellites in addition to anchors.
- `FurnitureGrouping.group_room` partition logic (file-kin > dir-kin).
- The HUD panel infrastructure, all other dials.
- Scene.json schema and analyzer.

### 7.2 Rewritten

- **`FurnitureTraits.traits_for(canonical, item_name, called)`** — new signature; family derived from item via `ITEM_TO_FAMILY` lookup; bins removed entirely. Color/material/wear slots stay (still hash-driven).
- **`FurnitureLayout.ASPECTS`** — adds 7 new items (vase, lamp, magazine-stack, book-stack, picture-frame, coffee-table, bookshelf). Existing 24 keep their aspects. Some old items disappear from active use (folding-chair, small-round-table, etc. survive as unused entries — left in for future flexibility, no maintenance cost).
- **`FurnitureLayout._COMPOSITE_SIDE_ALLOC`** — adds 9 new anchor entries (5 small-anchors + 4 new big-anchors beyond dinner/palace). Each entry now also carries a `vertical_placement` per slot ("floor" or "tabletop") and a `max_count` per tabletop slot.
- **`FurnitureLayout._composite_chair_positions` → `_composite_satellite_positions`** — generalised per-satellite-type. Tabletop slots use `i/(N+1)` formula along anchor's longer axis (centred for 1 item).
- **`FurnitureGrouping._groups_from_partition`** — replaces single `CHAIR_ITEMS` constant with per-anchor capacity table + per-satellite host whitelist; greedy match picks (anchor, satellites) combination that maximises consumed satellites; bin gate removed.
- **`FurnitureMesh.build_placeholder`** — placeholder dispatch grows to 31 items (24 current + 7 new).
- **`PalaceRenderer._populate_room_furniture`** — calls `_FurnitureFrequency.assign_for_scene` once per rebuild before grouping; threads the assignment map into both modules.

### 7.3 Deleted

- `FurnitureLayout.compute_bin_map` — bins are gone.
- All `bin_map` parameters threading through grouping/layout/renderer.
- The `bin` field on Member dicts.
- HUD `size α` dial — bin-curve knob; obsolete with bins gone. Remove from panel + state vars.
- `COMPOSITE_ANCHOR_BIN_MIN` constant.

### 7.4 New module: `FurnitureFrequency.gd`

Pure functions (RefCounted), no Godot nodes.

```gdscript
# Public:
static func assign_for_scene(
    unique_funcs: Array,         # of {canonical, bytes}
    threshold_percentile: float  # [0, 100]
) -> Dictionary
# Returns: {canonical: {tier: "big"|"small", item_name: String}}

# Helpers (internal, _-prefixed but static-callable for tests):
static func _bucket_id(canonical: String) -> int
static func _split_by_threshold(unique_funcs: Array, percentile: float) -> Dictionary
    # Returns {"small": [funcs], "big": [funcs]}
static func _assign_small_tier(small_funcs: Array) -> Dictionary
    # Returns canonical → item_name via bucket-rank funnel
static func _assign_big_tier(big_funcs: Array) -> Dictionary
    # Returns canonical → item_name via slot[2] hash-pick
```

### 7.5 Order of operations in renderer

In `PalaceRenderer._build_palace`:
1. Compute `_unique_funcs` (existing).
2. `_furniture_assignment = _FurnitureFrequency.assign_for_scene(_unique_funcs, _large_threshold)`
3. Compute `_furniture_bpv` via existing calibration.
4. For each room: group with assignment map, then layout, then render.

The assignment map is cached per rebuild (changes only when threshold dial moves or scene reloads). Grouping and layout look up `item_name` from the map instead of computing via traits.

---

## 8. Testing

### 8.1 New file: `phase2/tests/test_furniture_frequency.gd`

- `bucket_id` deterministic and within [0, 12]
- threshold split correctness — 90% threshold puts top 10% in big-tier
- threshold edge cases — 0 → all big, 100 → all small
- bucket population counting on a synthetic scene
- ranking stable under tied populations (lower bucket_id wins)
- rank → priority-item assignment matches priority list order
- underflow tail-drop — only K populated buckets → only top-K items appear
- big-tier hash-pick — same canonical always picks the same showpiece
- two scenes can independently rank the same canonicals to different items (per-scene assignment)

### 8.2 Update: `phase2/tests/test_furniture_grouping.gd`

- new composability tests per anchor type (couch + side-table + magazine-stack, bed + nightstand + lamp, etc.)
- per-satellite host whitelist enforcement (e.g., lamp on a dinner-table → not eligible)
- chair-specific tests rewritten to use the generalised composite path
- the "dinner-table + chair" tests survive but reference the new pipeline

### 8.3 Update: `phase2/tests/test_furniture_layout.gd`

- `_composite_satellite_positions` tests for tabletop slots: vase/plant-pot centred on small surface, distributed on palace-long-table
- existing chair-position tests survive renamed (`_composite_chair_positions` → `_composite_satellite_positions` with `chair` slot type)
- delete bin-map tests (`compute_bin_map` is gone)
- existing plant-attract-to-tables test extends to vase

### 8.4 Sanity targets

Both committed scenes (cardano, opnet) render without push_warnings under default thresholds. Composites visibly fire with at least one occurrence of every default-priority item type in the larger scene (opnet). Threshold slider produces a clear visual A/B (90 = scattered scenery; 50 = obstacle-heavy).

---

## 9. Risks / unknowns

- **Composability greedy match ambiguity.** When a kin-group has multiple eligible anchors (e.g., file with desk + side-table + chair + lamp), the algorithm picks one anchor and the other becomes scatter. Greedy maximises satellites consumed by the chosen anchor; ties broken by anchor priority. May produce unexpected groupings — surfacing an actual case will tell us if the heuristic needs refinement.
- **Bucket count vs item count rigidity.** 13-and-13 is locked. If the priority list changes length, the bucket modulo also changes. Acceptable initially; if the user wants to play with shorter lists later, a "padding to 13" rule keeps the modulo stable.
- **Per-scene ranking flips canonical identities.** A canonical's furniture is per-scene, not per-canonical. The same function might be a chair in cardano and a magazine-stack in opnet. Confirmed acceptable for honest visualization; may surprise users initially.
- **Vase + plant-pot both attract to tables.** With both available as "any-Surface" satellites, a popular table might get two plant-shaped items competing for the centre. The post-pass handles one-per-table; second one falls through to floor-scatter. Acceptable.
- **Big-tier showpiece distribution at low thresholds.** At threshold = 50 (half the scene is big-tier), 13 showpiece types distributed over ~250 functions = ~19 of each. Might read as monotonous despite size variation. If problematic, add showpiece variation logic later (sub-types? colours that shift with bytes?). Out of scope for this design.
- **HUD dial ordering.** The new `large threshold` dial probably belongs near the top of the panel since it gates everything else. The new `small-tier size variation` belongs grouped with it. Reorder during implementation.

---

## 10. Acceptance criteria

- Both cardano and opnet scenes render without any new push_warnings under default thresholds.
- At default threshold (90), small-tier scenery dominates rooms; big-tier showpieces are sparse and distinct.
- Composites visibly fire — at least one each of: dinner-table + chairs, desk + chair, side-table + plant-pot, couch + side-table, bed + nightstand.
- Threshold slider produces a clear visual A/B between scenery-heavy (90+) and obstacle-heavy (50-).
- Same canonical renders as the same item across rebuilds in the same scene; may differ across scenes (per-scene ranking).
- All tests from §8 green; existing tests pruned for deleted concepts (bins) and updated for new pipeline.
- No regressions in room sizing, box placement, plant-attract-to-tables, camera controls, doorway clearance.
