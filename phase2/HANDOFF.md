# Phase 2.6 handoff — furniture redesign shipped; pick next thread

Paste the prompt below into a fresh session.

---

Load CLAUDE.md, SESSION_CONTEXT.md, memory (auto-loaded), and `phase2/HANDOFF.md` (this file).

## Where things stand

Phase 2.6 furniture redesign + cross-kin chair redistribution are shipped (commits `64bf067` → `0b87f22`). Two-tier model (above threshold = showpieces, below = scenery via population funnel); per-anchor CAPACITY + per-satellite HOST_WHITELIST composability; generalised tabletop satellite placement. Cross-kin dining-chair migration (palace > dinner > regular > desk) with `kin_key` tag preserved on Entry for future highlight logic. Full state in `project_furniture_redesign_shipped.md` and `SESSION_CONTEXT.md`.

- Spec: `docs/superpowers/specs/2026-04-18-codepalace-furniture-redesign-design.md`
- Plan (executed): `docs/superpowers/plans/2026-04-18-codepalace-furniture-redesign.md`

Test count: 64 analyzer + 126 GUT (561 asserts). Cardano + opnet both render clean.

**Known funny-feature:** coffee-table can stack 3 tabletop items (vase + plant-pot + magazine-stack) on a 1.4m tabletop — they overlap visually. Deferred until silhouette meshes land.

## Next: silhouette meshes (phase 2.5.1)

User confirmed at end of 2026-04-19 session: **next thread is designing actual furniture pieces — per-item silhouette meshes replacing `FurnitureMesh.build_placeholder`.** They want to see real shapes before judging remaining tuning (coffee-table stacking, wall-hugging, corner preference, etc.).

Other deferred threads (do not start without user direction):
- **Coffee-table stacking tightening.** Reduce `max_count` to 2 or add inter-item ITEM_GAP to tabletop slots when silhouettes expose the overlap more clearly.
- **Wall-hugging.** Storage items (dresser, wardrobe, chest-of-drawers, armoire) and beds prefer wall-adjacent placement. Currently scatter is uniform.
- **Corner preference.** Sculptures, mannequins, suits-of-armor bias toward room corners.
- **Module clustering.** Beyond pairs, all same-file functions visibly cluster within a room.
- **Orientation logic.** Couches face open sight lines, beds face walls (outside composites too).
- **Density feedback.** Visualise dropped items.
- **Reorderable priority list HUD** — drag-and-drop UI for the user to tune `SMALL_TIER_PRIORITY` order live.

## Working conventions (unchanged)

- User runs Godot with hot-reload (`-e` then F5); don't ask to restart.
- HUD dials > commit-and-observe for visual iteration.
- Preserve camera state on rebuilds.
- `Array[Rect2]` obstacles concatenate into `forbidden`.
- Commits follow `phase2: <topic>` or `phase2.6: <topic>`.
- Decoration must encode a real function (`feedback_data_driven_placement.md`).
- Test runner: `~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit`
- Smoke runner: `~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 --quit-after 3`

## Anchor points

- `phase2/scripts/FurnitureFrequency.gd::assign_for_scene` — per-scene assignment.
- `phase2/scripts/FurnitureGrouping.gd::_groups_from_partition` — composite eligibility.
- `phase2/scripts/FurnitureLayout.gd::_place_composite` — composite layout.
- `phase2/scripts/FurnitureLayout.gd::_COMPOSITE_SIDE_ALLOC` — slot allocations per anchor.
- `phase2/scripts/FurnitureLayout.gd::_compute_dims_tiered` — tier-aware sizing.
- `phase2/scripts/PalaceRenderer.gd::_populate_room_furniture` — world-coord transform.
- Tests: `phase2/tests/test_furniture_frequency.gd`, `test_furniture_grouping.gd`, `test_furniture_layout.gd`, `test_furniture_traits.gd`.

Start by asking which thread to pursue, or propose your own based on what you see in the rendered scenes.
