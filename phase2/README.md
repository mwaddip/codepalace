# CodePalace Phase 2 — scene-driven renderer

Loads a v1 `scene.json` (from `analyzers/ts/`) and lays out its leaf rooms on a single hallway corridor. Sub-hallways are walked through; only rooms are drawn for now. Floors / nested hallways come later.

## Run

```bash
~/.local/bin/godot --path /home/mwaddip/projects/codepalace/phase2
```

## Regenerate the demo scene

`data/cardano-scene.json` is a checked-in snapshot for offline demo. Regenerate from the corpus:

```bash
cd ../analyzers/ts
npm run --silent analyze -- /home/mwaddip/projects/blockhost/blockhost-engine-cardano \
  > ../../phase2/data/cardano-scene.json
```

## Point the renderer at a different scene

Edit `SCENE_JSON_PATH` in `scripts/PalaceRenderer.gd`. Runtime CLI arg support is a future enhancement.

## Tuning

- `SIZE_SCALE` in `PalaceRenderer.gd` — smaller values make rooms larger. `500` gives ~4×4 for the smallest code file, ~16×16 for the largest in the corpus.
- `SIDE_MIN` — floor for tiny rooms so they stay walkable.

## Phase 1 relationship

Phase 1 (`../phase1/`) is the hand-authored 4-room visual-language reference, kept frozen. Phase 2 inherits its colors, wall/floor thicknesses, door convention, threshold strips, and orbital camera. What's new here is scene.json loading, the code_bytes → room-size formula, and the recursive flattening of the palace tree.
