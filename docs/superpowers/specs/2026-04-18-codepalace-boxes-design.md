# CodePalace — Boxes (Phase 2.4 Design)

**Date:** 2026-04-18
**Status:** Draft, pending user review
**Scope:** The renderer's first treatment of `room.deps[]` from scene.json v1. Adds physical box meshes against the back wall of each room, with sealed-vs-open visual states, derived box-volume calibration that guarantees no overflow, and procedural identity via SHA-256 trait slots ported from the TS analyzer. Source view only. Furniture, paintings, doors, and `used_exports`-driven partial-unpacked visuals are out of scope and ship in subsequent phases.

This spec follows the palace-model spec (`2026-04-17-codepalace-palace-model-design.md`) §4.3 for box trait slots and CLAUDE.md's vision statement that boxes are *"unopened moving boxes stacked in the corner of each room: heavy, paid for, taking up space, mostly never opened."*

---

## 1. Why this exists

The palace-model spec defines deps as boxes but stops at the schema. Phase 2.2's renderer loads `room.deps[]` and ignores it; rooms render as empty shells. This phase makes the imports visible — the entire point of CodePalace as articulated in CLAUDE.md is to convert *"200MB of node_modules"* from an abstract number into a wall of physical objects you walk past.

The metaphor target: a viewer walking into `src/` (the cardano demo's heaviest room) should see the 4MB of `@noble/curves` as a single box dominating the back wall. *"That's it. That's why this room is so big."*

---

## 2. Vision recap (from CLAUDE.md)

- Each dep is an **unopened moving box** stacked in a room.
- WASM blobs are **sealed crates** — *"you can see the box but you cannot see what is inside."*
- A direct dep where 2 of 300 functions are used = **a giant unopened box with two items on the shelf nearby** (Marie Kondo / partially-unpacked — future).
- Boxes are physical, weighted, paid-for. Their visual presence matches their cost.

---

## 3. Scope

### 3.1 In scope (this phase)

- Render one box per dep, per room that imports the dep.
- Linear-bytes volume scaling: a box's geometric volume is proportional to `dep.bytes`.
- Cube-preferred geometry that **flattens horizontally** when its volume would breach `ROOM_H` clearance.
- Place boxes against the room's **back wall** (the outer wall, opposite the hallway-facing door).
- Pack bytes-descending, biggest-on-the-left as you walk in (mirrored east-vs-west).
- Multi-row growth: when wall length is exhausted, start a second row in front of the first.
- **Sealed-vs-open** visual distinction driven by the `sealed` flag.
- **Derived `box_bytes_per_voxel`** — calibration anchored to the densest-dep room in the scene, with a HUD-tunable `fill_factor`. Guarantees no overflow.
- **Procedural identity** via §4.3 trait slots. Hash function ported from `analyzers/ts/src/hash.ts` to GDScript so visuals derive identically.
- Trait palettes (wood/cardboard, label, strap, wear, shape, orientation) implemented as GDScript tables.
- Front-face Label3D with the package name.

### 3.2 Out of scope (deferred)

- **Partially-unpacked visual.** Requires `used_exports` / `total_exports` from the analyzer — currently `null`. Ships when the analyzer learns per-symbol import resolution, which is also when the furniture phase needs that data. Visual hook is reserved (slot 7 has `partially-open` placeholder); v1 renders only `open` and `sealed`.
- **Furniture, paintings, doors.** Each gets its own design / phase.
- **Per-symbol "items on shelves next to box."** Requires furniture-phase analyzer work.
- **Box selection / inspection UI.** Boxes are static meshes only; no click-to-inspect, no tooltip.
- **Multi-floor.** Boxes cap at single-room ceiling. The cap rule is consistent with future stacked floors.
- **Box-side doors.** Boxes do not interact with the import-graph door system.
- **Shipped view.** Source view only; shipped view's bundled-bytes calibration is a later phase.

---

## 4. Visual language

### 4.1 Open box (default — `sealed: false`)

Cardboard moving box. Top flaps open; dark interior visible from above. Front face carries a paper label panel with the package name. A horizontal tape strip runs across the front. Wood/cardboard tone, label style, and strap colour vary by trait slots.

This is what every non-sealed dep looks like in v1. The fact that it's "open" doesn't claim full usage — it claims *"this dep is imported by this room."* (Real usage information arrives in the partial-unpacked phase.)

### 4.2 Sealed crate (`sealed: true`)

Wooden planks running vertically across the front face, nailed shut. Iron straps wrap the top. A hazard-stencil label (e.g. dashed yellow border) carries the package name. The whole thing reads as ominous and unauditable.

Triggered when the analyzer detects a `.wasm` file in the dep's installed tree (current heuristic in `analyzers/ts/src/deps.ts::isSealed`). The trait hash still varies wood tone, plank pattern, and strap finish — but the "sealed" character is forced.

### 4.3 Partially-unpacked (future, designed-for, not rendered)

Open box with some items lifted out and placed on the floor next to it. Items represent the dep's used exports. Reserved as slot 7 value `partially-open` in the trait palette so the v1 implementation does not preclude this addition.

### 4.4 Empty room (no deps)

The back wall stays bare. No boxes, no labels, no placeholders. This is correct: a room with no third-party deps genuinely has nothing to render.

---

## 5. Geometry

### 5.1 Volume

```
box_volume = dep.bytes / box_bytes_per_voxel
```

Linear in bytes. `box_bytes_per_voxel` is *derived* from corpus density (see §6) — not a global constant.

### 5.2 Aspect rule

Each box is a rectangular prism with dimensions `(width, depth, height)` where:

- **Width** runs along the back wall (parallel to the hallway).
- **Depth** runs into the room (perpendicular to the back wall).
- **Height** is vertical.

The aspect-ratio rule:

1. Compute the **base aspect** from trait slot 4 (cube / rectangular / long / flat). Each variant fixes a `(width_ratio, depth_ratio, height_ratio)` triplet whose product equals 1 (so the cube case is `(1, 1, 1)`, a flat-pancake might be `(1.6, 1.6, 0.39)`, etc.).
2. Compute the scaling factor `s = box_volume^(1/3)`. Each dimension = `s × ratio`. The product `width × depth × height = s³ × 1 = box_volume` by construction.
3. **Ceiling clamp.** If `height > ROOM_H − ceiling_clearance`, set `height = ROOM_H − ceiling_clearance` and recompute `width × depth = box_volume / height`, distributing the extra volume between width and depth in their original ratio.
4. **Wall length clamp.** If a box's `width > back_wall_length − wall_padding`, set `width = back_wall_length − wall_padding` and recompute `depth = box_volume / (width × height)`. (Rare under correct calibration but defensive.)

Constants:

- `ceiling_clearance = 0.4 voxels` — keeps the topmost box visibly below the ceiling so the room reads as a room, not a sealed crate of its own.
- `wall_padding = 0.2 voxels` per side — prevents box meshes from clipping into the partition walls.

The cube-preferred default (slot 4 == `cube`) means small boxes look like real moving boxes; as bytes grow, the rule organically pancakes the box without any discontinuity.

---

## 6. Calibration (no-overflow guarantee)

### 6.1 The problem

Room footprint scales **logarithmically** with `code_bytes + Σ dep.bytes` (per phase 2.2's calibrated `LOG_SIDE_K=1.45, LOG_SIDE_P=1.45`). Box volume scales **linearly** with `dep.bytes`. At sufficiently high byte counts the linear curve outruns the log curve and a single box would exceed the room it lives in.

A naive constant `box_bytes_per_voxel` cannot solve this — any value tuned for one room overflows another.

### 6.2 The rule

`box_bytes_per_voxel` is **derived** at scene-load time. Units check: `box_volume = bytes / bpv` where `box_volume` is voxels³, so `bpv` has units of bytes per voxel³. The calibration must work on a per-volume basis, not per-floor-area.

1. For each room, compute `room_volume(room) = floor_area(room) × ROOM_H`.
2. For each room, compute `dep_density(room) = Σ dep.bytes / room_volume(room)` (bytes per voxel³ in that room).
3. Find the maximum `dep_density` across all rooms. Call this room the **densest room** — it is the calibration anchor.
4. Compute `box_bytes_per_voxel = max_density / fill_factor`, where `fill_factor` ∈ (0, 1) is HUD-tunable (default **0.75**).

By construction, the densest room renders its total dep volume = `fill_factor × room_volume(densest_room)`. Every other room has lower `dep_density`, therefore strictly less dep volume per unit room volume, therefore guaranteed to fit within `fill_factor` of its own volume (and well within 100%).

The 0.25 of room volume left unfilled at the densest room reserves space for walking, future furniture, and ceiling clearance.

### 6.3 The `fill_factor` knob

`fill_factor` is the user-facing tunable. It answers: *"How full should the most-stuffed room look?"*

- `0.5` → densest room's boxes occupy half the available room volume. Lots of walking space.
- `0.75` (default) → densest room reads as *"dominated by deps"* — the metaphor lands without breaking walkability.
- `0.95` → densest room is essentially a warehouse with a narrow walkway.

Adding it to the existing HUD slider stack (`LOG_SIDE_K`, `LOG_SIDE_P`, `bytes_per_voxel`) gives the user live tuning the way the room-sizing memory recommends.

### 6.4 Implications

- A future codebase with a different dep distribution will recalibrate automatically: its own densest room becomes the anchor, no manual re-tuning needed.
- Cross-corpus comparison of "how big is this dep" is **not** preserved across renders of different codebases — bpv is per-scene, not per-tool. This is acceptable: CodePalace is a within-codebase exploration tool, not a cross-codebase ruler.
- Within a single scene, all boxes share the same bpv, so cross-room comparison ("this box looks 3× the volume of that one") *is* meaningful.

---

## 7. Wall packing

### 7.1 The back wall

Each room has four walls. The **back wall** is the long wall opposite the door (the room's outer wall, away from the hallway). For an east-side room the back wall faces east; for a west-side room it faces west. Boxes pack along this wall.

### 7.2 Order

Boxes sort **bytes-descending** before placement. Biggest-on-the-left as you walk in. "Left" depends on which side of the hallway the room sits on:

- **East-side room** — entering from the west, "left" is north (low Z).
- **West-side room** — entering from the east, "left" is south (high Z).

The convention mirrors so the experience is consistent: the dominant box is always in your near-left peripheral as you cross the threshold.

### 7.3 Multi-row growth

A single row spans `back_wall_length − 2 × wall_padding`. If the cumulative `Σ box.width` exceeds that, start a **second row** in front of the first row (closer to the door), separated by an `inter_row_gap` (default `0.3 voxels`). Subsequent rows continue eating into the floor.

Each row's box heights are independent — they all sit on the floor; the tops are jagged because each box has its own height.

### 7.4 No overflow

By the §6 calibration, total box volume in any room is ≤ `fill_factor × room_volume`. The packing always succeeds within room bounds. There is no "+N more" label, no skipped boxes, no fallback rendering.

If a future change breaks this invariant (e.g. someone disables the calibration pass), the renderer must `push_error` rather than silently overflow.

---

## 8. Trait derivation

### 8.1 Hash function (port from TS)

```
input  = dep.id  (the package name string, e.g. "@noble/curves")
hash   = sha256(input as utf-8)
slots  = [hash.byte[0] >> 4, hash.byte[1] >> 4, ..., hash.byte[7] >> 4]
         (first nibble of each of the first 8 bytes; each slot is 0-15)
```

Identical output to `analyzers/ts/src/hash.ts::traitSlots` for any input. This means the analyzer can pre-compute a `traits` array and emit it in scene.json *or* the renderer can derive on its own — both yield the same values. v1 derives in the renderer; analyzer-side pre-compute is a possible later optimization.

### 8.2 Palettes (per spec §4.3)

Each slot indexes into a curated palette table. The renderer holds these tables in GDScript constants. Initial palette suggestions:

| Slot | Variants (16 each unless noted) |
|---|---|
| 1 — Wood grain / material | cardboard-light, cardboard-medium, cardboard-dark, kraft, pine, oak-light, oak-dark, walnut, mahogany, plywood, particle-board, plastic-blue, plastic-grey, plastic-white, metal-grey, metal-rust |
| 2 — Strap / tape colour | 16 entries from the room palette family (warm browns, dusty blues, faded greens — coordinated to read as packing materials, not party streamers) |
| 3 — Label style | stamped-black, stamped-red, painted-white, painted-yellow, stenciled-black, stenciled-orange, handwritten-marker, handwritten-pencil, printed-thermal, sticker-glossy, sticker-matte, sticker-torn, embossed-foil, none, masking-tape, kraft-tag |
| 4 — Shape | 16 entries: 8 base aspects (cube, rect-wide, rect-tall, long-low, flat-pancake, square-tall, narrow-cube, broad-flat), each with two refinement variants (e.g. cube-snug / cube-loose differ by a few percent on dimension ratios) |
| 5 — Orientation | 16 entries weighted toward upright (12× upright, 2× sideways, 2× tipped); tipped is rare visual flavour and never applies to sealed crates |
| 6 — Wear | 16 entries (pristine, pristine, pristine, lightly-scuffed, lightly-scuffed, scuffed, scuffed, weathered, weathered, faded, water-damaged, corner-crushed, corner-crushed, dust-ringed, dust-ringed, label-peeling) |
| 7 — Seal | 16 entries: 14× open, 2× taped — see §8.3 for how `sealed: true` overrides this slot to `sealed-WASM`. The future `partially-open` value is not in the v1 palette (it activates only when the analyzer emits `used_exports`) |
| 8 — Reserved | (no rendering effect in v1) |

Palettes are renderer-owned, intentionally curated — *"results look intentional rather than thrift-store"* (palace-model spec §4.2). They are not load-bearing for correctness; they are taste.

### 8.3 Sealed override

When `dep.sealed == true`, slot 7 is overridden to `sealed-WASM` regardless of the hash value. All other slots derive from the hash normally — wood tone, label style, shape still vary so two sealed crates aren't identical.

### 8.4 Hash input stability

The hash input is `dep.id` — the canonical package name (e.g. `"@noble/curves"`, `"react-router-dom"`). It is stable across scene rebuilds and across codebases that import the same package. The same dep visited in two different scenes renders with the same wood, strap, and label style — building visual familiarity for high-frequency deps across a portfolio.

---

## 9. Pipeline

### 9.1 Phases

Per palace rebuild (triggered by HUD slider change or initial load):

1. **Existing**: scene-load → flatten rooms → compute room sizes → build hallway → place rooms.
2. **NEW: Calibration pass.** After rooms are sized, walk all rooms and compute `dep_density` per §6.2. Set `box_bytes_per_voxel` from densest room and current `fill_factor`. O(rooms × deps).
3. **NEW: Per-room packing pass.** For each room with `deps[].length > 0`, run §5 + §7: sort, compute geometry, place rows. Emit a list of `(box_dims, box_position, box_traits)` tuples per room. O(deps).
4. **NEW: Per-box rendering pass.** For each placed box, derive trait slots (§8), build mesh from palette tables, attach Label3D, parent under `_palace_root`. O(deps).

All new geometry parents under the existing `_palace_root` so HUD slider changes tear it down cleanly along with the rooms.

### 9.2 Files touched

- `phase2/scripts/PalaceRenderer.gd`
  - Add `_compute_box_calibration()` (calibration pass).
  - Add `_populate_room_boxes(room_node, room_dict, layout)` called from `_build_side` per room.
  - Add `fill_factor` to the HUD slider stack with rebuild callback.
  - Reserve `var _box_bpv: float` as derived state.
- `phase2/scripts/BoxTraits.gd` (NEW)
  - SHA-256 hash → 8 slots (port of `analyzers/ts/src/hash.ts`). Godot's `Crypto.hmac_digest` is HMAC; use `HashingContext` with `HASH_SHA256` for plain SHA-256.
  - Palette tables for slots 1–7.
  - `traits_for(dep_id, sealed) → Dictionary` returning resolved trait values (already palette-resolved, sealed-override applied).
- `phase2/scripts/BoxMesh.gd` (NEW)
  - Builds the Godot mesh for one box given `(dims, traits)`. Open-box vs sealed-crate variants.
  - Front-face Label3D placement.

No changes to the analyzer (`analyzers/ts/`). No changes to scene.json schema. No changes to `phase1/`.

---

## 10. Contracts (Design by Contract)

Following the user's DbC practice (architecture-level, boundary-focused; not function-level).

### 10.1 Unit A — Calibration Pass

**Boundary:** `_compute_box_calibration(rooms: Array, fill_factor: float) → float (box_bytes_per_voxel)`.

**Preconditions:**
- `rooms` is a non-empty array of room dictionaries each containing `deps: Array`, `z_width: float`, `x_depth: float`.
- `fill_factor ∈ (0.0, 1.0)`.

**Postconditions:**
- Returns a positive `box_bytes_per_voxel` such that the densest room's total dep volume = `fill_factor × room_volume(densest_room)` (within floating-point error).
- Every other room has total dep volume ≤ `fill_factor × room_volume(that_room)`, and in practice strictly less.
- If no room has any deps, returns a sentinel positive value (e.g. `1.0`); caller treats absence-of-deps as "no boxes to render."

**Invariants:**
- The function is pure: same input → same output. No side effects on rooms.
- The chosen `box_bytes_per_voxel` is the *minimum* value that satisfies the densest-room fill_factor — boxes are as large as possible without overflow.

### 10.2 Unit B — Per-room Box Layout

**Boundary:** `_layout_room_boxes(room: Dictionary, box_bpv: float) → Array[BoxLayout]` where `BoxLayout = {position: Vector3, dims: Vector3, dep: Dictionary}`.

**Preconditions:**
- `room.deps` is an array (possibly empty) of valid dep entries (`id: String, bytes: int|float, sealed: bool`).
- `box_bpv > 0`.
- Room dimensions (`z_width`, `x_depth`, `ROOM_H`) are positive.

**Postconditions:**
- Returns one `BoxLayout` per dep, ordered as placed (bytes-desc).
- Every layout entry's bounding box is fully inside the room volume `[0, x_depth] × [0, ROOM_H] × [0, z_width]` (modulo wall_padding/ceiling_clearance).
- No two layout entries' bounding boxes overlap.

**Invariants:**
- The pass is deterministic for fixed inputs.
- For `room.deps == []`, returns `[]` and emits no geometry.
- The layout is valid relative to the back wall regardless of east/west side (mirroring is handled here, not by the caller).

### 10.3 Unit C — Box Traits

**Boundary:** `BoxTraits.traits_for(dep_id: String, sealed: bool) → Dictionary` returning palette-resolved trait values.

**Preconditions:**
- `dep_id` is a non-empty UTF-8 string.
- Palette tables for all 8 slots are loaded.

**Postconditions:**
- Returns a dictionary with one key per slot, each value drawn from that slot's palette.
- If `sealed == true`, slot 7's value is `sealed-WASM` regardless of hash.

**Invariants:**
- Identical `(dep_id, sealed)` pairs yield identical traits across runs and across machines (SHA-256 determinism).
- Palette index is `hash_byte_high_nibble` (value 0–15). All palettes are sized exactly 16; no modulo is needed. If a future palette deviates from 16, the contract requires the rule be re-stated to avoid bias.
- Traits derivation is independent of the rest of the renderer state — no globals, no time, no random.

### 10.4 Unit D — Box Mesh

**Boundary:** `BoxMesh.build(dims: Vector3, traits: Dictionary, label: String) → Node3D`.

**Preconditions:**
- All three `dims` components are positive.
- `traits` is a fully-resolved trait dictionary from Unit C.
- `label` is a UTF-8 string (may be empty, in which case no Label3D is attached).

**Postconditions:**
- Returns a Node3D root containing the box geometry and (if applicable) a Label3D positioned on the front face.
- Sealed traits produce the wooden-crate appearance; open traits produce the cardboard-box appearance; the visual distinction is unambiguous from any reasonable camera angle.

**Invariants:**
- The returned node's local origin is at the box's footprint corner closest to the wall (so caller can position by setting `node.position` directly).
- Mesh resources are shareable across boxes with identical traits if optimization later requires (no per-instance side effects).

### 10.5 Unit E — Schema Compatibility

**Boundary:** scene.json v1 (palace-model spec §6) — this phase is a *consumer* contract.

**Preconditions (renderer assumes from the analyzer):**
- Every room node has `deps: Array`. May be empty.
- Each dep entry has `id: String`, `bytes: number`, `sealed: bool`. May have `label`, `used_exports`, `total_exports` (latter two ignored in v1).

**Postconditions:** N/A — this is read-only consumption.

**Invariants:**
- The renderer must not crash on `deps: []`, `bytes: 0`, missing optional fields, or `sealed: false` with a `.wasm`-bearing dep (analyzer's truth wins).

---

## 11. Testability

### 11.1 Pure-function tests (headless GDScript)

- **Unit A** — calibration: feed canned room arrays, assert returned `bpv` produces densest-room fill = `fill_factor`. Edge cases: zero deps everywhere, single dep, identical densities across rooms.
- **Unit B** — layout: feed canned dep arrays into a known-size room, assert returned positions are within bounds and non-overlapping. Edge cases: one giant dep, many tiny deps, exactly-fits-one-row, just-overflows-into-second-row.
- **Unit C** — traits: feed canned dep ids, assert palette indices match the SHA-256 derivation. Cross-check by running the TS analyzer's `traitSlots` on the same input and comparing output (existing analyzer tests cover the TS side; this just locks GDScript parity).

### 11.2 Visual verification (Godot live-reload)

Per the hot-reload memory: the user runs Godot in `-r` mode. Visual changes are verified by editing GDScript, switching to the open Godot window, and reloading. Calibration and layout passes show their effects immediately.

The cardano demo scene is the live calibration target. The success signal is *"src/'s back wall is dominated by the @noble/curves crate, with smaller boxes alongside it; smaller rooms have proportionally smaller box walls; the eye instantly identifies dep-heavy rooms."*

### 11.3 Headless smoke test

A first-pass headless run (`godot --headless --quit-after 60` or similar) should succeed without script-parse errors after the new files land. This is the gate before opening the Godot window for live iteration.

---

## 12. Open questions / known unknowns

| Topic | Decision needed before | Current leaning |
|---|---|---|
| Default `fill_factor` | First live-iteration session | 0.75 (tunable in HUD; revisit after seeing it on the cardano corpus) |
| Palette curation depth (16 vs fewer per slot) | Implementation | Start with 16 entries per slot; trim later if some slots feel noisy |
| Label3D legibility for huge floor-flattened boxes | Implementation | Try front-face label first; if flat pancake's "front" is too low, may need to also project the label onto the top face |
| GDScript SHA-256 perf for many deps | Implementation | Cache traits per dep id during scene rebuild; SHA-256 is fast but not free across hundreds of deps × HUD-rebuild loops |
| Mirroring east/west for "left as you walk in" | Implementation | Mirror in Unit B (layout pass), not Unit D (mesh pass), so the mesh is always built in canonical orientation |

---

## 13. Success criteria

### 13.1 Mechanical (verifiable)

- Loading `phase2/data/cardano-scene.json` produces visible boxes in every room with `deps[].length > 0`.
- No room has overflowing boxes (no mesh extends outside its room walls or ceiling).
- Toggling `fill_factor` in the HUD changes box sizes uniformly across the scene without rebuild errors.
- Toggling between two scene files (cardano + a synthetic test scene) recalibrates correctly.
- A WASM-bearing dep (any in cardano's tree, e.g. dependencies of `@blockfrost/blockfrost-js`) renders as a sealed wooden crate; a non-WASM dep renders as a cardboard open box.

### 13.2 Experiential (the real point)

- Walking into `src/` of the cardano demo immediately reveals *"this room is mostly @noble/curves."* The 4MB box is the first thing you see.
- A room with a few small deps shows a few proportionally small boxes — clearly less weighted than `src/`. The cross-room comparison reads at a glance.
- Sealed crates feel *visibly different* and *visually heavier* than open boxes. Walking past one prompts the *"what's in there?"* reaction the metaphor wants.
- The HUD `fill_factor` slider feels intuitive — moving it up makes all rooms feel more crowded; moving it down opens them up. No surprise rebalancing.

---

## 14. Phase plan (downstream from this spec)

1. **This spec** — approved and committed.
2. **Implementation plan** (writing-plans skill) — translates §9 file changes into ordered tasks with TDD where applicable.
3. **Implement and live-iterate** — build Units A–D, calibrate against cardano, tune `fill_factor`, lock palettes.
4. **Memory updates** — record the chosen `fill_factor` default and any palette decisions as project memories alongside the existing sizing-sweet-spot memory.
5. **Furniture phase** (next) — the analyzer learns per-symbol imports, populating `used_exports` / `total_exports`. At that point, partial-unpacked boxes ship as a follow-up to this design (slot 7 already reserved).

---

## 15. References

- `CLAUDE.md` — vision document; box metaphor canonical text.
- `docs/superpowers/specs/2026-04-17-codepalace-palace-model-design.md` — primitives, schema v1, §4.3 trait slots, §5.5 third-party dep mapping.
- `docs/superpowers/specs/2026-04-17-codepalace-phase1-design.md` — phase 1 hallway model (referenced for door/wall conventions inherited by phase 2).
- `analyzers/ts/src/hash.ts` — TS reference implementation of the trait hash.
- `analyzers/ts/src/deps.ts` — dep enumeration and `sealed` heuristic.
- `phase2/scripts/PalaceRenderer.gd` — current renderer, baseline for the §9 file changes.
- `phase2/data/cardano-scene.json` — calibration corpus.
- Per-project memory: `~/.claude/projects/-home-mwaddip-projects-codepalace/memory/` — sizing sweet spot, hot-reload workflow, chat-over-multichoice preference, DbC practice.
