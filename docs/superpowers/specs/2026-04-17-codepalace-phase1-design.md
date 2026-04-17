# CodePalace — Phase 1 Design (Metaphor Test)

**Date:** 2026-04-17
**Status:** Draft, pending user review
**Scope:** Phase 1 only — metaphor test with hand-authored scene data. No static analysis, no distribution.

---

## 1. Overview

Phase 1 is a **metaphor test**, not a production tool. The question being answered: *does the spatial "rooms + boxes + furniture" visualization produce genuine insight about code bloat, or does it merely seem clever on paper?*

**Approach.** Build only the renderer. Feed it a hand-authored `scene.json` that encodes an illustrative early-stage BlockHost Cardano engine — a codebase we know was full of unopened boxes (`meshjs`, `@emurgo/cardano-serialization-lib` at 8MB, `@blockfrost/blockfrost-js` at 40MB, `libsodium` WASM at 100MB+). Walk the camera through the resulting isometric view. Decide.

**Go/no-go.** If the walk-through produces the *"yes, that is what that codebase felt like"* reaction, phase 2 builds a real static analyzer. If it doesn't, the project ends. Phase 1 must be cheap enough that this binary outcome is acceptable either way.

**Non-hidden pre-existing context:** CLAUDE.md in the repo root is the vision document (rooms = modules, boxes = deps, furniture = functions, sealed crates = WASM, etc.). This spec assumes the reader has read it. CLAUDE.md constraints about shipped artifacts (no WASM, modest distributable) do **not** apply to phase 1 — phase 1 does not ship anything.

---

## 2. Architecture

### 2.1 Pipeline

```
hand-authored scene.json  ──▶  SchemaValidator  ──▶  SceneLoader  ──▶  Godot scene tree
                                    │
                                    └── rejects malformed input with full error list
```

Two halves:
- **Scene JSON schema v0** — the renderer-agnostic data contract. Phase 2 will produce scenes from a real analyzer; phase 1 produces them by hand.
- **Godot 4.x project** — the renderer. Validates, parses, instances a scene tree, runs the camera.

The boundary between halves is the scene JSON. The schema is designed around what the renderer *needs to show*, not around what any particular analyzer can emit. This biases the schema toward honesty.

### 2.2 In scope (phase 1)

- Scene JSON v0 schema definition.
- A single hand-authored `scene.json` encoding 3-4 rooms of an illustrative early BlockHost Cardano engine.
- A Godot 4.x project: orthographic camera, pan/zoom/click-to-focus, door-jam via collision, sealed-crate rendering, level-of-detail on zoom.
- A GDScript schema validator.

### 2.3 Out of scope (deferred or forever)

- Any real static analysis (`ts-morph`, `cargo metadata`, etc.) — phase 2.
- First-person / walkable mode — phase 3+.
- Two-mode sizing toggle (code-only vs code+deps) — phase 3+. Phase 1 is **code+deps combined** only, which is where the dysfunction lives.
- Marie Kondo highlight, before/after diffs, animations, houseguests, dead-code dimming, partially-unpacked boxes — phase 3+.
- Multiple ecosystems — phase 2+.
- Installable distribution, cross-platform export, browser build — forever, or until a concrete reason emerges.

---

## 3. Scene JSON v0

### 3.1 Example

```jsonc
{
  "version": "0.1",
  "scale": {
    "bytes_per_voxel": 100,
    "min_voxels_per_item": 1,
    "room_height_voxels": 8,
    "walking_padding_voxels": 2
  },
  "project": {
    "name": "blockhost-engine-cardano (early, illustrative)",
    "ecosystem": "typescript"
  },
  "rooms": [
    {
      "id": "bw-balance",
      "label": "bw balance",
      "code_bytes": 1200,
      "deps": [
        {
          "id": "blockfrost-js",
          "label": "@blockfrost/blockfrost-js",
          "bytes": 41943040,
          "used_exports": 1,
          "total_exports": 214,
          "sealed": false
        },
        {
          "id": "libsodium-wasm",
          "label": "libsodium (WASM)",
          "bytes": 104857600,
          "used_exports": 2,
          "total_exports": null,
          "sealed": true
        }
      ],
      "functions": [
        { "id": "fetchBalance", "bytes": 720, "called": true },
        { "id": "formatOutput", "bytes": 240, "called": true }
      ],
      "doors": [
        { "to": "blockhost-common", "label": "imports config" }
      ]
    }
    // ...bw-send, monitor-service, blockhost-common
  ]
}
```

### 3.2 Field reference

| Path | Type | Semantics |
|---|---|---|
| `version` | string | Schema version literal (`"0.1"` for v0). |
| `scale.bytes_per_voxel` | int ≥ 1 | How many bytes each voxel of world geometry represents. |
| `scale.min_voxels_per_item` | int ≥ 1 | Sub-voxel items are rounded up to this size, so a 50-byte function is never invisible. |
| `scale.room_height_voxels` | int ≥ 1 | Fixed ceiling height for every room in the scene. Boxes always run floor-to-ceiling. |
| `scale.walking_padding_voxels` | int ≥ 0 | Margin around items (between items, between items and walls) so rooms have navigation space. |
| `project.name` | string | Human label. |
| `project.ecosystem` | string | One of `typescript`, `rust`, `python` (phase 1 uses `typescript`). |
| `rooms[]` | array | The modules / components. |
| `rooms[].id` | string | Unique within the scene. |
| `rooms[].label` | string | Display name. |
| `rooms[].code_bytes` | int ≥ 0 | **Source** bytes the author wrote in this room (your code, not compiled). |
| `rooms[].deps[].id` | string | Unique within the room. |
| `rooms[].deps[].bytes` | int ≥ 0 | **Shipped dist** bytes of this dependency (`npm install` size of the package's own files). |
| `rooms[].deps[].used_exports` | int ≥ 0 | How many exports the room actually imports. Always known — the import list is in your source. |
| `rooms[].deps[].total_exports` | int ≥ 0 \| null | Total exports available in the dep. `null` when the dep is `sealed` (cannot inspect internals). |
| `rooms[].deps[].sealed` | bool | `true` for WASM blobs or other opaque artifacts whose internals cannot be inspected. |
| `rooms[].functions[].bytes` | int ≥ 0 | Source bytes of this function. |
| `rooms[].functions[].called` | bool | Whether the function is invoked anywhere (for future dead-code work; phase 1 may ignore). |
| `rooms[].doors[].to` | string | The `id` of another room in the scene. |
| `rooms[].doors[].label` | string | Human description of the import relationship. |

### 3.3 Sizing rule (renderer)

All rooms share a fixed ceiling height (`scale.room_height_voxels`). Floor area is **derived**, not declared.

**Per-item footprints (floor area in voxels):**

- **Function footprint** = ceil(`function.bytes / bytes_per_voxel / room_height_voxels`), floored to `min_voxels_per_item × min_voxels_per_item`. Functions are shorter than the ceiling; their height is chosen by the furniture-silhouette system (§4.5).
- **Box footprint** = ceil(`dep.bytes / bytes_per_voxel / room_height_voxels`). Boxes always run floor-to-ceiling (height = `room_height_voxels`).

**Room floor area:**

- **Required function floor** = Σ(function footprints) + `walking_padding_voxels` around each function and between functions.
- **Required box floor** = Σ(box footprints) + `walking_padding_voxels` around each box.
- **Room floor area** = `max(required function floor, required box floor) + walking_padding_voxels` perimeter against the walls.

Whichever of functions or boxes demands more floor, wins. Rooms are never smaller than needed to contain everything with some navigation margin.

**Properties that fall out:**

- **Empty floor is walking space**, not project volume. The room doesn't "represent" its empty area; it exists for navigation.
- **Boxes drive room size up when they're bigger than the function-driven base.** A 1.2 KB script importing 145 MB of deps produces a room whose floor is almost entirely the box footprint, with a thin walking corridor.
- **Dysfunction is conveyed by proportion.** When boxes dominate, furniture is squeezed to the edges; doors may have no clear swing arc; you navigate around a warehouse with a single voxel of folding-chair wedged in the corner.
- **Walls never bulge; boxes never pierce walls.** The room is sized to contain everything, always.

**Unit semantics are intentionally different across fields.** `code_bytes` and `function.bytes` are source bytes (what you wrote). `dep.bytes` is shipped dist bytes (the baggage each dep brings). These answer different questions, so they use different units. Do not try to normalize.

### 3.4 Hand-authored scene target for phase 1

The canonical `scene.json` encodes ~3-4 rooms illustrative of an early BlockHost Cardano engine:

- `bw-balance` — tiny script (~1 KB), imports `blockfrost-js` (one function used) and `libsodium-wasm` (one used). Demonstrates a room dominated by one regular box and one sealed crate.
- `bw-send` — larger script, imports `cardano-serialization-lib` (8 MB), `blockfrost-js`, `libsodium-wasm`, `meshjs`. Demonstrates multiple co-located big boxes.
- `monitor-service` — polls chain; imports `meshjs`, `blockfrost-js`, `libsodium-wasm`. Demonstrates repeated occurrence of the same bloat across modules.
- `blockhost-common` — shared library room; smaller, no big deps. Exists to have a room the others connect to via doors, demonstrating between-room navigation.

Exact byte values for dep sizes are taken from real install sizes known at the time of the early Cardano engine commit. Used-exports counts are illustrative: 1-3 per dep is typical, per the user's recollection ("a huge WASM is loaded into memory for 1 or 2 functions inside it").

---

## 4. Renderer (Godot 4.x)

### 4.1 Stack

- **Engine:** Godot 4.x.
- **Language:** GDScript.
- **Runtime:** Godot editor — run via the editor's play button. No export, no distribution.
- **Browser:** not used.

### 4.2 Project structure

```
phase1/
  project.godot
  scenes/
    World.tscn          # root: camera, lights, placeholder for loaded rooms
    Room.tscn           # reusable: floor, walls, door mounts, content slots
    Box.tscn            # reusable: dep crate (regular or sealed)
    Furniture.tscn      # reusable: function block
  scripts/
    SceneLoader.gd      # parses scene.json, instances World
    SchemaValidator.gd  # Unit B — validates scene.json against v0
    RoomLayout.gd       # packs boxes inside a room
    DoorJam.gd          # computes door-jam from box positions
    CameraController.gd # iso pan/zoom/click-to-focus
  data/
    scene.json          # canonical hand-authored scene
    scene.invalid.json  # deliberately-broken, for validator spot-checks
```

### 4.3 Camera and interaction

- `Camera3D` with `projection = ORTHOGONAL`, fixed isometric angle (~30° elevation, 45° azimuth).
- Mouse drag → pan. Mouse wheel → zoom (modifies `size`).
- Click on a room → camera tweens to a framed close-up of that room. Click empty space → tween back to overview.
- No first-person movement. No gamepad. No WASD.

### 4.4 Layout algorithm (rooms)

For each room:
1. Compute per-item footprints and required room floor area per §3.3.
2. Instance `Room.tscn` with the derived floor area and the fixed `room_height_voxels` ceiling.
3. Place boxes along the wall opposite the door, stacking from the back. When the back wall is full, spill toward the door.
4. Place furniture in the remaining floor, respecting `walking_padding_voxels` between items.
5. Each door's swing arc is checked against box footprints. If any box occupies any voxel of the arc, mark the door jammed.

Door-jam emerges from geometry; it is not declared in the scene JSON.

### 4.5 Furniture shapes (voxel silhouettes)

Each function is rendered as a small voxel-built furniture silhouette, sized by byte-budget bucket. Phase 1 ships ~4-5 shapes total, all built from Godot `CSGBox3D` (or prefab scenes) so they stay voxel-native and require no external art.

- **Bucket → shape mapping (illustrative; tunable):**
  - `< 300 bytes` → stool (1×1 base, short column).
  - `300 – 1,000 bytes` → chair (1×1 seat + back).
  - `1,000 – 5,000 bytes` → desk (2×1 surface + legs).
  - `5,000 – 20,000 bytes` → bookshelf (2×1 base, full-height shelves).
  - `> 20,000 bytes` → folding-chair (pre-deployment silhouette — compact, with a notional "unfolded" silhouette reserved for a future walkthrough animation).
- Each function's total *voxel count* is fixed by `function.bytes / bytes_per_voxel` (floored to minimum). The shape determines the silhouette; the voxel budget determines scale — a bigger function in the same bucket is a larger version of the same silhouette.
- Mapping is **deterministic**: the same `function.bytes` value always maps to the same bucket and shape.
- No semantic analysis. We don't inspect function names or behavior.

### 4.6 Level of detail

- **Zoomed out:** rooms are solid labeled blocks. No internal detail.
- **Mid zoom:** box outlines and dep names visible.
- **Zoomed in:** full detail — `used_exports / total_exports` on hover for regular boxes; sealed crates show their name but no internal stats; individual furniture labeled.

### 4.7 Sealed crate rendering

- Opaque dark material (no transparency, no internal geometry).
- Name label outside the crate.
- **No** `used_exports` / `total_exports` affordance, because those fields are `null` for sealed crates.
- Visually distinct from regular boxes (different material / color).

---

## 5. Contracts (Design by Contract)

Each architectural unit has an explicit contract at its boundary. Per the user's practice, contracts live at the architectural (not function) level.

### 5.1 Unit A — Scene JSON Schema v0 (data contract)

- **Preconditions (for a scene to be valid):**
  - The input is syntactically valid JSON.
  - Required top-level fields are present: `version`, `scale`, `project`, `rooms`.
- **Postconditions (for any consumer reading a valid scene):**
  - All rooms, deps, functions, and doors can be iterated without null-check surprises on required fields.
  - All size values are non-negative integers in defined units.
- **Invariants (must hold for every valid scene):**
  1. Every `room.id` is unique within the scene.
  2. Every `dep.id` is unique within its parent room.
  3. All `bytes`, `code_bytes`, `used_exports`, `total_exports` are non-negative integers (or `null` where allowed).
  4. `used_exports ≤ total_exports` when both are non-null.
  5. `sealed: true` ⇒ `total_exports == null` and `used_exports` may be any non-negative integer.
  6. `code_bytes ≥ Σ function.bytes` within each room (named functions are a subset of all source bytes).
  7. Every `door.to` resolves to an existing `room.id` in the same scene.
  8. `scale.bytes_per_voxel ≥ 1`, `scale.min_voxels_per_item ≥ 1`, `scale.room_height_voxels ≥ 1`, `scale.walking_padding_voxels ≥ 0`. All four are required fields; scenes without them are invalid.

### 5.2 Unit B — Schema Validator

- **Preconditions:** input is either a JSON string or a parsed object; not null.
- **Postconditions:** returns either
  - `{ ok: true, errors: [], scene }` where `scene` is the typed object, `errors` is an empty array, and every Unit A invariant has been verified; or
  - `{ ok: false, errors }` where `errors` is a non-empty list of every violation found.
- **Invariants:**
  1. Never returns `ok: true` for a scene that violates any Unit A invariant.
  2. Validation is pure: no I/O beyond reading input, no mutation of input.
  3. Deterministic: same input → same output.
  4. Reports *all* violations found, not just the first (hand-authoring needs full feedback to iterate).

### 5.3 Unit C — Renderer

- **Preconditions:**
  - Receives a scene object that satisfies Unit A invariants.
  - Runs inside Godot 4.x runtime (editor or export).
- **Postconditions:**
  - An interactive isometric view is mounted in the Godot viewport.
  - The user can pan (drag), zoom (wheel), orbit (Q/E around vertical axis), and click a room to focus.
  - Each room's visual dimensions reflect its derived content volume and the fixed ceiling height per §3.3 — split across `z_width` and `x_depth` per §9 (hallway layout).
  - Rooms attach orthogonally to a hallway corridor; each has one door into the hallway (§9). Short-side doors on the hallway are entry/exit.
  - Doors visibly jam when their swing arc intersects a placed box.
- **Invariants:**
  1. **No box extends beyond its room's walls.** Boxes can fill a room; they cannot pierce it.
  2. **No content under-renders.** Any item smaller than `min_voxels_per_item` is rendered at exactly that minimum; items never disappear due to scale.
  3. **Sealed crates never reveal internals.** No `used_exports / total_exports` affordance is rendered for any dep with `sealed: true`.
  4. **Door-jam state is derived, never declared.** Computed from current box placement and door swing arcs; no "this door is jammed" field exists in the schema.
  5. **Renderer reads, does not write.** The scene object is not mutated by rendering.

---

## 6. Success criteria

### 6.1 Mechanical (verifiable)

1. `SchemaValidator` rejects every Unit A violation in `scene.invalid.json` (a deliberately-malformed test scene), and accepts the canonical `scene.json`.
2. The Godot project runs `scene.json` from the editor without errors. Pan / zoom / click behave per §4.3.
3. Unit C invariants hold under inspection: no box pierces a wall; no item vanishes at any zoom; no sealed crate shows `used/total` text; door-jam is observable only when a box is in the swing arc.
4. The canonical scene encodes "early BlockHost Cardano engine"-shaped data: 3-4 rooms, 4 heavy deps including 1-2 sealed crates, sizes producing visible dysfunction (warehouse rooms with folding-chair furniture, ≥ 1 jammed door).

### 6.2 Experiential (the actual point)

5. **You load the scene and have the "yes, that's what that codebase felt like" reaction** — *or* you don't have it yet, but can see a concrete path to it by tuning the render (not by changing the metaphor).
6. **Someone unfamiliar** with the underlying codebase looks at the scene and, unprompted, says something close to *"wow, why is the room so empty except for those huge boxes?"* — the dysfunction reads without explanation.

### 6.3 Decision rule (with tuning loop)

Three outcomes after loading the first render:

- **Yes, it lands.** → proceed to phase 2.
- **Not yet, but you can see how it would with changes.** → enter the tuning loop (§6.4). Come back to (5) each round.
- **No, and you don't see a tuning path that would get there.** → project ends. No analyzer is built.

Criterion (6) is evaluated only after (5) is a firm yes. If (5) is yes but (6) is no, the metaphor works for insiders but doesn't teach — pause for a fresh brainstorm before phase 2, don't just proceed.

### 6.4 Tuning loop

When (5) is "not yet, but I can see it with changes," iterate on the **render**, not on the metaphor or scope. Legitimate tuning dimensions:

- **Scale:** `bytes_per_voxel`, `min_voxels_per_item`, `room_height_voxels`, `walking_padding_voxels`.
- **Camera:** elevation, azimuth, zoom ranges, tween speed.
- **Materials:** room / wall / floor colors, box colors and textures, sealed-crate treatment, lighting.
- **Layout:** box packing algorithm, furniture placement, door geometry (width, swing).
- **Labels:** placement, size, visibility thresholds per LOD tier.
- **Affordances:** hover tooltips, click highlights, transition easing.
- **Scene content:** which rooms, which deps per room, byte values — the hand-authored scene can be re-authored if the illustrative choices don't carry the feeling.

**Out of tuning (these mean the metaphor is wrong, not the execution):**

- Changing the core metaphor (e.g., boxes → shelves, rooms → buildings).
- Adding features scoped to later phases (first-person, Marie Kondo, before/after diffs, multiple ecosystems, analyzer work).

**Budget:** you call the loop done. Either you get to yes, or you lose faith that tuning will get there. No hard round count — but if you've cycled through the tuning list and nothing's landing, that's the signal to stop rather than invent new tuning dimensions.

### 6.5 Explicit non-criteria

- Performance, accessibility, mobile, i18n — not measured.
- Test coverage beyond Unit B/C invariant inspection.
- Cross-browser or cross-platform compatibility.
- Code quality metrics on the renderer itself (prototype code).

---

## 7. Non-goals

### 7.1 Deferred to phase 2 (analyzer)

- Any static analysis backend (`ts-morph`, `cargo metadata`, `importlab`, etc.).
- Multiple ecosystem support.

### 7.2 Deferred to phase 3+ (richer renderer)

- First-person walkable mode (WASD, mouse-look).
- Two-mode sizing toggle (code-only vs code+deps).
- Before/after diffs (two scenes, animated transition).
- Marie Kondo highlight mode (color-code by % used).
- Houseguest visualization (transitive deps distinct from direct).
- Furniture-never-sat-on dead-code dimming (beyond the schema's `called` bool, which is collected but unused in phase 1).
- Partially-unpacked boxes (extracted functions on a shelf next to the carton).
- Any animation.
- ASCII / terminal renderer.

### 7.3 Out of scope entirely (unless concrete need appears)

- Installable package, CLI, or distribution.
- Cross-browser / cross-platform compatibility.
- Accessibility, mobile support, i18n.
- Documentation beyond this spec.

---

## 8. Open items

- **Scale constant draft values.** `bytes_per_voxel: 5000`, `min_voxels_per_item: 1`, `room_height_voxels: 24`, `walking_padding_voxels: 2`. Tuned during visual iteration; document once canonical scene regenerates.
- **Exact dep-set per room.** User has confirmed four heavy deps (`meshjs`, `@emurgo/cardano-serialization-lib`, `@blockfrost/blockfrost-js`, libsodium WASM). Precise which-room-uses-which distribution for the canonical scene is to be finalized during authoring; the shape above is the current plan.
- **Furniture bucket thresholds.** The `< 300`, `300-1000`, etc. boundaries in §4.5 are illustrative. Actual bucket cutoffs should be tuned against the byte sizes of the canonical scene's functions so each bucket is populated.
- **Deriving `z_width` and `x_depth` from data (§9).** Currently hand-picked in `HallwayVariants.gd`. Needs a rule: probably `z_width ∝ some_f(function_total_bytes)` and `x_depth ∝ some_f(dep_total_bytes)`, with min-size floors so doors fit. To be decided when rooms become data-driven.

These are tuning decisions that do not block phase 1's shape.

---

## 9. Rendering update: hallway-based layout (added post-hoc during iteration)

During visual iteration, the "rooms on a grid" organization of §4 was replaced with a **hallway-based layout**:

- A hallway corridor (`ROOM_W` × `ROOM_H` × derived length) is the organizing backbone.
- Rooms attach to the east and west sides of the hallway via doors in the hallway's long walls.
- Short-side (N/S) hallway doors are entry/exit — not connected to a room.
- Each room has its own `z_width` (along the hallway) and `x_depth` (perpendicular, away from the hallway). Both derive from room data; larger rooms are longer *and* deeper.
- Ordering rule (default): **alternating** — rooms 1/2/3/4/... go east/west/east/west. Chosen after side-by-side comparison with "split" and "sorted-alternated".
- Door positions within each room's z-span use **DOOR_STAGGER = 0.25** — east doors near the room's north edge, west doors near its south edge, so the two long walls never have facing doors.
- Partition walls between adjacent same-side rooms are sized to the deeper of the two, so the outer corner is always covered.

**Live templates (current visual reference):**
- `phase1/scenes/HallwayDemo.tscn` — single empty hallway, for pure-hallway iteration.
- `phase1/scenes/HallwayVariants.tscn` — current polished default (alternating pattern, four rooms, empty interiors).

**What this changes vs §4:**
- §4.2 project structure still applies (Room, Box, Furniture prefabs) but the world-level arrangement is hallway-driven.
- §4.4 layout algorithm (rooms) was for room *interior* placement (boxes + furniture inside a room). That's still valid but becomes a per-room concern; `HallwayVariants.gd` currently leaves interiors empty.
- §3.3 sizing rule becomes 2D: instead of a single `floor_area` scalar, each room has `(z_width, x_depth)`. The product is analogous to the old floor area.

**What does NOT change:**
- Scene JSON schema (§3) — still the data contract.
- Validator (Unit B) — still enforces all Unit A invariants.
- Success criteria (§6) — the experiential test still applies; it's just that the visual vocabulary now has a hallway.
