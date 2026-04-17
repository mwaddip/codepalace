# Phase 2 handoff — continue the renderer

Paste the prompt below into a fresh session.

---

Load CLAUDE.md, SESSION_CONTEXT.md, memory, and `docs/superpowers/specs/2026-04-17-codepalace-palace-model-design.md`.

Phase 2.3 (TS analyzer) is done, 43 tests green. Phase 2.2 renderer draws rooms only — corridor, alternating east/west, log-scaled sizing calibrated to the sweet spot (K=1.45, P=1.45, bytes/voxel=10), labels flat on the iso-diagonal, HUD sliders for live tuning. The demo scene is `phase2/data/cardano-scene.json` (blockhost-engine-cardano, 29 rooms).

Everything in each room's scene.json — `functions[]`, `deps[]`, `paintings[]` — is loaded but not yet rendered. The rooms are empty.

**Next: pick one of three directions and brainstorm before coding.**

1. **Furniture** (functions → chairs / desks / bookshelves). Spec §4.3 defines 8 trait slots per function hashed from `<file>::<symbol>`. Biggest metaphor payoff; exercises the identity-hash system for the first time.
2. **Boxes** (deps → moving crates stacked in a corner). Spec §4.3 defines 8 trait slots per dep package. Makes "imported 2MB of @noble/curves" visceral — a giant unopened box with two items on the shelf next to it.
3. **Paintings** (non-code files → framed on walls, categorized per §5.4). Already classified by the analyzer; just needs wall-mounting and frame styling via identity hash.

My preferred starting point is furniture, because:
- It's the most obvious "empty rooms" gap visually
- It's the first time the identity-hash trait system actually drives visuals
- Gets the §4.3 trait palette implemented, which the other two will then reuse

User runs Godot with hot-reload (see memory `feedback_godot_hot_reload.md`); don't ask them to restart the window. All iteration is live-reload.

Before touching code, use `superpowers:brainstorming` to talk through furniture placement & styling in chat (user prefers conversational design per memory `feedback_chat_over_multichoice.md`). Then either use `superpowers:subagent-driven-development` or execute inline as agreed last session.

**Files to start with:**
- `phase2/scripts/PalaceRenderer.gd` — scene loader + renderer (add furniture in `_draw_side_room` or a new `_populate_room`)
- `phase2/data/cardano-scene.json` — test data (29 rooms, functions populated for non-dispatcher rooms)
- `docs/superpowers/specs/2026-04-17-codepalace-palace-model-design.md` §4.3 — trait slot definitions
- `analyzers/ts/src/hash.ts` — already computes `traitsHash` and `traitSlots`; port the same formula to GDScript so visuals derive identically from canonical identity
