# codepalace

> Working title. `codeshed` and `clutterhouse` are on the table — the metaphor leans toward "shed" or "clutterhouse" because the project is *about* bloat, not grandeur. But "palace" has the right rooms-with-doors imagery for the visualizer, and saying *"let me check codepalace"* is funnier when the project is, in fact, mostly empty boxes. Decide later.

## What it is

A **spatial visualizer for code bloat.**

- Each module / crate / package becomes a **room**, sized proportionally to its share of the codebase.
- Function calls and definitions become **furniture** — populated, arranged, used.
- External dependencies appear as **unopened moving boxes** stacked in the corner of each room: heavy, paid for, taking up space, mostly never opened.
- WASM blobs are **sealed crates** — you can see the box but you cannot see what is inside.
- Dead code is **furniture nobody has sat on** — present, dusty, greyed out.
- Transitive dependencies are **houseguests your friends invited** — some sleep on your couch forever.

You walk through the rooms. Most existing tools (`cargo bloat`, `webpack-bundle-analyzer`, treemap viewers, dependency graphs) give you an *outside* view of your code. CodePalace puts you *inside*, because that is where dependency bloat is actually felt — you open a door and find a fridge you never plugged in.

## Why

Bundle size and dependency surface are abstract numbers. *"200MB of node_modules"* and *"184KB after rewrite"* are claims that mean almost nothing until you see them. Rooms with stacked boxes are visceral. The metaphor *teaches*:

- A direct dep where 2 of 300 functions are used = a giant unopened box with two items on the shelf nearby.
- A WASM blob = a sealed crate.
- Dead code = furniture nobody sits on, fading and dust-covered.
- Two room-sizing modes:
  - **Code-only**: the size of what you wrote.
  - **Code + deps**: the size of the room you are actually renting.
  - Toggling between them shows the warehouse appear or disappear.

Companion to dependency-liberation work in the surrounding ecosystem (`cmttk`, `noble-bip32ed25519`, `frots`, the libpam-web3 Schnorr rewrite, the OPNet broker shrink). Each of those is a story that reads as *"we removed N moving boxes from the living room."* The visualizer is what makes those stories *show* instead of *tell*.

## Design directions (extensions of the metaphor that earn their keep)

- **Marie Kondo mode** — highlight every box where less than ~5% of the API surface is actually called. Spark joy → keep. Doesn't → unpack the one function you need and burn the box.
- **Partially unpacked boxes** — deps where some functions made it onto the shelves and others are still in the carton. Visualize the gap.
- **Two room-sizing modes** — toggle between "size of code I wrote" and "size of room I rent (= my code + deps)". Cardano engine before/after (200MB → 184KB) would be a spectacular demo: same furniture, same lived-in feel, no warehouse attached after the rewrite.
- **Furniture you've never sat on** — dead code, greyed out.
- **Houseguests** — transitive deps shown distinct from direct deps. Some leave; some never do.
- **Before / after diffs** — same room, two snapshots, watch the boxes leave (or arrive).
- **Sealed crates flag** — WASM blobs are visually distinct because their contents are unauditable. *"You imported this room-sized object that nobody can see inside."*

## Implementation directions

- **Pipeline**: `static analysis → portable scene JSON → renderer`. Two clean phases. The scene JSON is the contract; multiple renderers can consume it.
- **Renderer options:**
  - **Godot** for the walkable / first-person view (precedent: *Inference Inc.*).
  - **Three.js / React-Three-Fiber** for an embeddable web version.
  - **Terminal / ASCII** as a degraded view — still useful in CI dashboards.
- **Static analysis backends:**
  - Rust: `cargo metadata` + rust-analyzer's API for the call graph; `cargo bloat` data for binary sizes.
  - TypeScript / JavaScript: `ts-morph` for AST + call graph; bundle stats from `esbuild --metafile` or `vite build --report`.
  - Python: `python -m ast` + `importlab` for the dep graph.
- **Inputs**: project root + lockfile (for dep tree) + optional build artifact (for binary-size weighting).

Keep the analyzer agnostic of the visualizer. Don't bake one renderer's quirks into the analysis output.

## Constraints (inherited from the surrounding ecosystem)

- **No WASM in any artifact this project produces.** Project-wide rule across the whole portfolio (BlockHost, Otzi, frots, ergo-node-rust, libpam-web3, etc). Pure TS, pure Rust, pure Python — and ideally a pure-TS *or* pure-native renderer. The renderer can be Godot (native, not WASM) or browser-native via Three.js. **Do not, under any circumstances, ship a WASM blob whose visualization is itself a sealed crate in another room.** That would be a hilarious self-own.
- **Pure language wherever the artifact is shipped.** If a sub-piece (e.g. an analyzer plugin) becomes its own library, it follows the same liberation pattern: extract from heavy deps, ship pure code.
- **Don't ship a 50MB visualizer to mock 200MB of dependencies.** The tool itself must be modest; otherwise the joke writes itself.

## Project status

- **Idea phase.** No code yet. This file is a vision document.
- **Born:** 2026-04-17, during a BlockHost session, in the context of *"the indexer .deb is bigger than the ergo node .deb"* and discussing why dependency surface dominates binary size.
- **Sister project to *Inference Inc.*** (top-down Godot office sim for Claude sessions) — same spatial-metaphor-as-developer-tool genre. Not affiliated, just kindred. Whoever builds this should look at Inference Inc. for visual / interaction reference.

## Prior art worth checking before building

- **CodeCity** (Wettel & Lanza) — buildings = files, sized by metrics. Outside view (skyline). Closest predecessor.
- **`cargo bloat`** — function-level binary contribution data. Could feed CodePalace directly for Rust projects.
- **`webpack-bundle-analyzer` / `vite-bundle-visualizer`** — treemap views; same data, different metaphor.
- **`dust` / `du --max-depth`** — filesystem-size visualizers; the "where is the weight" question, just for files.

CodePalace is differentiated by being **inside** the rooms (first-person, walkable) and by treating **deps as physical objects** (boxes, crates) rather than as abstract bars or rectangles.

## When to start building

When a use case forces it. Don't pre-build. The strongest forcing function would be: a future BlockHost dependency liberation effort that wants to *show* the before/after, or onboarding documentation for the development skill that needs to *explain* why purity matters. If neither materializes, this can stay a design doc indefinitely.
