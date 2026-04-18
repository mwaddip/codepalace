# Phase 2.5+ handoff — natural pairs shipped; pick next thread

Paste the prompt below into a fresh session.

---

Load CLAUDE.md, SESSION_CONTEXT.md, memory (auto-loaded).

Phase 2.5+ natural pairs landed (thread 1 of the prior handoff):
- `FurnitureGrouping.gd` emits Array[Group] (composite / cluster / scatter tiers).
- File-kin beats dir-kin; same-file functions cluster or compose.
- Dinner-table and palace-long-table + chair-shaped satellites form composites with shared `composite_id`. Degrades to cluster on failure.
- Cluster satellites bias toward anchor (strength 0.7, radius factor 2.5 × anchor footprint).
- HUD dials: cluster bias, cluster radius, composites on.
- 110 GUT / 64 analyzer tests green. Spec + plan in `docs/superpowers/{specs,plans}/2026-04-18-codepalace-natural-pairs*.md`. Full state in `project_natural_pairs_shipped.md` and `SESSION_CONTEXT.md`.

**Next: pick a remaining thread.** The user directs at session start. Candidates carried forward from the pre-natural-pairs handoff, minus thread 1:

2. **Wall-hugging.** Storage items (armoire, wardrobe, dresser, chest-of-drawers) and beds prefer wall-adjacent placement rather than the room center.
3. **Corner preference.** Sculptures / mannequins / suits-of-armor bias toward room corners.
4. **Module clustering.** Beyond natural pairs, all same-file functions visibly cluster together within a room (not just pair-eligible items).
5. **Orientation logic.** Beds face a wall, couches face an open sight line, chairs face tables — outside composites too.
6. **Density feedback.** When a room drops items via the retry loop, surface it visually.

Or the separately-deferred:
- **Bed + nightstand composites.** Trivial extension now that composite machinery exists.
- **Silhouette meshes** (phase 2.5.1) — 24 per-item compositions replacing `FurnitureMesh.build_placeholder`.

**Working conventions (unchanged):**

- User runs Godot with hot-reload (`-e` then F5 in the editor). Don't ask them to restart.
- HUD dials > commit-and-observe for visual iteration.
- Preserve camera state on rebuilds (don't reintroduce `_update_camera_orbit` into `_rebuild_palace`).
- `Array[Rect2]` obstacles concatenate into `forbidden` inside `_place_*` helpers.
- Commits follow `phase2: <topic>` or `phase2.5+: <topic>` convention.
- Any new decoration must encode a real function (`feedback_data_driven_placement.md`).

**Anchor points for common changes:**

- `phase2/scripts/FurnitureGrouping.gd::group_room` — grouping decisions.
- `phase2/scripts/FurnitureLayout.gd::layout_room` — placement dispatcher.
- `phase2/scripts/FurnitureLayout.gd::_place_composite` — composite layout.
- `phase2/scripts/FurnitureLayout.gd::_place_cluster` — cluster (biased) layout.
- `phase2/scripts/FurnitureLayout.gd::_place_scatter` — scatter (independent) layout.
- `phase2/scripts/PalaceRenderer.gd::_populate_room_furniture` — world-coord transform.
- Tests: `phase2/tests/test_furniture_grouping.gd` (17 tests), `phase2/tests/test_furniture_layout.gd` (layout + composite + cluster tests).

Start by asking which thread to pursue, or propose your own based on what you see in the current scenes (cardano + opnet are committed).
