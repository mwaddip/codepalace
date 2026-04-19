# Phase 2.5.1 handoff — composite placement refactor

Paste the prompt below into a fresh session.

---

Load CLAUDE.md, SESSION_CONTEXT.md, memory (auto-loaded), and `phase2/HANDOFF.md` (this file).

## Where things stand

Phase 2.5.1 silhouettes shipped yesterday. Today's session layered polish fixes (physical-metre ASPECTS, label quad removal, dust/cobweb removal, desk/regular-table height match, nightstand-to-bed top alignment, chair-under-table height rescale, short_2/long_b slot symmetry, non-chair flush-snap, analyzer called=true) and got stuck on composite-satellite orientation.

Six iterations of per-entry yaw correction (yaw-swap, asymmetric sign_x mirror, universal mirror, look_at atan2, snap-to-90, snap by dominant axis) each fixed some configurations and left others wrong. User stopped the loop and proposed a cleaner architecture.

See `project_orientation_session_wip.md` and `feedback_composite_as_unit.md` for the trail of attempts and the refactor direction.

Tests: 64 analyzer + 209 GUT (701 asserts). Green. Both scenes render.

## Next: compose composites as whole units, then place

Current flow (wrong for orientation):
1. `_place_composite` emits an entry per piece — anchor and every satellite each with their own room-local `position` + `yaw`.
2. Renderer mirrors each entry's position depending on `sign_x`, and separately tries to correct each entry's yaw for the room mirror + the composite's own `yaw_idx` rotation.
3. Every correction formula fails somewhere because three different transforms are being recombined per entry.

Target flow:
1. `_place_composite` assembles the whole composite as a rigid unit in a neutral local frame. Anchor at origin (or wherever), satellites positioned and yawed relative to it — yaws baked in this frame. All the "chair should face anchor" decisions happen once, here, with no sign_x or yaw_idx in sight.
2. The composite is emitted as a SINGLE placement: one room-local position, one world yaw, plus an internal layout manifest (satellite offsets + yaws relative to the composite origin).
3. The renderer places the composite's root Node3D with one transform. The room mirror flips the root's position + yaw only. Children are relative to the root and stay correctly oriented — no per-child yaw math needed.

Concretely in Godot: build the composite as a `Node3D` subtree at construction time, each child positioned in the parent's local frame. Place the parent once. Done.

## What to keep from today's session

These fixes are architecture-independent and should stay:
- Physical-metre ASPECTS (real heights, doorway = 2.40 m = 6.4 units).
- Label quad removal (`alpha_cut = ALPHA_CUT_DISCARD`).
- Dust/cobweb overlay removal.
- Analyzer `called = true` for every export.
- Nightstand-to-bed height rescale.
- Desk-to-regular-table aspect match.
- Chair-under-table (`dims.y = 1.33 × anchor.dims.y`) rescale.
- Non-chair satellite flush-snap (outward half-footprint).
- `composite_role` tag on entries.

## What will likely be reworked

The entire yaw-correction chain in `PalaceRenderer._populate_room_furniture` (around line 890 — the `world_yaw` + `look_at` block and the pre-pass that collects anchor positions) goes away once the composite is placed as a unit.

The `_composite_satellite_positions` yaw values (local 0/90/180/270) become the composite-local yaws used at construction time — they don't flow through the room mirror anymore.

## Working conventions (unchanged)

- User runs Godot with hot-reload (`-e` then F5); don't ask to restart.
- HUD dials > commit-and-observe for visual iteration.
- Commits follow `phase2.5.1: <topic>` or `phase2: <topic>`.
- Decoration must encode a real function (`feedback_data_driven_placement.md`).
- GDScript type inference: `var x := min(a, b)` fails — use `var x: float = min(a, b)`.
- Test runner: `~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit`
- Smoke runner: `~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 --quit-after 3`

## Anchor points

- `phase2/scripts/FurnitureLayout.gd::_place_composite` (around line 640) — will be rewritten.
- `phase2/scripts/FurnitureLayout.gd::_composite_satellite_positions` (around line 188) — becomes the composite-local layout emitter.
- `phase2/scripts/FurnitureLayout.gd::_COMPOSITE_SIDE_ALLOC` (around line 55) — stays.
- `phase2/scripts/PalaceRenderer.gd::_populate_room_furniture` (around line 805) — pre-pass and per-entry yaw correction can go away.

Start by brainstorming the refactor (brainstorming skill → writing-plans skill → executing-plans skill). Don't hand-write the code path-by-path; plan it cleanly first.
