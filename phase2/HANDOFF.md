# Phase 2.5.1 handoff — silhouette meshes shipped; pick next thread

Paste the prompt below into a fresh session.

---

Load CLAUDE.md, SESSION_CONTEXT.md, memory (auto-loaded), and `phase2/HANDOFF.md` (this file).

## Where things stand

Phase 2.5.1 furniture silhouette meshes shipped 2026-04-19 (commits `6b97a4b` → `5011ff6`, 32 commits total). `FurnitureMesh.gd` now dispatches to 26 per-item `_build_<item>` silhouette builders — one per `FurnitureFrequency.SMALL_TIER_PRIORITY`/`BIG_TIER_POOL` entry — each composing 2-7 Godot primitives (BoxMesh + CylinderMesh + SphereMesh) with primary/accent color split across body vs structural primitives. Style B ("honest"): boxes pretending to be furniture; legs visible, primitive count honest. Public API unchanged — `PalaceRenderer` untouched.

Full state in `project_silhouettes_shipped.md` and `SESSION_CONTEXT.md`.

- Spec: `docs/superpowers/specs/2026-04-19-codepalace-silhouettes-design.md`
- Plan (executed): `docs/superpowers/plans/2026-04-19-codepalace-silhouettes.md`

Test count: 64 analyzer + 209 GUT (699 asserts). Cardano + opnet both render clean headless, no unknown-item warnings.

## Next: pick one of the deferred threads

With real silhouettes in place, the user can now judge remaining tuning knobs against actual shapes. Priority candidates, loosely ordered:

1. **Coffee-table stacking tightening.** Known funny-feature since 2.6: `coffee-table.tabletop_slots.max_count = 3` + CAPACITY (vase + plant-pot + magazine-stack + book-stack) stacks 3 items on a 1.4m tabletop. With silhouettes visible, assess whether to reduce `max_count` to 2 or add inter-item `ITEM_GAP`.
2. **Wall-hugging.** Storage items (dresser, wardrobe, chest-of-drawers, armoire) and beds prefer wall-adjacent placement. Currently scatter is uniform.
3. **Corner preference.** Sculptures, mannequins, suits-of-armor bias toward room corners.
4. **Silhouette polish / Style C.** Some builders may read under-scaled or bare. User can flag specific items for cushion/rail/apron details.
5. **Per-wear-type visuals.** Currently only `abandoned` has visual treatment; 15 other `PALETTE_WEAR` values are dead trait slots.
6. **Subtype variation.** `FurnitureTraits.subtype_index` is unused visually; could drive sub-shape variation per item (e.g., 4-leg vs sled vs pedestal chair).
7. **Module clustering.** Beyond pairs, all same-file functions visibly cluster within a room.
8. **Orientation logic.** Couches face open sight lines, beds face walls (outside composites too).
9. **Density feedback.** Visualise dropped items.
10. **Reorderable priority list HUD** — drag-and-drop UI for `SMALL_TIER_PRIORITY` order.

Longer-term (each its own session):
- Windows on outside walls.
- Paintings — non-code files on walls or as display furniture.
- Nested hallway visualisation.
- Cross-room doors.
- Shipped-view frontend.
- Additional language frontends (Rust, Python, Go).

## Working conventions (unchanged)

- User runs Godot with hot-reload (`-e` then F5); don't ask to restart.
- HUD dials > commit-and-observe for visual iteration.
- Preserve camera state on rebuilds.
- `Array[Rect2]` obstacles concatenate into `forbidden`.
- Commits follow `phase2: <topic>` or `phase2.6: <topic>` or `phase2.5.1: <topic>`.
- Decoration must encode a real function (`feedback_data_driven_placement.md`).
- Test runner: `~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit`
- Smoke runner: `~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 --quit-after 3`
- **GDScript type inference note:** `var x := min(a, b)` fails to compile — `min()` returns Variant. Use explicit `var x: float = min(a, b)`.

## Anchor points

- `phase2/scripts/FurnitureMesh.gd::build` — public entry (unchanged signature).
- `phase2/scripts/FurnitureMesh.gd::_build_by_item_name` — `match`-based dispatcher; falls through to `_build_placeholder` for unknown items.
- `phase2/scripts/FurnitureMesh.gd::_make_{box,cylinder,sphere}_primitive` — shared primitive helpers.
- `phase2/scripts/FurnitureMesh.gd::_attach_label / _apply_wear` — hoisted from old placeholder.
- 26 `_build_<item>` builders, sectioned by family (Seating / Surface / Storage / Accent).
- Tests: `phase2/tests/test_furniture_mesh.gd` (45 test cases, covers all 26 items + color role smoke + all-items smoke + placeholder fallback).

Start by asking which thread to pursue, or propose your own based on what you see in the rendered scenes.
