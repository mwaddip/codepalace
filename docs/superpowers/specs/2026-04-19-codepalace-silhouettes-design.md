# CodePalace — Furniture Silhouettes (Phase 2.5.1)

**Date:** 2026-04-19
**Status:** Design complete, awaiting review.
**Supersedes:** none. Replaces the single placeholder builder in `FurnitureMesh.gd` with per-item silhouettes; preserves every upstream layer (`FurnitureFrequency`, `FurnitureTraits`, `FurnitureGrouping`, `FurnitureLayout`) and every downstream consumer (`PalaceRenderer._populate_room_furniture`) unchanged.

---

## 1. Problem

Phase 2.6 redesign shipped 26 distinct `item_name` values (13 small-tier + 13 big-tier, see `FurnitureFrequency.SMALL_TIER_PRIORITY` and `BIG_TIER_POOL`). Every one of them currently renders through `FurnitureMesh.build_placeholder`: a single family-colored `BoxMesh` sized to `dims`, with a `Label3D` billboard above.

This was deliberate while the layout/grouping/frequency systems stabilised. Now that those systems are shipped and the user explicitly wants to "see actual shapes before judging remaining tuning" (`HANDOFF.md`), the single prism is the limiting factor. A roomful of dining-chairs and vases all render as identical size-varying prisms — visually indistinguishable until you read each `Label3D`.

The goal: give each of the 26 items a recognisable silhouette composed of 2-7 Godot primitives, so the palace reads as a palace at a glance and the user can tell from the doorway that there are chairs around a table, shelves against a wall, a lamp in the corner — without reading labels.

### Non-goals (explicit holds)

- **Subtype variation.** `FurnitureTraits.subtype_index` stays unused visually. Every `dining-chair` gets the same silhouette; every `lamp` the same silhouette. Hook preserved for a later phase.
- **Per-wear-type visual expression.** 15 of the 16 `PALETTE_WEAR` values remain dead slots. Only `abandoned` has visual treatment (unchanged from today).
- **Silhouette polish ("Style C").** Cushions, back rails, table aprons, drawer pulls, knobs — all deferred. Every primitive in v1 must earn its place; decorative bolt-ons that encode no function are disallowed per the data-driven placement rule.
- **Layout / grouping / frequency changes.** None. `FurnitureLayout`, `FurnitureGrouping`, `FurnitureFrequency`, `FurnitureTraits` untouched.
- **Scene.json or analyzer changes.** None. Pure renderer-side replacement.
- **Mesh optimisation (MultiMesh, ArrayMesh, instancing).** YAGNI. Each furniture root stays a plain `Node3D` with `MeshInstance3D` children. Revisit only if frame time regresses.

---

## 2. Architecture

### 2.1 Module boundary

All 26 silhouette builders live in `FurnitureMesh.gd` as private static functions (`_build_dining_chair`, `_build_dinner_table`, ...). The public surface is unchanged:

```gdscript
static func build(item_name: String, dims: Vector3, traits: Dictionary, label_scale: float = 1.0) -> Node3D
```

Internally, `build` dispatches via a constant lookup:

```gdscript
const _BUILDERS := {
    "dining-chair": _build_dining_chair,
    "dinner-table": _build_dinner_table,
    # ... 24 more
}

static func build(item_name, dims, traits, label_scale) -> Node3D:
    var builder: Callable = _BUILDERS.get(item_name, Callable(_build_placeholder))
    var root: Node3D = builder.call(dims, traits)
    _attach_label(root, item_name, dims, label_scale)
    _apply_wear(root, dims, traits)
    return root
```

Label and wear attachment are hoisted out of each builder into `_attach_label` / `_apply_wear`, so individual builders only emit geometry. `_build_placeholder` stays as the unknown-item fallback — the renderer keeps working if the analyzer ever emits an item_name the builder table doesn't know about, and logs a one-line warning instead of crashing.

### 2.2 Contract with callers

- **Signature unchanged.** `build(item_name, dims, traits, label_scale)`.
- **Return type unchanged.** `Node3D` root with `MeshInstance3D` geometry children + optional `Label3D` child (name `"ItemLabel"`) + optional `DustLayer` / `Cobweb` children.
- **Origin convention unchanged.** Root at `(0,0,0)`; content fills `(0,0,0) → dims`. Renderer's world-coord transform in `PalaceRenderer._populate_room_furniture` works untouched.
- **Root naming convention unchanged.** `"Furniture_" + item_name`.

### 2.3 File shape

Single `FurnitureMesh.gd` file, sectioned with comment banners:

```
# === Helpers ===
# === Builders: Seating ===
# === Builders: Surface ===
# === Builders: Storage ===
# === Builders: Accent ===
```

Estimated ~500 lines. Consistent with the existing big-single-file pattern in `FurnitureLayout.gd` (~800 lines) and `PalaceRenderer.gd`. Split into multiple files only if the single file grows past ~1000 lines.

---

## 3. Methodology

### 3.1 Bounding box

`dims: Vector3` defines the outer envelope. Every builder composes `MeshInstance3D` children whose positions + sizes are fractional functions of `dims`. Root origin at `(0,0,0)`; content fills `(0,0,0) → (dims.x, dims.y, dims.z)`.

Every primitive's axis-aligned bounding box must fit within this envelope (enforced by tests).

### 3.2 Proportion library

Constants-by-role, not per-item. Each builder picks which roles apply and reuses the same helper shapes. **These are starting points, not mandates** — specific items with unusual aspects (e.g., mannequin at 0.5×4.0×0.5) may diverge from the defaults where the aspect ratio demands it. Implementation pass tunes per item.

| Role | Shape | Default sizing |
|------|-------|----------------|
| Leg / upright | BoxMesh | `0.07 * dims.x × leg_h × 0.07 * dims.z`; corners inset `0.05 * dims.{x,z}`. `leg_h` typically 50-90% `dims.y` |
| Horizontal surface (seat, table top, shelf) | BoxMesh | `0.9 * dims.x × 0.08 * dims.y × 0.9 * dims.z` |
| Back / panel (vertical) | BoxMesh | `0.9 * dims.x × 0.5 * dims.y × 0.08 * dims.z` |
| Base plate | BoxMesh | `0.8 * dims.x × 0.05 * dims.y × 0.8 * dims.z` |
| Pedestal / stem | CylinderMesh | radius `0.1-0.2 * min(dims.x, dims.z)`, height per role |
| Spherical cap (head, sculpture top) | SphereMesh | radius `0.3-0.4 * min(dims.x, dims.z)` |

Each builder documents the proportions it chose via inline comments on the primitive assembly. The helpers themselves parameterise: `_make_box_primitive(size: Vector3, position: Vector3, color: Color, material: String) -> MeshInstance3D`.

### 3.3 Color roles

- `primary_color` — **visible / main surfaces**: seats, table tops, shelves, drawer and door faces, vase bodies, lamp shades, canvases, couch cushions, mattresses, mannequin body, sculpture body.
- `accent_color` — **structure / framing**: legs, frames, aprons, bases, pedestals, lamp stems, picture-frame borders, bed frames, bookshelf uprights.

`material` continues to drive `StandardMaterial3D.roughness` via the existing `_material_roughness` helper. Applies to every primitive identically.

### 3.4 Wear and labels

Unchanged. `_apply_wear(root, dims, traits)` runs `_attach_dust_layer` + `_attach_cobweb` + `_desaturate` on the root's primary material iff `traits.wear == "abandoned"`. Other 15 values no-op.

`_attach_label(root, item_name, dims, label_scale)` creates a `Label3D` at `(dims.x/2, dims.y + 0.3, dims.z/2)` with `pixel_size = 0.02 * label_scale`, iff `label_scale > 0.0`.

### 3.5 Primitives

Godot built-ins only: `BoxMesh`, `CylinderMesh`, `SphereMesh`. No `PrismMesh` (visual inconsistency), no `ArrayMesh` / custom geometry (YAGNI).

### 3.6 Primitive budget

- Simple accent items (vase, book-stack, magazine-stack, picture-frame, lamp): 1-3 primitives.
- Legged furniture (chair, table, desk, couch, bed): 5-7 primitives.
- Storage with internal structure (bookshelf, dresser, wardrobe, armoire, chest-of-drawers): 5-8 primitives.
- Figures (mannequin, sculpture, suit-of-armor): 3-6 primitives.

Total scene cost estimate: cardano (243 funcs) ≈ 1000-1500 primitives; opnet (560 funcs) ≈ 2500-3500. Well within GPU comfort on modern desktops.

---

## 4. Sample catalog

The six builders below demonstrate the recipe. The remaining 20 derive at implementation time, each following the same rules.

### 4.1 `dining-chair` (6 primitives)

| # | Shape | Role | Color |
|---|-------|------|-------|
| 1-4 | BoxMesh, 0.07×0.45×0.07·dims | 4 legs at corners inset 0.05 | accent |
| 5 | BoxMesh, 0.9×0.08×0.9·dims at y=0.45·dims.y | seat | primary |
| 6 | BoxMesh, 0.9×0.5×0.08·dims at back edge, y=0.5·dims.y | back | primary |

### 4.2 `dinner-table` (5 primitives)

| # | Shape | Role | Color |
|---|-------|------|-------|
| 1-4 | BoxMesh, 0.07×0.9·dims.y×0.07·dims | 4 legs at corners inset 0.05 | accent |
| 5 | BoxMesh, 0.95×0.08×0.95·dims at y=0.92·dims.y | top | primary |

### 4.3 `bookshelf` (7 primitives)

| # | Shape | Role | Color |
|---|-------|------|-------|
| 1 | BoxMesh, 0.05×dims.y×dims.z | left upright | accent |
| 2 | BoxMesh, 0.05×dims.y×dims.z, at right edge | right upright | accent |
| 3 | BoxMesh, dims.x×dims.y×0.05·dims.z, at back | back panel | accent |
| 4-7 | BoxMesh, 0.9×0.04×0.85·dims, at y = 0.0, 0.33, 0.66, 0.96 · dims.y | 4 shelves | primary |

### 4.4 `lamp` (3 primitives)

| # | Shape | Role | Color |
|---|-------|------|-------|
| 1 | BoxMesh, 0.4×0.05×0.4·dims at floor | base | accent |
| 2 | CylinderMesh, radius 0.05·min(x,z), h 0.7·dims.y, at center | stem | accent |
| 3 | BoxMesh, 0.5×0.2×0.5·dims at y=0.78·dims.y | shade | primary |

### 4.5 `mannequin` (5 primitives)

| # | Shape | Role | Color |
|---|-------|------|-------|
| 1 | BoxMesh, 0.6×0.03×0.6·dims at floor | base plate | accent |
| 2 | BoxMesh, 0.15×0.42×0.15·dims at left leg position, y=0.03 | left leg | primary |
| 3 | BoxMesh, 0.15×0.42×0.15·dims at right leg position, y=0.03 | right leg | primary |
| 4 | BoxMesh, 0.4×0.3×0.2·dims centered, y=0.45·dims.y | torso | primary |
| 5 | SphereMesh, radius 0.12·min(x,z), at y=0.85·dims.y | head | primary |

### 4.6 `picture-frame` (3 primitives)

| # | Shape | Role | Color |
|---|-------|------|-------|
| 1 | BoxMesh, 0.9×0.9×0.4·dims, centered x, y=0.05·dims.y | frame box | accent |
| 2 | BoxMesh, 0.8×0.8×0.2·dims, centered on front face of frame | canvas | primary |
| 3 | BoxMesh, 0.1×0.3×0.9·dims, at bottom-back edge | kickstand | accent |

Note: picture-frame aspect is `0.6×0.8×0.1` (shallow). The kickstand uses near-full `dims.z` to sit within the bounding box while still visually anchoring the frame to a surface — no rotation, all primitives axis-aligned.

### 4.7 Remaining 20

Each gets one builder at implementation time following the same recipe. Grouped by family for the implementation pass:

**Seating:** couch (5-6 prims: base + 2 armrests + back + optional cushion strip), single-bed (6 prims: mattress + 4 legs + headboard), twin-bed (same as single-bed at wider dims).

**Surface:** side-table (5: 4 legs + top), coffee-table (5: 4 legs + top), desk (6: 4 legs + top + optional modesty panel), regular-table (5: 4 legs + top), palace-long-table (5: 4 legs + top at elongated aspect).

**Storage:** book-stack (2-3: stacked thin boxes), magazine-stack (2: stacked thin boxes), nightstand (6: 4 legs + top + drawer face), dresser (6: base + top + 2-3 drawer faces), chest-of-drawers (6: base + top + stacked drawer faces), wardrobe (5: sides + top + door faces), armoire (5: same as wardrobe, taller aspect).

**Accent:** plant-pot (2: pot cylinder + dirt-top box), vase (2: body cylinder + neck cylinder), floor-plant (3: pot + vertical stem + foliage box), suit-of-armor (5-6: base + leg + torso + arm strip + helm sphere), sculpture (3-4: pedestal + body sphere/box + optional spire).

These compositions are starting points — the implementation pass may adjust proportions based on what reads well in Godot. No test locks exact positions (§6).

---

## 5. Data flow

Unchanged from today. The call chain into `FurnitureMesh.build` remains:

```
PalaceRenderer._populate_room_furniture(room, entries)
    │
    ▼  (per entry)
FurnitureTraits.traits_for(canonical, item_name, called)
    │
    ▼
FurnitureMesh.build(item_name, dims, traits, label_scale)
    │
    ▼
dispatcher → _build_<item_name>(dims, traits)
    │
    ▼
Node3D root with MeshInstance3D children
    │
    ▼
_attach_label(root, item_name, dims, label_scale)
_apply_wear(root, dims, traits)
    │
    ▼
(returned to renderer, placed in world via entry.position)
```

Only the middle box (the dispatcher + per-item builders) changes. Everything above and below stays identical.

---

## 6. Testing

Follows the existing GUT pattern in `phase2/tests/test_furniture_*.gd`.

### 6.1 Per-builder tests (`test_furniture_mesh.gd`)

For every one of the 26 item_names:

- `build(item_name, dims, traits)` returns a `Node3D` named `"Furniture_" + item_name`.
- **Primitive count.** Counts direct `MeshInstance3D` children whose name is not `"ItemLabel"`, `"DustLayer"`, or `"Cobweb"`. Must equal the documented budget for that builder.
- **Bounding box.** Every primitive's AABB in root-local space fits within `(0,0,0) → dims` (within 1e-4 float epsilon).
- **Label presence.** With `label_scale > 0`, an `"ItemLabel"` `Label3D` child exists; with `label_scale = 0`, none.

### 6.2 Wear tests

Unchanged from today. `wear = "abandoned"` → `"DustLayer"` + `"Cobweb"` children added; primary material albedo is desaturated. `wear = anything else` → neither added, albedo untouched.

### 6.3 Color role tests (lightweight)

For 2-3 representative items (chair, table, lamp): assert the leg primitive's `material_override.albedo_color` equals `traits.accent_color`, and the main-surface primitive's equals `traits.primary_color`. Don't exhaustively encode the whole color map in tests.

### 6.4 Smoke test

One test case loops all 26 `item_names` and calls `build()` at a canonical dims + traits. Crash-proofing only — no assertions on output shape beyond "builder returned a `Node3D`."

### 6.5 What we do NOT test

- Exact primitive positions (HUD-iteration territory).
- Exact color hex values (trait-palette-driven; brittle under palette tweaks).
- Material roughness numbers.
- Visual appearance.

### 6.6 Test count estimate

Current GUT total: 126 cases / 561 asserts. Post-silhouettes: ~160 cases / ~620 asserts. Adds ~30-35 cases (26 per-builder structural + wear + color role + smoke).

---

## 7. Migration & risks

### 7.1 Migration

Drop-in replacement. `FurnitureMesh.build()` signature stays identical. No callers change. No scene.json change. No `PalaceRenderer` change. Renderer continues to receive `Node3D` roots from `build()` and place them in world coords.

Existing tests in `phase2/tests/test_furniture_mesh.gd` (5 cases) are affected as follows:

- `test_build_returns_node3d`, `test_build_includes_label3d` — unchanged; test dispatcher behavior that still holds.
- `test_build_wear_abandoned_attaches_overlay`, `test_build_no_overlay_when_not_abandoned` — unchanged; test wear behavior that's explicitly preserved.
- `test_build_dims_match_bounding_prism` — **must be rewritten**. It currently locates a single `MeshInstance3D` child named `"Body"` and asserts its `BoxMesh.size` matches `dims`. Under the new dispatcher, no "Body" child exists for real item_names — the geometry is composed from multiple primitives. Replace with the AABB-fits-within-dims assertion (§6.1) that loops every non-overlay `MeshInstance3D` child.

The test uses `"armchair"` and `"couch"` as item_names. `armchair` is not in `FurnitureFrequency`'s BIG/SMALL tier pools, so it hits the `_build_placeholder` fallback — those tests exercise the safety path and remain valid. `couch` is a real item_name and hits its dedicated builder — the bounding-prism test needs the rewrite described above.

`_build_placeholder` itself stays in the file as the unknown-item fallback.

### 7.2 Risks

- **Primitive count inflation.** Scenes go from 1 prim per furniture to 2-7. Cardano ≈ 1000-1500 total; opnet ≈ 2500-3500. Modern desktop GPUs handle this trivially, but worth watching frame time on opnet at first render. No mitigation planned — revisit with MultiMesh if ever needed.
- **Unknown item names.** Dispatcher falls back to `_build_placeholder` + logs `push_warning("FurnitureMesh: no builder for '<item>'; using placeholder")`. Safety net if the analyzer ever emits an item name the builder table doesn't recognise.
- **Visual surprise.** Switching from single family-colored prisms to primary+accent silhouettes will change scenes substantially. This is the milestone — not a regression — but the change is large enough that the first render after merge will look noticeably different from the last committed screenshots.
- **Proportion mismatches.** The sample catalog's proportions are starting points. Some may read poorly in Godot (e.g., a palace-long-table with the same leg-thickness fraction as a dining-chair could look spindly). Implementation pass may need per-item proportion overrides. Not a design risk — expected fine-tuning.

---

## 8. Open questions (none blocking)

- Whether `_apply_wear` should modify *all* primitive materials' albedo or only the primary ones. Current placeholder only desaturates the single material it has. Leaning: desaturate all (uniform visual treatment). Decide at implementation time.
- Whether `_attach_label` should continue to place the label at `(dims.x/2, dims.y + 0.3, dims.z/2)` or adjust per item (e.g., above the mannequin's head sphere rather than floating over empty space above a short chair). Leaning: keep uniform `(cx, dims.y + 0.3, cz)` — labels are already billboarded, float-above is consistent. Decide at implementation time.
- Material roughness uniformity across primitive roles (does an accent-brass leg look off next to a primary-oak-light seat?). Current `_material_roughness` treats all primitives the same; fine for v1.

---

## 9. Key files touched

- `phase2/scripts/FurnitureMesh.gd` — primary site of change (dispatcher + 26 builders + helpers).
- `phase2/tests/test_furniture_mesh.gd` — extended (existing 5 tests preserved or migrated per §7.1; ~30 new cases added).

No other production files touched. `FurnitureLayout.gd`, `FurnitureGrouping.gd`, `FurnitureFrequency.gd`, `FurnitureTraits.gd`, `PalaceRenderer.gd`, `scene.json` — all unchanged.
