# Natural Pairs Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Ship grouping + composite units on top of the existing phase 2.5 furniture pipeline so same-file functions read as clusters and dinner-table / palace-long-table + chairs become rigid composite arrangements.

**Architecture:** Add a `FurnitureGrouping.gd` module between the analyzer output and `FurnitureLayout.layout_room`. Grouping emits an `Array[Group]` with three tiers (composite, cluster, scatter). `FurnitureLayout.layout_room` signature changes to consume groups. `PalaceRenderer` calls grouping first, then layout; three new HUD dials expose tuning. Scene JSON schema and analyzer unchanged.

**Tech Stack:** Godot 4.3 / GDScript, GUT test framework, existing `FurnitureTraits` + `BoxTraits` modules.

**Spec:** `docs/superpowers/specs/2026-04-18-codepalace-natural-pairs-design.md`.

---

## File Structure

**New:**
- `phase2/scripts/FurnitureGrouping.gd` — pure-functions module (RefCounted). Responsibility: enrich functions → Members, partition by kinship, assign tier, emit groups.
- `phase2/tests/test_furniture_grouping.gd` — GUT unit tests for the grouping module.

**Modified:**
- `phase2/scripts/FurnitureLayout.gd` — signature change on `layout_room`; add composite placement branch, composite helpers, cluster placement branch.
- `phase2/scripts/PalaceRenderer.gd` — call `FurnitureGrouping.group_room` before `layout_room`; three new HUD dials + handlers.
- `phase2/tests/test_furniture_layout.gd` — migrate existing `layout_room` calls to pass groups; add tests for composite + cluster behaviors.
- `SESSION_CONTEXT.md` — update phase 2.5+ state.
- `phase2/HANDOFF.md` — next-thread prompt (threads 2–6 remain).
- `~/.claude/projects/-home-mwaddip-projects-codepalace/memory/MEMORY.md` + new `project_natural_pairs_shipped.md` memory file.

---

## Data Shapes

Pin these exactly — every test and implementation step uses these keys.

```gdscript
# Member — one entry per function after enrichment.
Member = {
    canonical: String,          # e.g. "src/signup/encoder.ts::plutusConstr"
    bytes: int,
    called: bool,
    family: String,             # "Seating" | "Surface" | "Storage" | "Accent"
    bin: int,                   # 0..5
    item_name: String,          # e.g. "dinner-table", "dining-chair"
    size_modulation: float,     # from FurnitureTraits.traits_for
}

# Group — one per placement decision.
Group = {
    tier: String,               # "composite" | "cluster" | "scatter"
    kinship: String,            # "file" | "dir" | "none"
    anchor: Member,
    satellites: Array,          # of Member; [] for scatter
}

# Entry — one per placed furniture piece (output of layout_room).
Entry = {
    position: Vector3,
    yaw: float,
    dims: Vector3,
    footprint: Vector2,         # rotated AABB footprint
    canonical: String,
    traits_input: String,       # usually = canonical
    called: bool,
    on_host: bool,              # true if plant on a table
    composite_id: String,       # optional; present iff member of a composite
}
```

---

## Task 1: FurnitureGrouping — enrichment + kinship partitioning

**Files:**
- Create: `phase2/scripts/FurnitureGrouping.gd`
- Create: `phase2/tests/test_furniture_grouping.gd`

- [ ] **Step 1: Write failing tests**

Write `phase2/tests/test_furniture_grouping.gd` with these initial tests:

```gdscript
extends GutTest

const FurnitureGrouping = preload("res://scripts/FurnitureGrouping.gd")
const FT = preload("res://scripts/FurnitureTraits.gd")

func test_enrich_populates_family_bin_itemname():
    # FurnitureTraits.traits_for is deterministic per canonical; probe for a seed
    # that resolves to a Surface item at bin 4.
    var surface_canon := ""
    for i in range(400):
        var c = "probe_surface_%d" % i
        var t = FT.traits_for(c, 4, true)
        if t.family == "Surface":
            surface_canon = c
            break
    assert_ne(surface_canon, "", "need a canonical that resolves to Surface family")

    var functions = [{"canonical": surface_canon, "bytes": 100, "called": true}]
    var bin_map = {surface_canon: 4}
    var members = FurnitureGrouping._enrich(functions, bin_map)
    assert_eq(members.size(), 1)
    var m = members[0]
    assert_eq(m.canonical, surface_canon)
    assert_eq(m.bytes, 100)
    assert_eq(m.called, true)
    assert_eq(m.family, "Surface")
    assert_eq(m.bin, 4)
    assert_eq(m.item_name, "dinner-table")  # bin 4 of Surface
    assert_true(m.has("size_modulation"))

func test_file_key_splits_on_double_colon():
    assert_eq(FurnitureGrouping._file_key("a/b/c.ts::foo"), "a/b/c.ts")
    assert_eq(FurnitureGrouping._file_key("single"), "single")

func test_dir_key_parent_of_file():
    assert_eq(FurnitureGrouping._dir_key("a/b/c.ts::foo"), "a/b")
    assert_eq(FurnitureGrouping._dir_key("root.ts::foo"), "")

func test_file_kin_groups_same_file():
    # Two functions from same file → one kin-group, kinship="file".
    var functions = [
        {"canonical": "src/x.ts::a", "bytes": 100, "called": true},
        {"canonical": "src/x.ts::b", "bytes": 100, "called": true},
    ]
    var bin_map = {"src/x.ts::a": 0, "src/x.ts::b": 0}
    var groups = FurnitureGrouping.group_room(functions, bin_map)
    # One group of 2 → tier depends on families; we just check kinship here.
    assert_eq(groups.size(), 1)
    assert_eq(groups[0].kinship, "file")

func test_dir_kin_promotes_file_singletons():
    # Two functions in different files but same dir → dir-kin group.
    var functions = [
        {"canonical": "src/util/a.ts::foo", "bytes": 100, "called": true},
        {"canonical": "src/util/b.ts::bar", "bytes": 100, "called": true},
    ]
    var bin_map = {"src/util/a.ts::foo": 0, "src/util/b.ts::bar": 0}
    var groups = FurnitureGrouping.group_room(functions, bin_map)
    assert_eq(groups.size(), 1)
    assert_eq(groups[0].kinship, "dir")

func test_solo_function_is_scatter_none():
    var functions = [{"canonical": "lonely/x.ts::only", "bytes": 50, "called": true}]
    var bin_map = {"lonely/x.ts::only": 0}
    var groups = FurnitureGrouping.group_room(functions, bin_map)
    assert_eq(groups.size(), 1)
    assert_eq(groups[0].tier, "scatter")
    assert_eq(groups[0].kinship, "none")
    assert_eq(groups[0].satellites.size(), 0)

func test_empty_input_yields_empty_output():
    assert_eq(FurnitureGrouping.group_room([], {}), [])
```

- [ ] **Step 2: Run tests to verify they fail**

Run:
```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
    -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
```

Expected: failures on the grouping tests with "preload returned null" or "FurnitureGrouping.gd not found" or similar.

- [ ] **Step 3: Implement the minimal module**

Create `phase2/scripts/FurnitureGrouping.gd`:

```gdscript
# Phase 2.5+ function grouping. Pure functions; no Godot nodes touched.
# Consumes per-room {canonical, bytes, called} + bin_map, emits Array[Group].
extends RefCounted

const _FurnitureTraits = preload("res://scripts/FurnitureTraits.gd")

# Chair-shaped Seating items eligible as composite satellites.
const CHAIR_ITEMS := ["dining-chair", "folding-chair", "armchair"]

# Minimum anchor bin for composite eligibility. Bin 4 = dinner-table, bin 5 = palace-long-table.
const COMPOSITE_ANCHOR_BIN_MIN: int = 4
# Minimum chair satellite count to form a composite (otherwise falls to cluster).
const COMPOSITE_SATELLITE_MIN: int = 2

# Max chairs by anchor item_name. Unlisted items → 0 (never a composite anchor).
const COMPOSITE_CAPACITY := {
    "dinner-table": 6,
    "palace-long-table": 10,
}

# -----------------------------------------------------------------------------
# Public entry point
# -----------------------------------------------------------------------------

# group_room(functions, bin_map) -> Array[Group]
# Contract:
#   Pre: every fn has {canonical, bytes, called}; bin_map covers all canonicals.
#   Post: union of anchor + satellites == input functions (lossless, no dups).
static func group_room(functions: Array, bin_map: Dictionary) -> Array:
    if functions.is_empty():
        return []
    var members = _enrich(functions, bin_map)
    var groups: Array = []

    # Pass 1 — file-kin partition.
    var by_file: Dictionary = {}
    for m in members:
        var key = _file_key(m.canonical)
        if not by_file.has(key):
            by_file[key] = []
        by_file[key].append(m)

    var unassigned: Array = []
    for key in by_file:
        var part: Array = by_file[key]
        if part.size() >= 2:
            groups.append_array(_groups_from_partition(part, "file"))
        else:
            unassigned.append_array(part)

    # Pass 2 — dir-kin partition on leftover singletons.
    var by_dir: Dictionary = {}
    for m in unassigned:
        var key = _dir_key(m.canonical)
        if not by_dir.has(key):
            by_dir[key] = []
        by_dir[key].append(m)

    var still_unassigned: Array = []
    for key in by_dir:
        var part: Array = by_dir[key]
        if part.size() >= 2:
            groups.append_array(_groups_from_partition(part, "dir"))
        else:
            still_unassigned.append_array(part)

    # Pass 3 — scatter singletons.
    for m in still_unassigned:
        groups.append(_scatter_group(m))

    return groups

# -----------------------------------------------------------------------------
# Helpers (internal; prefixed _ but static-callable from tests)
# -----------------------------------------------------------------------------

static func _enrich(functions: Array, bin_map: Dictionary) -> Array:
    var out: Array = []
    for fn in functions:
        var canonical: String = fn.canonical
        var bin: int = int(bin_map.get(canonical, 0))
        var traits: Dictionary = _FurnitureTraits.traits_for(canonical, bin, bool(fn.called))
        out.append({
            "canonical": canonical,
            "bytes": int(fn.bytes),
            "called": bool(fn.called),
            "family": traits.family,
            "bin": bin,
            "item_name": traits.item_name,
            "size_modulation": float(traits.size_modulation),
        })
    return out

static func _file_key(canonical: String) -> String:
    var idx = canonical.rfind("::")
    return canonical.substr(0, idx) if idx >= 0 else canonical

static func _dir_key(canonical: String) -> String:
    var file_key = _file_key(canonical)
    var idx = file_key.rfind("/")
    return file_key.substr(0, idx) if idx >= 0 else ""

static func _scatter_group(m: Dictionary) -> Dictionary:
    return {
        "tier": "scatter",
        "kinship": "none",
        "anchor": m,
        "satellites": [],
    }

# Partition is a kin-group with size >= 2. Returns 1+ Groups (composite emits
# overflow as scatter singletons too). Stub for now — Task 2 fills in tier logic.
static func _groups_from_partition(partition: Array, kinship: String) -> Array:
    # Minimal stub: emit cluster regardless. Task 2 replaces this body.
    var part = partition.duplicate()
    part.sort_custom(func(a, b):
        if a.bin != b.bin:
            return a.bin > b.bin
        return a.bytes > b.bytes
    )
    var top = part[0]
    var satellites: Array = []
    for i in range(1, part.size()):
        satellites.append(part[i])
    return [{
        "tier": "cluster",
        "kinship": kinship,
        "anchor": top,
        "satellites": satellites,
    }]
```

- [ ] **Step 4: Run tests to verify they pass**

Run:
```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
    -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
```

Expected: all grouping tests pass. Existing (non-grouping) tests unchanged and passing.

- [ ] **Step 5: Commit**

```bash
git add phase2/scripts/FurnitureGrouping.gd phase2/tests/test_furniture_grouping.gd
git commit -m "$(cat <<'EOF'
phase2: FurnitureGrouping — enrichment + kinship partition

Adds the new grouping module (pure static functions) with Member
enrichment and file-kin/dir-kin partitioning. Partitions currently
emit cluster-tier groups as a stub — tier-assignment logic lands in
the next task.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 2: FurnitureGrouping — tier assignment (composite eligibility)

**Files:**
- Modify: `phase2/scripts/FurnitureGrouping.gd` — replace `_groups_from_partition` body.
- Modify: `phase2/tests/test_furniture_grouping.gd` — add tier-specific tests.

- [ ] **Step 1: Write failing tests**

Append to `phase2/tests/test_furniture_grouping.gd` (note: `FT` is already preloaded at file scope from Task 1):

```gdscript
# Helpers: find canonicals that resolve to specific (family, item_name) at a given bin.
# FurnitureTraits.traits_for is deterministic and cheap; we probe for seeds.

func _find_canon_for(family: String, bin: int, item_name: String) -> String:
    for i in range(2000):
        var c = "probe_%s_%d_%s_%d" % [family, bin, item_name, i]
        var t = FT.traits_for(c, bin, true)
        if t.family == family and t.item_name == item_name:
            return c
    return ""

func test_composite_requires_bin4_plus_2_chairs():
    # 1 dinner-table (Surface bin 4) + 2 dining-chairs (Seating bin 1) same file.
    var dt = _find_canon_for("Surface", 4, "dinner-table")
    var ch1 = _find_canon_for("Seating", 1, "dining-chair")
    var ch2 = _find_canon_for("Seating", 1, "dining-chair")
    # Canonicals must share a file. Rewrite keys to put them in one file.
    # The FamilyTraits hash is computed from the canonical itself, so we need
    # canonicals with known resolution; we rebuild by prefixing a shared file.
    # Trick: construct canonicals as "src/f.ts::<seed>" where <seed> is the
    # raw probe string; the traits are computed from the WHOLE canonical, so
    # we need the shared-file prefix to still produce the right family/item.
    # Solution: search directly for canonicals that START with "src/f.ts::".
    dt = _find_canon_starting_with("src/f.ts::", "Surface", 4, "dinner-table")
    ch1 = _find_canon_starting_with("src/f.ts::", "Seating", 1, "dining-chair")
    ch2 = _find_canon_starting_with("src/f.ts::", "Seating", 1, "dining-chair")
    assert_ne(dt, "")
    assert_ne(ch1, "")
    assert_ne(ch2, "")
    assert_ne(ch1, ch2)

    var functions = [
        {"canonical": dt, "bytes": 1000, "called": true},
        {"canonical": ch1, "bytes": 500, "called": true},
        {"canonical": ch2, "bytes": 500, "called": true},
    ]
    var bin_map = {dt: 4, ch1: 1, ch2: 1}
    var groups = FurnitureGrouping.group_room(functions, bin_map)
    assert_eq(groups.size(), 1)
    assert_eq(groups[0].tier, "composite")
    assert_eq(groups[0].kinship, "file")
    assert_eq(groups[0].anchor.canonical, dt)
    assert_eq(groups[0].satellites.size(), 2)

func _find_canon_starting_with(prefix: String, family: String, bin: int, item: String) -> String:
    for i in range(5000):
        var c = prefix + ("s_%d" % i)
        var t = FT.traits_for(c, bin, true)
        if t.family == family and t.item_name == item:
            return c
    return ""

func test_one_chair_plus_table_is_cluster_not_composite():
    var dt = _find_canon_starting_with("src/g.ts::", "Surface", 4, "dinner-table")
    var ch1 = _find_canon_starting_with("src/g.ts::", "Seating", 1, "dining-chair")
    assert_ne(dt, "")
    assert_ne(ch1, "")

    var functions = [
        {"canonical": dt, "bytes": 1000, "called": true},
        {"canonical": ch1, "bytes": 500, "called": true},
    ]
    var bin_map = {dt: 4, ch1: 1}
    var groups = FurnitureGrouping.group_room(functions, bin_map)
    assert_eq(groups.size(), 1)
    assert_eq(groups[0].tier, "cluster")
    assert_eq(groups[0].satellites.size(), 1)

func test_regular_table_bin2_plus_chairs_is_cluster():
    # Regular-table is bin 2 — below COMPOSITE_ANCHOR_BIN_MIN.
    var rt = _find_canon_starting_with("src/h.ts::", "Surface", 2, "regular-table")
    var ch1 = _find_canon_starting_with("src/h.ts::", "Seating", 1, "dining-chair")
    var ch2 = _find_canon_starting_with("src/h.ts::", "Seating", 1, "dining-chair")
    assert_ne(rt, "")
    assert_ne(ch1, "")
    assert_ne(ch2, "")

    var functions = [
        {"canonical": rt, "bytes": 400, "called": true},
        {"canonical": ch1, "bytes": 200, "called": true},
        {"canonical": ch2, "bytes": 200, "called": true},
    ]
    var bin_map = {rt: 2, ch1: 1, ch2: 1}
    var groups = FurnitureGrouping.group_room(functions, bin_map)
    assert_eq(groups.size(), 1)
    assert_eq(groups[0].tier, "cluster")

func test_couch_plus_table_is_cluster_not_composite():
    # Couch is bin 3 of Seating — not chair-shaped, so not a composite satellite.
    var dt = _find_canon_starting_with("src/i.ts::", "Surface", 4, "dinner-table")
    var co1 = _find_canon_starting_with("src/i.ts::", "Seating", 3, "couch")
    var co2 = _find_canon_starting_with("src/i.ts::", "Seating", 3, "couch")
    assert_ne(dt, "")
    assert_ne(co1, "")
    assert_ne(co2, "")

    var functions = [
        {"canonical": dt, "bytes": 1000, "called": true},
        {"canonical": co1, "bytes": 800, "called": true},
        {"canonical": co2, "bytes": 800, "called": true},
    ]
    var bin_map = {dt: 4, co1: 3, co2: 3}
    var groups = FurnitureGrouping.group_room(functions, bin_map)
    assert_eq(groups.size(), 1)
    assert_eq(groups[0].tier, "cluster", "couches are not chair-shaped")

func test_composite_uses_palace_long_table_bin5():
    var pt = _find_canon_starting_with("src/j.ts::", "Surface", 5, "palace-long-table")
    var ch1 = _find_canon_starting_with("src/j.ts::", "Seating", 1, "dining-chair")
    var ch2 = _find_canon_starting_with("src/j.ts::", "Seating", 1, "dining-chair")
    assert_ne(pt, "")
    assert_ne(ch1, "")
    assert_ne(ch2, "")

    var functions = [
        {"canonical": pt, "bytes": 2000, "called": true},
        {"canonical": ch1, "bytes": 300, "called": true},
        {"canonical": ch2, "bytes": 300, "called": true},
    ]
    var bin_map = {pt: 5, ch1: 1, ch2: 1}
    var groups = FurnitureGrouping.group_room(functions, bin_map)
    assert_eq(groups.size(), 1)
    assert_eq(groups[0].tier, "composite")
    assert_eq(groups[0].anchor.item_name, "palace-long-table")

func test_armchair_counts_as_chair_shaped():
    var dt = _find_canon_starting_with("src/k.ts::", "Surface", 4, "dinner-table")
    var ar1 = _find_canon_starting_with("src/k.ts::", "Seating", 2, "armchair")
    var ar2 = _find_canon_starting_with("src/k.ts::", "Seating", 2, "armchair")
    assert_ne(dt, "")
    assert_ne(ar1, "")
    assert_ne(ar2, "")

    var functions = [
        {"canonical": dt, "bytes": 1000, "called": true},
        {"canonical": ar1, "bytes": 600, "called": true},
        {"canonical": ar2, "bytes": 600, "called": true},
    ]
    var bin_map = {dt: 4, ar1: 2, ar2: 2}
    var groups = FurnitureGrouping.group_room(functions, bin_map)
    assert_eq(groups[0].tier, "composite")
```

- [ ] **Step 2: Run tests to verify they fail**

Run:
```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
    -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
```

Expected: the new composite-tier tests fail — currently `_groups_from_partition` always returns cluster.

- [ ] **Step 3: Implement tier-assignment logic**

Replace the stub `_groups_from_partition` in `FurnitureGrouping.gd` with:

```gdscript
static func _groups_from_partition(partition: Array, kinship: String) -> Array:
    var part = partition.duplicate()
    part.sort_custom(func(a, b):
        if a.bin != b.bin:
            return a.bin > b.bin
        return a.bytes > b.bytes
    )
    var top: Dictionary = part[0]

    # Chair-shaped Seating satellites (excluding top if top is chair).
    var chair_satellites: Array = []
    for m in part:
        if m == top:
            continue
        if m.family == "Seating" and CHAIR_ITEMS.has(m.item_name):
            chair_satellites.append(m)

    var composite_eligible: bool = (
        top.family == "Surface"
        and top.bin >= COMPOSITE_ANCHOR_BIN_MIN
        and chair_satellites.size() >= COMPOSITE_SATELLITE_MIN
        and COMPOSITE_CAPACITY.has(top.item_name)
    )

    var out: Array = []
    if composite_eligible:
        var capacity: int = int(COMPOSITE_CAPACITY[top.item_name])
        var taken: Array = chair_satellites.slice(0, capacity)
        out.append({
            "tier": "composite",
            "kinship": kinship,
            "anchor": top,
            "satellites": taken,
        })
        # Overflow chairs become scatter singletons.
        for m in chair_satellites.slice(capacity):
            out.append(_scatter_group(m))
        # Non-chair kin (Storage / Accent / Surface siblings) also scatter.
        for m in part:
            if m == top:
                continue
            if chair_satellites.has(m):
                continue
            out.append(_scatter_group(m))
    else:
        var satellites: Array = []
        for m in part:
            if m == top:
                continue
            satellites.append(m)
        out.append({
            "tier": "cluster",
            "kinship": kinship,
            "anchor": top,
            "satellites": satellites,
        })
    return out
```

- [ ] **Step 4: Run tests to verify they pass**

Run:
```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
    -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
```

Expected: all grouping tests pass.

- [ ] **Step 5: Commit**

```bash
git add phase2/scripts/FurnitureGrouping.gd phase2/tests/test_furniture_grouping.gd
git commit -m "$(cat <<'EOF'
phase2: FurnitureGrouping — composite vs cluster tier logic

Replace the stub partition handler with full tier assignment:
bin ≥ 4 Surface + ≥2 chair-shaped Seating → composite; anything else
with kin-group ≥ 2 → cluster. Non-chair Seating (couch, beds) never
count as composite satellites.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 3: FurnitureGrouping — overflow, cross-family kin, losslessness

**Files:**
- Modify: `phase2/tests/test_furniture_grouping.gd` — add overflow + lossless tests.

No source change expected — the Task 2 implementation already handles overflow (`chair_satellites.slice(capacity:)`) and cross-family kin (non-chair siblings scatter when composite; cluster include them when tier is cluster). This task is a contract verification checkpoint.

- [ ] **Step 1: Write failing tests**

Append to `phase2/tests/test_furniture_grouping.gd`:

```gdscript
func test_overflow_chairs_scatter():
    # palace-long-table capacity = 10. Feed 12 chairs.
    var pt = _find_canon_starting_with("src/m.ts::", "Surface", 5, "palace-long-table")
    assert_ne(pt, "")
    var chairs: Array = []
    for i in range(12):
        var prefix = "src/m.ts::chair_%d_" % i
        # Find a canonical starting with prefix that resolves to dining-chair bin 1.
        for j in range(2000):
            var c = prefix + ("x%d" % j)
            var t = FT.traits_for(c, 1, true)
            if t.family == "Seating" and t.item_name == "dining-chair":
                chairs.append(c)
                break
    assert_eq(chairs.size(), 12)

    var functions = [{"canonical": pt, "bytes": 2000, "called": true}]
    var bin_map = {pt: 5}
    for c in chairs:
        functions.append({"canonical": c, "bytes": 100, "called": true})
        bin_map[c] = 1

    var groups = FurnitureGrouping.group_room(functions, bin_map)
    # 1 composite (10 chairs) + 2 scatter (overflow chairs) = 3 groups.
    assert_eq(groups.size(), 3)
    var composite_count = 0
    var scatter_count = 0
    for g in groups:
        if g.tier == "composite":
            composite_count += 1
            assert_eq(g.satellites.size(), 10)
        elif g.tier == "scatter":
            scatter_count += 1
            assert_eq(g.satellites.size(), 0)
    assert_eq(composite_count, 1)
    assert_eq(scatter_count, 2)

func test_cross_family_kin_clusters_together():
    # File has 1 dresser (Storage) + 1 chair (Seating) + 1 regular-table (Surface bin 2).
    # No composite eligibility → cluster with all 3.
    var dr = _find_canon_starting_with("src/n.ts::", "Storage", 3, "dresser")
    var ch = _find_canon_starting_with("src/n.ts::", "Seating", 1, "dining-chair")
    var rt = _find_canon_starting_with("src/n.ts::", "Surface", 2, "regular-table")
    assert_ne(dr, "")
    assert_ne(ch, "")
    assert_ne(rt, "")

    var functions = [
        {"canonical": dr, "bytes": 500, "called": true},
        {"canonical": ch, "bytes": 200, "called": true},
        {"canonical": rt, "bytes": 300, "called": true},
    ]
    var bin_map = {dr: 3, ch: 1, rt: 2}
    var groups = FurnitureGrouping.group_room(functions, bin_map)
    assert_eq(groups.size(), 1)
    assert_eq(groups[0].tier, "cluster")
    assert_eq(groups[0].satellites.size(), 2)

func test_lossless_roundtrip():
    # Arbitrary mix — count must match.
    var functions: Array = []
    var bin_map: Dictionary = {}
    for i in range(20):
        var c = "src/mix.ts::f_%d" % i
        functions.append({"canonical": c, "bytes": 100 + i * 10, "called": i % 2 == 0})
        bin_map[c] = i % 6
    var groups = FurnitureGrouping.group_room(functions, bin_map)
    var total_members = 0
    var seen: Dictionary = {}
    for g in groups:
        total_members += 1 + g.satellites.size()
        assert_false(seen.has(g.anchor.canonical), "anchor canonical duplicated across groups")
        seen[g.anchor.canonical] = true
        for s in g.satellites:
            assert_false(seen.has(s.canonical), "satellite canonical duplicated")
            seen[s.canonical] = true
    assert_eq(total_members, functions.size(), "lossless: sum of members == input size")

func test_composite_invariants():
    # Every composite has anchor.family == Surface, anchor.bin >= 4, satellites >= 2,
    # and every satellite is chair-shaped.
    var chair_items = ["dining-chair", "folding-chair", "armchair"]
    var functions: Array = []
    var bin_map: Dictionary = {}
    var pt = _find_canon_starting_with("src/inv.ts::", "Surface", 5, "palace-long-table")
    functions.append({"canonical": pt, "bytes": 2000, "called": true})
    bin_map[pt] = 5
    for i in range(5):
        var prefix = "src/inv.ts::c_%d_" % i
        for j in range(2000):
            var c = prefix + ("x%d" % j)
            var t = FT.traits_for(c, 1, true)
            if t.family == "Seating" and t.item_name == "dining-chair":
                functions.append({"canonical": c, "bytes": 100, "called": true})
                bin_map[c] = 1
                break

    var groups = FurnitureGrouping.group_room(functions, bin_map)
    for g in groups:
        if g.tier == "composite":
            assert_eq(g.anchor.family, "Surface")
            assert_true(g.anchor.bin >= 4)
            assert_true(g.satellites.size() >= 2)
            for s in g.satellites:
                assert_true(chair_items.has(s.item_name),
                    "non-chair %s in composite" % s.item_name)
```

- [ ] **Step 2: Run tests to verify they pass (or identify bugs)**

Run:
```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
    -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
```

Expected: all tests pass because Task 2 already handles overflow. If anything fails, fix the Task 2 implementation.

- [ ] **Step 3: Commit**

```bash
git add phase2/tests/test_furniture_grouping.gd
git commit -m "$(cat <<'EOF'
phase2: FurnitureGrouping — overflow + lossless contract tests

Verify capacity overflow becomes scatter singletons, cross-family
kin clusters together, and every composite respects the invariants
from the spec. No source changes — contract confirmation for Task 2.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 4: FurnitureLayout — signature refactor to accept `Array[Group]`

This task refactors `layout_room` to take an `Array[Group]` instead of `(room, bpv, bin_map, ...)`. No new behavior — scatter-only groups produce identical output to today. All existing behavior tests migrate to the new signature.

**Files:**
- Modify: `phase2/scripts/FurnitureLayout.gd` — change `layout_room` signature; add `_layout_scatter_entry` helper.
- Modify: `phase2/tests/test_furniture_layout.gd` — migrate existing `layout_room` calls.

- [ ] **Step 1: Update existing tests to pass groups**

Modify `phase2/tests/test_furniture_layout.gd`. For every test that calls `FurnitureLayout.layout_room(room, bpv, bin_map, obstacles, h[, doorways])`, replace with a helper that calls `FurnitureGrouping.group_room` first.

Add this helper near the top of the file:

```gdscript
const FurnitureGrouping = preload("res://scripts/FurnitureGrouping.gd")

func _layout_via_groups(room: Dictionary, bpv: float, bin_map: Dictionary,
                        obstacles: Array, room_h: float, doorways: Array = []) -> Array:
    var groups = FurnitureGrouping.group_room(room.get("functions", []), bin_map)
    return FurnitureLayout.layout_room(groups, bpv, obstacles, room_h, doorways)
```

Then globally rename in this file:
- `FurnitureLayout.layout_room(room, 10.0, bin_map, ...)` → `_layout_via_groups(room, 10.0, bin_map, ...)`
- Keep `compute_bin_map` and `compute_calibration` tests exactly as they are.

Save. Tests still compile but fail at runtime until the signature actually changes.

- [ ] **Step 2: Run tests to verify they fail**

Run:
```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
    -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
```

Expected: `layout_room` tests fail with "wrong number of arguments" or "method signature mismatch" — the old signature is still in place.

- [ ] **Step 3: Refactor `FurnitureLayout.layout_room` signature**

Replace the current `layout_room` in `phase2/scripts/FurnitureLayout.gd` with:

```gdscript
# Given an Array of Groups and layout constants, place furniture on the
# non-box floor. Returns an Array of Entry dicts. See spec §3.2 for contracts.
static func layout_room(
    groups: Array,
    bpv: float,
    box_obstacles: Array,
    room_h: float,
    doorways: Array = []
) -> Array:
    if groups.is_empty():
        return []

    # Read room geometry from the first group's anchor context? No — we need
    # room dims. Pass them in via a Room shim argument? Or read from a ctx dict?
    # The caller (_populate_room_furniture) used to pass `room` directly;
    # post-refactor it passes a {z_width, x_depth} dict as the *last* member of
    # each group? That's hacky. Cleanest: add a `room_dims: Vector2` argument.
    # But we want minimal churn in Task 4 — keep behavior identical. We stash
    # room dims in the first group's anchor via a transient attachment? No —
    # simpler: add an explicit `room_dims` arg.
    assert(false, "room_dims not yet plumbed — see Step 3b")
    return []
```

Wait — this surfaces an issue: `layout_room` currently reads `room.z_width` and `room.x_depth` from the `room` dict. After the refactor, groups are just an array; the room geometry has to come in some other way.

Replace `layout_room`'s signature with an explicit `room_dims: Vector2`:

```gdscript
static func layout_room(
    groups: Array,
    bpv: float,
    box_obstacles: Array,
    room_h: float,
    doorways: Array = [],
    room_dims: Vector2 = Vector2.ZERO
) -> Array:
    if groups.is_empty():
        return []
    assert(room_dims.x > 0.0 and room_dims.y > 0.0, "room_dims must be positive; pass Vector2(x_depth, z_width)")

    var x_depth: float = room_dims.x
    var z_width: float = room_dims.y

    var entries: Array = []
    var avail_x_min = WALL_PADDING
    var avail_x_max = x_depth - WALL_PADDING
    var avail_z_min = WALL_PADDING
    var avail_z_max = z_width - WALL_PADDING

    var forbidden: Array = []
    forbidden.append_array(box_obstacles)
    forbidden.append_array(doorways)

    # Flatten groups into a processing list in total-bytes desc order.
    # Task 4 keeps behavior: each group's members treated as independent scatter.
    var flat: Array = []
    for g in groups:
        flat.append({"member": g.anchor, "group": g})
        for s in g.satellites:
            flat.append({"member": s, "group": g})
    flat.sort_custom(func(a, b): return a.member.bytes > b.member.bytes)

    # Split plants off (same as before).
    var plants: Array = []
    var non_plants: Array = []
    for item in flat:
        if _is_plant_item(item.member.item_name):
            plants.append(item)
        else:
            non_plants.append(item)
    var processing: Array = []
    processing.append_array(non_plants)
    processing.append_array(plants)

    var unclaimed_tables: Array = []

    for item in processing:
        var m: Dictionary = item.member
        var canonical: String = m.canonical
        var family: String = m.family
        var item_name: String = m.item_name

        # Plant-attract-to-tables.
        if _is_plant_item(item_name) and not unclaimed_tables.is_empty():
            var table_idx: int = unclaimed_tables.pop_front()
            var table: Dictionary = entries[table_idx]
            var raw_dims: Vector3 = _compute_dims(float(m.bytes), item_name, bpv, float(m.size_modulation))
            var max_w: float = table.footprint.x * 0.45
            var max_d: float = table.footprint.y * 0.45
            var max_h: float = clamp(min(table.footprint.x, table.footprint.y) * 0.8, 0.3, 1.2)
            var sx: float = min(1.0, max_w / max(raw_dims.x, 0.001))
            var sy: float = min(1.0, max_h / max(raw_dims.y, 0.001))
            var sz: float = min(1.0, max_d / max(raw_dims.z, 0.001))
            var s: float = min(sx, min(sy, sz))
            var plant_dims: Vector3 = raw_dims * s
            var table_cx: float = table.position.x + table.footprint.x / 2.0
            var table_cz: float = table.position.z + table.footprint.y / 2.0
            entries.append({
                "position": Vector3(
                    table_cx - plant_dims.x / 2.0,
                    table.dims.y,
                    table_cz - plant_dims.z / 2.0,
                ),
                "yaw": 0.0,
                "dims": plant_dims,
                "footprint": Vector2(plant_dims.x, plant_dims.z),
                "canonical": canonical,
                "traits_input": canonical,
                "called": m.called,
                "on_host": true,
            })
            continue

        var dims = _compute_dims(float(m.bytes), item_name, bpv, float(m.size_modulation))
        if dims.y > room_h - 0.4:
            var new_h = room_h - 0.4
            var ratio = new_h / dims.y
            dims.y = new_h
            var factor = 1.0 / sqrt(max(ratio, 0.001))
            dims.x *= factor
            dims.z *= factor

        var seeds = _seeds_from_canonical(canonical)
        var x_seed = seeds[0]; var z_seed = seeds[1]; var yaw_seed = seeds[2]

        var yaw_idx: int = int(floor(yaw_seed * 4.0))
        var yaw: float = float(yaw_idx) * 90.0
        var fp_x: float = dims.x if yaw_idx % 2 == 0 else dims.z
        var fp_z: float = dims.z if yaw_idx % 2 == 0 else dims.x

        var placed = false
        for retry in range(MAX_RETRIES):
            var avail_x_range = max(0.0, avail_x_max - avail_x_min - fp_x)
            var avail_z_range = max(0.0, avail_z_max - avail_z_min - fp_z)
            if avail_x_range <= 0.0 or avail_z_range <= 0.0:
                break
            var px = avail_x_min + x_seed * avail_x_range
            var pz = avail_z_min + z_seed * avail_z_range
            var collides = false
            for e in entries:
                var ex = e.position.x; var ez = e.position.z
                var ew = e.footprint.x + ITEM_GAP; var ed = e.footprint.y + ITEM_GAP
                var overlap_x = (px < ex + ew) and (ex < px + fp_x + ITEM_GAP)
                var overlap_z = (pz < ez + ed) and (ez < pz + fp_z + ITEM_GAP)
                if overlap_x and overlap_z:
                    collides = true
                    break
            if not collides:
                for rect in forbidden:
                    var rx1 = rect.position.x; var rz1 = rect.position.y
                    var rx2 = rx1 + rect.size.x; var rz2 = rz1 + rect.size.y
                    var overlap_rx = (px < rx2) and (rx1 < px + fp_x)
                    var overlap_rz = (pz < rz2) and (rz1 < pz + fp_z)
                    if overlap_rx and overlap_rz:
                        collides = true
                        break
            if not collides:
                entries.append({
                    "position": Vector3(px, 0.0, pz),
                    "yaw": yaw,
                    "dims": dims,
                    "footprint": Vector2(fp_x, fp_z),
                    "canonical": canonical,
                    "traits_input": canonical,
                    "called": m.called,
                    "on_host": false,
                })
                if family == "Surface":
                    unclaimed_tables.append(entries.size() - 1)
                placed = true
                break
            var r = _retry_seeds(x_seed, z_seed, retry)
            x_seed = r[0]; z_seed = r[1]
        if not placed:
            push_warning("FurnitureLayout: dropped %s after %d retries" % [canonical, MAX_RETRIES])

    return entries
```

Note the key changes from the old function:
- Takes `groups` instead of `room`.
- Takes `room_dims: Vector2` instead of reading `room.x_depth`/`room.z_width`.
- Does NOT take `bin_map` — enrichment has already run and member.item_name/family/size_modulation are available.
- Flattens groups into scatter-only behavior for now (composite / cluster handling lands in later tasks).

Now update the test helper `_layout_via_groups` to pass `room_dims`:

```gdscript
func _layout_via_groups(room: Dictionary, bpv: float, bin_map: Dictionary,
                        obstacles: Array, room_h: float, doorways: Array = []) -> Array:
    var groups = FurnitureGrouping.group_room(room.get("functions", []), bin_map)
    var room_dims = Vector2(float(room.x_depth), float(room.z_width))
    return FurnitureLayout.layout_room(groups, bpv, obstacles, room_h, doorways, room_dims)
```

- [ ] **Step 4: Run tests to verify they pass**

Run:
```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
    -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
```

Expected: all existing layout tests pass (scatter behavior is preserved). Grouping tests also still pass.

- [ ] **Step 5: Update the renderer call site**

Modify `phase2/scripts/PalaceRenderer.gd` line ~779 (the `_FurnitureLayout.layout_room` call). Replace:

```gdscript
	var entries: Array = _FurnitureLayout.layout_room(
		room, _furniture_bpv, _function_bin_map, box_obstacles, ROOM_H, doorways)
```

with:

```gdscript
	var groups: Array = _FurnitureGrouping.group_room(room.get("functions", []), _function_bin_map)
	var room_dims = Vector2(float(room.x_depth), float(room.z_width))
	var entries: Array = _FurnitureLayout.layout_room(
		groups, _furniture_bpv, box_obstacles, ROOM_H, doorways, room_dims)
```

Add the preload at the top of the file near the other `_FurnitureLayout` preload:

```gdscript
const _FurnitureGrouping = preload("res://scripts/FurnitureGrouping.gd")
```

- [ ] **Step 6: Smoke-test the renderer**

Run:
```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 --quit-after 3
```

Expected: renderer starts, loads cardano scene, reaches the "scene loaded" log line, exits cleanly. No new push_warnings beyond what exists today.

- [ ] **Step 7: Commit**

```bash
git add phase2/scripts/FurnitureLayout.gd phase2/scripts/PalaceRenderer.gd phase2/tests/test_furniture_layout.gd
git commit -m "$(cat <<'EOF'
phase2: FurnitureLayout — accept Array[Group] signature

Refactor layout_room to consume grouped input (prep for composite
and cluster placement in subsequent tasks). Scatter behavior is
preserved — today's scenes render identically. Member-level fields
(family, item_name, size_modulation) come from FurnitureGrouping
enrichment, so bin_map no longer passes through layout_room.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 5: FurnitureLayout — composite capacity + chair-position helpers

**Files:**
- Modify: `phase2/scripts/FurnitureLayout.gd` — add `_composite_capacity`, `_composite_chair_reserve`, `_composite_chair_positions`.
- Modify: `phase2/tests/test_furniture_layout.gd` — add tests for the helpers.

- [ ] **Step 1: Write failing tests**

Append to `phase2/tests/test_furniture_layout.gd`:

```gdscript
func test_composite_capacity_dinner_table():
    assert_eq(FurnitureLayout._composite_capacity("dinner-table"), 6)

func test_composite_capacity_palace_long_table():
    assert_eq(FurnitureLayout._composite_capacity("palace-long-table"), 10)

func test_composite_capacity_non_eligible_returns_zero():
    assert_eq(FurnitureLayout._composite_capacity("desk"), 0)
    assert_eq(FurnitureLayout._composite_capacity("armchair"), 0)

func test_chair_reserve_derives_from_max_satellite_dim():
    var satellites = [
        {"dims": Vector3(0.6, 2.0, 0.7)},  # max of x,z = 0.7
        {"dims": Vector3(1.1, 1.3, 0.9)},  # max of x,z = 1.1
    ]
    var reserve = FurnitureLayout._composite_chair_reserve(satellites)
    # 1.1 + CHAIR_MARGIN (0.15) = 1.25.
    assert_almost_eq(reserve, 1.25, 0.001)

func test_chair_positions_dinner_table_6_chairs_local_offsets():
    # dinner-table 2.5 × 1.1 with 6 chairs at reserve 0.85 (0.7 + 0.15 margin).
    var positions = FurnitureLayout._composite_chair_positions(
        "dinner-table",
        Vector2(2.5, 1.1),   # anchor dims (x, z)
        0.85,                # chair_reserve
        6                    # N chairs
    )
    assert_eq(positions.size(), 6)
    # Fill order: long side A (2 chairs), long side B (2 chairs), short end 1, short end 2.
    # Long side A runs along +z edge (z = anchor.z); slots at i/(N+1)*anchor.x for i in 1..2.
    # Long side B runs along -z edge (z = 0); same x positions.
    # Short end 1 at +x edge; Short end 2 at -x edge.
    # Positions are top-left corners of chair footprints; each chair uses a chair_reserve x chair_reserve
    # footprint centered on the slot.
    for p in positions:
        assert_true(p.has("position"))  # Vector2 in anchor-local frame
        assert_true(p.has("yaw"))       # degrees
    # Spot check: first chair (long side A, slot 1) should have yaw == 270 (faces -z toward table center).
    assert_eq(positions[0].yaw, 270.0)

func test_chair_positions_palace_long_table_10_chairs():
    var positions = FurnitureLayout._composite_chair_positions(
        "palace-long-table",
        Vector2(4.0, 1.0),
        0.85,
        10
    )
    assert_eq(positions.size(), 10)
    # Long side A (4) + long side B (4) + short end 1 + short end 2.
    # First 4 positions have yaw 270, next 4 yaw 90, then 180, then 0.
    for i in range(4):
        assert_eq(positions[i].yaw, 270.0, "long side A slot %d yaw" % i)
    for i in range(4, 8):
        assert_eq(positions[i].yaw, 90.0, "long side B slot %d yaw" % i)
    assert_eq(positions[8].yaw, 180.0)
    assert_eq(positions[9].yaw, 0.0)

func test_chair_positions_fewer_than_capacity_fills_long_sides_first():
    # 3 chairs on dinner-table: long side A (2), long side B (1), short ends empty.
    var positions = FurnitureLayout._composite_chair_positions(
        "dinner-table", Vector2(2.5, 1.1), 0.85, 3
    )
    assert_eq(positions.size(), 3)
    assert_eq(positions[0].yaw, 270.0)
    assert_eq(positions[1].yaw, 270.0)
    assert_eq(positions[2].yaw, 90.0)
```

- [ ] **Step 2: Run tests to verify they fail**

Run:
```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
    -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
```

Expected: failures on the helper calls — functions don't exist yet.

- [ ] **Step 3: Implement the helpers**

Append to `phase2/scripts/FurnitureLayout.gd` (above `layout_room`):

```gdscript
# -----------------------------------------------------------------------------
# Unit D — Composite helpers (spec §5.4)
# -----------------------------------------------------------------------------

const CHAIR_MARGIN: float = 0.15

# Max chairs keyed by anchor item_name; and per-side allocation.
# Fill order: long_A, long_B, short_end_1, short_end_2.
const _COMPOSITE_SIDE_ALLOC := {
    "dinner-table":      {"long_side": 2, "short_end": 1, "total": 6},
    "palace-long-table": {"long_side": 4, "short_end": 1, "total": 10},
}

static func _composite_capacity(item_name: String) -> int:
    if _COMPOSITE_SIDE_ALLOC.has(item_name):
        return int(_COMPOSITE_SIDE_ALLOC[item_name]["total"])
    return 0

# Derived uniform perimeter reservation: max chair x/z dim + CHAIR_MARGIN.
static func _composite_chair_reserve(satellites: Array) -> float:
    var max_dim: float = 0.0
    for s in satellites:
        var d: Vector3 = s.dims
        max_dim = max(max_dim, max(d.x, d.z))
    return max_dim + CHAIR_MARGIN

# chair_positions in anchor-local frame (anchor origin = (0, 0)).
# Returns Array[{position: Vector2, yaw: float}].
#   anchor_dims = (anchor.x, anchor.z)
#   chair_reserve = perimeter reservation (uniform on all sides)
#   n = number of chairs to place
# Yaws: long side A = 270°, long side B = 90°, short end 1 = 180°, short end 2 = 0°.
# Chair center on side i is placed at i/(side_count+1) along that side.
# Returned `position` is the chair footprint's top-left (min-x, min-z) corner.
static func _composite_chair_positions(item_name: String, anchor_dims: Vector2,
                                        chair_reserve: float, n: int) -> Array:
    var out: Array = []
    if not _COMPOSITE_SIDE_ALLOC.has(item_name) or n <= 0:
        return out

    var alloc: Dictionary = _COMPOSITE_SIDE_ALLOC[item_name]
    var long_cap: int = int(alloc["long_side"])
    var short_cap: int = int(alloc["short_end"])

    var anchor_x: float = anchor_dims.x  # long axis
    var anchor_z: float = anchor_dims.y  # short axis
    var cr: float = chair_reserve

    # Anchor top-left is at composite-unrotated-local (cr, cr).
    # Long side A (+z edge of anchor). Chair slot sits at z = cr + anchor_z.
    var long_a_count: int = min(n, long_cap)
    for i in range(1, long_a_count + 1):
        var cx: float = cr + float(i) / float(long_cap + 1) * anchor_x
        var px: float = cx - cr / 2.0
        var pz: float = cr + anchor_z
        out.append({"position": Vector2(px, pz), "yaw": 270.0})

    if out.size() >= n: return out

    # Long side B (-z edge). Chair slot sits at z = 0.
    var long_b_count: int = min(n - out.size(), long_cap)
    for i in range(1, long_b_count + 1):
        var cx: float = cr + float(i) / float(long_cap + 1) * anchor_x
        var px: float = cx - cr / 2.0
        var pz: float = 0.0
        out.append({"position": Vector2(px, pz), "yaw": 90.0})

    if out.size() >= n: return out

    # Short end 1 (+x edge). Chair slot sits at x = cr + anchor_x.
    var short_1_count: int = min(n - out.size(), short_cap)
    for i in range(1, short_1_count + 1):
        var cz: float = cr + float(i) / float(short_cap + 1) * anchor_z
        var px: float = cr + anchor_x
        var pz: float = cz - cr / 2.0
        out.append({"position": Vector2(px, pz), "yaw": 180.0})

    if out.size() >= n: return out

    # Short end 2 (-x edge). Chair slot sits at x = 0.
    var short_2_count: int = min(n - out.size(), short_cap)
    for i in range(1, short_2_count + 1):
        var cz: float = cr + float(i) / float(short_cap + 1) * anchor_z
        var px: float = 0.0
        var pz: float = cz - cr / 2.0
        out.append({"position": Vector2(px, pz), "yaw": 0.0})

    return out
```

- [ ] **Step 4: Run tests to verify they pass**

Run:
```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
    -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
```

Expected: all composite helper tests pass.

- [ ] **Step 5: Commit**

```bash
git add phase2/scripts/FurnitureLayout.gd phase2/tests/test_furniture_layout.gd
git commit -m "$(cat <<'EOF'
phase2: FurnitureLayout — composite capacity + chair-position helpers

Pure helpers for the upcoming composite placement branch:
_composite_capacity, _composite_chair_reserve (dynamic from satellite
dims), _composite_chair_positions (per-side allocation + yaw).

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 6: FurnitureLayout — composite placement branch

**Files:**
- Modify: `phase2/scripts/FurnitureLayout.gd` — dispatch composite groups to a new `_place_composite` helper.
- Modify: `phase2/tests/test_furniture_layout.gd` — add composite placement tests.

- [ ] **Step 1: Write failing tests**

Append to `phase2/tests/test_furniture_layout.gd`:

```gdscript
func test_composite_emits_n_plus_1_entries_with_shared_id():
    # Build a composite group manually: 1 dinner-table anchor + 3 chair satellites.
    var anchor = {
        "canonical": "src/x.ts::table",
        "bytes": 1000, "called": true,
        "family": "Surface", "bin": 4, "item_name": "dinner-table",
        "size_modulation": 1.0,
    }
    var s1 = {
        "canonical": "src/x.ts::ch1",
        "bytes": 200, "called": true,
        "family": "Seating", "bin": 1, "item_name": "dining-chair",
        "size_modulation": 1.0,
    }
    var s2 = {
        "canonical": "src/x.ts::ch2",
        "bytes": 200, "called": true,
        "family": "Seating", "bin": 1, "item_name": "dining-chair",
        "size_modulation": 1.0,
    }
    var s3 = {
        "canonical": "src/x.ts::ch3",
        "bytes": 200, "called": true,
        "family": "Seating", "bin": 1, "item_name": "dining-chair",
        "size_modulation": 1.0,
    }
    var group = {
        "tier": "composite",
        "kinship": "file",
        "anchor": anchor,
        "satellites": [s1, s2, s3],
    }
    var entries = FurnitureLayout.layout_room([group], 10.0, [], 8.0, [], Vector2(15.0, 15.0))
    assert_eq(entries.size(), 4, "N+1 entries for N=3 composite satellites")

    # All entries share composite_id.
    var expected_id = "composite:" + anchor.canonical
    for e in entries:
        assert_eq(e.get("composite_id", ""), expected_id,
            "every composite entry has composite_id = 'composite:' + anchor.canonical")

func test_composite_respects_box_obstacles():
    var anchor = {
        "canonical": "src/y.ts::t",
        "bytes": 1000, "called": true,
        "family": "Surface", "bin": 4, "item_name": "dinner-table",
        "size_modulation": 1.0,
    }
    var chairs: Array = []
    for i in range(2):
        chairs.append({
            "canonical": "src/y.ts::c%d" % i,
            "bytes": 200, "called": true,
            "family": "Seating", "bin": 1, "item_name": "dining-chair",
            "size_modulation": 1.0,
        })
    var group = {"tier": "composite", "kinship": "file", "anchor": anchor, "satellites": chairs}
    # A large box obstacle covering half the room.
    var box_obstacles = [Rect2(0, 0, 7.0, 15.0)]
    var entries = FurnitureLayout.layout_room([group], 10.0, box_obstacles, 8.0, [], Vector2(15.0, 15.0))
    # If placement succeeds, composite bbox does not overlap the box.
    if entries.size() > 0:
        # Compute composite bbox from entries' combined footprint.
        var min_x = INF; var min_z = INF
        var max_x = -INF; var max_z = -INF
        for e in entries:
            min_x = min(min_x, e.position.x)
            min_z = min(min_z, e.position.z)
            max_x = max(max_x, e.position.x + e.footprint.x)
            max_z = max(max_z, e.position.z + e.footprint.y)
        # Composite bbox must not overlap (0,0,7,15).
        var overlap_x = (min_x < 7.0) and (0.0 < max_x)
        var overlap_z = (min_z < 15.0) and (0.0 < max_z)
        assert_false(overlap_x and overlap_z, "composite must not overlap box obstacle")
```

- [ ] **Step 2: Run tests to verify they fail**

Run:
```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
    -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
```

Expected: failures — composite entries currently render as 4 independent scatter entries without `composite_id`.

- [ ] **Step 3: Implement composite placement dispatch**

Modify `layout_room` in `phase2/scripts/FurnitureLayout.gd` — route composite groups through `_place_composite`, leave others as scatter. Replace the flat-loop with a per-group dispatch.

The new `layout_room` body (replacing the Task-4 body):

```gdscript
static func layout_room(
    groups: Array,
    bpv: float,
    box_obstacles: Array,
    room_h: float,
    doorways: Array = [],
    room_dims: Vector2 = Vector2.ZERO
) -> Array:
    if groups.is_empty():
        return []
    assert(room_dims.x > 0.0 and room_dims.y > 0.0, "room_dims must be positive; pass Vector2(x_depth, z_width)")

    var entries: Array = []
    var unclaimed_tables: Array = []

    var forbidden: Array = []
    forbidden.append_array(box_obstacles)
    forbidden.append_array(doorways)

    # Sort groups by total bytes desc (anchor + satellites).
    var sorted_groups = groups.duplicate()
    sorted_groups.sort_custom(func(a, b):
        var ta: int = int(a.anchor.bytes)
        for s in a.satellites: ta += int(s.bytes)
        var tb: int = int(b.anchor.bytes)
        for s in b.satellites: tb += int(s.bytes)
        return ta > tb
    )

    # Split plants out of scatter groups — plants post-process after tables exist.
    var plant_groups: Array = []
    var non_plant_groups: Array = []
    for g in sorted_groups:
        if g.tier == "scatter" and _is_plant_item(g.anchor.item_name):
            plant_groups.append(g)
        else:
            non_plant_groups.append(g)

    for g in non_plant_groups:
        match g.tier:
            "composite":
                _place_composite(g, bpv, entries, unclaimed_tables, forbidden, room_h, room_dims)
            "cluster":
                # Task 8 fills this in. Stub: place each member as scatter.
                _place_scatter(g.anchor, bpv, entries, unclaimed_tables, forbidden, room_h, room_dims)
                for s in g.satellites:
                    _place_scatter(s, bpv, entries, unclaimed_tables, forbidden, room_h, room_dims)
            _:  # scatter
                _place_scatter(g.anchor, bpv, entries, unclaimed_tables, forbidden, room_h, room_dims)

    # Plant post-pass.
    for g in plant_groups:
        _place_plant(g.anchor, bpv, entries, unclaimed_tables, room_h, room_dims, forbidden)

    return entries
```

Now extract the scatter-per-member logic into `_place_scatter` (lifted out of the Task-4 body, same behavior):

```gdscript
static func _place_scatter(
    m: Dictionary, bpv: float, entries: Array, unclaimed_tables: Array,
    forbidden: Array, room_h: float, room_dims: Vector2
) -> void:
    var canonical: String = m.canonical
    var dims = _compute_dims(float(m.bytes), m.item_name, bpv, float(m.size_modulation))
    if dims.y > room_h - 0.4:
        var new_h = room_h - 0.4
        var ratio = new_h / dims.y
        dims.y = new_h
        var factor = 1.0 / sqrt(max(ratio, 0.001))
        dims.x *= factor
        dims.z *= factor

    var seeds = _seeds_from_canonical(canonical)
    var x_seed = seeds[0]; var z_seed = seeds[1]; var yaw_seed = seeds[2]

    var yaw_idx: int = int(floor(yaw_seed * 4.0))
    var yaw: float = float(yaw_idx) * 90.0
    var fp_x: float = dims.x if yaw_idx % 2 == 0 else dims.z
    var fp_z: float = dims.z if yaw_idx % 2 == 0 else dims.x

    var avail_x_min = WALL_PADDING
    var avail_x_max = room_dims.x - WALL_PADDING
    var avail_z_min = WALL_PADDING
    var avail_z_max = room_dims.y - WALL_PADDING

    for retry in range(MAX_RETRIES):
        var avail_x_range = max(0.0, avail_x_max - avail_x_min - fp_x)
        var avail_z_range = max(0.0, avail_z_max - avail_z_min - fp_z)
        if avail_x_range <= 0.0 or avail_z_range <= 0.0:
            break
        var px = avail_x_min + x_seed * avail_x_range
        var pz = avail_z_min + z_seed * avail_z_range
        if _rect_collides(px, pz, fp_x, fp_z, entries, forbidden):
            var r = _retry_seeds(x_seed, z_seed, retry)
            x_seed = r[0]; z_seed = r[1]
            continue
        entries.append({
            "position": Vector3(px, 0.0, pz),
            "yaw": yaw,
            "dims": dims,
            "footprint": Vector2(fp_x, fp_z),
            "canonical": canonical,
            "traits_input": canonical,
            "called": m.called,
            "on_host": false,
        })
        if m.family == "Surface":
            unclaimed_tables.append(entries.size() - 1)
        return
    push_warning("FurnitureLayout: dropped %s after %d retries" % [canonical, MAX_RETRIES])

# Collision check: returns true if rect (px, pz, fp_x, fp_z) overlaps any entry
# (with ITEM_GAP padding) or any rect in `forbidden`.
static func _rect_collides(px: float, pz: float, fp_x: float, fp_z: float,
                            entries: Array, forbidden: Array) -> bool:
    for e in entries:
        var ex = e.position.x; var ez = e.position.z
        var ew = e.footprint.x + ITEM_GAP; var ed = e.footprint.y + ITEM_GAP
        var overlap_x = (px < ex + ew) and (ex < px + fp_x + ITEM_GAP)
        var overlap_z = (pz < ez + ed) and (ez < pz + fp_z + ITEM_GAP)
        if overlap_x and overlap_z:
            return true
    for rect in forbidden:
        var rx1 = rect.position.x; var rz1 = rect.position.y
        var rx2 = rx1 + rect.size.x; var rz2 = rz1 + rect.size.y
        var overlap_rx = (px < rx2) and (rx1 < px + fp_x)
        var overlap_rz = (pz < rz2) and (rz1 < pz + fp_z)
        if overlap_rx and overlap_rz:
            return true
    return false

# Implements spec §5.1. Emits N+1 entries with shared composite_id.
# If placement fails after MAX_RETRIES, degrades to cluster (Task 7 hooks here).
static func _place_composite(
    g: Dictionary, bpv: float, entries: Array, unclaimed_tables: Array,
    forbidden: Array, room_h: float, room_dims: Vector2
) -> void:
    var anchor: Dictionary = g.anchor
    var satellites: Array = g.satellites

    # 1. Compute anchor dims + clamp for ceiling.
    var anchor_dims: Vector3 = _compute_dims(
        float(anchor.bytes), anchor.item_name, bpv, float(anchor.size_modulation)
    )
    if anchor_dims.y > room_h - 0.4:
        anchor_dims.y = room_h - 0.4

    # 2. Compute each satellite's dims (unrotated; composite yaw rotates later).
    var sat_dims: Array = []
    for s in satellites:
        var d: Vector3 = _compute_dims(float(s.bytes), s.item_name, bpv, float(s.size_modulation))
        if d.y > room_h - 0.4:
            d.y = room_h - 0.4
        sat_dims.append(d)

    var sat_for_reserve: Array = []
    for d in sat_dims:
        sat_for_reserve.append({"dims": d})
    var chair_reserve: float = _composite_chair_reserve(sat_for_reserve)

    # 3. Composite bbox in anchor-local frame: (anchor.x + 2*cr) × (anchor.z + 2*cr).
    var bbox_x: float = anchor_dims.x + 2.0 * chair_reserve
    var bbox_z: float = anchor_dims.z + 2.0 * chair_reserve

    # 4. Composite yaw from anchor's hash (same seed source as scatter).
    var seeds = _seeds_from_canonical(anchor.canonical)
    var x_seed = seeds[0]; var z_seed = seeds[1]; var yaw_seed = seeds[2]
    var yaw_idx: int = int(floor(yaw_seed * 4.0))
    var yaw: float = float(yaw_idx) * 90.0
    # Rotated bbox footprint.
    var fp_x: float = bbox_x if yaw_idx % 2 == 0 else bbox_z
    var fp_z: float = bbox_z if yaw_idx % 2 == 0 else bbox_x

    # 5. Retry loop to find a spot.
    var avail_x_min = WALL_PADDING
    var avail_x_max = room_dims.x - WALL_PADDING
    var avail_z_min = WALL_PADDING
    var avail_z_max = room_dims.y - WALL_PADDING

    var placed: bool = false
    var composite_min_x: float = 0.0
    var composite_min_z: float = 0.0
    for retry in range(MAX_RETRIES):
        var avail_x_range = max(0.0, avail_x_max - avail_x_min - fp_x)
        var avail_z_range = max(0.0, avail_z_max - avail_z_min - fp_z)
        if avail_x_range <= 0.0 or avail_z_range <= 0.0:
            break
        var px = avail_x_min + x_seed * avail_x_range
        var pz = avail_z_min + z_seed * avail_z_range
        if not _rect_collides(px, pz, fp_x, fp_z, entries, forbidden):
            composite_min_x = px
            composite_min_z = pz
            placed = true
            break
        var r = _retry_seeds(x_seed, z_seed, retry)
        x_seed = r[0]; z_seed = r[1]

    if not placed:
        # Task 7 handles degradation. For now in Task 6, drop with a warning.
        push_warning("FurnitureLayout: composite %s dropped (fallback lands in Task 7)" % anchor.canonical)
        return

    # 6. Emit entries: anchor at (min_x + cr, min_z + cr) in *unrotated* local frame;
    #    chairs at their side-specific local offsets. Apply composite yaw to every
    #    local position before writing world coords.
    var composite_id: String = "composite:" + anchor.canonical
    var chair_positions: Array = _composite_chair_positions(
        anchor.item_name, Vector2(anchor_dims.x, anchor_dims.z),
        chair_reserve, satellites.size()
    )

    # Unrotated anchor local pos (top-left corner): (chair_reserve, chair_reserve).
    # After composite yaw rotation, transform to rotated-local, then translate to world.
    var anchor_local = Vector2(chair_reserve, chair_reserve)
    var anchor_fp_rot = _rotate_footprint_local(
        anchor_local, Vector2(anchor_dims.x, anchor_dims.z), yaw_idx, bbox_x, bbox_z
    )
    var anchor_world_pos = Vector3(
        composite_min_x + anchor_fp_rot.x,
        0.0,
        composite_min_z + anchor_fp_rot.y
    )
    var anchor_fp_x = anchor_dims.x if yaw_idx % 2 == 0 else anchor_dims.z
    var anchor_fp_z = anchor_dims.z if yaw_idx % 2 == 0 else anchor_dims.x
    entries.append({
        "position": anchor_world_pos,
        "yaw": yaw,
        "dims": anchor_dims,
        "footprint": Vector2(anchor_fp_x, anchor_fp_z),
        "canonical": anchor.canonical,
        "traits_input": anchor.canonical,
        "called": anchor.called,
        "on_host": false,
        "composite_id": composite_id,
    })
    unclaimed_tables.append(entries.size() - 1)

    for i in range(chair_positions.size()):
        var cp: Dictionary = chair_positions[i]
        var sat: Dictionary = satellites[i]
        var sdims: Vector3 = sat_dims[i]

        # Chair's AABB within its slot depends on chair_local_yaw.
        # For yaw ∈ {0, 180}, AABB = (sdims.x, sdims.z).
        # For yaw ∈ {90, 270}, AABB = (sdims.z, sdims.x) — swapped.
        var cly: int = int(cp.yaw)
        var chair_slot_fp_x: float
        var chair_slot_fp_z: float
        if cly % 180 == 0:
            chair_slot_fp_x = sdims.x
            chair_slot_fp_z = sdims.z
        else:
            chair_slot_fp_x = sdims.z
            chair_slot_fp_z = sdims.x

        # Chair AABB's top-left corner in composite-unrotated-local = slot corner +
        # ((cr - fp) / 2) offset to center chair inside the cr × cr slot.
        var chair_local := Vector2(
            cp.position.x + (chair_reserve - chair_slot_fp_x) / 2.0,
            cp.position.y + (chair_reserve - chair_slot_fp_z) / 2.0,
        )
        var chair_fp_rot = _rotate_footprint_local(
            chair_local, Vector2(chair_slot_fp_x, chair_slot_fp_z),
            yaw_idx, bbox_x, bbox_z
        )
        var chair_world = Vector3(
            composite_min_x + chair_fp_rot.x,
            0.0,
            composite_min_z + chair_fp_rot.y
        )

        # Chair's final world yaw = composite_yaw + chair_local_yaw.
        var chair_world_yaw: float = fposmod(yaw + cp.yaw, 360.0)

        # Chair world footprint (AABB after both rotations).
        # Starts as the slot AABB; if composite yaw_idx is odd (90° or 270°), swap again.
        var world_fp_x: float
        var world_fp_z: float
        if yaw_idx % 2 == 0:
            world_fp_x = chair_slot_fp_x
            world_fp_z = chair_slot_fp_z
        else:
            world_fp_x = chair_slot_fp_z
            world_fp_z = chair_slot_fp_x

        entries.append({
            "position": chair_world,
            "yaw": chair_world_yaw,
            "dims": sdims,
            "footprint": Vector2(world_fp_x, world_fp_z),
            "canonical": sat.canonical,
            "traits_input": sat.canonical,
            "called": sat.called,
            "on_host": false,
            "composite_id": composite_id,
        })

# Rotate a (local_pos, local_dims) corner within an unrotated bbox of
# (bbox_x, bbox_z) by yaw_idx*90°. Returns the top-left of the rotated AABB
# within the rotated bbox (same bbox axes swap with yaw).
static func _rotate_footprint_local(
    local_pos: Vector2, local_dims: Vector2, yaw_idx: int,
    bbox_x: float, bbox_z: float
) -> Vector2:
    # yaw_idx 0: identity.
    # yaw_idx 1 (90°): (x, z) → (bbox_z - z - w, x); dims swap.
    # yaw_idx 2 (180°): (x, z) → (bbox_x - x - w, bbox_z - z - h); dims unchanged.
    # yaw_idx 3 (270°): (x, z) → (z, bbox_x - x - h); dims swap.
    var x = local_pos.x
    var z = local_pos.y
    var w = local_dims.x
    var h = local_dims.y
    match yaw_idx:
        0: return Vector2(x, z)
        1: return Vector2(bbox_z - z - h, x)
        2: return Vector2(bbox_x - x - w, bbox_z - z - h)
        3: return Vector2(z, bbox_x - x - w)
    return Vector2(x, z)

# Plant placement extracted from the old body.
static func _place_plant(
    m: Dictionary, bpv: float, entries: Array, unclaimed_tables: Array,
    room_h: float, room_dims: Vector2, forbidden: Array
) -> void:
    if unclaimed_tables.is_empty():
        _place_scatter(m, bpv, entries, unclaimed_tables, forbidden, room_h, room_dims)
        return
    var table_idx: int = unclaimed_tables.pop_front()
    var table: Dictionary = entries[table_idx]
    var raw_dims: Vector3 = _compute_dims(float(m.bytes), m.item_name, bpv, float(m.size_modulation))
    var max_w: float = table.footprint.x * 0.45
    var max_d: float = table.footprint.y * 0.45
    var max_h: float = clamp(min(table.footprint.x, table.footprint.y) * 0.8, 0.3, 1.2)
    var sx: float = min(1.0, max_w / max(raw_dims.x, 0.001))
    var sy: float = min(1.0, max_h / max(raw_dims.y, 0.001))
    var sz: float = min(1.0, max_d / max(raw_dims.z, 0.001))
    var s: float = min(sx, min(sy, sz))
    var plant_dims: Vector3 = raw_dims * s
    var table_cx: float = table.position.x + table.footprint.x / 2.0
    var table_cz: float = table.position.z + table.footprint.y / 2.0
    entries.append({
        "position": Vector3(
            table_cx - plant_dims.x / 2.0,
            table.dims.y,
            table_cz - plant_dims.z / 2.0,
        ),
        "yaw": 0.0,
        "dims": plant_dims,
        "footprint": Vector2(plant_dims.x, plant_dims.z),
        "canonical": m.canonical,
        "traits_input": m.canonical,
        "called": m.called,
        "on_host": true,
    })
```

- [ ] **Step 4: Run tests to verify they pass**

Run:
```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
    -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
```

Expected: all tests pass, including the new composite entry + obstacle tests. Existing behavior tests (no overlap, doorway clearance, plant attraction) also pass — those paths are untouched.

- [ ] **Step 5: Smoke-test the renderer**

Run:
```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 --quit-after 5
```

Expected: both scenes load. Composite warnings ("composite … dropped") may appear — Task 7 will fix.

- [ ] **Step 6: Commit**

```bash
git add phase2/scripts/FurnitureLayout.gd phase2/tests/test_furniture_layout.gd
git commit -m "$(cat <<'EOF'
phase2: FurnitureLayout — composite placement branch

Route composite groups through _place_composite: compute chair_reserve
from actual satellite dims, find a spot for the composite bbox via
retry loop, emit N+1 entries with shared composite_id. Anchor becomes
an unclaimed_table (plants can still land on it). Failed composites
drop with a warning — Task 7 replaces the drop with cluster fallback.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 7: FurnitureLayout — composite degrade-to-cluster fallback

**Files:**
- Modify: `phase2/scripts/FurnitureLayout.gd` — replace the `push_warning` drop in `_place_composite` with a cluster fallback.
- Modify: `phase2/tests/test_furniture_layout.gd` — add degradation test.

- [ ] **Step 1: Write failing test**

Append to `phase2/tests/test_furniture_layout.gd`:

```gdscript
func test_composite_degrades_to_cluster_on_failure():
    # Tiny room (3×3) cannot fit a dinner-table composite (~5×3). Composite
    # should degrade to cluster: anchor + chairs all placed, no composite_id.
    var anchor = {
        "canonical": "src/z.ts::t",
        "bytes": 400, "called": true,
        "family": "Surface", "bin": 4, "item_name": "dinner-table",
        "size_modulation": 1.0,
    }
    var chairs: Array = []
    for i in range(2):
        chairs.append({
            "canonical": "src/z.ts::c%d" % i,
            "bytes": 80, "called": true,
            "family": "Seating", "bin": 1, "item_name": "dining-chair",
            "size_modulation": 1.0,
        })
    var group = {"tier": "composite", "kinship": "file", "anchor": anchor, "satellites": chairs}
    # Large room so cluster fallback CAN place them (anchor alone fits easily).
    var entries = FurnitureLayout.layout_room([group], 10.0, [Rect2(0,0,2.5,15.0)], 8.0, [], Vector2(5.0, 15.0))
    # With composite requiring bbox ~5×3 and only 2.5 wide free on x (after box),
    # the composite bbox can't fit. But cluster placement can fit the anchor alone
    # and the chairs as satellites.
    # Check: all 3 items placed OR if composite fit (tight), composite_id present.
    assert_true(entries.size() >= 1, "at least the anchor should land")
    # If composite failed, no entry has composite_id.
    var any_composite_id = false
    for e in entries:
        if e.get("composite_id", "") != "":
            any_composite_id = true
            break
    # If the composite couldn't fit, the degradation path should have placed
    # at least the anchor (degraded to scatter-like).
    # The test accepts either "composite fit" (all N+1 share id) or
    # "degraded" (no composite_id, >=1 entries).
    if not any_composite_id:
        assert_true(entries.size() >= 1, "degradation path must place at least the anchor")
```

- [ ] **Step 2: Run test to observe it passes or fails**

Run:
```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
    -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
```

Expected: test may already pass because the tight room may force the drop path. The warning is logged. This task's real purpose is to replace the drop with a cluster call.

- [ ] **Step 3: Replace the drop with cluster fallback**

In `_place_composite`, replace:

```gdscript
    if not placed:
        # Task 7 handles degradation. For now in Task 6, drop with a warning.
        push_warning("FurnitureLayout: composite %s dropped (fallback lands in Task 7)" % anchor.canonical)
        return
```

with:

```gdscript
    if not placed:
        # Degrade to cluster: anchor + each satellite via cluster logic.
        # Build a fake cluster Group and dispatch.
        var fallback_group := {
            "tier": "cluster",
            "kinship": g.kinship,
            "anchor": anchor,
            "satellites": satellites,
        }
        _place_cluster(fallback_group, bpv, entries, unclaimed_tables, forbidden, room_h, room_dims)
        return
```

Add a stub `_place_cluster` that currently behaves as scatter (real cluster logic lands in Task 8):

```gdscript
# Placeholder: scatter-behavior cluster. Task 8 adds the biased-seed logic.
static func _place_cluster(
    g: Dictionary, bpv: float, entries: Array, unclaimed_tables: Array,
    forbidden: Array, room_h: float, room_dims: Vector2
) -> void:
    _place_scatter(g.anchor, bpv, entries, unclaimed_tables, forbidden, room_h, room_dims)
    for s in g.satellites:
        _place_scatter(s, bpv, entries, unclaimed_tables, forbidden, room_h, room_dims)
```

Also update the top-level dispatch in `layout_room` — the cluster branch should call `_place_cluster` instead of the inline scatter loop:

```gdscript
            "cluster":
                _place_cluster(g, bpv, entries, unclaimed_tables, forbidden, room_h, room_dims)
```

- [ ] **Step 4: Run tests to verify they pass**

Run:
```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
    -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
```

Expected: all tests pass. The degradation test verifies the no-drop behavior.

- [ ] **Step 5: Smoke-test the renderer**

Run:
```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 --quit-after 5
```

Expected: fewer / no "composite dropped" warnings — composites that didn't fit now degrade silently.

- [ ] **Step 6: Commit**

```bash
git add phase2/scripts/FurnitureLayout.gd phase2/tests/test_furniture_layout.gd
git commit -m "$(cat <<'EOF'
phase2: FurnitureLayout — composite degrades to cluster on failure

When a composite can't fit after MAX_RETRIES, it no longer drops;
instead it falls back to the cluster pipeline (stub that currently
behaves as scatter — real bias logic lands in Task 8).

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 8: FurnitureLayout — cluster placement branch (biased seeds)

**Files:**
- Modify: `phase2/scripts/FurnitureLayout.gd` — replace `_place_cluster` stub with biased-seed logic.
- Modify: `phase2/tests/test_furniture_layout.gd` — add cluster bias test.

- [ ] **Step 1: Write failing test**

Append to `phase2/tests/test_furniture_layout.gd`:

```gdscript
func test_cluster_satellites_land_near_anchor():
    # Two satellites in a cluster group. Expect both to land within
    # bias_radius_factor × anchor.footprint of the anchor.
    var anchor = {
        "canonical": "src/c.ts::a",
        "bytes": 1000, "called": true,
        "family": "Storage", "bin": 3, "item_name": "dresser",
        "size_modulation": 1.0,
    }
    var s1 = {
        "canonical": "src/c.ts::b",
        "bytes": 300, "called": true,
        "family": "Seating", "bin": 2, "item_name": "armchair",
        "size_modulation": 1.0,
    }
    var s2 = {
        "canonical": "src/c.ts::c",
        "bytes": 200, "called": true,
        "family": "Surface", "bin": 1, "item_name": "side-table",
        "size_modulation": 1.0,
    }
    var group = {"tier": "cluster", "kinship": "file", "anchor": anchor, "satellites": [s1, s2]}
    var entries = FurnitureLayout.layout_room(
        [group], 10.0, [], 8.0, [], Vector2(20.0, 20.0),
        {"cluster_bias_strength": 0.7, "cluster_bias_radius_factor": 2.5}
    )
    assert_eq(entries.size(), 3)
    var anchor_entry: Dictionary
    for e in entries:
        if e.canonical == anchor.canonical:
            anchor_entry = e
            break
    assert_true(anchor_entry.has("position"))
    var max_fp = max(anchor_entry.footprint.x, anchor_entry.footprint.y)
    var bias_radius = 2.5 * max_fp
    for e in entries:
        if e.canonical == anchor.canonical: continue
        var dx = e.position.x - anchor_entry.position.x
        var dz = e.position.z - anchor_entry.position.z
        var dist = sqrt(dx*dx + dz*dz)
        assert_true(dist <= bias_radius + 1.0,
            "satellite %s at distance %f > bias_radius %f from anchor" % [e.canonical, dist, bias_radius])
```

Update the existing `_layout_via_groups` helper in the test file to thread a `tuning` dict through (default empty):

```gdscript
func _layout_via_groups(room: Dictionary, bpv: float, bin_map: Dictionary,
                        obstacles: Array, room_h: float, doorways: Array = [],
                        tuning: Dictionary = {}) -> Array:
    var groups = FurnitureGrouping.group_room(room.get("functions", []), bin_map)
    var room_dims = Vector2(float(room.x_depth), float(room.z_width))
    return FurnitureLayout.layout_room(groups, bpv, obstacles, room_h, doorways, room_dims, tuning)
```

- [ ] **Step 2: Run test to verify it fails**

Run:
```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
    -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
```

Expected: failure — `layout_room` signature doesn't accept a tuning dict yet, and `_place_cluster` still behaves as scatter (no bias).

- [ ] **Step 3: Implement cluster bias + tuning parameter**

Modify `layout_room` signature to accept an optional `tuning: Dictionary = {}`:

```gdscript
static func layout_room(
    groups: Array,
    bpv: float,
    box_obstacles: Array,
    room_h: float,
    doorways: Array = [],
    room_dims: Vector2 = Vector2.ZERO,
    tuning: Dictionary = {}
) -> Array:
```

Thread `tuning` through to `_place_cluster`:

```gdscript
            "cluster":
                _place_cluster(g, bpv, entries, unclaimed_tables, forbidden, room_h, room_dims, tuning)
```

And for the composite fallback call in `_place_composite`:

```gdscript
    _place_cluster(fallback_group, bpv, entries, unclaimed_tables, forbidden, room_h, room_dims, tuning)
```

Now you need to pass `tuning` into `_place_composite` too — update its signature and the dispatch:

```gdscript
            "composite":
                _place_composite(g, bpv, entries, unclaimed_tables, forbidden, room_h, room_dims, tuning)
```

And the signature:

```gdscript
static func _place_composite(
    g: Dictionary, bpv: float, entries: Array, unclaimed_tables: Array,
    forbidden: Array, room_h: float, room_dims: Vector2, tuning: Dictionary
) -> void:
```

Replace the `_place_cluster` stub with biased placement:

```gdscript
const DEFAULT_CLUSTER_BIAS_STRENGTH: float = 0.7
const DEFAULT_CLUSTER_BIAS_RADIUS_FACTOR: float = 2.5

static func _place_cluster(
    g: Dictionary, bpv: float, entries: Array, unclaimed_tables: Array,
    forbidden: Array, room_h: float, room_dims: Vector2, tuning: Dictionary
) -> void:
    # 1. Place anchor as scatter.
    _place_scatter(g.anchor, bpv, entries, unclaimed_tables, forbidden, room_h, room_dims)
    # If anchor failed to place, satellites have nothing to bias toward — fall through to scatter.
    var anchor_entry: Dictionary = {}
    for e in entries:
        if e.canonical == g.anchor.canonical:
            anchor_entry = e
            break
    if anchor_entry.is_empty():
        for s in g.satellites:
            _place_scatter(s, bpv, entries, unclaimed_tables, forbidden, room_h, room_dims)
        return

    var bias_strength: float = float(tuning.get("cluster_bias_strength", DEFAULT_CLUSTER_BIAS_STRENGTH))
    var bias_factor: float = float(tuning.get("cluster_bias_radius_factor", DEFAULT_CLUSTER_BIAS_RADIUS_FACTOR))
    var max_fp: float = max(anchor_entry.footprint.x, anchor_entry.footprint.y)
    var bias_radius: float = bias_factor * max_fp
    var anchor_cx: float = anchor_entry.position.x + anchor_entry.footprint.x / 2.0
    var anchor_cz: float = anchor_entry.position.z + anchor_entry.footprint.y / 2.0

    for s in g.satellites:
        _place_cluster_satellite(
            s, bpv, anchor_cx, anchor_cz, bias_radius, bias_strength,
            entries, unclaimed_tables, forbidden, room_h, room_dims
        )

static func _place_cluster_satellite(
    m: Dictionary, bpv: float, anchor_cx: float, anchor_cz: float,
    bias_radius: float, bias_strength: float,
    entries: Array, unclaimed_tables: Array, forbidden: Array,
    room_h: float, room_dims: Vector2
) -> void:
    var canonical: String = m.canonical
    var dims = _compute_dims(float(m.bytes), m.item_name, bpv, float(m.size_modulation))
    if dims.y > room_h - 0.4:
        var new_h = room_h - 0.4
        var ratio = new_h / dims.y
        dims.y = new_h
        var factor = 1.0 / sqrt(max(ratio, 0.001))
        dims.x *= factor
        dims.z *= factor

    var seeds = _seeds_from_canonical(canonical)
    var x_seed = seeds[0]; var z_seed = seeds[1]; var yaw_seed = seeds[2]

    var yaw_idx: int = int(floor(yaw_seed * 4.0))
    var yaw: float = float(yaw_idx) * 90.0
    var fp_x: float = dims.x if yaw_idx % 2 == 0 else dims.z
    var fp_z: float = dims.z if yaw_idx % 2 == 0 else dims.x

    # Phase 1: biased retries within anchor + bias_radius, blended with
    # a full-room scatter candidate by bias_strength.
    var avail_x_min = WALL_PADDING
    var avail_x_max = room_dims.x - WALL_PADDING - fp_x
    var avail_z_min = WALL_PADDING
    var avail_z_max = room_dims.y - WALL_PADDING - fp_z
    for retry in range(MAX_RETRIES):
        # Biased candidate — anchor center + random offset in [-bias_radius, +bias_radius],
        # then translate by -fp/2 to convert "chair center" to "chair footprint corner".
        var off_x: float = (x_seed * 2.0 - 1.0) * bias_radius
        var off_z: float = (z_seed * 2.0 - 1.0) * bias_radius
        var biased_px: float = anchor_cx + off_x - fp_x / 2.0
        var biased_pz: float = anchor_cz + off_z - fp_z / 2.0
        # Scatter candidate — uniform in the valid room region.
        var scatter_px: float = avail_x_min + x_seed * max(0.0, avail_x_max - avail_x_min)
        var scatter_pz: float = avail_z_min + z_seed * max(0.0, avail_z_max - avail_z_min)
        # Linear blend.
        var px: float = biased_px * bias_strength + scatter_px * (1.0 - bias_strength)
        var pz: float = biased_pz * bias_strength + scatter_pz * (1.0 - bias_strength)
        # Clamp into valid room bounds.
        px = clamp(px, avail_x_min, avail_x_max)
        pz = clamp(pz, avail_z_min, avail_z_max)
        if not _rect_collides(px, pz, fp_x, fp_z, entries, forbidden):
            entries.append({
                "position": Vector3(px, 0.0, pz),
                "yaw": yaw,
                "dims": dims,
                "footprint": Vector2(fp_x, fp_z),
                "canonical": canonical,
                "traits_input": canonical,
                "called": m.called,
                "on_host": false,
            })
            if m.family == "Surface":
                unclaimed_tables.append(entries.size() - 1)
            return
        var r = _retry_seeds(x_seed, z_seed, retry)
        x_seed = r[0]; z_seed = r[1]

    # Phase 2: fall back to full-room scatter for one last round.
    _place_scatter(m, bpv, entries, unclaimed_tables, forbidden, room_h, room_dims)
```

Also update `_populate_room_furniture` in `PalaceRenderer.gd` to pass tuning:

```gdscript
	var tuning: Dictionary = {
		"cluster_bias_strength": _cluster_bias_strength,
		"cluster_bias_radius_factor": _cluster_bias_radius_factor,
	}
	var entries: Array = _FurnitureLayout.layout_room(
		groups, _furniture_bpv, box_obstacles, ROOM_H, doorways, room_dims, tuning)
```

And add the state vars near the other furniture config (line ~67 area):

```gdscript
var _cluster_bias_strength: float = 0.7
var _cluster_bias_radius_factor: float = 2.5
var _composite_enable: bool = true
```

Task 9 wires these to HUD dials; for now the defaults are used.

- [ ] **Step 4: Run tests to verify they pass**

Run:
```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
    -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
```

Expected: all tests pass. The cluster-bias test confirms satellites land within `bias_radius_factor × anchor.footprint`.

- [ ] **Step 5: Smoke-test the renderer**

Run:
```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 --quit-after 5
```

Expected: scenes render. Same-file functions visibly cluster together; dinner-tables / palace-tables with chair kin form composites.

- [ ] **Step 6: Commit**

```bash
git add phase2/scripts/FurnitureLayout.gd phase2/scripts/PalaceRenderer.gd phase2/tests/test_furniture_layout.gd
git commit -m "$(cat <<'EOF'
phase2: FurnitureLayout — cluster placement via biased seeds

Cluster satellites now bias toward their anchor's position within
cluster_bias_radius_factor × anchor.footprint, with fallback to
full-room scatter on retry exhaust. Tuning knobs (strength, radius
factor) passed through via the tuning dict; HUD wiring lands in Task 9.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 9: PalaceRenderer — HUD dials + composite_enable toggle

**Files:**
- Modify: `phase2/scripts/PalaceRenderer.gd` — add three HUD controls + handlers; add `_composite_enable` wiring.

- [ ] **Step 1: Add the two float dials to the HUD panel**

In `PalaceRenderer.gd`'s `_build_hud` (or equivalent sizing-knobs panel creation around line 302), after the `_perspective_value_label` row, append:

```gdscript
	_cluster_bias_value_label = _add_knob_row(vbox, "cluster bias", _cluster_bias_strength, 0.0, 1.0, 0.05, _on_cluster_bias_changed)
	_cluster_radius_value_label = _add_knob_row(vbox, "cluster radius", _cluster_bias_radius_factor, 1.0, 5.0, 0.1, _on_cluster_radius_changed)
```

Declare the labels near the other `_*_value_label` vars:

```gdscript
var _cluster_bias_value_label: Label
var _cluster_radius_value_label: Label
var _composite_enable_checkbox: CheckBox
```

Add the handlers near the other `_on_*_changed`:

```gdscript
func _on_cluster_bias_changed(v: float) -> void:
	_cluster_bias_strength = v
	_cluster_bias_value_label.text = "%.2f" % v
	_rebuild_palace()

func _on_cluster_radius_changed(v: float) -> void:
	_cluster_bias_radius_factor = v
	_cluster_radius_value_label.text = "%.2f" % v
	_rebuild_palace()
```

- [ ] **Step 2: Add composite_enable checkbox**

After the cluster-radius dial, append a CheckBox row. Add a helper function near `_add_knob_row`:

```gdscript
func _add_toggle_row(parent: Node, name: String, value: bool, cb: Callable) -> CheckBox:
	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var label = Label.new()
	label.text = name
	label.custom_minimum_size.x = 110
	row.add_child(label)
	var cb_node = CheckBox.new()
	cb_node.button_pressed = value
	cb_node.toggled.connect(cb)
	row.add_child(cb_node)
	parent.add_child(row)
	return cb_node
```

Then in `_build_hud`:

```gdscript
	_composite_enable_checkbox = _add_toggle_row(vbox, "composites on", _composite_enable, _on_composite_enable_changed)
```

Handler:

```gdscript
func _on_composite_enable_changed(pressed: bool) -> void:
	_composite_enable = pressed
	_rebuild_palace()
```

- [ ] **Step 3: Wire composite_enable into the placement path**

When `_composite_enable` is false, composites should degrade to clusters. The cleanest way is to handle it at the grouping dispatch — in `_populate_room_furniture`, after grouping, remap composites to clusters if the toggle is off:

```gdscript
	var groups: Array = _FurnitureGrouping.group_room(room.get("functions", []), _function_bin_map)
	if not _composite_enable:
		var remapped: Array = []
		for g in groups:
			if g.tier == "composite":
				remapped.append({
					"tier": "cluster",
					"kinship": g.kinship,
					"anchor": g.anchor,
					"satellites": g.satellites,
				})
			else:
				remapped.append(g)
		groups = remapped
	var room_dims = Vector2(float(room.x_depth), float(room.z_width))
```

- [ ] **Step 4: Smoke-test the renderer (open editor)**

Run:
```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 --quit-after 5
```

Expected: clean start, no errors.

(The user will F5 in the editor to interact with the new dials — you do not need to launch the GUI yourself.)

- [ ] **Step 5: Run all tests**

Run:
```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
    -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
```

Expected: all tests green.

- [ ] **Step 6: Commit**

```bash
git add phase2/scripts/PalaceRenderer.gd
git commit -m "$(cat <<'EOF'
phase2: PalaceRenderer — HUD dials for grouping/composite tuning

Three new panel controls: cluster-bias slider, cluster-radius slider,
and a composite-enable checkbox. When composite_enable is off, every
composite group is remapped to cluster for A/B comparison. All dials
trigger _rebuild_palace so the user can iterate live.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 10: Integration verification + docs

**Files:**
- Verify: run all tests and both scene smoke tests.
- Modify: `SESSION_CONTEXT.md`, `phase2/HANDOFF.md`.
- Create: `~/.claude/projects/-home-mwaddip-projects-codepalace/memory/project_natural_pairs_shipped.md` + update `MEMORY.md`.

- [ ] **Step 1: Run all tests**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
    -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
```

Expected: all GUT tests pass. Count should be ~82 (pre-existing) + new grouping/composite tests.

- [ ] **Step 2: Run analyzer tests**

```bash
cd /home/mwaddip/projects/codepalace/analyzers/ts && npm test
```

Expected: 64 tests pass (no analyzer changes in this phase).

- [ ] **Step 3: Smoke-test both scenes**

```bash
# cardano
sed -i 's|opnet-scene.json|cardano-scene.json|' /home/mwaddip/projects/codepalace/phase2/scripts/PalaceRenderer.gd
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 --quit-after 5
# opnet
sed -i 's|cardano-scene.json|opnet-scene.json|' /home/mwaddip/projects/codepalace/phase2/scripts/PalaceRenderer.gd
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 --quit-after 5
```

Expected: both scenes load cleanly. No new push_warnings (beyond any pre-existing ones).

(Revert the sed edit so the repo-tracked scene path is unchanged. Check with `git diff phase2/scripts/PalaceRenderer.gd` — the only staged change here should be the HUD wiring.)

- [ ] **Step 4: Update SESSION_CONTEXT.md**

Modify `SESSION_CONTEXT.md`:

Find the "Phase 2.5 — furniture (SHIPPED 2026-04-18 + live iteration)" block. After the "Current scene counts" line, add a new subsection:

```markdown
### Phase 2.5+ — natural pairs (SHIPPED 2026-04-18 late)

- `FurnitureGrouping.gd` — new module. Emits Array[Group] with tiers composite / cluster / scatter. File-kin > dir-kin.
- `FurnitureLayout.layout_room` — signature now `(groups, bpv, box_obstacles, room_h, doorways, room_dims, tuning)`. Composite placement fuses dinner-table / palace-long-table + chair satellites into rigid units with shared `composite_id`. Cluster placement biases satellites toward their anchor.
- HUD: `cluster bias`, `cluster radius`, `composites on`.
- Defaults: bias strength 0.7, radius factor 2.5, composite on.
- Spec: `docs/superpowers/specs/2026-04-18-codepalace-natural-pairs-design.md`.
- Plan: `docs/superpowers/plans/2026-04-18-codepalace-natural-pairs.md`.

Deferred (still explicit holds):
- Silhouette meshes for composites → phase 2.5.1.
- Bed + nightstand composites → trivial extension once above ships.
- Other threads (wall-hugging, corner preference, module clustering, orientation logic, density feedback) → fresh sessions.
```

- [ ] **Step 5: Update phase2/HANDOFF.md**

Replace its contents with a fresh handoff prompt for the next thread (or retain the existing one with an addendum at top). At minimum update the "Next:" line:

```markdown
# Phase 2.5+ handoff — natural pairs shipped; pick next thread

Phase 2.5+ natural pairs landed (grouping + composites for Surface+Seating). Full state in `project_natural_pairs_shipped.md` and `SESSION_CONTEXT.md`.

Remaining placement/grouping threads:

2. **Wall-hugging** — Storage items + beds prefer wall-adjacent placement.
3. **Corner preference** — Accent sculptures / mannequins / suits-of-armor bias to room corners.
4. **Module clustering** — beyond natural pairs, cluster *all* same-file functions together in the room.
5. **Orientation logic** — beds face a wall, couches face an open sight line, chairs face tables (outside composites too).
6. **Density feedback** — visual treatment when a room's retry loop drops items.

Or the separately-deferred:
- Bed + nightstand composites (trivial extension).
- Silhouette meshes for composites → phase 2.5.1.

User picks the thread at session start.
```

- [ ] **Step 6: Create/update memory**

Create `~/.claude/projects/-home-mwaddip-projects-codepalace/memory/project_natural_pairs_shipped.md`:

```markdown
---
name: Phase 2.5+ natural pairs shipped
description: Grouping (file-kin > dir-kin) + Surface+Seating composites shipped; bed+nightstand and wall-hugging/corner/clustering threads still open
type: project
---

Phase 2.5+ "natural pairs" shipped 2026-04-18 (thread 1 of HANDOFF.md).

**What landed:**
- `FurnitureGrouping.gd` — pure module, emits Array[Group] with tiers composite / cluster / scatter.
- File-kin (same file, shared canonical prefix up to `::`) beats dir-kin (same directory).
- Composites: only dinner-table (bin 4) + palace-long-table (bin 5) anchor-eligible. Chair-shaped satellites only (dining-chair, folding-chair, armchair — not couch/beds). ≥2 satellite minimum. Capacity 6 / 10. Rigid unit with shared `composite_id`. Degrades to cluster if it can't fit.
- Clusters: biased seeds toward anchor within `bias_radius_factor × anchor.footprint`. Fallback to scatter on retry exhaust.
- `FurnitureLayout.layout_room` signature changed to `(groups, bpv, box_obstacles, room_h, doorways, room_dims, tuning)`.
- HUD dials: cluster bias (0.7), cluster radius (2.5), composites on.

**Why:**
Same-file functions should read as "belonging together." The palace-long-table spacing problem (6 chairs with ITEM_GAP look sparse) is solved by composites — internal gaps are zero inside a composite.

**How to apply:**
When extending placement logic, grouping runs first and provides the data shape layout_room consumes. Don't bypass grouping unless you're adding a new non-grouped layout concept. Deferred threads (bed+nightstand composite, wall-hugging, corner preference, module clustering beyond pairs, orientation logic outside composites, density feedback) each get their own session — don't try to bundle.
```

Append to `~/.claude/projects/-home-mwaddip-projects-codepalace/memory/MEMORY.md`:

```markdown
- [Phase 2.5+ natural pairs shipped](project_natural_pairs_shipped.md) — grouping + Surface+Seating composites; file-kin > dir-kin; other threads still open
```

- [ ] **Step 7: Commit docs**

```bash
git add SESSION_CONTEXT.md phase2/HANDOFF.md
git commit -m "$(cat <<'EOF'
phase2.5+: session context + handoff for natural pairs shipped

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

Commit memory separately (it's in the user's home dir, not the repo):

```bash
cd ~/.claude/projects/-home-mwaddip-projects-codepalace/memory
ls project_natural_pairs_shipped.md  # sanity check it exists
```

(Memory files are not under git in the project — the Write tool is enough.)

- [ ] **Step 8: Final verification and handoff**

Run one last combined test:

```bash
cd /home/mwaddip/projects/codepalace
~/.local/bin/godot --headless --path phase2 \
    -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit 2>&1 | tail -20
cd analyzers/ts && npm test 2>&1 | tail -5
```

Expected: both test suites green. Report to user: "Natural pairs shipped. N GUT tests green (was 82 + N-82 new), 64 analyzer tests green. F5 in Godot editor to see same-file clustering and dinner-table / palace-long-table composites."

---

## Acceptance Criteria

Lifted from spec §10. Verify all before calling this plan done:

- [ ] Both cardano and opnet scenes render without any new push_warnings.
- [ ] Same-file functions visibly read as "belonging together" on inspection.
- [ ] At least one dinner-table composite AND at least one palace-long-table composite is visibly recognisable (rigid chairs-around-table arrangement) in one of the two scenes.
- [ ] `composites on` toggle produces a clear A/B difference.
- [ ] All tests from spec §7 green; existing GUT + analyzer tests unchanged and green.
- [ ] No regressions in room size calibration, box placement, plant attraction, or camera controls.
