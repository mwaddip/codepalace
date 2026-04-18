# CodePalace — Furniture (Phase 2.5 Design)

**Date:** 2026-04-18
**Status:** Draft, pending user review
**Scope:** The renderer's first treatment of `room.functions[]` from scene.json v1, plus the analyzer pass that finally populates per-symbol import information. Ships the full furniture *pipeline* — scattered placement with derived `furniture_bytes_per_voxel` calibration, α-curve size bins, trait derivation, wear-for-dead-code — using **placeholder meshes** (family-colored prisms with item labels) for v1. Silhouette design for the 24 items is a separate downstream session. Extends the TS analyzer to compute a project-wide symbol-consumer index in one pass, which unlocks shared-utility duplication (spec §3.4/§5.6), correct `called` flags, and `used_exports`/`total_exports` per dep. Includes the retroactive upgrade of boxes to the **partially-unpacked** visual when `used_exports < total_exports`. Source view only.

This spec follows the palace-model spec (`2026-04-17-codepalace-palace-model-design.md`) §4.3 for furniture trait slots, and closely parallels the boxes spec (`2026-04-18-codepalace-boxes-design.md`) for architectural structure (Traits / Layout / Mesh triplet, derived-bpv calibration, DbC-at-boundaries).

---

## 1. Why this exists

Phase 2.4 shipped boxes — making *third-party deps* visible. Rooms now have a back-wall strip of cartons that reads as "this room imports 4MB of @noble/curves." But the rest of each room is still bare floor. The first-party code — the thing the engineer actually wrote — has no visual presence yet.

Furniture closes that gap. Every exported function becomes a piece of furniture occupying floor space. Room density now reflects both *what was imported* (boxes) and *what was written* (furniture). A room full of boxes but no furniture reads as "a closet of vendored code, nothing implemented here." A room with many chairs but few boxes reads as "a lot of first-party logic, minimal dependency surface." The single-look communication is the whole point.

Three signature features ride on this phase:

- **Shared utilities become visible.** A function defined in `src/crypto.ts` and imported by `monitor/` + `fund-manager/` + `admin/` now appears as an *identical chair* in all four rooms. Coupling you could only guess at from `grep` is now architectural. Currently the analyzer emits functions only from their home room's exports — imports aren't surfaced at all, so this central vision-doc feature hasn't shipped yet.
- **Dead code becomes unmistakable.** Functions that no other room imports render with dust + cobwebs. Walk through a codebase; the dusty chairs are your cleanup list.
- **Partially-unpacked boxes.** When a dep is imported but only 2 of its 300 exports are used, the carton now shows items lifted out onto the floor alongside it. Marie Kondo on a visual budget.

---

## 2. Vision recap (from CLAUDE.md)

- *"Function calls and definitions become furniture — populated, arranged, used."*
- *"Dead code is furniture nobody has sat on — present, dusty, greyed out."*
- *"Marie Kondo mode — highlight every box where less than ~5% of the API surface is actually called. ... Partially unpacked boxes — deps where some functions made it onto the shelves and others are still in the carton."*

The palace model spec §3.4 and §5.6 further require that **a function imported by 2+ rooms render as identical furniture in each host room**. The canonical-identity hash system guarantees visual identity; the analyzer must emit the same `canonical` into every consumer room's `functions[]`.

---

## 3. Scope

### 3.1 In scope (this phase)

- 24-item furniture palette organized as 4 families × 6 size bins. Hash slot 1 selects family; bytes select size bin.
- **Adaptive size bins** with α aggressiveness dial: `bin = floor(percentile_of(bytes)^α × 6)`, scene-adaptive thresholds recomputed per rebuild.
- Bytes-scaled volume within each bin, via **derived `furniture_bytes_per_voxel`** calibrated from the densest-furniture room in the scene. Gated by HUD-tunable `furniture_fill_factor` (default 0.25).
- **Scattered placement** on the non-box floor area, hash-driven seed, retry-on-overlap.
- **Procedural identity via SHA-256 trait slots** (§4.3 of palace-model spec). Hash function reused from `BoxTraits.gd`'s `HashingContext` machinery.
- **Called vs uncalled visual split.** `called: true` → hash-driven wear palette (pristine / lightly-scuffed / lived-in / worn / faded / water-stained). `called: false` → visual override: desaturate + thick dust layer + cobwebs on highest edges.
- **Analyzer extension** — single additional pass over scene.ts that builds a project-wide symbol-consumer index, then populates:
  - Correct `called` flag for every exported function (true iff any other room imports it, or it's an entry point).
  - Shared-utility duplication: imported canonicals appear as FunctionEntries in every consumer room.
  - `used_exports` / `total_exports` per dep entry.
- **Partially-unpacked box upgrade** — `BoxMesh.gd` renders the Marie Kondo visual (items lifted out of the carton onto adjacent floor) when `used_exports < total_exports`. Activates slot 7's reserved `partially-open` value.
- **HUD additions**: `furniture_fill_factor` and `size_alpha` sliders.
- **Placeholder mesh builder** in `FurnitureMesh.gd` (§4.6) — family-colored labeled prism, wear overlay active. Interface designed so the downstream silhouette session replaces the body without touching callers. The 24 per-item silhouette builders themselves are out of scope for this phase.

### 3.2 Out of scope (deferred)

- **Natural furniture sets.** *"This room has a dinner table and 4 chairs — that's a dining set."* Clever semantic overlay on top of scattered placement. Post-furniture follow-up phase.
- **Paintings.** Display/showcase vocabulary (posters, frames, trinket shelves, bookshelves, vitrines, gallery cabinets) is reserved for the paintings phase. Not used for functions.
- **Cross-room doors.** Import-graph doors between rooms remain deferred per the palace-model spec.
- **Nested hallway visualization.** Sub-hallways still flatten to root hallway. Separate phase.
- **Non-TS frontends.** Rust, Python, Go — all follow after TS is validated end-to-end on this feature.
- **Selection / inspection UI.** Furniture is static meshes only. No click-to-identify.
- **Intra-room call graph.** Which function calls which, inside a room. v1 still tracks file-level imports only.
- **Types / interfaces / enums as furniture.** Compile-time constructs. Excluded from the function list.
- **Transitive re-export resolution.** If `foo.ts` re-exports from `bar.ts` which re-exports from `baz.ts`, the analyzer resolves the first hop only. Good enough for the shared-utility visual; deeper chasing is deferred.
- **24 recognizable silhouette mesh builders.** v1 ships **placeholder meshes** — prisms sized by each item's aspect ratio, colored per family, with item-name Label3D and the wear overlay applied. The 24 proper silhouette builders (what primitives compose a folding-chair vs a dining-chair vs a dresser, etc.) is a separate downstream session. The `FurnitureMesh.gd` interface is designed so the placeholder can be swapped for real builders without touching other units.
- **Shipped view.** Source view only.

---

## 4. Visual language

### 4.1 The 24-item palette

4 families × 6 size bins. Bytes pick the column, hash picks the row.

| Family | Tiny | Small | Smallish | Medium | Large | Grand |
|---|---|---|---|---|---|---|
| **Seating** | folding-chair | dining-chair | armchair | couch | single-bed | twin-bed |
| **Surface** | small-round-table | side-table | regular-table | desk | dinner-table | palace-long-table |
| **Storage** (closed) | magazine-rack | nightstand | chest-of-drawers | dresser | armoire | wardrobe |
| **Accent** | plant-pot | potted-plant | floor-plant | mannequin | suit-of-armor | sculpture |

Storage is deliberately all **closed** containers (no bookshelves, no glass-front cabinets) — shelves and vitrines are reserved for the paintings phase, where non-code assets render as wall-hangings (small) or display furniture (large).

### 4.2 Called furniture (hash-driven wear)

Wear slot (slot 7) picks from a curated palette of lived-in finishes when the function is `called: true`:

- `pristine`, `pristine-shiny`, `lightly-scuffed`, `lightly-scuffed-pale`, `lived-in`, `lived-in-faded`, `worn-edges`, `worn-corners`, `patina`, `patina-dark`, `faded-uniform`, `faded-mottled`, `water-stained`, `ring-stained`, `scratched`, `polished-worn`

All 16 variants imply the chair has been sat on — just at different ages. No dust. No cobwebs. The visual range is **mild** relative to the dead-code state.

### 4.3 Dead-code override (`called: false`)

When a function is not called from anywhere, slot 7 is overridden to the abandonment state:

- Base color desaturated 60–75% toward grey.
- Visible dust layer on all upward-facing surfaces (seat cushions, table tops, shelves, sculpture crowns). Rendered as a semi-transparent light-grey plane a hair above the geometry.
- **Cobwebs** on the highest edges. Procedurally placed as thin white triangular or arc polys stretched between a high corner and a nearby edge. One or two per piece — sparse, not Halloween.
- Optional: a softly pulsing ambient particle (slow-falling dust motes) — deferred to visual polish; not required for v1.

The override is visually unambiguous. A reader glancing at a room with 30 chairs and 3 dusty ones immediately knows which is dead.

### 4.4 Partially-unpacked boxes (deps with `used_exports < total_exports`)

Triggered by the retroactive upgrade to `BoxMesh.gd`. When a dep has partial usage:

- Carton remains open-topped.
- A number of small boxes/items (`items_count = clamp(total_exports - used_exports, 0, 6)`) render on the floor immediately adjacent to the box, on the door-facing side.
- Items are small cubes styled after the carton's palette (same wood grain / color), visually *"lifted out and set aside."*
- Slot 7's reserved `partially-open` value activates exactly here.

Fully-used deps (`used_exports == total_exports`) render as the regular open carton. Unused deps (`used_exports == 0`) are a warning sign we'll note but not re-style in v1 — the existing open-box visual still applies.

### 4.5 Empty room (no functions)

The floor stays bare except for any boxes at the back wall. A room with exported types/interfaces only (now excluded from the function list) genuinely has no first-party runtime code and should look empty. This is correct.

### 4.6 Placeholder meshes (v1 rendering)

Each of the 24 items renders as a **rectangular prism** sized by the item's aspect-ratio triplet (§5.2), with:

- **Family color** — each family has a base color (Seating: warm tan; Surface: cool wood brown; Storage: dark oak; Accent: olive/sage green). Slot 2 primary-color and slot 4 accent still vary within the family tone so individual pieces are distinguishable.
- **Material appearance** — slot 3 still modulates surface finish (matte/satin/lacquer) via StandardMaterial3D parameters, no texture swapping required.
- **Item-name Label3D** — floats above the prism at eye level, billboarded, carries the palette-item name (e.g. `"armchair"`, `"palace-long-table"`). Label face-up, same style as room-label convention.
- **Wear overlay** — fully active in v1. Dust + cobwebs apply to dead-code prisms exactly as specified in §4.3.

The placeholder is enough to validate every piece of this phase's machinery — families are distinguishable, sizes are correct, wear reads, shared-utility chairs look identical across rooms. Only the *silhouette recognizability* (chair vs table vs shelf) is deferred to the silhouette-design session.

`FurnitureMesh.build(item_name, dims, traits)` dispatches internally: in v1 it calls a single `build_placeholder(item_name, dims, traits)` function regardless of `item_name`. The downstream silhouette session replaces the dispatcher's body with per-item builders while preserving the same interface.

---

## 5. Geometry

### 5.1 Volume rule

For a function at bytes `b` in size bin `k`:

```
furniture_volume(b) = b / furniture_bytes_per_voxel
```

Linear in bytes. `furniture_bytes_per_voxel` is *derived* per scene (§7) — not a global constant.

### 5.2 Item silhouettes

Each of the 24 items has a **characteristic aspect ratio triplet** `(w_ratio, d_ratio, h_ratio)` with product = 1, so `volume = s³ × 1` where `s = volume^(1/3)`. The aspect triplet makes the item recognizable (a couch is wide-and-low, a sculpture is tall-and-narrow, a dining chair is square-ish).

Proposed aspects (renderer-owned, tunable):

| Item | (w, d, h) |
|---|---|
| folding-chair | (0.6, 0.6, 2.8) |
| dining-chair | (0.7, 0.7, 2.0) |
| armchair | (1.2, 1.1, 1.3) |
| couch | (2.5, 1.0, 0.8) |
| single-bed | (1.0, 2.1, 0.5) |
| twin-bed | (1.4, 2.1, 0.5) |
| small-round-table | (1.0, 1.0, 1.0) |
| side-table | (0.8, 0.8, 1.6) |
| regular-table | (1.6, 1.1, 0.6) |
| desk | (1.8, 1.0, 0.6) |
| dinner-table | (2.5, 1.1, 0.4) |
| palace-long-table | (4.0, 1.0, 0.3) |
| magazine-rack | (0.7, 0.7, 2.0) |
| nightstand | (0.7, 0.8, 1.8) |
| chest-of-drawers | (1.2, 0.8, 1.1) |
| dresser | (1.6, 0.9, 0.8) |
| armoire | (1.3, 0.8, 1.2) |
| wardrobe | (1.4, 0.8, 1.0) |
| plant-pot | (0.8, 0.8, 1.6) |
| potted-plant | (1.0, 1.0, 1.0) |
| floor-plant | (1.0, 1.0, 1.0) |
| mannequin | (0.5, 0.5, 4.0) |
| suit-of-armor | (0.7, 0.7, 2.9) |
| sculpture | (1.2, 1.2, 1.2) |

Numbers are starting values; renderer owns the table and tunes via visual iteration.

### 5.3 Ceiling + wall clamps

Analogous to boxes' clamps:

- **Ceiling clamp.** If `height > ROOM_H − ceiling_clearance` (0.4 voxels), set `height = ROOM_H − ceiling_clearance` and redistribute volume across width/depth.
- **Footprint clamp.** If `width > room_usable_width − wall_padding` (same constants as boxes: 0.2 voxels per side), set `width` at the clamp and redistribute volume to depth/height.

Under correct calibration (§7), clamps should be rare. Defensive anyway.

### 5.4 Size-within-type (slot 6)

Slot 6 applies a ±10% hash-driven fine-scale modulation to `volume` after the bin/byte calculation. Same function → same hash → same slot 6 → same final volume, in every room.

---

## 6. Size bins (α curve)

### 6.1 The problem

Different codebases have wildly different byte distributions. Hardcoded thresholds (`<500` = tiny, `500-2000` = small, …) render reasonable for codebases like blockhost-engine-cardano but would collapse into extremes on, say, a tiny MCP server where every function is sub-1K (all Tiny) or a codebase with mostly huge god-functions (all Grand). The visual informativeness of the bins vanishes.

### 6.2 The rule

`bin(f) = floor(percentile_of(f.bytes)^α × 6)`

where:
- `percentile_of(b)` is `f.bytes`'s percentile in the **scene-global distribution of unique functions** (deduplicated by `canonical`, so a shared utility appearing in 4 rooms counts once). Values in `[0, 1)`.
- `α ∈ [0.3, 3.0]` is the HUD-tunable aggressiveness. Default **α = 1.0** (strict sextiles).
- `bin` clamped to `[0, 5]` (six bins, indices 0–5).

### 6.3 The α dial

- `α = 1.0` — strict sextiles. Each bin holds ~1/6 of all unique functions.
- `α > 1.0` — percentiles get compressed; most functions shift toward lower bins. Only genuinely huge functions reach Medium+. Dramatic spread, *"most code is small, a few things stand out."*
- `α < 1.0` — percentiles stretch upward; middle/large bins fill. Compressed spread, *"everything looks substantial."*

Like `LOG_SIDE_K`, `fill_factor`, and `LOG_SIDE_P` before it, `size_alpha` is tuned once per corpus via HUD and the resulting default is locked in project memory.

### 6.4 Edge cases

- **Single function in the scene.** Percentile = 0 → bin 0 (Tiny). Acceptable edge behavior.
- **All functions same bytes.** All percentiles = 0 → all bin 0. Also acceptable.
- **Empty scene.** No furniture. No calibration needed.

---

## 7. Calibration (no-overflow guarantee)

Analogous to boxes' derived-bpv. The goal: furniture across the whole scene fits within its fraction of room volume, regardless of corpus size.

### 7.1 Computation

1. For each room, compute `room_volume(room) = floor_area(room) × ROOM_H`.
2. For each room, compute `funcs_density(room) = Σ f.bytes / room_volume(room)` over the room's `functions[]` (both native and imported).
3. Find the maximum `funcs_density` across all rooms — call it the **densest furniture room**.
4. `furniture_bytes_per_voxel = max_density / furniture_fill_factor`, where `furniture_fill_factor ∈ (0, 1)` is HUD-tunable (default **0.25**).

By construction, the densest room's total furniture volume = `furniture_fill_factor × room_volume(densest)`. Every other room has strictly less relative volume consumed by furniture. Combined with boxes' `fill_factor = 0.45`, the densest box-heavy room has `0.45 + (something ≤ 0.25)` = up to 0.70 of room volume filled; the remaining 0.30 is walking + ceiling clearance.

### 7.2 The `furniture_fill_factor` knob

Answers: *"How crowded with furniture should the most-populated room look?"*

- `0.10` — most rooms feel sparse; furniture is punctuation.
- `0.25` (default) — densest room feels "lived in"; others feel walkable.
- `0.40` — densest room feels cramped; walk paths narrow.

### 7.3 Box + furniture co-existence

Boxes claim back-wall volume first (up to `fill_factor × room_volume`). Furniture calibration sees the *entire* room volume in `room_volume(room)` but the placement pass (§8) knows to avoid the box strip. A future optimization could carve the box footprint out of the volume used for furn_density; not necessary for correctness since `furniture_fill_factor` is tuned empirically with boxes already present.

---

## 8. Placement — scattered

### 8.1 Available floor area

Each room's floor is a rectangle `[0, x_depth] × [0, z_width]` in room-local coordinates. The box strip — everything within `box_depth` voxels of the back wall, where `box_depth` is the deepest row any box extends to (computed by the box layout pass) — is reserved. Furniture floor area = the remaining rectangle, minus a `wall_padding` margin around all walls.

`FurnitureLayout.layout_room` receives the reserved region as a `Rect2` (see Unit C contract) — the box layout pass is responsible for emitting it.

### 8.2 Scatter algorithm

For each room:

1. Sort `room.functions[]` bytes-descending (biggest placed first; better-fit packing).
2. For each function:
   - Derive its `canonical_hash` and thus a deterministic `(x_seed, z_seed)` for position and a `yaw_seed` for rotation.
   - Compute its footprint `(width, depth)` from §5 geometry.
   - Candidate position: anchor the footprint inside the available floor at `(x_seed × x_available + wall_padding, z_seed × z_available + wall_padding)`.
   - If it overlaps any previously-placed item's footprint (with a minimum `item_gap` = 0.3 voxels), perturb the seed via a deterministic hash-chain retry (`seed_i+1 = hash(seed_i + i)`). Max 32 retries.
   - If still unplaced after 32 retries, drop the item with a warning. Should not happen under correct calibration; if it does, investigate `furniture_fill_factor` or mesh dimensions.

3. Rotate item by `yaw = yaw_seed × 90°` (discrete 0/90/180/270) so walls and doors still read cleanly.

### 8.3 Determinism

Same scene + same `furniture_fill_factor` + same `size_alpha` → same placement. Rebuilds during HUD-slider tuning recalibrate then re-lay out identically.

### 8.4 Shared-utility placement

Imported canonicals appear in consumer rooms' `functions[]` just like native ones. The placement algorithm doesn't distinguish — same canonical → same visual → different position in different rooms (because rooms differ in dimensions and box strip position). Shared-utility recognition comes entirely from the *visual* match, not from spatial placement.

---

## 9. Trait derivation

### 9.1 Hash function (port from TS, parity with BoxTraits)

```
input  = function.canonical  (e.g. "src/crypto.ts::eciesDecrypt")
hash   = sha256(input as utf-8)
slots  = [hash.byte[i] >> 4 for i in 0..7]
         (first nibble of each of the first 8 bytes; each slot is 0–15)
```

Identical to `BoxTraits.compute_slots` byte-for-byte. Shared helper in `BoxTraits.gd` is lifted to a common `HashSlots.gd` if we want deduplication, otherwise copy the 6-line routine.

### 9.2 Slot semantics

| Slot | Role | Palette |
|---|---|---|
| 1 | Family | 4-family cycle via `slot_1 % 4` → Seating / Surface / Storage / Accent |
| 2 | Primary color | 16-entry paired palette (coordinated warm-earth tones) |
| 3 | Material | 16-entry table: oak-light, oak-dark, walnut, mahogany, pine, beech, painted-cream, painted-white, painted-black, lacquer-red, wicker, leather-brown, leather-black, steel, brass, marble |
| 4 | Accent color | 16-entry paired with slot 2 (complement / tint) |
| 5 | Subtype | 16-entry variant within the item (e.g. for folding-chair: tall-back / low-back / with-arms / with-cushion / …) |
| 6 | Size-within-type | ±10% hash-driven volume modulation |
| 7 | Wear | 16-entry palette (§4.2) — overridden to `abandoned` when `called: false` |
| 8 | Reserved | No effect in v1 |

Family selection uses `slot_1 % 4`. Size bin comes from bytes (§6), not from hash. Item = `palette[family][bin]`.

### 9.3 Called override

When `function.called == false`, slot 7's value is replaced with the abandonment marker. All other slots derive from the hash normally — wood tone, subtype, color still vary so two dusty chairs aren't identical.

### 9.4 Hash input stability

Input is the full `canonical` string (e.g. `src/crypto.ts::eciesDecrypt`). Same across scene rebuilds and across renders of different consuming rooms — the chair is identical in every hosting room. Renaming the file or the symbol changes the canonical and thus the identity; that is correct.

---

## 10. Analyzer extension

### 10.1 The one-pass index

A single new pass in `scene.ts::buildScene`, after `walk` + `inspectDeps`, before or during room assembly:

1. For every code file in the codebase, call `parseImports(file)` (already used) to get its `imports[]` and `exports[]`.
2. Build a dictionary `canonical_to_consumers: Map<string, Set<string>>` keyed by fully-resolved canonical (`<source_file>::<symbol>`), with values being the set of **room IDs** that import that canonical.
3. For each local import in each file, resolve the specifier to a source file path, look up the named imports on that file, and for each resolved canonical, add the importing file's **room ID** to `canonical_to_consumers[canonical]`.
4. Also track `package_to_used_symbols: Map<string, Map<string, Set<string>>>` — for each room, each external package, the set of imported symbol names. This feeds `used_exports`.

Room ID lookup: a file belongs to the innermost enclosing room (or sub-hallway index room). Standard directory-to-room resolution already used by `collectNodes` — extract helper.

### 10.2 Shared-utility duplication

After the index is built, during room construction (§ scene.ts::buildRoom):

- For each local import in the room's code files: resolve to canonical. If that canonical is *not* already native to this room, append a `FunctionEntry` with `canonical = resolved_canonical` and `bytes = home_function_bytes` (so the chair renders at the same byte scale everywhere).
- Deduplicate: within one room, a canonical may appear via multiple files. Emit once.
- Home room also retains the function in its own `functions[]` — visible ubiquity per spec §5.6.

### 10.3 `called` correctness

- For a function with canonical C: `called = canonical_to_consumers[C].size > 0 OR is_entry_point(C)`.
- `is_entry_point(C)` is true if the symbol's source file is a package entry (e.g. listed in `package.json` `"bin"`, `"main"`, `"exports"` or the CLI-dispatched files of a sub-hallway). Not called by any *room* but called by the outside world.
- Functions imported into consumer rooms have `called: true` trivially.

### 10.4 `used_exports` / `total_exports`

For each `DepEntry`:

- `total_exports` = number of distinct symbols the dep declares as exports. Determined by reading the installed package's `package.json` → `main`/`module`/`exports` fields + parsing the entry file's top-level exports. Best-effort; on failure, null.
- `used_exports` = `package_to_used_symbols[room_id][dep_id].size`, summed across all rooms importing the dep, deduplicated by symbol name.

Dep entries gain these two non-null numeric fields. Nulls remain allowed when the entry file can't be parsed (e.g. non-JS packages, native binaries).

### 10.5 Back-compat

The scene.json schema gains:

- Per-`DepEntry`: `used_exports: number | null`, `total_exports: number | null` (already declared as nullable in the schema; just filled in now).
- Per-`RoomNode.functions[]`: entries may now include imports (same `FunctionEntry` shape, same fields). Consumers of v1 scene.json that don't expect imported functions will see them as regular functions — no parse error.

No new fields required. Additive.

### 10.6 First-hop resolution only

If `foo.ts` does `export { eciesDecrypt } from './crypto'` (pure re-export), the analyzer records `foo.ts::eciesDecrypt` as a distinct canonical. It does *not* chase into `crypto.ts` to collapse the two. Consumers importing from `foo.ts` see chairs that differ from those importing from `crypto.ts` directly. Imperfect but tractable; transitive collapse is a future pass.

---

## 11. Pipeline

### 11.1 Phases per palace rebuild

1. **Existing.** Scene-load → flatten rooms → compute room sizes → build hallway → place rooms → box calibration → box placement → box meshes.
2. **NEW: Size-bin calibration.** Gather all unique function canonicals across all rooms. Sort bytes. Compute α-curve bin for each. Store in `_function_bin_map: Dictionary`. O(unique functions).
3. **NEW: Furniture calibration.** For each room, compute `funcs_density`. Find max. Compute `furniture_bytes_per_voxel`. O(rooms × functions).
4. **NEW: Per-room furniture layout.** Sort room functions bytes-desc. Scatter-place each using §8 algorithm. Emit `(position, yaw, dims, traits, canonical, called)` tuples per room. O(functions × retries).
5. **NEW: Per-furniture mesh build.** For each placed item, derive traits (§9), call `FurnitureMesh.build(item_name, dims, traits)`, parent under `_palace_root`. O(functions). In v1, `build` dispatches to a single `build_placeholder` that emits a family-colored labeled prism (§4.6); the silhouette-design session replaces the dispatcher with 24 per-item builders.
6. **NEW: Box partial-unpacked upgrade.** In the existing box-mesh step, for each dep with `used_exports < total_exports`, render lifted-out items alongside the carton. No new pass; inline extension to the existing pass.

All new geometry parents under `_palace_root` so HUD slider changes rebuild cleanly.

### 11.2 Files touched

**New:**
- `phase2/scripts/FurnitureTraits.gd` — hash → 8 slots, palette tables, item resolver `(family, bin) → item_name`, trait derivation.
- `phase2/scripts/FurnitureLayout.gd` — `compute_bin_map`, `compute_calibration`, `layout_room`.
- `phase2/scripts/FurnitureMesh.gd` — `build(item_name, dims, traits)` dispatcher + `build_placeholder(...)` v1 implementation (family-colored prism + Label3D + wear overlay). 24 proper silhouette builders are a downstream session.

**Modified:**
- `phase2/scripts/PalaceRenderer.gd` — add `_populate_room_furniture(room_node, room_dict, layout)` called from `_build_side` per room. Add `furniture_fill_factor`, `size_alpha` HUD sliders.
- `phase2/scripts/BoxMesh.gd` — extend `build` to check `used_exports / total_exports`, render the lifted-out items if partially-used.
- `analyzers/ts/src/scene.ts` — the one-pass index + shared-util emission.
- `analyzers/ts/src/deps.ts` — `total_exports` computation by reading installed package entry.
- `analyzers/ts/src/imports.ts` — small helpers for resolving local specifiers and for extracting an entry file's top-level export names.
- `phase2/data/cardano-scene.json`, `phase2/data/opnet-scene.json` — regenerated with new fields.

No changes to `phase1/`.

---

## 12. Contracts (Design by Contract)

Following the user's DbC practice (architecture-level, boundary-focused; not function-level).

### 12.1 Unit A — Size-bin Calibration

**Boundary:** `FurnitureLayout.compute_bin_map(all_functions: Array, alpha: float) → Dictionary[canonical → bin]`.

**Preconditions:**
- `all_functions` is an array of `{canonical: String, bytes: Number}` entries, deduplicated by canonical.
- `alpha ∈ (0.0, 10.0)`.

**Postconditions:**
- Returns a dictionary mapping every input canonical to an integer bin in `[0, 5]`.
- Ordering by bytes is preserved: for any two canonicals c1, c2 with `c1.bytes < c2.bytes`, `map[c1] ≤ map[c2]`.

**Invariants:**
- Deterministic: same `(all_functions, alpha)` → same output.
- `alpha = 1.0` produces strict sextiles (up to floor rounding).
- No side effects.

### 12.2 Unit B — Furniture Calibration

**Boundary:** `FurnitureLayout.compute_calibration(rooms: Array, fill_factor: float) → float`.

**Preconditions:**
- `rooms` is a non-empty array of room dictionaries each containing `functions: Array` (native + imported), `z_width: float`, `x_depth: float`.
- `fill_factor ∈ (0.0, 1.0)`.

**Postconditions:**
- Returns a positive `furniture_bytes_per_voxel`.
- For the densest-furniture room: `Σ f.bytes / furniture_bytes_per_voxel = fill_factor × room_volume(densest)` (within floating-point error).
- For every other room: `Σ f.bytes / furniture_bytes_per_voxel ≤ fill_factor × room_volume(room)`, and in practice strictly less.
- Returns sentinel `1.0` if no room has any functions.

**Invariants:**
- Pure: no side effects on rooms.
- Chosen bpv is the minimum value that satisfies the densest-room fill — furniture as large as possible without overflow.

### 12.3 Unit C — Per-room Furniture Layout

**Boundary:** `FurnitureLayout.layout_room(room: Dictionary, bpv: float, bin_map: Dictionary, box_footprint: Rect2) → Array[FurnitureLayoutEntry]` where `FurnitureLayoutEntry = {position: Vector3, yaw: float, dims: Vector3, canonical: String, traits_input: String, called: bool}`.

**Preconditions:**
- `room.functions` is an array (possibly empty) of valid function entries (`canonical: String, bytes: Number, called: bool`).
- `bpv > 0`.
- `bin_map[f.canonical]` is defined for every function in the room.
- Room dimensions positive; `box_footprint` describes the back-wall strip already claimed.

**Postconditions:**
- Returns one entry per placed function, in bytes-desc placement order.
- Every entry's footprint lies fully within the room's available floor area (room bounds minus box strip minus wall padding).
- No two entries' footprints overlap (with `item_gap` minimum separation).
- If placement fails for an item after 32 retries, the item is omitted and a warning is pushed — not silently rendered overlapping or out of bounds.

**Invariants:**
- Deterministic: same (room, bpv, bin_map) → same output.
- For `room.functions == []`, returns `[]` and emits no geometry.

### 12.4 Unit D — Furniture Traits

**Boundary:** `FurnitureTraits.traits_for(canonical: String, bin: int, called: bool) → Dictionary`.

**Preconditions:**
- `canonical` is a non-empty UTF-8 string.
- `bin ∈ [0, 5]`.
- Palette tables for all slots are loaded.

**Postconditions:**
- Returns a dictionary with `family`, `item_name`, `primary_color`, `material`, `accent_color`, `subtype_index`, `size_modulation`, `wear`, slot 8 reserved.
- If `called == false`, `wear` is `abandoned`; otherwise it's a hash-derived value from the wear palette.

**Invariants:**
- Identical `(canonical, bin, called)` → identical traits across runs, machines, scenes.
- Derivation independent of renderer state — no globals, no time, no random.

### 12.5 Unit E — Furniture Mesh (v1: placeholder; silhouette-session will replace)

**Boundary:** `FurnitureMesh.build(item_name: String, dims: Vector3, traits: Dictionary) → Node3D`.

**Preconditions:**
- `item_name ∈ {folding-chair, dining-chair, …, sculpture}` (24 entries).
- All three `dims` components positive.
- `traits` is a fully-resolved dictionary from Unit D.

**Postconditions (v1):**
- Returns a Node3D whose bounding box matches `dims`.
- Mesh is a prism colored by `traits.family` base color, modulated by slot 2 primary, slot 4 accent, slot 3 material finish.
- Item-name `Label3D` attached, billboarded.
- Wear layer (dust + cobwebs) applied iff `traits.wear == abandoned`.

**Postconditions (silhouette-session, downstream):** same as above, plus: silhouette is unambiguously the named item from any reasonable camera angle. This postcondition is **intentionally deferred** in v1 — the placeholder does not need to look like a chair.

**Invariants:**
- Local origin at the footprint corner closest to `+z` and `-x` (convention matching boxes).
- Interface (`build` signature + return contract) is stable across v1 and silhouette-session — consumers of `FurnitureMesh.build` don't change when placeholders are replaced.
- Mesh resources are shareable across identical-traits instances if later optimization requires.

### 12.6 Unit F — Analyzer Symbol-Consumer Index

**Boundary:** `scene.ts::buildSymbolIndex(tree: DirNode, rooms: Array) → SymbolIndex`.

**Preconditions:**
- `tree` is a valid walked directory structure.
- `rooms` contains every room node's `id` and source path mapping.

**Postconditions:**
- Returns a dictionary with:
  - `canonical_to_consumers: Map<canonical, Set<room_id>>` for all local-symbol imports.
  - `package_used_symbols: Map<room_id, Map<package_name, Set<symbol_name>>>` for all external-symbol imports.
  - `entry_points: Set<canonical>` for package-declared entry points.

**Invariants:**
- Deterministic: same input codebase → same output.
- First-hop resolution only; re-exports don't collapse.
- Symbols not successfully resolved are *skipped*, not silently rewritten to bogus canonicals.

### 12.7 Unit G — Schema Compatibility (Consumer Contract)

**Boundary:** scene.json v1 — the renderer is a consumer.

**Preconditions (renderer assumes from analyzer):**
- Every room's `functions[]` may contain both native exports and imported canonicals. Both use the same `FunctionEntry` shape.
- `called: bool` is accurate when the symbol-consumer index is populated (always, post-extension).
- `DepEntry.used_exports` and `total_exports` may be numbers or null.

**Postconditions:** N/A — read-only consumption.

**Invariants:**
- Renderer must not crash on `functions: []`, `called: false`, missing optional dep fields, or `used_exports > total_exports` (analyzer's truth wins; log and clamp).

---

## 13. Testability

### 13.1 Pure-function tests (headless GDScript)

- **Unit A (bin calibration).** Canned function arrays; assert bin assignment is monotonic in bytes; assert `α=1` gives strict sextiles; assert extreme `α` values push distributions as documented.
- **Unit B (furniture calibration).** Canned room arrays; assert returned bpv produces densest-room fill = `fill_factor`. Edge cases: zero functions, single-function scene, identical density across rooms.
- **Unit C (layout).** Canned rooms; assert placed entries are in-bounds, non-overlapping, deterministic. Edge cases: one huge function, many tiny functions, room fills to capacity, impossible scene (should warn + drop).
- **Unit D (traits).** Canned canonicals; assert family cycles correctly by `slot_1 % 4`; assert `called: false` always yields `abandoned` wear; assert hash parity with TS analyzer's port.

### 13.2 Analyzer tests (TS, existing test harness)

- **Unit F (symbol index).** Canned small codebases with (a) a shared utility imported by 2 rooms, (b) a dead export nobody imports, (c) an external dep partially imported, (d) a re-export chain. Assert the index correctly classifies each.
- **Shared-util duplication.** Load a canned codebase; assert the shared utility appears in every importing room's `functions[]` with the home-room canonical.
- **used_exports / total_exports.** Canned codebase with a dep; assert the counts match imported symbol count and dep's entry-file exports respectively.

### 13.3 Visual verification (Godot live-reload)

Per the hot-reload memory, the user runs Godot in `-r` mode. Placeholder-mesh visibility is verified by editing GDScript, switching to the open Godot window, and reloading.

v1 visual checks (verifiable with placeholder meshes, no silhouette design required):

- **Cardano scene.** `src/` (heaviest room) shows a spread of family-colored prisms alongside its @noble/curves box. Prism sizes scale with function bytes. Shared utilities from `src/crypto.ts` appear as identical (same family colour + same label) prisms in every consumer room. Dead code — pick a known-uncalled export and verify dust + cobwebs render on its prism.
- **OPNet scene.** Similar check. Some rooms should have partial-unpacked boxes (items lifted out alongside carton) if any @btc-vision or `opnet` symbols are imported with `used_exports < total_exports`.
- **HUD sliders.** `furniture_fill_factor` changes prism crowding uniformly; `size_alpha` shifts the bin distribution visibly.

Silhouette-recognizability checks ("this looks like a chair vs a desk") are deferred to the silhouette-design session; v1's placeholder only validates the pipeline.

### 13.4 Headless smoke test

`godot --headless` parse + initial render without errors after new files land. Precedes live iteration.

---

## 14. Open questions / known unknowns

| Topic | Decision needed before | Current leaning |
|---|---|---|
| Default `furniture_fill_factor` | First live-iteration session | 0.25; tune against cardano + opnet corpora |
| Default `size_alpha` | First live-iteration session | 1.0; tune against observed function-byte distributions |
| Palette curation for slots 2–4 | Implementation | Start with 16-entry tables reusing box-palette design patterns; iterate when in-room |
| Cobweb density (one per piece vs a few per piece) | Implementation | One to two per piece; "sparse, not Halloween" |
| Item builder mesh fidelity | **Silhouette-design session (downstream)** | Placeholder prisms in v1; per-item silhouette design happens in a separate session once the pipeline is live and calibrated |
| Entry-point detection robustness | Analyzer implementation | Start with package.json `bin`/`main`/`exports`; extend if false-negatives appear |
| `total_exports` fallback when entry file can't be parsed | Analyzer implementation | Return null; renderer treats null as "unknown, render as fully-opened carton" |
| Re-export chain collapse | Future phase | First-hop only in v1; full chasing deferred |

---

## 15. Success criteria

### 15.1 Mechanical (verifiable)

- Loading `cardano-scene.json` or `opnet-scene.json` produces visible furniture in every room with `functions[].length > 0`.
- No furniture overlaps boxes, walls, or other furniture (no mesh extends outside the available floor area).
- Toggling `furniture_fill_factor` and `size_alpha` in the HUD changes furniture uniformly across the scene without rebuild errors.
- A shared utility appears in all importing rooms with visually identical meshes.
- A known uncalled export renders with dust + cobwebs.
- A dep with `used_exports < total_exports` renders as a carton with items lifted out onto the floor.
- All 50+ existing GUT tests pass; new tests for Units A–D/F pass; TS analyzer tests pass including new ones for the symbol index.

### 15.2 Experiential — achievable with v1 placeholders

- Walking into `src/` of cardano reveals first-party code as visible furniture alongside the @noble/curves box. The room no longer reads as *"a closet with one huge box."*
- A shared utility imported into 4 rooms is immediately recognizable as the same prism in each (same family colour, same item-label) — *"oh, there it is again."*
- A dusty-cobwebbed prism in a corner is unmistakable. The reader's gut response is *"this is dead code."*
- Marie Kondo boxes read at a glance: carton + a small cluster of items beside it = *"only a couple of things from this dep actually made it to the shelves."*
- HUD sliders feel intuitive — `size_alpha` fans the distribution across bins, `furniture_fill_factor` tunes crowding without surprise rebalance.

### 15.3 Experiential — deferred to the silhouette-design session

- *"A couch feels different from a dining-chair."* Not true with placeholders; both are rectangular prisms sized differently.
- *"This room has 3 desks and a couch"* as an at-a-glance read of code shape. Requires recognizable silhouettes.
- The *"walking through a lived-in workshop / abandoned library / organized study"* emotional register — the atmosphere the vision doc calls for. Placeholders get the structure right; they don't get the *feel* right. That's the silhouette session's job.

---

## 16. Phase plan (downstream from this spec)

1. **This spec** — approved and committed.
2. **Implementation plan** (writing-plans skill) — translates §11 file changes into ordered tasks with TDD where applicable. Analyzer work first (feeds the renderer), renderer triplet second, HUD + live-iteration last. `FurnitureMesh.gd` ships only the placeholder builder.
3. **Implement and live-iterate (phase 2.5)** — build Units A–D + F + G, placeholder Unit E, calibrate against cardano + opnet, tune `furniture_fill_factor` and `size_alpha`, lock palettes for slots 2–4/7.
4. **Memory updates** — record chosen defaults, palette decisions, and any placement tweaks as project memories alongside the existing sizing/box memories.
5. **Silhouette-design session (phase 2.5.1 — separate session)** — design the 24 per-item primitive compositions: what boxes/cylinders/cones make a folding-chair vs a palace-long-table vs a sculpture. Iterate each against the live scene using hot-reload. `FurnitureMesh.build`'s interface is unchanged; only the dispatcher body expands. The pipeline is already validated by that point, so the session is pure mesh craft.
6. **Paintings phase** — the reserved display/showcase vocabulary (posters, frames, trinket-shelves, bookshelves, vitrines, gallery-cabinets) ships as paintings for non-code assets.

---

## 17. References

- `CLAUDE.md` — vision document; furniture/dead-code/Marie-Kondo canonical text.
- `docs/superpowers/specs/2026-04-17-codepalace-palace-model-design.md` — primitives, schema v1, §4.3 trait slots, §3.4 shared-utility duplication, §5.6 shared-utility detection.
- `docs/superpowers/specs/2026-04-18-codepalace-boxes-design.md` — architectural template; derived-bpv calibration; DbC pattern; slot 7 reserved `partially-open` (activated here).
- `analyzers/ts/src/hash.ts` — TS hash reference; GDScript port already exists in `BoxTraits.gd`.
- `analyzers/ts/src/imports.ts`, `scene.ts`, `deps.ts` — analyzer extension sites.
- `phase2/scripts/BoxTraits.gd`, `BoxLayout.gd`, `BoxMesh.gd` — renderer triplet template.
- `phase2/scripts/PalaceRenderer.gd` — renderer baseline; `_populate_room_boxes` is the template for `_populate_room_furniture`.
- `phase2/data/cardano-scene.json`, `phase2/data/opnet-scene.json` — calibration corpora.
- Per-project memory: `~/.claude/projects/-home-mwaddip-projects-codepalace/memory/` — sizing sweet spot, box rendering, hot-reload workflow, chat-over-multichoice, DbC practice, paintings-display-vocabulary-reservation.
