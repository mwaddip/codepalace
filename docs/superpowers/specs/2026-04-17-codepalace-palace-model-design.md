# CodePalace — Palace Model (Design)

**Date:** 2026-04-17
**Status:** Draft, pending user review
**Scope:** Language-agnostic model for turning any codebase into a walkable palace scene. Covers the primitives, the recursive palace structure, the procedural identity (hash) system, the codebase-to-primitives mapping rules, and the Scene JSON schema v1. The TypeScript-first analyzer frontend and the renderer updates needed to consume v1 are *separate* implementation plans that follow from this spec.

---

## 1. Overview

Phase 1 proved the metaphor with a hand-authored, flat, single-hallway scene. This spec defines the model a **real analyzer** should produce — and therefore the schema the renderer must evolve to consume.

Key differences from phase 1:

- **Recursive palace.** Submodules nest: BlockHost (meta) → blockhost-engine-cardano (submodule) → `bw/` (CLI dispatcher) is three levels deep and all three are first-class in the render. One scene, no scene-switching.
- **Paintings** as a first-class primitive for non-code files (icons, templates, configs, docs).
- **Procedural identity** — every primitive (function, room, box, painting) derives its visual traits from a hash of a stable input. Rename a thing → its identity changes. Shared utilities appear as identical furniture across every room that imports them.
- **Language-agnostic schema.** Any per-language frontend (TS first; Rust, Python, Go later) emits the same JSON. The renderer does not care about source language.
- **View modes** (plumbing only, one mode implemented first). The same codebase can be rendered through different mappings:
  - **Source view** — rooms are mapped from source-tree structure (directories, dispatcher patterns). Dead code visible. Internal organization preserved. This is the only view this spec fully specifies.
  - **Shipped view** (deferred) — rooms are mapped from build artifacts / bundled outputs. Room size reflects what actually ships. Shared utilities appear *literally* duplicated (because they are, post-compile). Tree-shaken dead code disappears. Dep box sizes reflect bundled bytes, not manifest-declared bytes.
  Both views produce the same schema; they differ only in how a codebase is mapped to primitives. Users can toggle between views at render time if both are produced. The first implementation produces only the source view; the plumbing must not preclude a later shipped-view frontend.

This spec does **not** cover: the TypeScript frontend implementation, renderer changes to consume v1 (hallway recursion, paintings, nested sub-hallways), non-TS analyzer backends, or the shipped-view mapping rules. Each is a separate plan.

---

## 2. Primitives

The palace is built from eight primitives. Every code/non-code artifact maps to exactly one.

| primitive | represents | notes |
|---|---|---|
| **Super-hallway** | a meta-project or workspace root | A hallway whose doors lead to other hallways, not rooms. Exists only at the top of a recursive palace (e.g. BlockHost). |
| **Hallway** | a cohesive subproject, submodule, or workspace member | Has one main corridor with rooms and sub-hallways attached along its walls. |
| **Sub-hallway** | a dispatcher pattern inside a hallway | e.g. `src/bw/index.ts + src/bw/commands/` — the dir is a hallway whose rooms are the individual command files. |
| **Room** | a service / coherent code directory | Terminal space. Contains furniture, boxes, and paintings. Door edges connect to other rooms. |
| **Furniture** | a function (definition) | Procedurally generated from the function's canonical identity hash. |
| **Box** | a third-party dependency | Stacked in every room that imports the dep. Sealed if opaque (WASM, binary blobs). |
| **Painting** | a non-code file | Icons, HTML templates, configs, migrations, docs, schemas, i18n, SVGs. Hangs on the walls of the room whose directory contains the file. |
| **Door** | an edge in the import graph | Connects two rooms (or a room and a sub-hallway). Labeled with the name of the imported symbol or module. |

**Invariant**: every artifact in a codebase maps to exactly one primitive. Nothing falls through the cracks.

---

## 3. Palace model

### 3.1 Recursion

A palace is a tree of hallways. At the root: a single super-hallway (if the codebase is a meta-project) or a single hallway (if it's a standalone project). Each hallway has:

- Rooms attached along its walls.
- Sub-hallways attached along its walls (dispatcher pattern or nested submodule).
- An entry point (N/S door at the short end — inherited from phase 1's hallway convention).

Sub-hallways recurse. The same rules apply at every level: BlockHost's super-hallway has blockhost-engine-cardano as one door; inside that door, cardano's hallway has `bw/` as one door; inside `bw/`, its sub-hallway has `commands/send.ts` as one door; that door leads to a small room with the `sendCommand` furniture.

### 3.2 Static render, one scene

The entire recursive palace is rendered in a single Godot scene. No dynamic loading, no scene-switching on door-entry. Navigation (teleport, minimap, or walk) happens within the single scene. This decision constrains the scene.json to carry the whole tree.

Rationale: the palace is a *visualization*, not a debugger. Scene-switching would bias toward the debugger reading. One scene preserves the geography of the whole codebase in one walk.

### 3.3 Doors

Doors connect rooms via the import graph:

- **Import-door** — room A imports symbol(s) from room B. Creates a door from A to B, labeled with the imported symbol or module name.
- **Entry-door** — a room that is an external entry point (a `bin` in package.json, a `main.rs`, a script target) gets a labeled outside-facing door into the hallway.

Cross-hallway doors exist (a room in one sub-hallway can import from a room in another). Rendering them cleanly across hallway boundaries is a renderer concern, not a schema concern.

### 3.4 Shared utilities

First-party functions defined in a widely-imported file (e.g. `src/crypto.ts::eciesDecrypt`) appear as **furniture duplicated into every room that imports them**. The procedural identity system guarantees the furniture is visually identical across rooms, making coupling visible at a glance.

No "commons room". No special category. Just normal furniture with many hosts.

---

## 4. Identity system (procedural visuals)

Every primitive's visual traits derive from a stable hash. Same input → same output across runs, across machines, across codebases (where semantically appropriate).

### 4.1 Hash inputs and outputs

| primitive | hash input | drives |
|---|---|---|
| Function (furniture) | canonical identity: `<file-path>::<symbol-name>` | type (chair / desk / bookshelf / couch / stool / ...), color, material, subtype, wear, accent, … |
| Room (including sub-hallway) | name only (e.g. `"monitor"`) | wall color, wall material, floor material, floor tint, ceiling style, molding, lighting fixture, door frame |
| Hallway / super-hallway | name only | same palette as Room, possibly at a different scale |
| Box (dep) | package name (e.g. `"@blockfrost/blockfrost-js"`) | wood grain, strap color, label style, sealed-vs-open (sealed = WASM or opaque binary) |
| Painting | filename + file-type category | category (photo / poster / scroll / plaque / tapestry / icon-set), frame style, inner pattern, color, size (from file bytes) |

### 4.2 Hash function

SHA-256 of the input string, UTF-8 encoded. Take 8 bytes (16 hex chars) off the front and use them as a 16-slot trait tuple (each hex digit = one trait slot, 16 variants per slot). Remaining bytes reserved for future slots.

Trait slots are **curated, not random** — each slot maps through a palette/enum that the renderer maintains, so results look intentional rather than thrift-store. See §4.3.

### 4.3 Trait slot specifications

Slots are ordered. Each slot consumes one hex digit (0–F). The renderer holds a curated palette/table per slot; the digit is an index into that table.

**Furniture slots** (function → furniture):
1. Type (chair, desk, bookshelf, couch, stool, folding-chair, table, stand, ...)
2. Primary color (16 curated palette entries — must harmonize pairwise)
3. Material (oak, walnut, steel, plastic, leather, wicker, ...)
4. Accent color (coordinated with primary via palette pairing, not raw 0–F)
5. Subtype (variant within the type — e.g. chair: armchair / swivel / chesterfield / folding)
6. Size-within-type (scales geometry — honours `bytes_per_voxel` floor)
7. Wear (new / lived-in / dusty / broken — modulated by "called" status; uncalled → dusty)
8. Reserved

**Room / hallway / super-hallway slots**:
1. Wall color (paired-palette entry)
2. Wall material (paint / wallpaper / stone / brick / wood panel / tile / plaster)
3. Floor material (hardwood / tile / stone / carpet / polished / dirt)
4. Floor tint (paired-palette)
5. Ceiling style (flat / coffered / vaulted / beamed / dropped)
6. Molding/trim (none / simple / ornate / industrial)
7. Lighting fixture (bare bulb / chandelier / sconces / fluorescent / lantern)
8. Door-frame style (plain / carved / metal-clad / arched / glass)

**Box (dep) slots**:
1. Wood grain (pine / oak / mahogany / plywood / cardboard)
2. Strap / tape color (paired-palette)
3. Label style (stamped / painted / stenciled / handwritten)
4. Shape (cube / rectangular / long / flat)
5. Orientation (upright / sideways / tipped)
6. Wear (pristine / weathered / damaged)
7. Seal (open / taped / sealed-WASM)
8. Reserved

**Painting slots** (non-code file):
1. Category (photo / poster / scroll / plaque / tapestry / icon-set — *derived from file extension, not from hash*; see §5.4)
2. Frame style (plain / gilt / carved / metal / driftwood)
3. Inner pattern / motif (geometric / abstract / figurative / typographic)
4. Primary color (paired-palette)
5. Secondary color (paired-palette)
6. Size (derived from file bytes, with floor)
7. Orientation (portrait / landscape / square)
8. Reserved

The ordering above is *proposed*, not locked. Trait curation is a renderer concern.

### 4.4 Collision behavior

- Different functions with the same name in different files → different canonical identities → different furniture. Correct.
- Same function imported into 12 rooms → 12 identical chairs. Coupling visible.
- Two different codebases' `monitor/` rooms → same wall/floor palette (same name). Intentional: builds visual vocabulary across projects.
- Two different codebases' `fetchBalance` functions in different files → visually different (different canonical path). Intentional.

Occasional accidental collisions between unrelated same-named rooms in different projects are accepted — the user is unlikely to see both at the same time.

---

## 5. Mapping rules (codebase → primitives)

This section specifies the **source view** mapping (§1): how source-tree structure becomes scene primitives. The shipped view will be specified in a later plan; §5.8 sketches the direction without committing to rules.

### 5.1 Per-directory decision

Given a directory `D`:

1. Compute `code_bytes(D)` — total bytes of code files (not paintings) directly in `D` (non-recursive).
2. Examine subdirectories:
   - If `D` has a dispatcher pattern (`index.<ext> + <subdir>/` where index imports from the subdir), mark `D` as a sub-hallway; the subdir's files become its rooms.
   - Otherwise, each subdirectory is independently classified.
3. Classify `D`:
   - **Room** if `code_bytes(D) ≥ min_room_bytes` (default ~500) OR has ≥2 non-trivial files.
   - **Absorbed into parent** if below threshold AND no code content worth preserving.
   - **Sub-hallway** (from step 2) overrides room.
4. Any non-code files in `D` become paintings of the room `D` resolves to.

### 5.2 Dispatcher detection (sub-hallway promotion)

A dir becomes a sub-hallway if:

- It contains an index file (`index.ts`, `index.js`, `mod.rs`, `__init__.py`, etc. — language-specific).
- It contains exactly one conventional-name subdirectory (`commands/`, `routes/`, `handlers/`, etc. — language-specific list).
- The index file imports from that subdirectory (at least N of its files, default N=2).

Example: `src/bw/index.ts` imports from `src/bw/commands/*.ts` → `bw/` is a sub-hallway. Each file in `commands/` becomes a room. The dispatcher `index.ts` (plus any loose sibling files like `cli-utils.ts`) becomes the **index room** — an entry room at the sub-hallway's mouth, labeled with the sub-hallway's name, hosting the dispatcher's functions as furniture. Terminologically, "index room" is just a room (§2); the term denotes its role, not a new primitive.

### 5.3 Submodule boundary detection

A submodule is a hallway (or super-hallway if nested). Signals:

- `.gitmodules` entry pointing at the directory.
- Cargo workspace member (`Cargo.toml` `[workspace]` entries).
- npm workspace member (`package.json` `"workspaces"` field).
- Any directory at the root of a recognized ecosystem (`package.json`, `Cargo.toml`, `pyproject.toml`, `go.mod`) that is *itself* inside another such ecosystem.

### 5.4 Painting classification

File extension → painting category:

| category | extensions |
|---|---|
| photo (framed) | `.png`, `.jpg`, `.jpeg`, `.webp`, `.gif` |
| icon-set (small painting) | `.svg`, `.ico` |
| poster | `.html`, `.htm`, `.tmpl`, `.hbs`, `.njk`, `.ejs` |
| scroll | `.sql`, `.graphql`, `.proto`, `.schema.yaml`, `.openapi.yaml` |
| plaque | `.json` (configs: `package.json`, `tsconfig.json`, `*.config.json`), `.yaml`, `.yml`, `.toml` (small, structural) |
| tapestry | `.md`, `.rst`, `.adoc` (prose docs) |
| illuminated manuscript | i18n files (`.po`, `.mo`, `locale/*.json`) |
| (other / default) | any unrecognized non-code file → generic framed painting |

**Non-code** means: not in the language's code extensions. Each language frontend declares what "code" means for its ecosystem.

### 5.5 Third-party deps

Dependency list comes from the language manifest (`package.json`, `Cargo.toml`, `requirements.txt`, `go.mod`). Byte weight comes from installed-size queries (`npm ls --json` + disk for node_modules; `cargo tree` + target/ for Rust; etc.).

For each dep that is used by room `R` (detected via import statements in `R`'s files), one box is emitted inside `R`. The box's size is the dep's byte weight. Unused exports (where detectable) inform whether the box is "mostly-unopened" — a visible metaphor for underutilized deps.

### 5.6 Shared-utility detection

A file whose exported symbols are imported by **2+ distinct rooms** is a **shared utility source**. Its exported functions appear as furniture duplicated into every importing room (canonical-identity hashing guarantees they render identically). If the file itself also meets `min_room_bytes` and is not absorbed, the shared functions are furniture *both* in their home room AND in every caller — visible ubiquity. Depth of the file in the tree does not matter; the rule is purely "imported from 2+ rooms".

### 5.7 Absorb-into-parent threshold

`min_room_bytes` (default **500**, measuring code bytes only; paintings do not count). A directory below the threshold with no sub-dir rooms of its own is absorbed into its parent: its code files contribute furniture to the parent room, and its non-code files become paintings of the parent room. A directory below the threshold *but* containing a promoted sub-hallway keeps the sub-hallway; the dir's own loose files (code and paintings) attach to the sub-hallway's **index room** (see §5.2).

### 5.8 Shipped view (direction sketch, not specified)

The shipped view replaces the source-tree walk above with a walk of **build outputs**. A later plan specifies the rules. High-level intent captured now so the schema and contracts don't preclude it:

- **One room per shipped artifact.** Each binary / bundle / published library / wheel / npm package is a room. Room name = artifact name.
- **Workspaces with multiple artifacts** become a hallway whose rooms are those artifacts. Submodule boundaries still create super-hallways / nested hallways as in §5.3.
- **Sub-hallways are opt-in.** The dispatcher pattern in the source still promotes to a sub-hallway if the artifact's build preserves the sub-structure (e.g. the bundle's metafile shows chunk boundaries that line up with dispatcher commands). Otherwise the artifact is one flat room with all its code as furniture.
- **Deps are bundled-bytes, not manifest-bytes.** A box's size reflects what actually lands in the artifact after tree-shaking / dead-code elimination.
- **Shared first-party code appears in every artifact it ships into.** This makes "identical furniture across rooms" a literal truth rather than a metaphorical one — the code really is compiled into both places.
- **Dead code absent.** If it doesn't ship, it's not in the room.
- **Data sources per language**: `cargo bloat --crates`, esbuild/webpack/vite metafiles, `.whl` inspection for Python, `go build` output size breakdown, etc.

The schema and the per-language frontend contract (§7.4) must accommodate this view; nothing in §5.1–5.7 is allowed to be required-only-in-source-view in a way that would break a shipped-view frontend emitting the same v1 scene.json.

---

## 6. Scene JSON schema v1

### 6.1 Delta from v0

Phase 1's v0 schema has a flat `rooms` array with a fixed global scale. v1:

- Replaces the flat `rooms` array with a recursive `root` node (a hallway or super-hallway).
- Adds `paintings` alongside `functions` and `deps` in every room.
- Adds `traits` fields for procedural-identity hash outputs (so frontend can pre-compute and renderer just applies).
- Adds `doors` as explicit edges between named rooms across the whole palace.

### 6.2 Example (minimal)

```json
{
  "version": "1.0",
  "scale": {
    "bytes_per_voxel": 5000,
    "min_voxels_per_item": 1,
    "room_height_voxels": 24,
    "walking_padding_voxels": 2,
    "min_room_bytes": 500
  },
  "project": {
    "name": "blockhost-engine-cardano",
    "ecosystem": "typescript",
    "kind": "submodule",
    "view": "source"
  },
  "root": {
    "kind": "hallway",
    "id": "blockhost-engine-cardano",
    "label": "blockhost-engine-cardano",
    "traits_hash_input": "blockhost-engine-cardano",
    "children": [
      {
        "kind": "sub-hallway",
        "id": "bw",
        "label": "bw",
        "traits_hash_input": "bw",
        "children": [
          {
            "kind": "room",
            "id": "bw/commands/send",
            "label": "send",
            "traits_hash_input": "send",
            "code_bytes": 3200,
            "functions": [
              {"id": "sendCommand", "canonical": "src/bw/commands/send.ts::sendCommand", "bytes": 3200, "called": true}
            ],
            "deps": [
              {"id": "cmttk", "label": "cmttk", "bytes": 1048576, "sealed": false, "used_exports": 2, "total_exports": 40}
            ],
            "paintings": []
          }
        ]
      },
      {
        "kind": "room",
        "id": "monitor",
        "label": "monitor",
        "traits_hash_input": "monitor",
        "code_bytes": 27700,
        "functions": [
          {"id": "scanBeacons", "canonical": "src/monitor/scanner.ts::scanBeacons", "bytes": 14000, "called": true},
          {"id": "poll",        "canonical": "src/monitor/index.ts::poll",          "bytes": 3200,  "called": true}
        ],
        "deps": [
          {"id": "cmttk", "label": "cmttk", "bytes": 1048576, "sealed": false, "used_exports": 5, "total_exports": 40}
        ],
        "paintings": []
      }
    ]
  },
  "doors": [
    {"from": "monitor", "to": "fund-manager", "label": "imports web3-config"},
    {"from": "monitor", "to": "reconcile",    "label": "imports runReconciliation"}
  ]
}
```

### 6.3 Field reference

**Top level:**

- `version`: `"1.0"`.
- `scale`: same as v0 plus `min_room_bytes`.
- `project`: `name`, `ecosystem` (`"typescript"` / `"rust"` / `"python"` / `"go"` / `"mixed"`), `kind` (`"standalone"` / `"submodule"` / `"meta"`), `view` (`"source"` / `"shipped"` — declares which mapping produced this scene so the renderer can label it and so two scenes of the same codebase can be toggled).
- `root`: a hallway or super-hallway node (see below).
- `doors`: flat array of cross-room edges (may cross hallway boundaries).

**Node kinds** (`root` and any `children` entry):

- `"super-hallway"`: organizes other hallways only. Has `id`, `label`, `traits_hash_input`, `children` (other hallways).
- `"hallway"`: organizes rooms and sub-hallways. Has `id`, `label`, `traits_hash_input`, `children`.
- `"sub-hallway"`: same shape as hallway; distinguished by context (inside a hallway rather than at root). Children are rooms.
- `"room"`: terminal. Has `id`, `label`, `traits_hash_input`, `code_bytes`, `functions[]`, `deps[]`, `paintings[]`. No `children`.

**Function entry**: `id`, `canonical` (the hash input for furniture), `bytes`, `called` (bool).

**Dep entry**: `id`, `label` (may differ from id), `bytes`, `sealed`, `used_exports` (nullable), `total_exports` (nullable).

**Painting entry**: `id` (filename or relative path), `category` (see §5.4), `bytes`, optional `canonical` (for hash — defaults to filename if omitted).

**Door entry** (top-level `doors`): `from` (room id), `to` (room id), `label`.

### 6.4 Invariants

- Every `id` is unique across the whole scene.
- Every `door.from` and `door.to` references an existing room id.
- Every `sub-hallway` is a descendant of exactly one `hallway`.
- A `room` has no `children`; a `super-hallway` has no direct rooms (only hallway children).
- `traits_hash_input` is present on every hallway/room node (so renderer can procedurally generate visuals without the frontend pre-computing traits).
- `project.view` is always present and equals exactly one of `"source"` or `"shipped"`.

---

## 7. Contracts (Design by Contract)

### 7.1 Unit A — Scene JSON Schema v1 (data contract)

**Boundary**: the JSON file on disk between the frontend analyzer and the renderer.

**Preconditions** (must hold when frontend writes):
- File is valid JSON and matches the v1 structural requirements (§6.3).
- All invariants in §6.4 hold.
- All referenced files and symbols existed in the source at analysis time.

**Postconditions** (renderer may assume):
- Every node it encounters has the required fields.
- Every door references a real room id.
- Traits can be derived from `traits_hash_input` deterministically.

**Invariants** (must hold throughout a render):
- The scene is static — no fields change after load.
- Every artifact in the source codebase maps to exactly one primitive in the scene.

### 7.2 Unit B — Palace Model (frontend analyzer)

**Boundary**: the function `analyze(codebase_root, view, options) → scene.json`.

**Preconditions**:
- `codebase_root` points at a directory containing a recognized ecosystem (package.json, Cargo.toml, etc.) OR the caller specifies the ecosystem.
- `view` is either `"source"` or `"shipped"`. A given frontend may support one or both views; unsupported views raise an error rather than silently falling back.
- All dependency manifests are present and parseable.
- For `view: "shipped"`, build artifacts (bundle output, installed packages, etc.) exist at known locations and are readable. Source-only codebases cannot produce a shipped view.

**Postconditions**:
- Returns a scene.json satisfying Unit A's preconditions, with `project.view` equal to the requested view.
- Classification is deterministic: same (input, view) → same output.

**Invariants**:
- For `view: "source"`: every file in the codebase root (except those explicitly filtered — `.git`, `node_modules`, build output) is accounted for in the scene. Nothing is silently dropped.
- For `view: "shipped"`: every shipped artifact and every byte of code inside each artifact (after tree-shaking and bundling) is accounted for.
- `min_room_bytes` is respected: no emitted room has `code_bytes < min_room_bytes` unless justified by a sub-hallway or dispatcher promotion.
- The two views may produce different scene trees for the same codebase; that is not a correctness violation — it is the purpose of view modes.

### 7.3 Unit C — Identity System

**Boundary**: the function `traits(kind, hash_input) → traits_tuple`.

**Preconditions**:
- `kind` is one of the enumerated primitive kinds (furniture, room, hallway, box, painting).
- `hash_input` is a non-empty UTF-8 string.

**Postconditions**:
- Returns a stable, fixed-size traits tuple matching `kind`'s slot specification (§4.3).

**Invariants**:
- Identical `(kind, hash_input)` pairs yield identical traits (deterministic).
- Traits-slot palettes are the renderer's responsibility; this function only produces indices.

### 7.4 Unit D — Per-language Frontend (interface contract)

**Boundary**: each language frontend (TS, Rust, Python, Go, …) implements this contract.

**Preconditions**:
- Receives `codebase_root` and a `view` parameter and produces v1 scene.json.
- Each frontend declares which views it supports (`"source"`, `"shipped"`, or both). Unsupported views must error, not degrade.

**Postconditions**:
- Resolves language-specific questions before emitting scene.json:
  - What counts as a code file (extensions).
  - What counts as an import (language-specific syntax).
  - How submodules / workspaces are detected.
  - What dispatcher patterns exist (index + subdir convention).
  - For shipped view: where build artifacts live and how to enumerate them (e.g. `target/release/` for Rust, `dist/` for TS bundlers, `.whl` archives for Python, output binaries listed in `go build -o`).
- Emits hash inputs that are canonical for that language (e.g. TS: `path/to/file.ts::symbolName`).

**Invariants**:
- Multiple frontends may run in parallel (for polyglot codebases), but the aggregator that merges their outputs is a separate unit (out of scope here).

---

## 8. Out of scope / deferred

- **Intra-room call graph.** Who calls whom inside a room. v1 only tracks file-level imports for doors. A later version may add call edges as intra-room corridors or furniture arrangement hints.
- **Dynamic imports, reflection, string-named handlers.** AST-level analysis will miss these; v1 accepts the false negatives rather than running code.
- **Macros / codegen.** Generated code at build time is invisible unless the frontend opts in to a specific macro expansion.
- **Polyglot merge.** A codebase with TS + Python + Aiken needs a merge step. Not in v1.
- **Renderer extension to consume v1.** Separate plan. The phase-1 renderer consumes v0 and must be extended for nested hallways, paintings, and the identity-hash path.
- **TS frontend implementation.** Separate plan. This spec defines the contract it must satisfy.
- **Non-TS frontends.** Rust, Python, Go frontends are separate later plans.
- **Runtime coverage data** (e.g. `called` status informed by actual execution). v1 uses static detection (import reachability) only.
- **Shipped view frontend.** The plumbing exists (§5.8, §6.3 `view` field, §7.2 / §7.4 view parameters), but no frontend that produces shipped-view scenes is specified here. A later plan specifies the mapping rules and per-language extraction strategies.
- **View toggling in the renderer.** Rendering two scenes of the same codebase and providing a toggle is out of scope; both views currently produce standalone scenes.

---

## 9. Phase plan (downstream from this spec)

1. **This spec** — approved and committed.
2. **Renderer v1 extension plan** — adds nested hallway rendering, paintings, and the identity-hash traits pipeline. Consumes scene.json v1.
3. **TypeScript frontend plan (source view)** — implements Unit B (Palace Model) for TS in source view. Uses `ts-morph` or the TypeScript compiler API for imports. Target: produce a valid v1 scene.json for blockhost-engine-cardano.
4. **Worked example** — run the TS frontend against blockhost-engine-cardano, render in the v1 renderer, iterate until the walk-through produces the desired "yes, that's what it feels like" reaction.
5. **Additional frontends** (Rust, Python, Go) — each a separate plan after TS is validated, in source view first.
6. **Shipped view (later)** — specify the §5.8 mapping rules concretely, then add shipped-view capability to one or more existing frontends. Unlocks view toggling in the renderer as a follow-up.

---

## 10. Open questions / known unknowns

| topic | decision needed before | current leaning |
|---|---|---|
| Default `min_room_bytes` value | TS frontend implementation | 500 bytes of code (tentative; tune against real output). |
| Nested-hallway spatial layout | renderer extension plan | Sub-hallways extend perpendicularly from the parent hallway. Depth grows along a consistent axis. |
| Painting category taxonomy | renderer extension plan | §5.4 is a proposal, not locked. Expect adjustments as real codebases surface categories not yet covered. |
| Trait slot palettes | renderer extension plan | Curated per slot. Renderer owns the palette tables. |
| Door rendering across hallway boundaries | renderer extension plan | TBD — direct corridor through walls, or a shortcut via the super-hallway, or an abstract "teleport" marker. |
| Shared-utility duplication when the home file is large enough to be a room on its own | TS frontend | Current rule: duplicate into callers AND keep in home room. Confirm with real output. |

---

## 11. Success criteria

### 11.1 Mechanical (verifiable)

- A sample v1 scene.json for blockhost-engine-cardano validates against §6.3 field reference and §6.4 invariants.
- Running the (future) TS frontend against the same codebase produces an output that round-trips through the renderer with no schema errors.
- Every file in the codebase root (minus the standard ignore list) is accounted for in the output.
- Re-running the frontend produces byte-identical output for an unchanged codebase (determinism).

### 11.2 Experiential (the real point)

- Walking the blockhost-engine-cardano palace reveals the structure we already know (4 entry points, monitor as the biggest room, fund-manager as a cohesive service, shared utilities visible as duplicated chairs).
- Boxes are visibly dominant in rooms with heavy deps.
- Walking into `bw/` and then into `bw/commands/withdraw.ts` feels like navigating the actual code.
- The recursive palace conveys scale — BlockHost's super-hallway into cardano's hallway into bw's sub-hallway — without scene switching.

---

## 12. References

- CLAUDE.md — vision document for CodePalace.
- `docs/superpowers/specs/2026-04-17-codepalace-phase1-design.md` — phase 1 design (introduces scene.json v0 and the hallway renderer).
- `phase1/data/scene.json` — hand-authored v0 sample (4-room, flat).
- Per-project memory: `~/.claude/projects/-home-mwaddip-projects-codepalace/memory/` — design decisions captured during brainstorming.
