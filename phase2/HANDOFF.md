# Phase 2.6 handoff — execute furniture redesign plan inline

Paste the prompt below into a fresh session.

---

Load CLAUDE.md, SESSION_CONTEXT.md, memory (auto-loaded), and `phase2/HANDOFF.md` (this file).

## Where things stand

Phase 2.5+ natural pairs is shipped (commits up to `5a13d77`). The composability machinery works but visible composites are rare under the random hash → (family, bin) → item rule because the trait distribution doesn't match real-house frequency.

**Phase 2.6 furniture redesign was brainstormed and written up in the previous session.** Spec + plan are committed to the repo. **No source code changed yet.** Ready to execute.

- Spec: `docs/superpowers/specs/2026-04-18-codepalace-furniture-redesign-design.md`
- Plan: `docs/superpowers/plans/2026-04-18-codepalace-furniture-redesign.md` (14 tasks, ~2,900 lines, TDD)

## Resume action

Execute the plan inline using the `superpowers:executing-plans` skill:

```
Skill: superpowers:executing-plans
```

The skill will load and execute the plan task by task. The plan ships:
- New `FurnitureFrequency.gd` module (5 tasks: bucket hash → threshold split → small-tier funnel → big-tier hash-pick → orchestrator).
- Rewrite `FurnitureTraits.gd` for `(canonical, item_name, called)` signature (drops `bin`).
- `FurnitureLayout.gd` — delete `compute_bin_map`, add 7 new ASPECTS, generalize `_COMPOSITE_SIDE_ALLOC` schema, rename `_composite_chair_positions` → `_composite_satellite_positions`, register Surface satellites for plant-attract.
- `FurnitureGrouping.gd` — replace `CHAIR_ITEMS` with `HOST_WHITELIST` + `CAPACITY` tables, greedy best-anchor algorithm.
- `PalaceRenderer.gd` — wire `FurnitureFrequency`, add `large threshold` + `small-tier size var` HUD dials, remove `size α`.
- Small-tier size variation logic + integration verification + docs update.

## Working conventions (unchanged)

- User runs Godot with hot-reload (`-e` then F5); don't ask to restart.
- HUD dials > commit-and-observe for visual iteration.
- Preserve camera state on rebuilds.
- Commits follow `phase2: <topic>` or `phase2.6: <topic>`.
- Decoration must encode a real function (`feedback_data_driven_placement.md`).
- Test runner: `~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit`
- Smoke runner: `~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 --quit-after 3`

## After the redesign ships

User wants to focus on **actual furniture designs** (silhouette meshes — phase 2.5.1). Expect them to direct the next thread that way once the redesign is verified.

## What gets verified visually after the plan completes

- Both cardano and opnet scenes render without push_warnings under default thresholds.
- Small-tier scenery dominates rooms; big-tier showpieces sparse and distinct.
- Composites visibly fire: dinner-table + chairs, desk + chair, side-table + plant-pot, couch + side-table, bed + nightstand.
- `large threshold` slider produces clear A/B between scenery-heavy (90+) and obstacle-heavy (50-).
- `composites on` checkbox visibly toggles composite formation.

The user runs the editor with hot-reload — they'll inspect as you commit each task.
