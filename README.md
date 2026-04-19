# codepalace

> Working title — `codeshed` and `clutterhouse` are also candidates. The metaphor argues for the latter; the joke argues for the former.

A spatial visualizer for code bloat. Each module is a **room**; functions are **furniture**; external dependencies are **unopened moving boxes** stacked in the corner. WASM blobs are **sealed crates** you cannot see inside. You walk through the rooms and see, instead of read, where the weight lives.

Existing tools (`cargo bloat`, `webpack-bundle-analyzer`, treemaps, dependency graphs) give you an outside view of your code. CodePalace puts you inside.

---

## Try it on your own codebase

Requires **Node ≥ 22** and **Godot 4.3** (on your PATH, or at `~/.local/bin/godot`).

```bash
git clone <this-repo>
cd codepalace
bin/codepalace /path/to/your/typescript/project
```

This analyzes the project, writes a scene to `phase2/data/user-scene.json`, and opens Godot pointed at it. In the Godot editor, press **F5** to walk the palace.

Only TypeScript / JavaScript codebases are supported at the moment — the analyzer frontend is TS-only. Rust / Python / Go frontends are on the roadmap.

### What you'll see

- **Rooms** sized by source bytes per module / directory. Drill into directories via sub-hallways.
- **Furniture** — functions rendered as 26 different item types (chairs, tables, beds, wardrobes, couches, plants, lamps, etc.) drawn from a population funnel so the scene reads like a real house, not a pile of prisms.
- **Composites** — natural pairs like desk+chair, table+chairs, bed+nightstand, couch+armchairs+coffee-table+plant, rendered as a single conversational set.
- **Boxes** — external dependencies stacked against the back wall of each room, sized by install footprint. WASM deps appear as sealed wooden crates.
- **Dust + desaturation** on functions marked `called: false` (by default all exports are treated as called; plug in your own dead-code signal separately if you want to see it).

### HUD knobs

The top-right HUD has live sliders for fill factor, label scale, centre-spiral step, and more. Adjust any slider and the palace rebuilds without restarting.

---

## What's shipped

- **Phase 1.** Hand-authored hallway + rooms renderer as a reference scene (`phase1/scenes/HallwayVariants.tscn`).
- **Phase 2.** Language-agnostic scene.json pipeline:
  - **2.3** TypeScript analyzer (`analyzers/ts/`). Consumes a project root, emits a v1 scene.json.
  - **2.2** Godot renderer (`phase2/`). Rooms, corridor, labels.
  - **2.4** Box rendering with calibrated fill factor.
  - **2.5** Furniture layout with grouping, composite pairs, plant/vase/stack tabletops.
  - **2.5.1** Per-item silhouettes (26 builders), composite-unit refactor (one Node3D subtree per unit, one world transform per root).
  - **2.6** Two-tier furniture identity with population-funnel small-tier assignment.

## What's on the roadmap

- Walkable first-person mode.
- Non-TS frontends (Rust, Python, Go).
- Shipped-view (binary sizes from the build artifact, not just source).
- Paintings for non-code files, windows on outside walls, nested-hallway visualisation.
- Marie Kondo mode (highlight boxes where <5% of the API is actually called).
- Before/after diffs for dependency-liberation stories.

---

## Development

Two separate tools:

- `analyzers/ts/` — TypeScript frontend. `npm test` for unit tests. `npm run analyze -- <root>` to emit a scene to stdout.
- `phase2/` — Godot 4.3 project. GUT tests under `phase2/tests/`. Headless test runner:
  ```bash
  ~/.local/bin/godot --headless --path phase2 \
    -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
  ```

The scene path is a `const` in `phase2/scripts/PalaceRenderer.gd`. The `CODEPALACE_SCENE` environment variable overrides it — this is how `bin/codepalace` points the renderer at a user scene without editing code.

Design and architecture docs live under `docs/superpowers/specs/` and `docs/superpowers/plans/`. See also [CLAUDE.md](CLAUDE.md) for the project's vision and constraints, and [SESSION_CONTEXT.md](SESSION_CONTEXT.md) for the current state of work.
