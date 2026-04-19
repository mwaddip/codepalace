# CodePalace — Composite Unit Refactor (Phase 2.5.1 follow-up)

**Date:** 2026-04-19
**Status:** Design complete, awaiting review.
**Supersedes:** none. Replaces the composite-satellite yaw-correction chain and the plant-attract post-pass with a unified `FurnitureUnit` pipeline.

---

## 1. Problem

Phase 2.5.1 silhouettes shipped, and the session that followed spent hours chasing composite-satellite yaw bugs. Six per-entry correction formulas were tried (yaw-swap, asymmetric sign_x mirror, universal mirror, look_at atan2, snap-to-90, snap-by-dominant-axis); each fixed some configurations and broke others. The root cause is architectural, not formulaic.

### Why the current design is load-bearing wrong

Three transforms are composed across two modules:

1. `FurnitureLayout._composite_satellite_positions` emits each satellite's composite-local position + yaw (facing the anchor).
2. `FurnitureLayout._place_composite` bakes the composite's `yaw_idx` rotation into each satellite's room-local position via `_rotate_footprint_local`, but stores `yaw = fposmod(composite_yaw + slot_yaw)` as a plain sum.
3. `PalaceRenderer._populate_room_furniture` mirrors each entry independently: position mirrors per `sign_x` (east = X-flip, west = Z-flip), yaw mirrors via a universal `180 − yaw`. The position and yaw mirrors don't share an axis convention, so satellite orientation drifts relative to its anchor on one side or the other.

Stacked this way, every patch has to re-derive a formula that composes `yaw_idx`, `slot_yaw`, and two `sign_x` variants correctly — per entry, forever. There's no clean place to put the fix.

### Adjacent pain

The "attract plants to tables" post-pass (`unclaimed_tables` + `_place_plant`) has the same smell: it's a second phase that snaps items to targets *after* placement is done. It imposes an ordering constraint (non-plants must place before plants) and uses world positions to find hosts. The user has explicitly called this pattern out as wrong: *"'X attracts Y' has been replaced by the compositor."*

### The reframe

The composite is not a group of N+1 independent entries that happen to share a `composite_id`. It's a **rigid unit** — anchor + satellites + nested tabletop decorations — composed once in a neutral local frame, then placed into the room as a single transform. The room mirror operates on the unit's root only; children inherit via Godot's scene-tree transform. Per-entry yaw correction disappears.

---

## 2. Goals and non-goals

### Goals

1. **Compose composites as whole units before placing them.** Anchor + satellites + any nested tabletop decorations are baked into a composite-local manifest at construction time. No room coords, no `sign_x`, no mirror math in the manifest.
2. **Unify all furniture placement under a single `FurnitureUnit` data shape.** Composite, cluster, scatter all emit units. The renderer iterates units and builds one Node3D subtree per unit.
3. **Place composites first, in sensible spots.** Wall-huggers (bed, desk, wardrobe, couch, bookshelf, dresser, armoire, chest-of-drawers) flush against walls; centre-seekers (dinner-table, regular-table, palace-long-table, coffee-table) arranged on a golden-angle spiral around the room centre.
4. **Replace the attract post-pass with cross-kin redistribution.** Plant-pot / vase / book-stack / magazine-stack / armchair / lone-coffee-table without a kin composite get pulled into eligible tabletop / floor slots on existing composites. Same mechanism as the 2.6.1 chair redistribution, generalised.
5. **Add a U-shape couch composite.** Couch + 2 armchairs + optional coffee-table (with optional tabletop plant), as a conversation set. Wall-hugging with its back to the outer wall.
6. **Delete everything the new architecture makes unnecessary.** Per-entry yaw correction, `_rotate_footprint_local`, `_composite_satellite_positions`'s room-coord baking, `unclaimed_tables`, `_place_plant`, `TABLETOP_ITEMS`, the renderer's pre-pass, and the lamp slots in bed / twin-bed.

### Non-goals (explicit holds)

- **Silhouette changes.** `FurnitureMesh` is untouched. All 26 silhouette builders stay as shipped in phase 2.5.1.
- **Analyzer or scene.json changes.** Pure renderer + layout refactor. `called=true` default and symbol-index pipeline stay as they are.
- **New items.** Item vocabulary stays at 26. No new `item_name` values added.
- **Wall-affinity for scatter items.** Only composite anchors are wall-seekers or centre-seekers. Scatter items stay scatter (hash-driven random placement).
- **Recursive nested composites beyond depth 1.** A satellite's `floor_slots` are never filled from its own kin — a side-table that's a short-end satellite of a couch doesn't bring its own side-table neighbour. Only `tabletop_slots` recurse, and only one level deep.
- **Wall-hugger orientation heuristics beyond "back to wall".** No "couch facing the fireplace" or "desk near window" logic. Back-to-wall + door-facing is the full spec.
- **Paintings, windows, cross-room doors, shipped-view.** All deferred (unchanged from current backlog).

---

## 3. Architecture

### 3.1 Module layout

```
 FurnitureGrouping          FurnitureComposite        FurniturePlacer           FurnitureLayout
 ─────────────────          ──────────────────        ────────────────          ────────────────
 functions[]  ──→ groups ──→ composite groups ──→ units ──→ placed units ──→ Array[FurnitureUnit]
   (kin + redistribution)     (rigid unit baked           (world placement
                               in composite-local          per strategy:
                               frame; no room coords)      wall-hugger /
                                                           centre-spiral /
                                                           scatter / cluster)
                                                                │
                                                                ▼
                                                        PalaceRenderer
                                                        (one Node3D subtree
                                                         per unit, one world
                                                         transform at root;
                                                         children inherit)
```

### 3.2 Module-level shifts from today

| Module | Today | After |
|--------|-------|-------|
| `FurnitureGrouping.gd` | File-kin > dir-kin grouping; 2.6.1 cross-kin chair redistribution | + cross-kin redistribution for plants / vases / book-stacks / magazine-stacks / armchairs / lone coffee-tables; same kin-pass semantics |
| `FurnitureComposite.gd` | Does not exist | New module. Builds `FurnitureUnit` from composite group — bakes anchor + satellites + nested tabletop decorations in composite-local frame. Pure function; no room coords in/out. |
| `FurniturePlacer.gd` | Does not exist | New module. Picks room-local placement per unit using strategy driven by anchor's `wall_affinity`. Handles obstacles, doorways, collision retry. |
| `FurnitureLayout.gd` | ~940 lines; does grouping-consumption + composition + placement + plant attraction all in one | Thin orchestrator (~150 lines): `group → redistribute → compose → place → return Array[FurnitureUnit]`. All the substantial logic lives in the new modules. |
| `PalaceRenderer._populate_room_furniture` | Iterates entries, per-entry mirror + yaw correction + look_at + snap | Iterates units, one Node3D subtree per unit, one transform at the root. Yaw mirror applied once per unit (not per member). |
| `_COMPOSITE_SIDE_ALLOC` | 11 anchor types; lamp satellites for bed / twin-bed | Drop lamp satellites (lamp is now floor-standalone). Add `front_u` slots (2× armchair) and `center_u` slot (1× coffee-table) to couch. |

### 3.3 Deletions that fall out

- `FurnitureLayout._place_composite`, `_place_cluster`, `_place_scatter`, `_place_plant`, `_place_cluster_satellite`, `_composite_satellite_positions` (room-coord helper; slot geometry migrates into `FurnitureComposite`), `_rotate_footprint_local`, `_satellites_with_dims`, `unclaimed_tables` tracking, `TABLETOP_ITEMS` constant, `_is_tabletop_item`.
- `PalaceRenderer._populate_room_furniture`'s pre-pass (`pivot_positions`, `anchor_pos_by_composite`), the universal `world_yaw = fposmod(180.0 - float(e["yaw"]), 360.0)` line, and the `composite_role == "satellite"` block with look_at / snap-by-dominant-axis.
- Lamp slots in `_COMPOSITE_SIDE_ALLOC["single-bed"].tabletop_slots` and `["twin-bed"].tabletop_slots`.

---

## 4. Data shape

### 4.1 FurnitureUnit

```gdscript
# GDScript dict schema; GDScript lacks data classes, so a dict convention applies.
{
    root_position:    Vector3,        # room-local; set by placer; anchor centre in world
    root_yaw:         float,          # room-local; 0/90/180/270; set by placer
    bbox:             Vector2,        # composite-local axis-aligned footprint
    world_footprint:  Vector2,        # room-local axis-aligned footprint after root_yaw
    members:          Array[Member],  # anchor first, then satellites, then nested tabletop items
    strategy:         String,         # "wall-hugger" | "centre-spiral" | "scatter" | "cluster"
    dropped:          bool,           # true if placement retries exhausted
}
```

Composite origin convention: **anchor centre** at composite-local `(0, 0, 0)`. Members' `local_offset` is the member's centre position in composite-local frame.

### 4.2 Member

```gdscript
{
    canonical:       String,         # e.g. "src/bw/commands/deploy.ts::deployContract"
    item_name:       String,         # "dining-chair", "plant-pot", "dinner-table", etc.
    bytes:           int,
    called:          bool,           # dead-code signal (default true per 2026-04-19 analyzer change)
    family:          String,         # "Seating" | "Surface" | "Storage" | "Accent" | "Sleeping"
    tier:            String,         # "big" | "small"
    size_modulation: float,
    dims:            Vector3,        # post-scaling (nightstand→bed, chair→anchor rescales applied)

    local_offset:    Vector3,        # composite-local; member centre
    local_yaw:       float,          # composite-local; 0/90/180/270
    role:            String,         # "anchor" | "satellite"
    vertical:        String,         # "floor" | "tabletop"

    kin_key:         String,         # original file-kin; preserved through redistribution
    composite_id:    String,         # shared across all members of this unit
}
```

Every member still produces its own `Label3D`, its own trait hash → primary/accent color, its own mesh silhouette, and its own wear state. A cross-kin-redistributed plant keeps its original `kin_key` (not the target composite's), so a future "highlight all functions from file X" feature still works.

---

## 5. Contracts (DbC at module boundaries)

### 5.1 FurnitureGrouping.group_room(functions, assignment) → Array[Group]

**Preconditions.**
- `functions` is a non-empty `Array[Dict]` with fields `{canonical, bytes, called, ...}`.
- `assignment` maps every canonical to `{tier, item_name}`.

**Postconditions.**
- Returns `Array[Group]`. Each group has fields `{tier: "composite"|"cluster"|"scatter", kinship: String, anchor: Dict, satellites: Array[Dict]}`.
- Every input function appears as either an anchor or a satellite in exactly one group.
- Composite groups satisfy anchor + satellite whitelist per `_COMPOSITE_SIDE_ALLOC` capacities and `HOST_WHITELIST`.
- Cross-kin redistribution has filled every eligible empty tabletop / `front_u` / `center_u` slot on a composite anchor with a function of matching `item_name` from the scatter/cluster pool in the same room, when one was available. The `plant-pot / vase / book-stack / magazine-stack / armchair / coffee-table` redistribution pool is drained greedy (largest anchor first).
- A redistributed member retains its **original** `kin_key` (not the target composite's).
- Coffee-tables that are already anchors of their own composite are **not** pulled as satellites of a couch; only lone coffee-tables (no kin, no composite of their own) are eligible for cross-kin pull.

**Invariants.**
- No function lost or duplicated across groups. `|⋃ members| = |functions|`.
- Composite anchor + satellite relationships valid per ALLOC.

### 5.2 FurnitureComposite.compose(group, bpv, tuning) → FurnitureUnit

**Preconditions.**
- `group.tier == "composite"` with valid anchor (`item_name` in `_COMPOSITE_SIDE_ALLOC`) and ≥1 satellite.
- `bpv > 0`.
- `tuning` is a dict (may include `stsv`, `stbv`, `front_u_gap`, `center_u_gap`).

**Postconditions.**
- Returns a `FurnitureUnit` with:
  - `bbox` sized to cover anchor + all baked-in satellites.
  - `members` populated with anchor first (role = `"anchor"`), then satellites in slot order. Each member has `local_offset` + `local_yaw` set.
  - Composite origin = anchor centre at `(0, 0, 0)`.
  - Non-chair floor satellites sit flush at the anchor's edge (outward half-footprint offset applied to `local_offset`); chair satellites straddle the anchor edge (chair back intentionally under the table).
  - Nightstand-to-bed and chair-to-anchor `dims` rescales already applied.
  - `front_u` armchair slots positioned at `(±couch.w/2, 0, couch.d/2 + front_u_gap)` with `local_yaw` 90° (left) / 270° (right) so they face the U centerline.
  - `center_u` coffee-table slot positioned at `(0, 0, couch.d/2 + center_u_gap + coffee_table.d/2)` with `local_yaw = 0°`.
  - For each Surface-family floor satellite that itself has `tabletop_slots` in ALLOC (coffee-table, side-table, nightstand), those tabletop slots are filled from the redistribution pool one level deep; their `local_offset` is computed as `satellite.local_offset + tabletop_offset_within_satellite`. Nested items have `vertical = "tabletop"` and `local_offset.y = satellite.dims.y`.
- `root_position`, `root_yaw`, `world_footprint`, `strategy`, `dropped` are left unset (placer fills them).

**Invariants.**
- Manifest contains **no room coords, no sign_x, no mirror, no yaw_idx.** Pure composite-local geometry.
- Silhouette +Z=front convention honoured throughout.
- Determinism: same `(group, bpv, tuning)` → same manifest (positions + yaws byte-identical).
- Nested tabletop filling stops at depth 1 (no satellite-of-satellite-of-satellite).

### 5.3 FurniturePlacer.place(units, room_dims, obstacles, doorways, tuning) → Array[FurnitureUnit]

**Preconditions.**
- `units` are compose()-output units with baked members (no placements yet).
- `room_dims: Vector2(x_depth, z_width) > 0`.
- `obstacles: Array[Rect2]` in room-local (boxes + lifted items + doorways).
- `tuning` dict.

**Postconditions.**
- Each unit has `root_position`, `root_yaw`, `world_footprint`, `strategy`, and `dropped` set.
- Placements respect:
  - `ITEM_GAP` spacing between units.
  - `WALL_PADDING` from room edges (except for wall-huggers' chosen flush edge).
  - Obstacles and doorways.
- Per-strategy guarantees:
  - **WallHugger.** Anchor's back (composite-local `-Z`) flush to chosen wall. Walls tried in order: outer (x=0) → z=0 → z=z_width. `root_yaw` ∈ {0° (z=0), 90° (outer), 180° (z=z_width)}. Falls through to Scatter if no wall has space; marks `dropped=true` if Scatter also fails.
  - **CentreSpiral.** *i*-th centre-seeker (bytes desc indexing from 0) has its bbox centre targeted at `room_centre + (centre_spiral_step·√i · cos(i·φ_golden), centre_spiral_step·√i · sin(i·φ_golden))` with `φ_golden ≈ 137.5077°`. `root_yaw` hash-driven from anchor canonical. On collision, `r` increments by `spiral_retry_step` at the same `θ` up to `MAX_RETRIES`.
  - **Scatter.** Hash-driven position + retry. `root_yaw` hash-driven. `WALL_PADDING` from all room edges.
  - **Cluster.** Cluster units (where members have baked hash-biased offsets at compose time) place via Scatter strategy on the cluster's bbox.

**Invariants.**
- Placement order: wall-huggers first, centre-spiral second, cluster + scatter third. Within each tier: bytes desc.
- Determinism: same inputs → same placements.
- Units that fail placement stay in the output array with `dropped=true` for audit.

### 5.4 FurnitureLayout.layout_room(...) → Array[FurnitureUnit]

**Preconditions.** Unchanged signature plus `furniture_assignment: Dict` (canonical → `{tier, item_name}`).

**Postconditions.** Returns `Array[FurnitureUnit]`. Every input function appears as a unit member, or as `dropped=true`.

**Invariants.** Pure function. Same inputs → same output (bytes-identical).

### 5.5 PalaceRenderer._populate_room_furniture(room, hall_edge_x, sign_x, z_start, box_obstacles)

**Preconditions.** Signature unchanged.

**Postconditions.**
- One `FurnitureUnit` Node3D (named `"FurnitureUnit"`) attached to `_palace_root` per placed unit.
- Parent positioned at world-mirrored `root_position` with `y = 0.005` (floor lift against z-fight).
- Parent `rotation_degrees.y = _mirror_yaw(unit.root_yaw, sign_x)`.
- For each member: a child Node3D at `member.local_offset` with `rotation_degrees.y = member.local_yaw`. `FurnitureMesh.build(member.item_name, member.dims, traits, label_scale)` attached; mesh offset by `(-dims.x/2, 0, -dims.z/2)` so its bbox centre lands at the child origin.

**Invariants.**
- Yaw mirror applied **once** per unit root, never per member. Per-entry look_at / snap / correction all gone.
- Child world positions + orientations are Godot-scene-tree computed — not materialised in GDScript.

### 5.6 The yaw-mirror formula

```gdscript
func _mirror_yaw(local_yaw: float, sign_x: int) -> float:
    if sign_x > 0:
        return fposmod(360.0 - local_yaw, 360.0)   # east: X-flip
    else:
        return fposmod(180.0 - local_yaw, 360.0)   # west: Z-flip
```

**Derivation.** The renderer's position mirror is per-axis: east (sign_x = +1) flips X while leaving Z, west (sign_x = −1) flips Z while leaving X. A yaw `θ_local` in room-local corresponds to facing direction `(sin θ, 0, cos θ)`. Under X-flip, `(sin θ, 0, cos θ) → (−sin θ, 0, cos θ) = (sin(−θ), 0, cos(−θ))`, so `θ_world = 360° − θ_local`. Under Z-flip, `(sin θ, 0, cos θ) → (sin θ, 0, −cos θ) = (sin(180° − θ), 0, cos(180° − θ))`, so `θ_world = 180° − θ_local`. The current universal `180 − yaw` is correct for west and wrong for east; under the old architecture this compounded with the composite's internal yaw_idx to produce the six-attempt yaw rabbit hole. Under the new architecture it applies once per unit root and is isolated.

---

## 6. Composition rules

### 6.1 `_COMPOSITE_SIDE_ALLOC` after refactor

```
# Chair hosts — unchanged structure, lamp slots removed from beds.
"desk":              floor_slots: [dining-chair × long_a], tabletop_slots: [any × 1]
"regular-table":     floor_slots: [dining-chair × 4 (long_a, long_b × 2 each)], tabletop_slots: [any × 1]
"dinner-table":      floor_slots: [dining-chair × 6 (long_a/b × 2, short_1/2 × 1)], tabletop_slots: [any × 1]
"palace-long-table": floor_slots: [dining-chair × 10 (long_a/b × 4, short_1/2 × 1)], tabletop_slots: [any × 2]

# Beds — nightstand satellites only; lamp slots REMOVED (lamp is floor-standalone).
"single-bed":        floor_slots: [nightstand × short_1]
"twin-bed":          floor_slots: [nightstand × short_1 + short_2]

# Couch — U-set extension.
"couch":             floor_slots: [
                        side-table × short_1,
                        magazine-stack × short_2,
                        armchair × 2 (front_u),     # NEW
                        coffee-table × 1 (center_u), # NEW (optional)
                     ]

# Tables that are only satellites-with-tabletop; unchanged.
"side-table":        tabletop_slots: [any × 1]
"coffee-table":      tabletop_slots: [any × 3]
"nightstand":        tabletop_slots: [any × 2]
"bookshelf":         tabletop_slots: [any × 4]
```

### 6.2 New slot geometry: `front_u` and `center_u`

Applied in `FurnitureComposite.compose()`. Composite-local, couch at origin, front = +Z:

| Slot | local_offset | local_yaw | notes |
|------|--------------|-----------|-------|
| `front_u` slot 0 (left armchair) | `(−couch.w/2, 0, couch.d/2 + front_u_gap + armchair.d/2)` | 90° | faces +X → toward U centerline |
| `front_u` slot 1 (right armchair) | `(+couch.w/2, 0, couch.d/2 + front_u_gap + armchair.d/2)` | 270° | faces −X → toward U centerline |
| `center_u` slot 0 (coffee-table) | `(0, 0, couch.d/2 + center_u_gap + coffee_table.d/2)` | 0° | long axis parallel to couch |

`front_u_gap` ≈ 0.5 m, `center_u_gap` ≈ 0.3 m. Both exposed as HUD knobs.

Bbox expands on the +Z side to cover armchairs (and the coffee-table if present). No X-expansion unless an armchair is wider than `couch.w / 2`, in which case `chair_reserve`-equivalent slack is added.

### 6.3 Cross-kin redistribution (generalised)

Runs in `FurnitureGrouping` after the primary kin pass, before the scatter/cluster/composite groups are finalised.

**Pool for each room:** all functions whose kin-group produced a `scatter` or non-anchor `cluster` outcome, whose `item_name` matches any satellite type declared in any composite anchor's `_COMPOSITE_SIDE_ALLOC` slot in the same room. Concretely:

- **plant-pot, vase, book-stack, magazine-stack** — pulled into any available `tabletop_slots` with `satellite_type: "any"`.
- **armchair** — pulled into `front_u` slots of couch anchors (max 2 per couch).
- **coffee-table** — pulled into `center_u` slot of couch anchors **only if the coffee-table is not already a composite anchor of its own**. Lone coffee-tables (no kin, no satellites) are eligible; coffee-tables with their own tabletop decorations stay independent centre-seekers.

**Fill order per room:**
1. Fill every composite anchor's **direct** slots (`floor_slots` + `tabletop_slots`) first. Anchors ordered by bytes desc.
2. Then fill **nested** tabletop slots (Surface-family floor satellites with `tabletop_slots` in ALLOC: coffee-table, side-table, nightstand). One level deep only.
3. Pool residue (items not pulled into any slot) stays in its scatter / cluster group.

**Retained behaviours.**
- 2.6.1 chair redistribution still runs — chairs without chair-host anchors still get fed to anchors in priority order (palace > dinner > regular > desk).
- `kin_key` preserved on every redistributed member.

### 6.4 Compose-then-place separation

- `FurnitureComposite.compose` runs for **every** composite group in the room. Produces a fully-baked `FurnitureUnit`. No placement decisions at this step.
- `FurnitureComposite.compose_cluster` runs for every cluster group. Bakes hash-biased satellite offsets in the cluster's local frame (anchor at origin, satellites within `bias_radius × footprint_max` of origin). No placement decisions.
- `FurnitureComposite.compose_scatter` trivially wraps each scatter item as a 1-member unit (anchor at origin, bbox = dims).
- `FurniturePlacer.place` then takes the full `Array[FurnitureUnit]` and assigns world placements per strategy.

This split means the composite's **internal geometry is independent of where it lands**. The room's walls, doorways, obstacles, and mirror never reach into the composite's local frame.

---

## 7. Placement strategies

### 7.1 Wall-affinity (per-anchor property)

New config dict `_WALL_AFFINITY` indexed by `item_name`:

```
"wall":   bed, single-bed, twin-bed, desk, wardrobe, armoire, dresser,
          chest-of-drawers, bookshelf, couch
"center": dinner-table, regular-table, palace-long-table, coffee-table
"any":    side-table, nightstand, small-round-table       # rarely standalone anchors
```

Determines which placement strategy a composite / scatter unit uses. Items not in the dict default to `"any"`.

### 7.2 WallHugger

**Candidate walls** (room-local; door wall `x = x_depth` excluded — door occupies middle):

| Wall | `root_yaw` | rationale |
|------|-----------|-----------|
| Outer (x=0) | 90° | Back of room from hall-walker's view; deepest runway for long pieces. First-choice. |
| Short z=0 | 0° | Fallback 1 |
| Short z=z_width | 180° | Fallback 2 |

**Per-unit algorithm:**
1. **Try outer wall.** `root_yaw = 90°`. Candidate `root_position.x` fixed such that the anchor's back edge lands at x=0: `root_position.x = anchor.d/2` (where anchor.d is the anchor's depth along composite-local Z). Pick `root_position.z` from the anchor canonical's hash, clamped so the rotated `world_footprint` stays within `[WALL_PADDING, z_width − WALL_PADDING]`. If collision-free with placed units + obstacles: accept.
2. Else try `z = 0` (`root_yaw = 0°`), then `z = z_width` (`root_yaw = 180°`) with analogous math.
3. If no wall has space: fall through to Scatter strategy for this unit. If Scatter also fails: `dropped = true`.

Wall-huggers are placed **first** (before centre-spiral and scatter) so they get first pick of wall space. Within the wall-hugger tier, units are ordered bytes desc.

### 7.3 CentreSpiral

**Math:**
- `φ_golden = 360° × (1 − 1/φ) ≈ 137.5077°` where `φ` = golden ratio.
- *i*-th centre-seeker (bytes desc, indexed from 0):
  - `r_i = centre_spiral_step × √i`
  - `θ_i = i × φ_golden`
  - `target_bbox_centre = room_centre + (r_i · cos θ_i, r_i · sin θ_i)`
- Unit's bbox centre placed at `target_bbox_centre`; `root_position` derived from bbox centre and composite origin offset.
- `root_yaw` hash-driven from anchor canonical (0°, 90°, 180°, 270°). Centre-seekers have no wall preference; free rotation reads as lived-in variation.

**Collision retry:** if the first placement collides, increment `r` by `spiral_retry_step` at the same `θ` until `MAX_RETRIES`. If still colliding: fall through to Scatter.

**Edge cases:**
- `i = 0 → r = 0` → sits at room centre. Perfect for single-centre-seeker rooms.
- Multiple centre-seekers → natural sunflower distribution; never clump.

**HUD knobs (new):**
- `centre_spiral_step` — base radius growth per index (starting value: ≈ 2.0 scene units).
- `spiral_retry_step` — collision-retry radius increment (starting value: ≈ 1.0 scene unit).

### 7.4 Scatter

Unchanged from today. Hash-driven (x, z), random yaw_idx, collision retry, `WALL_PADDING` from walls. Used for:
- Units whose anchor has `wall_affinity: "any"` (side-table, nightstand, small-round-table standalone).
- Fallback for wall-huggers and centre-seekers that can't find their preferred spot.
- All cluster units (which are just units with hash-biased members).
- All 1-member scatter units (lone functions).

### 7.5 Cluster

**Semantic shift from today:** cluster units now bake their member offsets at compose time (in `FurnitureComposite.compose_cluster`) rather than biasing at placement time. Each satellite's `local_offset` is `(hash-driven offset within bias_radius × max(anchor.footprint), 0, hash-driven offset similar)`, and the unit's bbox grows to enclose all members plus margin. Placement then uses Scatter on the whole cluster unit.

**Why change:** the old "satellites bias toward anchor's eventual position after retries" pattern required per-entry world positions that no longer exist in the unit model. Baking offsets at compose time preserves the loose-group visual character without the retry-dependency.

**Tunables carried forward:** `cluster_bias_strength`, `cluster_bias_radius_factor` (HUD-exposed, same defaults: 0.7 / 2.5).

### 7.6 Placement order across strategies

```
1. WallHugger units   (most constrained: fewer valid positions — must claim walls first)
2. CentreSpiral units (need central space but many angles — second most constrained)
3. Cluster + Scatter  (fills remaining space; resilient to collisions)
```

Within each tier: bytes desc.

---

## 8. Renderer changes

### 8.1 New `_populate_room_furniture`

```gdscript
var units: Array[FurnitureUnit] = _FurnitureLayout.layout_room(...)

for unit in units:
    if unit.dropped: continue

    var world_pos := _mirror_position(unit.root_position, sign_x, hall_edge_x, z_start, room_dims, unit.world_footprint)
    var world_yaw := _mirror_yaw(unit.root_yaw, sign_x)

    var parent := Node3D.new()
    parent.name = "FurnitureUnit"
    parent.position = Vector3(world_pos.x, 0.005, world_pos.z)
    parent.rotation_degrees = Vector3(0, world_yaw, 0)
    _palace_root.add_child(parent)

    for m in unit.members:
        var traits := _FurnitureTraits.traits_for(m.canonical, m.item_name, m.called)
        var mesh := _FurnitureMesh.build(m.item_name, m.dims, traits, _furniture_label_scale)
        mesh.position = Vector3(-m.dims.x / 2.0, 0.0, -m.dims.z / 2.0)  # centre mesh on child origin

        var child := Node3D.new()
        child.name = m.item_name
        child.position = m.local_offset
        child.rotation_degrees = Vector3(0, m.local_yaw, 0)
        child.add_child(mesh)
        parent.add_child(child)
```

### 8.2 `_mirror_position`

Extracted helper; transforms a room-local anchor-centre point to world-anchor-centre per `sign_x`:

```gdscript
func _mirror_position(
    room_local_anchor_centre: Vector3,   # unit.root_position
    sign_x: int,
    hall_edge_x: float,
    z_start: float,
    room_dims: Vector2                   # (x_depth, z_width)
) -> Vector3:
    var wx: float
    var wz: float
    if sign_x > 0:
        wx = hall_edge_x + room_dims.x - room_local_anchor_centre.x
        wz = z_start + room_local_anchor_centre.z
    else:
        wx = hall_edge_x - room_dims.x + room_local_anchor_centre.x
        wz = z_start + room_dims.y - room_local_anchor_centre.z
    return Vector3(wx, 0.0, wz)
```

Because `root_position` is already the anchor centre (not a bbox corner), no footprint offset is required in the transform. `world_footprint` is carried on the unit for collision testing and wall-flush alignment in the placer, but the renderer's mirror function does not consume it.

**Verification.** East (sign_x > 0): `room_local = 0` maps to world x = `hall_edge_x + room_dims.x` (outer wall); `room_local = room_dims.x` maps to world x = `hall_edge_x` (door). West (sign_x < 0): `room_local = 0` maps to `hall_edge_x - room_dims.x` (outer wall); `room_local = room_dims.x` maps to `hall_edge_x` (door). Z axis: east preserves direction, west flips — matches the mirror-axis analysis in Section 5.6.

### 8.3 `_mirror_yaw`

```gdscript
func _mirror_yaw(local_yaw: float, sign_x: int) -> float:
    if sign_x > 0:
        return fposmod(360.0 - local_yaw, 360.0)   # east: X-flip
    else:
        return fposmod(180.0 - local_yaw, 360.0)   # west: Z-flip
```

Applied once per unit root. Children inherit composite-local orientation through Godot's scene tree — no per-member correction.

### 8.4 What the renderer stops doing

- No pre-pass to compute `pivot_positions` + `anchor_pos_by_composite`.
- No universal `180 − yaw` mirror.
- No `composite_role == "satellite"` special case with `look_at`, atan2, snap-to-90, or snap-by-dominant-axis.
- No `_furniture_assignment.get(canonical, ...)` fallback lookup — `item_name` already lives on the member.

---

## 9. Testing and migration

### 9.1 Test distribution

| File | Purpose | New/Updated tests |
|------|---------|-------------------|
| `test_furniture_composite.gd` *(new)* | compose() contract — all 4 composite types, nested tabletop, bbox invariants, determinism | ~15 |
| `test_furniture_placer.gd` *(new)* | place() strategies — wall-hugger outer-first + fallback + correct root_yaw; centre-spiral math (i=0 at centre, multi-distribution, collision retry); scatter unchanged; cluster baked offsets | ~15 |
| `test_furniture_grouping.gd` *(extend)* | cross-kin for 4 tabletop items + armchair + coffee-table; kin_key preservation; coffee-table-with-own-composite independence | ~8 new |
| `test_furniture_layout.gd` *(update)* | orchestrator shape; rewrite assertions to `Array[FurnitureUnit]` output | ~existing ported |
| `test_palace_renderer.gd` *(update if exists)* | unit iteration; per-axis yaw mirror; scene-tree child composition | ~5 new |

**Target delta:** +40–50 test cases. GUT count moves from 209 → ~250.

### 9.2 Migration sequence (7 phases)

Each phase leaves tests green:

1. **`FurnitureComposite.gd`** — new module with compose() for all composite types including U-set + nested tabletop + cluster + scatter. TDD: tests before code. Does not wire into `FurnitureLayout` yet (new module is dormant).
2. **`FurnitureGrouping.gd`** — extend cross-kin redistribution to plant-pot / vase / book-stack / magazine-stack / armchair / lone-coffee-table. Update 2.6.1 chair redistribution tests as needed to stay green.
3. **`FurniturePlacer.gd`** — new module with four strategies. TDD. Dormant.
4. **`FurnitureLayout.layout_room`** — rewrite as thin orchestrator using the three new modules. Switch output shape from `Array[Entry]` to `Array[FurnitureUnit]`. Delete `_place_composite`, `_place_cluster`, `_place_scatter`, `_place_plant`, `_place_cluster_satellite`, `_composite_satellite_positions`, `_rotate_footprint_local`, `_satellites_with_dims`, `unclaimed_tables`, `TABLETOP_ITEMS`, `_is_tabletop_item`.
5. **`PalaceRenderer._populate_room_furniture`** — rewrite to iterate units + build subtrees. Delete pre-pass, per-entry yaw correction, `_furniture_assignment` fallback lookup.
6. **`_COMPOSITE_SIDE_ALLOC`** — remove lamp slots from single-bed + twin-bed; add `front_u` × 2 + `center_u` × 1 to couch. Add corresponding `_WALL_AFFINITY` dict.
7. **Headless smoke + visual check.** Both corpora (cardano + opnet) render clean. HUD dials verify calibration; adjust `centre_spiral_step`, `spiral_retry_step`, `front_u_gap`, `center_u_gap` defaults based on visual result.

### 9.3 Risk points

- **Cluster semantic shift.** Today's clusters "follow anchor through retries"; new clusters bake offsets at compose time. Visual drift possible. Mitigation: render both corpora after step 4 and eyeball clusters; if drift is visible, re-tune `cluster_bias_radius_factor`.
- **Test port from layout to composite/placer.** Some existing tests assume entry-shape internals. Porting is mechanical but voluminous — budget time in each phase.
- **HUD knob calibration.** New strategies introduce `centre_spiral_step`, `spiral_retry_step`, `front_u_gap`, `center_u_gap`. Start with defaults, tune via HUD against cardano corpus (the "sizing sweet-spot" memory applies).
- **Yaw-mirror formula validation.** The new `_mirror_yaw(local_yaw, sign_x)` is the one place composite orientation is controlled. Testing against a known-correct reference: `test_palace_renderer.gd` should include cases that construct a composite with known composite-local geometry and assert world-space positions of specific members on each side.

### 9.4 What doesn't break

- Analyzer output (`scene.json`) unchanged.
- `FurnitureMesh` unchanged.
- `FurnitureTraits` unchanged (still `traits_for(canonical, item_name, called)`).
- `FurnitureFrequency` unchanged (still produces `canonical → {tier, item_name}`).
- Box rendering, paintings, corridor, room geometry, walls, doors — all unchanged.
- HUD camera controls unchanged.
- All 209 existing GUT tests either stay as-is or port mechanically.

---

## 10. Open threads (deferred, not part of this spec)

From SESSION_CONTEXT's "longer-term threads still open":

1. **Coffee-table stacking tightening** (max_count on 1.4m tabletop). Not addressed here; `_place_plant` deletion means plants-on-coffee-tables flow through composite tabletop slots now, so this thread may need re-evaluation after this refactor lands.
2. **Silhouette polish / Style C.** Unchanged.
3. **Per-wear-type visuals.** Unchanged.
4. **Subtype variation.** Unchanged.
5. **Orientation logic for non-composite items** (couch back to wall standalone etc.). Partially addressed — a lone couch function now flows as a 1-member wall-hugger unit, so it gets wall-back orientation automatically.
6. **Density feedback** (visualise drops). Unchanged.
7. **Reorderable priority list HUD.** Unchanged.
8. **Windows, paintings, nested hallways, cross-room doors, shipped-view frontend, more language frontends.** All unchanged.

---

## 11. Summary

The composite-unit refactor replaces three stacked transforms across two modules with one transform per unit root. It unifies composite / cluster / scatter / plant-on-table under a single `FurnitureUnit` data shape, kills the attract post-pass, adds a U-shape couch composite with optional coffee-table (and optional plant on that coffee-table via nested tabletop fill), and introduces wall-hugger + centre-spiral as named, tunable placement strategies.

Four modules with explicit Pre/Post/Inv contracts. Renderer becomes a scene-tree builder — no per-entry math. Six months from now, composite yaw bugs should be impossible to express in this codebase.

**Tests:** +40–50 GUT cases. **Deletions:** substantial — roughly half of `FurnitureLayout.gd` plus the renderer's pre-pass and special-case yaw block. **Visuals:** same-or-better; new U-set composite adds a recognisable conversation-pit pattern in couch rooms.
