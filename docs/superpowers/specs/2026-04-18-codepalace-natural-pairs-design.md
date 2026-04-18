# CodePalace Phase 2.5+ — Natural Pairs Design

**Date:** 2026-04-18
**Status:** Design complete, awaiting review.
**Supersedes:** n/a (extension of phase 2.5 furniture pipeline; no prior spec on grouping).
**Preceding specs:** `2026-04-18-codepalace-furniture-design.md` (furniture pipeline), `2026-04-17-codepalace-palace-model-design.md` (room/corridor model).

---

## 1. Problem

Phase 2.5's furniture pipeline scatters every item independently via a per-canonical hash seed. A palace-long-table ends up alone in a room with its six dining-chairs flung to random corners — functions that live in the same file do not read as "belonging together," and the ITEM_GAP rule forces visible padding between a table and each chair that would, in a real dining room, be tucked directly against the table edge.

This phase introduces **natural pairs**: a grouping layer between the analyzer output and the placement loop that (a) biases kin-related items toward each other, and (b) fuses certain anchor+satellite combinations into rigid composite units that internal-gap-zero themselves.

Non-goals (explicit holds for later):
- Silhouette meshes for composites (shared bases, tablecloths) → phase 2.5.1.
- Bed + nightstand composites → deferred; the composite machinery introduced here is a trivial extension once shipped.
- Orientation logic outside composites → thread 5.
- Wall-hugging Storage, corner-preferred Accent → threads 2 & 3.

This spec is scoped to **Surface + Seating composites only**, plus a lightweight cluster tier for all other kin-related items.

---

## 2. Kinship signal

Each function carries a canonical of the form `path/to/file.ts::symbolName`. Two signals fall out of it, in decreasing strictness:

- **File-kin** — two functions share kinship if their canonicals agree up to `::`. Strongest signal: same-file functions are already the developer's mental "working set."
- **Dir-kin** — two functions share kinship if the parent directory of each file agrees. Looser signal; picks up utility modules that live together.

An item with a file-kin peer never gets promoted to dir-kin. File-kin is always preferred when available; dir-kin is the fallback for items whose file is singleton-occupied.

The scene.json schema is unchanged — these signals derive from existing `canonical` strings at render time, so thresholds remain HUD-tunable without regenerating scenes.

---

## 3. Module architecture

Grouping lives renderer-side as a new module between the analyzer output and `FurnitureLayout.layout_room`:

```
room.functions + bin_map
        │
        ▼
FurnitureGrouping.group_room()   ← new module
        │
        ▼
Array[Group]
        │
        ▼
FurnitureLayout.layout_room()    ← signature changes
        │
        ▼
Array[Entry]  (with optional composite_id)
        │
        ▼
PalaceRenderer._populate_room_furniture()
```

`FurnitureGrouping.gd` is a pure-functions module (RefCounted, no Godot nodes), consistent with `FurnitureLayout` and `FurnitureTraits`.

### 3.1 Group data shape

```gdscript
Group = {
    tier: String,            # "composite" | "cluster" | "scatter"
    kinship: String,         # "file" | "dir" | "none"
    anchor: Member,          # always present
    satellites: Array,       # of Member; 0..N
}

Member = {
    canonical: String,
    bytes: int,
    called: bool,
    family: String,          # from FurnitureTraits
    bin: int,                # from bin_map
    item_name: String,       # from FurnitureTraits
}
```

### 3.2 Module contract

`FurnitureGrouping.group_room(functions: Array, bin_map: Dictionary) -> Array[Group]`

- **Pre:** `functions` non-empty; every canonical unique; `bin_map` covers all canonicals.
- **Post:** the multiset union of `group.anchor + group.satellites` across all returned groups equals the input `functions` set exactly — no item is lost, none duplicated.
- **Invariant — composite:** `tier == "composite"` implies all of: `anchor.family == "Surface"`, `anchor.bin >= 4`, `len(satellites) >= 2`, every `s.item_name in {dining-chair, folding-chair, armchair}`.
- **Invariant — scatter:** `tier == "scatter"` implies `len(satellites) == 0`.
- **Invariant — cluster:** `tier == "cluster"` implies `len(satellites) >= 1`.

`FurnitureLayout.layout_room(groups: Array, bpv: float, box_obstacles: Array, room_h: float, doorways: Array) -> Array[Entry]`

- **Pre:** every Group satisfies the grouping invariants above; anchor present on every group.
- **Post:** returned entries cover every anchor and every satellite across all input groups; entries from the same composite share a `composite_id`; no two entries overlap each other beyond `ITEM_GAP`; no entry overlaps a box obstacle or a doorway rect.

No backward-compat shim — the old `layout_room(room, bpv, bin_map, box_obstacles, room_h, doorways)` signature is replaced. `PalaceRenderer` calls `FurnitureGrouping.group_room` first, then `FurnitureLayout.layout_room` with the result. Tests update accordingly.

---

## 4. Grouping algorithm

Input: a list of functions within a room, each already bin-mapped.

```
1. For each function:
       enrich with traits (family, bin, item_name).
       key_file = canonical[:canonical.rfind("::")]
       key_dir  = path.dirname(key_file)

2. Partition by key_file.
   For each partition with size >= 2:
       mark all members as kinship="file".
       store as a kin-group keyed by ("file", key_file).

3. For every function still unassigned (singleton in its file):
       partition by key_dir.
       For each partition with size >= 2:
           mark members as kinship="dir".
           store as a kin-group keyed by ("dir", key_dir).

4. Remaining unassigned functions are solo (kinship="none").

5. For each kin-group:
   a. Sort members by (bin desc, bytes desc). Let top = members[0].
   b. chair_satellites =
          { m in members : m.family == "Seating"
                          and m.item_name in {dining-chair, folding-chair, armchair} }
      COMPOSITE_ANCHOR_ELIGIBLE = (top.family == "Surface" and top.bin >= 4)
   c. If COMPOSITE_ANCHOR_ELIGIBLE and len(chair_satellites) >= 2:
          capacity = composite_capacity(top.item_name)  # see §5.4
          # chair_satellites preserves the (bin desc, bytes desc) order from 5a.
          taken    = chair_satellites[:capacity]
          overflow = chair_satellites[capacity:]
          other    = members \ ({top} ∪ chair_satellites)
          emit Group(tier="composite", kinship=<from step 2/3>,
                     anchor=top, satellites=taken)
          emit a scatter Group for every item in overflow ∪ other.
   d. Else if len(members) >= 2:
          emit Group(tier="cluster", kinship=<from step 2/3>,
                     anchor=top, satellites=members \ {top})
   e. Else:  # single-member kin-group cannot exist by construction;
             # defensive branch — emit scatter.
          emit Group(tier="scatter", kinship="none",
                     anchor=members[0], satellites=[])

6. For every kinship="none" function:
       emit Group(tier="scatter", kinship="none",
                  anchor=fn, satellites=[]).
```

### 4.1 Key rules captured

- **File-kin beats dir-kin.** An item with a file-kin peer never looks for dir-kin relatives.
- **Anchor is the largest *eligible Surface* item, not the kin-group's overall top.** *Post-implementation correction:* the spec originally said "Sort members by (bin desc, bytes desc); top = members[0]" and used that top as anchor. That selection rule kills composites whenever the byte-largest kin member happens to be a non-Surface family (e.g., a Storage dresser). The implementation searches eligible Surface anchors directly and picks the largest among them; non-anchor non-satellite members scatter as before.
- **One anchor per kin-group.** If a file has two Surface items (rare), the bigger claims all chair satellites; the smaller becomes a scatter singleton.
- **Composite overflow → scatter.** Extras past anchor capacity don't cluster around the composite — they get separate scatter placements. Cleaner separation; the composite's footprint is stable.
- **Non-chair Seating breaks composite eligibility.** Couches, beds, etc. with a compose-eligible Surface become a cluster, not a composite. Clustering handles them fine; compositing would force awkward tucking.
- **Clusters accept cross-family kin.** A file with 1 dresser + 1 chair + 1 table becomes a cluster — all three items get pulled together even though they span families.
- **Desk (bin 3) is explicitly not a composite anchor.** A desk visually seats one chair, not two+ — the ≥2-satellite rule doesn't match desk geometry. A file with 1 desk + 3 chairs becomes a cluster (all four items pulled together), not a forced multi-chair desk composite. This is why `COMPOSITE_ANCHOR_BIN_MIN = 4`, not 3.

### 4.2 Edge cases

| Case | Outcome |
|------|---------|
| All kin are Surface (no Seating) | cluster (biggest Surface as anchor) |
| Kin has ≥2 Seating but no Surface | cluster (biggest Seating as anchor) |
| Kin-group of exactly 2 Seating | cluster, larger Seating as anchor |
| palace-long-table + 15 chairs in one file | composite with 10 chairs + 5 scatter singletons |
| dinner-table + 1 chair in one file | cluster (below satellite min) |
| regular-table + 4 chairs in one file | cluster (anchor bin 2 < 4) |

---

## 5. Placement pipeline

`FurnitureLayout.layout_room` iterates groups in **total-bytes descending** order. Each group places according to its tier.

### 5.1 Composite placement

1. Compute composite bounding footprint: `(anchor.dims.x + 2 × chair_reserve) × (anchor.dims.z + 2 × chair_reserve)` where `chair_reserve = max(s.dims.x, s.dims.z for s in satellites) + CHAIR_MARGIN` (see §5.4 — chair dims vary with per-function bytes, so the reservation is derived at placement time, not a fixed constant).
2. Treat the composite as a single rigid entry for the standard retry loop — same collision checks against other placed entries, box obstacles, doorways.
3. Composite yaw: one `yaw_idx * 90°` drawn from the anchor's hash seed (same seed source as scatter items). The whole composite rotates as a unit.
4. On successful placement, emit **N+1 entries**:
   - anchor at its position (inside the composite's footprint)
   - each chair at a fixed local offset from the anchor (see §5.4 for chair positions within the composite)
   - all entries share a `composite_id` — a stable id derived from `anchor.canonical` hash.
5. **Degradation on failure** — if MAX_RETRIES exhausts without placement, the composite does not drop. It degrades to a cluster: emit the anchor at the best-found cluster-style position, then place each chair-satellite via cluster-satellite logic (§5.2). This guarantees composites never lose data.

### 5.2 Cluster placement

1. Place anchor with normal scatter seeds (from `_seeds_from_canonical(anchor.canonical)`).
2. For each satellite (sorted by bytes desc):
   - Compute biased seeds: `(anchor_pos + cluster_bias_strength × (hash_offset within cluster_bias_radius_factor × anchor.footprint))`.
   - Run the standard retry loop.
   - If no fit within the biased window after MAX_RETRIES, widen to a full-room scatter for one more retry round.
   - If that also fails, drop with `push_warning` (same as scatter drops today).
3. All cluster entries omit `composite_id` (absent = not a composite).

### 5.3 Scatter placement

Unchanged — today's code path.

### 5.4 Composite capacity and chair positions

For each compose-eligible anchor type, a fixed per-side allocation:

| Anchor             | Nominal dims (x × z) | Long-side cap | Short-end cap | Max chairs |
|--------------------|----------------------|---------------|---------------|------------|
| desk               | 1.8 × 1.0            | 1             | 0             | 1          |
| dinner-table       | 2.5 × 1.1            | 2             | 1             | 6          |
| palace-long-table  | 4.0 × 1.0            | 4             | 1             | 10         |

**`chair_reserve` is derived at placement time**, not fixed: `chair_reserve = max(s.dims.x, s.dims.z for s in satellites) + CHAIR_MARGIN` where `CHAIR_MARGIN = 0.15`. The same reservation is used uniformly on all four sides of the anchor. Chair sizes vary widely with function bytes (bin-0 chair vs bin-5 chair can differ 10×), so a fixed constant would under- or over-reserve unpredictably.

**Chair-to-position assignment.** Satellites are ordered by (bin desc, bytes desc) — the same sort as step 5a of the grouping algorithm. The first chair in this sorted order goes to the first fill position; the second to the second; and so on. This means the largest chair in a composite sits at the first long-side A slot; smallest chair ends up at a short-end if capacity is full. Determinism: same input → same position assignment.

**Fill order of positions:** long side A slot 1 → long side A slot 2 → ... → long side B slot 1 → ... → short end 1 → short end 2. Each side fills with chairs at evenly-spaced centers `i/(N+1)` for `i in 1..N`, where N is the side's chair count after allocation.

**Chair yaw within composite** (convention: yaw=0 faces +x, yaw=90 faces +z):
- Long side A (+z edge of anchor): yaw=270° (chair faces −z, toward table center)
- Long side B (−z edge of anchor): yaw=90° (chair faces +z, toward table center)
- Short end 1 (+x edge of anchor): yaw=180° (chair faces −x)
- Short end 2 (−x edge of anchor): yaw=0° (chair faces +x)

These are chair yaws *relative* to the composite's local frame. The composite's own yaw adds on top when emitted to the world.

**Chair size.** Each chair's `dims` derives from its own `bytes` via the existing `_compute_dims`. No clamping to match the anchor — the size encodes the chair's own function. A palace-long-table with one bin-0 folding-chair at its end is expected; the mismatch encodes a real byte-size relationship.

**Composite placement reference frame.** The composite's position is the (min-x, min-z) corner of its bounding footprint. The anchor sits at `(chair_reserve, chair_reserve)` inside this frame. Chairs sit at their side-specific offsets relative to the anchor edges.

### 5.5 Plant attraction

Composite anchors count as `unclaimed_tables` just like scatter-placed Surface entries. A plant from a later group can still land on a composite table's top. The `table` passed into `FurnitureLayout`'s existing plant-attract code path uses the anchor's position / footprint / dims, not the composite's bounding fp. Plants rendered on a composite table get their own entry (not part of the composite_id grouping).

### 5.6 Processing order inside `layout_room`

1. Group pool sorted by total bytes desc.
2. For each group: dispatch by tier. Within cluster/composite, bulk-emit the N or N+1 entries.
3. Plant post-pass: as today, runs after all other groups place. It walks the existing `unclaimed_tables` list.

This preserves the existing "plants last" invariant without special-casing composites.

---

## 6. HUD / tuning knobs

Added to the existing furniture panel:

| Dial | Range | Default | Effect |
|------|-------|---------|--------|
| `cluster_bias_strength` | [0.0, 1.0] | 0.7 | 0 = full scatter (no pull), 1 = glued to anchor |
| `cluster_bias_radius_factor` | [1.0, 5.0] | 2.5 | Multiplier on anchor footprint for bias window |
| `composite_enable` | bool | on | When off, composites degrade to clusters (A/B comparison) |

Threshold constants (kept in-code, not HUD — they change less often):

| Constant | Value | Purpose |
|----------|-------|---------|
| `COMPOSITE_ANCHOR_BIN_MIN` | 3 | Desk (bin 3), dinner-table (bin 4) and palace-long-table (bin 5) compose. *Tightened from 4 → 3 post-implementation when the original threshold produced 0 visible composites in committed scenes.* |
| `COMPOSITE_SATELLITE_MIN` | 1 | Minimum chair satellites to form a composite. *Lowered from 2 → 1 post-implementation; desk-with-1-chair is a valid composite.* |
| `CHAIR_MARGIN` | 0.15 | Extra buffer added to `max(chair.dims.x, chair.dims.z)` for composite perimeter reservation |

---

## 7. Testing

### 7.1 New file: `phase2/tests/test_furniture_grouping.gd`

- file-kin with 2 chairs + dinner-table → composite
- file-kin with 1 chair + dinner-table → cluster
- file-kin with 3 chairs + regular-table (bin 2) → cluster (anchor below threshold)
- file-kin with 2 couches + dinner-table → cluster (couches aren't chair-shaped)
- file-kin with palace-long-table + 15 dining-chairs → composite(10 chairs) + 5 scatter
- dir-kin promotion only for items without a file-kin peer
- kinship="none" items → scatter singletons
- lossless round-trip: `sum(len(g.satellites) + 1 for g in groups) == len(functions)`
- no duplicate canonicals across output groups

### 7.2 Extend: `phase2/tests/test_furniture_layout.gd`

- composite placed as one rigid unit — all N+1 entries share composite_id
- composite fails placement → degrades to cluster (same anchor, biased satellites, composite_id absent)
- cluster satellites land within `cluster_bias_radius_factor × anchor.footprint` of anchor position
- composite overflow → extras from the grouping stage become scatter singletons in the output
- composite respects box_obstacles + doorways (rejection on composite bbox, not individual pieces)
- composite anchor counts as unclaimed_table for plant attraction

### 7.3 Sanity targets

Both committed scenes (cardano, opnet) render without push_warnings when composite_enable is on and grouping is active. Total placed entry count matches the function count — no drops.

---

## 8. Implementation sketch (non-normative)

File changes:

- **New:** `phase2/scripts/FurnitureGrouping.gd` (~150 LOC).
- **Modified:** `phase2/scripts/FurnitureLayout.gd` — signature change + composite/cluster branches in `layout_room`. ~100 LOC added.
- **Modified:** `phase2/scripts/PalaceRenderer.gd::_populate_room_furniture` — call `FurnitureGrouping.group_room` before `layout_room`. ~10 LOC.
- **Modified:** `phase2/scripts/PalaceRenderer.gd` HUD panel — three new dials. ~30 LOC.
- **New:** `phase2/tests/test_furniture_grouping.gd`.
- **Modified:** `phase2/tests/test_furniture_layout.gd`.

No analyzer changes. No scene.json schema changes. No new dependencies.

---

## 9. Risks / unknowns

- **Composite bounding footprint can be large** — a palace-long-table composite is ~5.4 × 2.4. Rooms with many boxes may fail composite placement more often than expected. The degrade-to-cluster fallback handles this cleanly, but the user should see whether the degradation rate is high on the opnet scene (which has heavy box density). Mitigation: if degradation is >50% on opnet, drop `composite_enable` default to off and let the user toggle in.
- **Adjacent-chair touching at full capacity** — palace-long-table has 4 long-side slots at table-local positions `i × length / 5` for i ∈ {1..4} (so 0.8, 1.6, 2.4, 3.2 for a 4.0-long table). Center-to-center spacing is 0.8. If satellite chairs all derive to an x-footprint of ~0.8 or more (a full-bin-5 dining-chair with a large `size_modulation`), the chairs will touch edge-to-edge. The internal no-gap rule already permits touching; this is acceptable for placeholder meshes. Phase 2.5.1 silhouettes may need a side-slot cap keyed to `chair_reserve` if it reads worse than scatter.
- **dir-kin coverage** — some rooms may have too many dir-kin items, creating overly-aggressive clustering. Watch for rooms where the cluster bias makes most items pile into one corner. Mitigation: if this happens on a real scene, tighten dir-kin to require a shared grandparent directory instead of immediate parent.
- **composite_id uniqueness across rooms** — derived from `anchor.canonical` hash. Canonicals are globally unique, so ids are too. No collision risk.

---

## 10. Acceptance criteria

- Both cardano and opnet scenes render without any new push_warnings.
- Same-file functions visibly read as "belonging together" on inspection.
- At least one dinner-table composite and at least one palace-long-table composite is visibly recognisable (rigid chairs-around-table arrangement) in one of the two scenes.
- `composite_enable` toggle produces a clear A/B difference.
- All tests from §7 green; existing GUT + analyzer tests unchanged and green.
- No regressions in room size calibration, box placement, plant attraction, or camera controls.
