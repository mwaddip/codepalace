# Composite Unit Refactor Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the composite-satellite yaw-correction chain and attract post-pass with a unified `FurnitureUnit` pipeline: compose composites as rigid units in a composite-local frame, place them with a single world transform, render them as one Node3D subtree per unit.

**Architecture:** Four modules with explicit DbC contracts. `FurnitureGrouping.gd` groups by kin and runs generalised cross-kin redistribution. New `FurnitureComposite.gd` bakes composite/cluster/scatter groups into rigid `FurnitureUnit` manifests in composite-local frame (no room coords). New `FurniturePlacer.gd` picks room-local placement per unit using wall-hugger / centre-spiral / scatter / cluster strategies driven by anchor `wall_affinity`. `FurnitureLayout.gd` becomes a thin orchestrator. `PalaceRenderer._populate_room_furniture` iterates units and builds one Node3D subtree per unit with the room mirror applied **once** at the root.

**Tech Stack:** Godot 4.3 GDScript; GUT for tests; pure-function modules (`extends RefCounted` with static methods).

**Spec:** `docs/superpowers/specs/2026-04-19-codepalace-composite-unit-refactor-design.md`.

---

## File Structure

**Created:**
- `phase2/scripts/FurnitureComposite.gd` — new module. Composes `FurnitureUnit` manifests from groups. ~400 lines. Holds slot-geometry helpers migrated from `_composite_satellite_positions`, plus new `front_u` / `center_u` handlers, composite-local offset math, and nested tabletop filling.
- `phase2/scripts/FurniturePlacer.gd` — new module. Picks world placements per unit by strategy. ~250 lines. Holds `_mirror_yaw` + `_mirror_position` helpers, wall-hugger + centre-spiral + scatter + cluster strategies.
- `phase2/tests/test_furniture_composite.gd` — new test file. ~15 GUT test cases covering slot types, rescales, nesting, determinism.
- `phase2/tests/test_furniture_placer.gd` — new test file. ~15 GUT test cases covering strategies + mirror math.

**Modified:**
- `phase2/scripts/FurnitureGrouping.gd` — extended. Adds generalised cross-kin redistribution pass after existing chair redistribution. Adds armchair + lone-coffee-table + tabletop-items redistribution.
- `phase2/scripts/FurnitureLayout.gd` — major rewrite. `layout_room()` becomes a thin orchestrator (~150 lines). Deletes `_place_composite`, `_place_cluster`, `_place_scatter`, `_place_plant`, `_place_cluster_satellite`, `_composite_satellite_positions`, `_rotate_footprint_local`, `_satellites_with_dims`, `_composite_satellite_capacities`, `_composite_chair_reserve`, `TABLETOP_ITEMS`, `_is_tabletop_item`. Keeps `ASPECTS`, `compute_calibration`, `_compute_dims_tiered` (renamed public: `compute_dims_tiered`), `_seeds_from_canonical`, `_retry_seeds`, `_rect_collides`, `_COMPOSITE_SIDE_ALLOC` (with updates), and new `_WALL_AFFINITY` dict.
- `phase2/scripts/PalaceRenderer.gd` — `_populate_room_furniture` rewritten (lines ~805-928). New helpers `_mirror_position`, `_mirror_yaw` (or delegated to `FurniturePlacer`). Pre-pass deleted. Per-entry yaw correction deleted. Unit-iteration loop builds subtree per unit.
- `phase2/tests/test_furniture_grouping.gd` — extended with ~8 new test cases for cross-kin tabletop / armchair / coffee-table redistribution.
- `phase2/tests/test_furniture_layout.gd` — updated. Existing assertions ported to new `FurnitureUnit` shape (members, root_position, root_yaw).

**Unchanged:**
- `phase2/scripts/FurnitureMesh.gd` (silhouettes untouched)
- `phase2/scripts/FurnitureTraits.gd`
- `phase2/scripts/FurnitureFrequency.gd`
- `phase2/scripts/BoxLayout.gd`, `BoxMesh.gd`, `BoxTraits.gd`
- `phase2/scripts/CameraController.gd`
- `analyzers/ts/` (all analyzer code; scene.json schema unchanged)

---

## Commit Convention

All task commits use prefix `phase2.5.1:` and the `Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>` trailer. Template:

```bash
git add <files>
git commit -m "$(cat <<'EOF'
phase2.5.1: <short topic>

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Test Runner

All tasks use the same command:

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
  -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit 2>&1 | tail -40
```

To focus on one file, append `-gselect=test_<filename>.gd`. Full run is fast and catches adjacent regressions.

---

## FurnitureUnit / Member schema (used throughout Phase B–F)

```gdscript
# FurnitureUnit — one placement unit (composite, cluster, or scatter).
# {
#   root_position:    Vector3,        # room-local anchor centre; set by placer
#   root_yaw:         float,          # room-local; 0/90/180/270; set by placer
#   bbox:             Vector2,        # composite-local axis-aligned footprint
#   world_footprint:  Vector2,        # room-local axis-aligned footprint after root_yaw
#   members:          Array[Dictionary],  # anchor first; see Member schema
#   strategy:         String,         # "wall-hugger" | "centre-spiral" | "scatter" | "cluster"
#   dropped:          bool,           # true if placer retries exhausted
# }

# Member — one function rendered within a unit.
# {
#   canonical:       String,
#   item_name:       String,
#   bytes:           int,
#   called:          bool,
#   family:          String,          # "Seating" | "Surface" | "Storage" | "Accent" | "Sleeping"
#   tier:            String,          # "big" | "small"
#   size_modulation: float,
#   dims:            Vector3,         # post-scaling
#   local_offset:    Vector3,         # composite-local; member centre
#   local_yaw:       float,           # composite-local; 0/90/180/270
#   role:            String,          # "anchor" | "satellite"
#   vertical:        String,          # "floor" | "tabletop"
#   kin_key:         String,
#   composite_id:    String,
# }
```

---

# Phase A — Config foundation

## Task 1: Add `_WALL_AFFINITY` dict to FurnitureLayout

**Files:**
- Modify: `phase2/scripts/FurnitureLayout.gd` (add constant near `ASPECTS` dict around line 299)
- Test: `phase2/tests/test_furniture_layout.gd` (add constant-presence test)

- [ ] **Step 1: Write the failing test**

Append to `phase2/tests/test_furniture_layout.gd`:

```gdscript
func test_wall_affinity_dict_present():
    assert_true(FurnitureLayout.has_method("get") or "_WALL_AFFINITY" in FurnitureLayout,
        "FurnitureLayout should expose _WALL_AFFINITY")
    var wa = FurnitureLayout._WALL_AFFINITY
    # Wall-seekers
    assert_eq(wa["single-bed"], "wall")
    assert_eq(wa["twin-bed"], "wall")
    assert_eq(wa["desk"], "wall")
    assert_eq(wa["wardrobe"], "wall")
    assert_eq(wa["armoire"], "wall")
    assert_eq(wa["dresser"], "wall")
    assert_eq(wa["chest-of-drawers"], "wall")
    assert_eq(wa["bookshelf"], "wall")
    assert_eq(wa["couch"], "wall")
    # Centre-seekers
    assert_eq(wa["dinner-table"], "center")
    assert_eq(wa["regular-table"], "center")
    assert_eq(wa["palace-long-table"], "center")
    assert_eq(wa["coffee-table"], "center")
    # Any
    assert_eq(wa["side-table"], "any")
    assert_eq(wa["nightstand"], "any")
    assert_eq(wa["small-round-table"], "any")
```

- [ ] **Step 2: Run test, verify fail**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
  -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit -gselect=test_furniture_layout.gd 2>&1 | tail -20
```

Expected: `test_wall_affinity_dict_present` FAIL ("Invalid access to property or key '_WALL_AFFINITY'").

- [ ] **Step 3: Add the constant**

Add to `phase2/scripts/FurnitureLayout.gd` just above the `ASPECTS` const (around line 299):

```gdscript
# Per-anchor placement affinity; drives FurniturePlacer strategy selection.
# "wall"   — anchor's back (composite-local -Z) flush to a room wall.
# "center" — anchor placed via golden-angle spiral from the room centre.
# "any"    — anchor scattered (hash-driven random position).
# Items not in the dict default to "any".
const _WALL_AFFINITY := {
    "single-bed":        "wall",
    "twin-bed":          "wall",
    "desk":              "wall",
    "wardrobe":          "wall",
    "armoire":           "wall",
    "dresser":           "wall",
    "chest-of-drawers":  "wall",
    "bookshelf":         "wall",
    "couch":             "wall",
    "dinner-table":      "center",
    "regular-table":     "center",
    "palace-long-table": "center",
    "coffee-table":      "center",
    "side-table":        "any",
    "nightstand":        "any",
    "small-round-table": "any",
}
```

- [ ] **Step 4: Run test, verify pass**

Same command; expect PASS.

- [ ] **Step 5: Commit**

```bash
git add phase2/scripts/FurnitureLayout.gd phase2/tests/test_furniture_layout.gd
git commit -m "$(cat <<'EOF'
phase2.5.1: add _WALL_AFFINITY dict for placement strategy selection

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 2: Update HOST_WHITELIST + CAPACITY (lamps out, armchair + coffee-table in)

**Files:**
- Modify: `phase2/scripts/FurnitureGrouping.gd` (lines 9-37: HOST_WHITELIST + CAPACITY)
- Test: `phase2/tests/test_furniture_grouping.gd` (add lamp-not-host + armchair-host + coffee-table-host tests)

- [ ] **Step 1: Write the failing tests**

Append to `phase2/tests/test_furniture_grouping.gd`:

```gdscript
func test_lamp_no_longer_satellite_of_any_host():
    # Lamp is now a floor-standalone item. It should not appear in HOST_WHITELIST.
    assert_false(FurnitureGrouping.HOST_WHITELIST.has("lamp"),
        "lamp should not be a satellite type any more")
    # No anchor's CAPACITY should include lamp.
    for anchor_name in FurnitureGrouping.CAPACITY:
        var caps: Dictionary = FurnitureGrouping.CAPACITY[anchor_name]
        assert_false(caps.has("lamp"),
            "CAPACITY[%s] should not list lamp" % anchor_name)

func test_armchair_is_satellite_of_couch():
    assert_true(FurnitureGrouping.HOST_WHITELIST.has("armchair"))
    assert_true(FurnitureGrouping.HOST_WHITELIST["armchair"].has("couch"))
    assert_eq(FurnitureGrouping.CAPACITY["couch"]["armchair"], 2)

func test_coffee_table_is_satellite_of_couch():
    assert_true(FurnitureGrouping.HOST_WHITELIST.has("coffee-table"))
    assert_true(FurnitureGrouping.HOST_WHITELIST["coffee-table"].has("couch"))
    assert_eq(FurnitureGrouping.CAPACITY["couch"]["coffee-table"], 1)
```

- [ ] **Step 2: Run tests, verify fail**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
  -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit -gselect=test_furniture_grouping.gd 2>&1 | tail -30
```

Expected: all three new tests FAIL.

- [ ] **Step 3: Update HOST_WHITELIST + CAPACITY**

Replace the `HOST_WHITELIST` and `CAPACITY` const declarations in `phase2/scripts/FurnitureGrouping.gd` (lines 9-37) with:

```gdscript
# Spec §5.2 — per-satellite host whitelist. Lamp removed (now floor-standalone).
# Armchair + coffee-table added as couch satellites for U-set composites.
const HOST_WHITELIST := {
    "dining-chair":   ["desk", "regular-table", "dinner-table", "palace-long-table"],
    "plant-pot":      ["side-table", "coffee-table", "nightstand", "desk", "bookshelf",
                       "regular-table", "dinner-table", "palace-long-table"],
    "vase":           ["side-table", "coffee-table", "nightstand", "desk", "bookshelf",
                       "regular-table", "dinner-table", "palace-long-table"],
    "book-stack":     ["bookshelf", "side-table", "nightstand", "coffee-table"],
    "magazine-stack": ["side-table", "coffee-table", "couch"],
    "picture-frame":  ["side-table", "nightstand"],
    "side-table":     ["couch"],
    "nightstand":     ["single-bed", "twin-bed"],
    "armchair":       ["couch"],
    "coffee-table":   ["couch"],
}

# Spec §5.1 — per-anchor capacity. Lamp slots removed from desk/side-table/
# nightstand/single-bed/twin-bed. Couch gains armchair + coffee-table.
const CAPACITY := {
    "desk":              {"dining-chair": 1, "plant-pot": 1, "vase": 1},
    "side-table":        {"vase": 1, "plant-pot": 1, "picture-frame": 1, "book-stack": 1},
    "coffee-table":      {"vase": 1, "plant-pot": 1, "magazine-stack": 1, "book-stack": 1},
    "nightstand":        {"picture-frame": 1, "plant-pot": 1, "vase": 1, "book-stack": 1},
    "bookshelf":         {"book-stack": 4, "plant-pot": 1, "vase": 1},
    "regular-table":     {"dining-chair": 4, "vase": 1, "plant-pot": 1},
    "dinner-table":      {"dining-chair": 6, "vase": 1, "plant-pot": 1},
    "palace-long-table": {"dining-chair": 10, "vase": 2, "plant-pot": 2},
    "couch":             {"side-table": 1, "magazine-stack": 1, "armchair": 2, "coffee-table": 1},
    "single-bed":        {"nightstand": 1},
    "twin-bed":          {"nightstand": 2},
}
```

- [ ] **Step 4: Run all tests, verify everything still passes**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
  -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit 2>&1 | tail -20
```

Expected: all green. Any existing test that referenced lamp-as-satellite should have been picked up and is listed as a failure — fix those tests by removing lamp-as-satellite expectations.

- [ ] **Step 5: Commit**

```bash
git add phase2/scripts/FurnitureGrouping.gd phase2/tests/test_furniture_grouping.gd
git commit -m "$(cat <<'EOF'
phase2.5.1: lamp out of HOST_WHITELIST + CAPACITY; add armchair + coffee-table for couch

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 3: Update `_COMPOSITE_SIDE_ALLOC` — remove lamp slots from beds

**Files:**
- Modify: `phase2/scripts/FurnitureLayout.gd` (lines ~136-153: single-bed + twin-bed ALLOC entries)
- Test: `phase2/tests/test_furniture_layout.gd` (add bed-alloc test)

- [ ] **Step 1: Write the failing tests**

Append to `phase2/tests/test_furniture_layout.gd`:

```gdscript
func test_single_bed_alloc_has_no_lamp_slots():
    var alloc: Dictionary = FurnitureLayout._COMPOSITE_SIDE_ALLOC["single-bed"]
    var tabletop: Array = alloc.get("tabletop_slots", [])
    for slot in tabletop:
        assert_ne(slot.satellite_type, "lamp",
            "single-bed should have no lamp tabletop slots")
    var floor_slots: Array = alloc.get("floor_slots", [])
    # single-bed keeps its nightstand short_1 slot.
    var types: Array = []
    for slot in floor_slots:
        types.append(slot.satellite_type)
    assert_true(types.has("nightstand"))
    assert_false(types.has("lamp"))

func test_twin_bed_alloc_has_no_lamp_slots():
    var alloc: Dictionary = FurnitureLayout._COMPOSITE_SIDE_ALLOC["twin-bed"]
    var tabletop: Array = alloc.get("tabletop_slots", [])
    for slot in tabletop:
        assert_ne(slot.satellite_type, "lamp",
            "twin-bed should have no lamp tabletop slots")
    var floor_slots: Array = alloc.get("floor_slots", [])
    var count_nightstand := 0
    for slot in floor_slots:
        if slot.satellite_type == "nightstand":
            count_nightstand += 1
        assert_ne(slot.satellite_type, "lamp",
            "twin-bed should have no lamp floor slots")
    assert_eq(count_nightstand, 2, "twin-bed keeps two nightstand slots")
```

- [ ] **Step 2: Run tests, verify fail**

Expected: both tests FAIL (lamp currently appears as tabletop_slot for both beds).

- [ ] **Step 3: Update ALLOC**

In `phase2/scripts/FurnitureLayout.gd`, find the `single-bed` + `twin-bed` entries in `_COMPOSITE_SIDE_ALLOC` (around line 136) and replace with:

```gdscript
    "single-bed": {
        "floor_slots": [
            {"side": "short_1", "satellite_type": "nightstand", "slot": 0},
        ],
        "tabletop_slots": [],
    },
    "twin-bed": {
        "floor_slots": [
            {"side": "short_1", "satellite_type": "nightstand", "slot": 0},
            {"side": "short_2", "satellite_type": "nightstand", "slot": 0},
        ],
        "tabletop_slots": [],
    },
```

- [ ] **Step 4: Run all tests**

Expect green. Any existing test that asserted lamps on beds should have been updated in Task 2.

- [ ] **Step 5: Commit**

```bash
git add phase2/scripts/FurnitureLayout.gd phase2/tests/test_furniture_layout.gd
git commit -m "$(cat <<'EOF'
phase2.5.1: remove lamp tabletop slots from single-bed + twin-bed ALLOC

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 4: Add `front_u` + `center_u` slots to couch ALLOC

**Files:**
- Modify: `phase2/scripts/FurnitureLayout.gd` (around line 129: couch ALLOC entry)
- Test: `phase2/tests/test_furniture_layout.gd` (add couch-alloc test)

- [ ] **Step 1: Write the failing test**

Append to `phase2/tests/test_furniture_layout.gd`:

```gdscript
func test_couch_alloc_has_u_set_slots():
    var alloc: Dictionary = FurnitureLayout._COMPOSITE_SIDE_ALLOC["couch"]
    var floor_slots: Array = alloc.floor_slots
    var sides_by_type: Dictionary = {}
    for slot in floor_slots:
        var t: String = slot.satellite_type
        sides_by_type[t] = sides_by_type.get(t, 0) + 1
    assert_eq(sides_by_type.get("side-table", 0), 1)
    assert_eq(sides_by_type.get("magazine-stack", 0), 1)
    assert_eq(sides_by_type.get("armchair", 0), 2,
        "couch gets 2 armchair slots on front_u")
    assert_eq(sides_by_type.get("coffee-table", 0), 1,
        "couch gets 1 coffee-table slot on center_u")
    # Sides check.
    var armchair_sides := []
    var coffee_sides := []
    for slot in floor_slots:
        if slot.satellite_type == "armchair":
            armchair_sides.append(slot.side)
        if slot.satellite_type == "coffee-table":
            coffee_sides.append(slot.side)
    assert_eq(armchair_sides.size(), 2)
    for s in armchair_sides:
        assert_eq(s, "front_u")
    assert_eq(coffee_sides.size(), 1)
    assert_eq(coffee_sides[0], "center_u")
```

- [ ] **Step 2: Run test, verify fail**

Expected: FAIL (couch lacks armchair + coffee-table slots).

- [ ] **Step 3: Update couch ALLOC**

In `phase2/scripts/FurnitureLayout.gd`, find the couch entry in `_COMPOSITE_SIDE_ALLOC` and replace with:

```gdscript
    "couch": {
        "floor_slots": [
            # Short-end satellites (existing).
            {"side": "short_1", "satellite_type": "side-table",     "slot": 0},
            {"side": "short_2", "satellite_type": "magazine-stack", "slot": 0},
            # U-shape armchair satellites.
            {"side": "front_u", "satellite_type": "armchair",       "slot": 0},  # left
            {"side": "front_u", "satellite_type": "armchair",       "slot": 1},  # right
            # Optional centre coffee-table — only filled if a coffee-table is available.
            {"side": "center_u", "satellite_type": "coffee-table",  "slot": 0},
        ],
        "tabletop_slots": [],
    },
```

- [ ] **Step 4: Run test, verify pass**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
  -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit -gselect=test_furniture_layout.gd 2>&1 | tail -10
```

Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add phase2/scripts/FurnitureLayout.gd phase2/tests/test_furniture_layout.gd
git commit -m "$(cat <<'EOF'
phase2.5.1: add front_u armchair + center_u coffee-table slots to couch ALLOC

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

# Phase B — FurnitureComposite.gd (new module)

## Task 5: Create `FurnitureComposite.gd` skeleton + test file

**Files:**
- Create: `phase2/scripts/FurnitureComposite.gd`
- Create: `phase2/tests/test_furniture_composite.gd`

- [ ] **Step 1: Write the skeleton test**

Create `phase2/tests/test_furniture_composite.gd` with:

```gdscript
extends GutTest

const FurnitureComposite = preload("res://scripts/FurnitureComposite.gd")
const FurnitureLayout = preload("res://scripts/FurnitureLayout.gd")

# Synthetic member dict — matches the shape produced by FurnitureGrouping._enrich.
func _member(canonical: String, item_name: String, bytes: int, called := true,
             family := "", tier := "small", kin_key := "") -> Dictionary:
    return {
        "canonical": canonical,
        "item_name": item_name,
        "bytes": bytes,
        "called": called,
        "family": family,
        "tier": tier,
        "size_modulation": 1.0,
        "kin_key": kin_key if kin_key != "" else canonical,
    }

# Synthetic composite group.
func _composite_group(anchor: Dictionary, satellites: Array, kinship := "file") -> Dictionary:
    return {
        "tier": "composite",
        "kinship": kinship,
        "anchor": anchor,
        "satellites": satellites,
    }

func test_module_loads():
    # Smoke — the module must be a loadable GDScript.
    assert_not_null(FurnitureComposite)
```

- [ ] **Step 2: Run test, verify fail**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
  -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit -gselect=test_furniture_composite.gd 2>&1 | tail -20
```

Expected: FAIL or parse error (`FurnitureComposite.gd` doesn't exist).

- [ ] **Step 3: Create the module skeleton**

Create `phase2/scripts/FurnitureComposite.gd`:

```gdscript
# Phase 2.5.1 furniture compositor. Pure functions; no Godot nodes; no room
# coords in inputs or outputs. Given a group (composite/cluster/scatter) plus
# bpv + tuning, produces a FurnitureUnit with a manifest of members in a
# composite-local frame. Room placement is applied later by FurniturePlacer.
#
# FurnitureUnit schema:
# {
#   root_position:    Vector3,        # room-local; set by placer (not here)
#   root_yaw:         float,          # room-local; set by placer (not here)
#   bbox:             Vector2,        # composite-local axis-aligned footprint
#   world_footprint:  Vector2,        # room-local, after root_yaw; set by placer
#   members:          Array[Dictionary],  # anchor first, then satellites
#   strategy:         String,         # set by placer
#   dropped:          bool,           # set by placer
# }
#
# Member schema:
# {
#   canonical:       String,
#   item_name:       String,
#   bytes:           int,
#   called:          bool,
#   family:          String,
#   tier:            String,
#   size_modulation: float,
#   dims:            Vector3,         # post-scaling
#   local_offset:    Vector3,         # composite-local; member centre
#   local_yaw:       float,           # composite-local; 0/90/180/270
#   role:            String,          # "anchor" | "satellite"
#   vertical:        String,          # "floor" | "tabletop"
#   kin_key:         String,
#   composite_id:    String,
# }
extends RefCounted

const _FurnitureLayout = preload("res://scripts/FurnitureLayout.gd")

# -----------------------------------------------------------------------------
# Public entry points
# -----------------------------------------------------------------------------

# Trivial 1-member scatter unit. Anchor at origin; bbox = dims x/z.
static func compose_scatter(member: Dictionary, bpv: float, tuning: Dictionary) -> Dictionary:
    push_error("compose_scatter not yet implemented")
    return {}

# Cluster unit. Anchor at origin; satellites at hash-biased offsets within
# bias_radius * anchor.footprint_max. Bbox covers all members + gap.
static func compose_cluster(group: Dictionary, bpv: float, tuning: Dictionary) -> Dictionary:
    push_error("compose_cluster not yet implemented")
    return {}

# Composite unit. Anchor at origin; satellites positioned per ALLOC slot
# geometry. Nested tabletop slots filled one level deep. Nightstand-to-bed
# and chair-to-anchor rescales applied to member dims.
static func compose_composite(group: Dictionary, bpv: float, tuning: Dictionary) -> Dictionary:
    push_error("compose_composite not yet implemented")
    return {}
```

- [ ] **Step 4: Run test, verify pass**

Expected: `test_module_loads` PASS.

- [ ] **Step 5: Commit**

```bash
git add phase2/scripts/FurnitureComposite.gd phase2/tests/test_furniture_composite.gd
git commit -m "$(cat <<'EOF'
phase2.5.1: scaffold FurnitureComposite module + test file

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 6: `compose_scatter` — trivial 1-member unit

**Files:**
- Modify: `phase2/scripts/FurnitureComposite.gd`
- Modify: `phase2/tests/test_furniture_composite.gd`

- [ ] **Step 1: Write the failing test**

Append to `phase2/tests/test_furniture_composite.gd`:

```gdscript
func test_compose_scatter_single_member_unit():
    var m := _member("foo::a", "side-table", 1000, true, "Surface", "small")
    var unit := FurnitureComposite.compose_scatter(m, 10.0, {})
    assert_eq(unit.members.size(), 1)
    var member: Dictionary = unit.members[0]
    assert_eq(member.canonical, "foo::a")
    assert_eq(member.item_name, "side-table")
    assert_eq(member.role, "anchor")
    assert_eq(member.vertical, "floor")
    assert_eq(member.local_offset, Vector3.ZERO, "scatter anchor sits at composite origin")
    assert_eq(member.local_yaw, 0.0)
    assert_true(unit.bbox.x > 0.0 and unit.bbox.y > 0.0)
    # bbox == dims x/z for a trivial scatter.
    assert_almost_eq(unit.bbox.x, member.dims.x, 0.001)
    assert_almost_eq(unit.bbox.y, member.dims.z, 0.001)
    assert_false(unit.dropped)
    assert_true(member.has("composite_id"))
    assert_eq(member.kin_key, "foo::a")
```

- [ ] **Step 2: Run test, verify fail**

Expected: FAIL (compose_scatter still pushes error).

- [ ] **Step 3: Implement compose_scatter**

Replace the `compose_scatter` stub in `phase2/scripts/FurnitureComposite.gd` with:

```gdscript
static func compose_scatter(member: Dictionary, bpv: float, tuning: Dictionary) -> Dictionary:
    var stsv: float = float(tuning.get("small_tier_size_variation", 0.0))
    var small_byte_total: float = float(member.bytes) * 0.5
    var stbv: float = small_byte_total / bpv
    var dims: Vector3 = _FurnitureLayout.compute_dims_tiered(
        float(member.bytes), member.item_name, bpv, float(member.size_modulation),
        member.get("tier", "big"), stsv, stbv
    )
    var composite_id: String = "scatter:" + member.canonical
    var out: Dictionary = {
        "canonical":       member.canonical,
        "item_name":       member.item_name,
        "bytes":           int(member.bytes),
        "called":          bool(member.called),
        "family":          String(member.get("family", "")),
        "tier":            String(member.get("tier", "big")),
        "size_modulation": float(member.size_modulation),
        "dims":            dims,
        "local_offset":    Vector3.ZERO,
        "local_yaw":       0.0,
        "role":            "anchor",
        "vertical":        "floor",
        "kin_key":         String(member.get("kin_key", member.canonical)),
        "composite_id":    composite_id,
    }
    return {
        "root_position":    Vector3.ZERO,
        "root_yaw":         0.0,
        "bbox":             Vector2(dims.x, dims.z),
        "world_footprint":  Vector2.ZERO,
        "members":          [out],
        "strategy":         "",
        "dropped":          false,
    }
```

- [ ] **Step 4: Make `compute_dims_tiered` public in FurnitureLayout**

Edit `phase2/scripts/FurnitureLayout.gd` — find `static func _compute_dims_tiered(...)` and rename:

```gdscript
# Rename: private _compute_dims_tiered → public compute_dims_tiered.
# Every internal caller also updated below.
static func compute_dims_tiered(
    bytes: float, item_name: String, bpv: float, size_modulation: float,
    tier: String, stsv: float, stbv: float
) -> Vector3:
    # (body unchanged)
```

Then update every internal call in `FurnitureLayout.gd` from `_compute_dims_tiered(...)` to `compute_dims_tiered(...)`. Grep to find them:

```bash
grep -n "_compute_dims_tiered" phase2/scripts/FurnitureLayout.gd
```

Change each occurrence.

- [ ] **Step 5: Run tests, verify pass**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
  -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit 2>&1 | tail -20
```

Expected: all green.

- [ ] **Step 6: Commit**

```bash
git add phase2/scripts/FurnitureComposite.gd phase2/scripts/FurnitureLayout.gd phase2/tests/test_furniture_composite.gd
git commit -m "$(cat <<'EOF'
phase2.5.1: FurnitureComposite.compose_scatter + public compute_dims_tiered

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 7: `compose_cluster` — hash-biased offsets in local frame

**Files:**
- Modify: `phase2/scripts/FurnitureComposite.gd`
- Modify: `phase2/tests/test_furniture_composite.gd`

- [ ] **Step 1: Write the failing test**

Append to `phase2/tests/test_furniture_composite.gd`:

```gdscript
func test_compose_cluster_anchor_at_origin_satellites_biased():
    var anchor := _member("kin::tbl", "dinner-table", 5000, true, "Surface", "big")
    var sat1 := _member("kin::ch1", "dining-chair", 100, true, "Seating", "small")
    var sat2 := _member("kin::ch2", "dining-chair", 100, true, "Seating", "small")
    var group := {
        "tier": "cluster",
        "kinship": "file",
        "anchor": anchor,
        "satellites": [sat1, sat2],
    }
    var tuning := {"cluster_bias_radius_factor": 2.5}
    var unit := FurnitureComposite.compose_cluster(group, 10.0, tuning)
    assert_eq(unit.members.size(), 3)
    var anchor_m: Dictionary = unit.members[0]
    assert_eq(anchor_m.role, "anchor")
    assert_eq(anchor_m.local_offset, Vector3.ZERO, "anchor at composite origin")
    # Satellites must all share the same composite_id as the anchor.
    var cid: String = anchor_m.composite_id
    for i in range(1, unit.members.size()):
        assert_eq(unit.members[i].composite_id, cid)
        assert_eq(unit.members[i].role, "satellite")
        # Satellite offset is within bias_radius of origin.
        var off_len := Vector2(unit.members[i].local_offset.x, unit.members[i].local_offset.z).length()
        var max_bias: float = 2.5 * max(anchor_m.dims.x, anchor_m.dims.z)
        assert_true(off_len <= max_bias + 0.01, "satellite offset within bias radius")
    # Bbox covers all members.
    assert_true(unit.bbox.x > 0.0 and unit.bbox.y > 0.0)

func test_compose_cluster_deterministic():
    var anchor := _member("kin::tbl", "dinner-table", 5000, true, "Surface", "big")
    var sat := _member("kin::ch1", "dining-chair", 100, true, "Seating", "small")
    var group := {"tier": "cluster", "kinship": "file", "anchor": anchor, "satellites": [sat]}
    var u1 := FurnitureComposite.compose_cluster(group, 10.0, {})
    var u2 := FurnitureComposite.compose_cluster(group, 10.0, {})
    assert_eq(u1.members[1].local_offset, u2.members[1].local_offset,
        "cluster offsets deterministic")
```

- [ ] **Step 2: Run tests, verify fail**

Expected: both tests FAIL.

- [ ] **Step 3: Implement `compose_cluster` + helpers**

Add to `phase2/scripts/FurnitureComposite.gd` (replace the stub):

```gdscript
const DEFAULT_CLUSTER_BIAS_RADIUS_FACTOR: float = 2.5
const CLUSTER_MEMBER_GAP: float = 0.3

# Deterministic [0,1) seeds from canonical — same formula as FurnitureLayout.
static func _seeds_from_canonical(canonical: String) -> Array:
    return _FurnitureLayout._seeds_from_canonical(canonical)

# Cluster bakes satellites at hash-biased offsets around the anchor in the
# cluster's local frame (anchor at origin). No room coords involved.
static func compose_cluster(group: Dictionary, bpv: float, tuning: Dictionary) -> Dictionary:
    var anchor: Dictionary = group.anchor
    var satellites: Array = group.satellites
    var stsv: float = float(tuning.get("small_tier_size_variation", 0.0))
    var bias_factor: float = float(tuning.get("cluster_bias_radius_factor", DEFAULT_CLUSTER_BIAS_RADIUS_FACTOR))

    var stbv_total: float = float(anchor.bytes)
    var n: int = 1
    for s in satellites:
        stbv_total += float(s.bytes); n += 1
    var stbv: float = (stbv_total / float(n)) * 0.5 / bpv

    var anchor_dims: Vector3 = _FurnitureLayout.compute_dims_tiered(
        float(anchor.bytes), anchor.item_name, bpv, float(anchor.size_modulation),
        anchor.get("tier", "big"), stsv, stbv)
    var max_anchor_fp: float = max(anchor_dims.x, anchor_dims.z)
    var bias_radius: float = bias_factor * max_anchor_fp

    var composite_id: String = "cluster:" + anchor.canonical

    var members: Array = [_member_dict(anchor, anchor_dims, Vector3.ZERO, 0.0, "anchor", "floor", composite_id)]

    var min_x: float = -anchor_dims.x / 2.0
    var max_x: float =  anchor_dims.x / 2.0
    var min_z: float = -anchor_dims.z / 2.0
    var max_z: float =  anchor_dims.z / 2.0

    for s in satellites:
        var sd: Vector3 = _FurnitureLayout.compute_dims_tiered(
            float(s.bytes), s.item_name, bpv, float(s.size_modulation),
            s.get("tier", "big"), stsv, stbv)
        var seeds: Array = _seeds_from_canonical(s.canonical)
        var x_seed: float = seeds[0]
        var z_seed: float = seeds[1]
        var off_x: float = (x_seed * 2.0 - 1.0) * bias_radius
        var off_z: float = (z_seed * 2.0 - 1.0) * bias_radius
        var offset: Vector3 = Vector3(off_x, 0.0, off_z)
        members.append(_member_dict(s, sd, offset, 0.0, "satellite", "floor", composite_id))
        min_x = min(min_x, off_x - sd.x / 2.0)
        max_x = max(max_x, off_x + sd.x / 2.0)
        min_z = min(min_z, off_z - sd.z / 2.0)
        max_z = max(max_z, off_z + sd.z / 2.0)

    var bbox := Vector2((max_x - min_x) + CLUSTER_MEMBER_GAP, (max_z - min_z) + CLUSTER_MEMBER_GAP)

    return {
        "root_position":    Vector3.ZERO,
        "root_yaw":         0.0,
        "bbox":             bbox,
        "world_footprint":  Vector2.ZERO,
        "members":          members,
        "strategy":         "",
        "dropped":          false,
    }

# Shared member-dict builder.
static func _member_dict(src: Dictionary, dims: Vector3, local_offset: Vector3,
                         local_yaw: float, role: String, vertical: String,
                         composite_id: String) -> Dictionary:
    return {
        "canonical":       src.canonical,
        "item_name":       src.item_name,
        "bytes":           int(src.bytes),
        "called":          bool(src.called),
        "family":          String(src.get("family", "")),
        "tier":            String(src.get("tier", "big")),
        "size_modulation": float(src.size_modulation),
        "dims":            dims,
        "local_offset":    local_offset,
        "local_yaw":       local_yaw,
        "role":            role,
        "vertical":        vertical,
        "kin_key":         String(src.get("kin_key", src.canonical)),
        "composite_id":    composite_id,
    }
```

Also update `compose_scatter` to use `_member_dict` (DRY):

```gdscript
static func compose_scatter(member: Dictionary, bpv: float, tuning: Dictionary) -> Dictionary:
    var stsv: float = float(tuning.get("small_tier_size_variation", 0.0))
    var stbv: float = (float(member.bytes) * 0.5) / bpv
    var dims: Vector3 = _FurnitureLayout.compute_dims_tiered(
        float(member.bytes), member.item_name, bpv, float(member.size_modulation),
        member.get("tier", "big"), stsv, stbv
    )
    var composite_id: String = "scatter:" + member.canonical
    var m: Dictionary = _member_dict(member, dims, Vector3.ZERO, 0.0, "anchor", "floor", composite_id)
    return {
        "root_position":    Vector3.ZERO,
        "root_yaw":         0.0,
        "bbox":             Vector2(dims.x, dims.z),
        "world_footprint":  Vector2.ZERO,
        "members":          [m],
        "strategy":         "",
        "dropped":          false,
    }
```

- [ ] **Step 4: Run tests, verify pass**

Expected: both tests PASS.

- [ ] **Step 5: Commit**

```bash
git add phase2/scripts/FurnitureComposite.gd phase2/tests/test_furniture_composite.gd
git commit -m "$(cat <<'EOF'
phase2.5.1: FurnitureComposite.compose_cluster with hash-biased local offsets

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 8: `compose_composite` — anchor-only baseline

**Files:**
- Modify: `phase2/scripts/FurnitureComposite.gd`
- Modify: `phase2/tests/test_furniture_composite.gd`

- [ ] **Step 1: Write the failing test**

Append:

```gdscript
func test_compose_composite_anchor_only_baseline():
    # Composite group with anchor but no satellites (degenerate case).
    var anchor := _member("kin::tbl", "dinner-table", 5000, true, "Surface", "big")
    var group := _composite_group(anchor, [])
    var unit := FurnitureComposite.compose_composite(group, 10.0, {})
    assert_eq(unit.members.size(), 1)
    assert_eq(unit.members[0].canonical, "kin::tbl")
    assert_eq(unit.members[0].role, "anchor")
    assert_eq(unit.members[0].local_offset, Vector3.ZERO, "anchor at composite origin")
    assert_almost_eq(unit.bbox.x, unit.members[0].dims.x, 0.001)
    assert_almost_eq(unit.bbox.y, unit.members[0].dims.z, 0.001)
    assert_eq(unit.members[0].composite_id, "composite:kin::tbl")
    assert_false(unit.dropped)
```

- [ ] **Step 2: Run test, verify fail**

Expected: FAIL (compose_composite still stubs).

- [ ] **Step 3: Implement the baseline**

Replace the `compose_composite` stub in `phase2/scripts/FurnitureComposite.gd`:

```gdscript
static func compose_composite(group: Dictionary, bpv: float, tuning: Dictionary) -> Dictionary:
    var anchor: Dictionary = group.anchor
    var satellites: Array = group.satellites
    var stsv: float = float(tuning.get("small_tier_size_variation", 0.0))

    # Small-tier reference volume — mirrors FurnitureLayout.layout_room.
    var small_byte_total: float = 0.0
    var small_byte_count: int = 0
    if anchor.get("tier", "big") == "small":
        small_byte_total += float(anchor.bytes); small_byte_count += 1
    for s in satellites:
        if s.get("tier", "big") == "small":
            small_byte_total += float(s.bytes); small_byte_count += 1
    var stbv: float = (small_byte_total / float(max(small_byte_count, 1))) * 0.5 / bpv

    # Anchor dims.
    var anchor_dims: Vector3 = _FurnitureLayout.compute_dims_tiered(
        float(anchor.bytes), anchor.item_name, bpv, float(anchor.size_modulation),
        anchor.get("tier", "big"), stsv, stbv)

    var composite_id: String = "composite:" + anchor.canonical
    var members: Array = [_member_dict(anchor, anchor_dims, Vector3.ZERO, 0.0, "anchor", "floor", composite_id)]

    # Satellite slots handled in subsequent tasks; for now return anchor-only.
    var bbox := Vector2(anchor_dims.x, anchor_dims.z)

    return {
        "root_position":    Vector3.ZERO,
        "root_yaw":         0.0,
        "bbox":             bbox,
        "world_footprint":  Vector2.ZERO,
        "members":          members,
        "strategy":         "",
        "dropped":          false,
    }
```

- [ ] **Step 4: Run test, verify pass**

Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add phase2/scripts/FurnitureComposite.gd phase2/tests/test_furniture_composite.gd
git commit -m "$(cat <<'EOF'
phase2.5.1: compose_composite anchor-only baseline

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 9: `compose_composite` long_a / long_b slots + chair-under-table rescale

**Files:**
- Modify: `phase2/scripts/FurnitureComposite.gd`
- Modify: `phase2/tests/test_furniture_composite.gd`

- [ ] **Step 1: Write the failing test**

Append:

```gdscript
func test_compose_composite_dinner_table_with_long_side_chairs():
    var anchor := _member("kin::tbl", "dinner-table", 5000, true, "Surface", "big")
    var c1 := _member("kin::ch1", "dining-chair", 100, true, "Seating", "small")
    var c2 := _member("kin::ch2", "dining-chair", 100, true, "Seating", "small")
    var c3 := _member("kin::ch3", "dining-chair", 100, true, "Seating", "small")
    var c4 := _member("kin::ch4", "dining-chair", 100, true, "Seating", "small")
    var group := _composite_group(anchor, [c1, c2, c3, c4])
    var unit := FurnitureComposite.compose_composite(group, 10.0, {})
    # Dinner-table ALLOC has 4 long-side chair slots (2 long_a, 2 long_b) +
    # 2 short-end chair slots; short slots handled in next task. With 4
    # chairs available, long slots fill first — all 4 chairs should be
    # placed on long_a/long_b.
    assert_eq(unit.members.size(), 5)
    # Anchor at origin.
    assert_eq(unit.members[0].role, "anchor")
    assert_eq(unit.members[0].local_offset, Vector3.ZERO)
    # All 4 chairs satellites.
    var chair_yaws: Array = []
    for i in range(1, 5):
        assert_eq(unit.members[i].role, "satellite")
        assert_eq(unit.members[i].item_name, "dining-chair")
        chair_yaws.append(unit.members[i].local_yaw)
        # Chair Z offset is at ±anchor.dims.z/2 (long_a or long_b side).
        var off_z: float = unit.members[i].local_offset.z
        assert_true(abs(abs(off_z) - unit.members[0].dims.z / 2.0) < 0.5,
            "chair %d local z offset %f is on long side of anchor" % [i, off_z])
    # long_a yaw = 180, long_b yaw = 0. Exactly 2 of each expected.
    var n_long_a := 0; var n_long_b := 0
    for y in chair_yaws:
        if abs(y - 180.0) < 0.01: n_long_a += 1
        if abs(y - 0.0) < 0.01: n_long_b += 1
    assert_eq(n_long_a, 2, "2 chairs on long_a (yaw 180)")
    assert_eq(n_long_b, 2, "2 chairs on long_b (yaw 0)")

func test_compose_composite_chair_rescales_to_anchor_height():
    var anchor := _member("kin::desk", "desk", 5000, true, "Surface", "big")
    var chair := _member("kin::ch1", "dining-chair", 100, true, "Seating", "small")
    var group := _composite_group(anchor, [chair])
    var unit := FurnitureComposite.compose_composite(group, 10.0, {})
    assert_eq(unit.members.size(), 2)
    var anchor_m := unit.members[0]
    var chair_m := unit.members[1]
    assert_almost_eq(chair_m.dims.y, 1.33 * anchor_m.dims.y, 0.001,
        "chair y rescaled to 1.33x anchor y per spec §5.2")
```

- [ ] **Step 2: Run tests, verify fail**

Expected: both FAIL (satellite slots not yet processed).

- [ ] **Step 3: Implement long_a / long_b slot handling + chair rescale**

Replace `compose_composite` with:

```gdscript
const CHAIR_MARGIN: float = 0.15
const CHAIR_UNDER_TABLE_HEIGHT_FACTOR: float = 1.33
const CHAIR_HOST_ITEMS := PackedStringArray([
    "desk", "regular-table", "dinner-table", "palace-long-table"
])

static func compose_composite(group: Dictionary, bpv: float, tuning: Dictionary) -> Dictionary:
    var anchor: Dictionary = group.anchor
    var satellites: Array = group.satellites
    var stsv: float = float(tuning.get("small_tier_size_variation", 0.0))

    var small_byte_total: float = 0.0
    var small_byte_count: int = 0
    if anchor.get("tier", "big") == "small":
        small_byte_total += float(anchor.bytes); small_byte_count += 1
    for s in satellites:
        if s.get("tier", "big") == "small":
            small_byte_total += float(s.bytes); small_byte_count += 1
    var stbv: float = (small_byte_total / float(max(small_byte_count, 1))) * 0.5 / bpv

    var anchor_dims: Vector3 = _FurnitureLayout.compute_dims_tiered(
        float(anchor.bytes), anchor.item_name, bpv, float(anchor.size_modulation),
        anchor.get("tier", "big"), stsv, stbv)

    # Per-satellite dims.
    var sat_dims: Array = []
    for s in satellites:
        var d: Vector3 = _FurnitureLayout.compute_dims_tiered(
            float(s.bytes), s.item_name, bpv, float(s.size_modulation),
            s.get("tier", "big"), stsv, stbv)
        sat_dims.append(d)

    # Chair-under-table rescale: chair dims.y = 1.33 * anchor.dims.y.
    if anchor.item_name in CHAIR_HOST_ITEMS:
        for si in range(satellites.size()):
            if satellites[si].item_name != "dining-chair":
                continue
            var target_y: float = CHAIR_UNDER_TABLE_HEIGHT_FACTOR * anchor_dims.y
            var scale: float = target_y / max(sat_dims[si].y, 0.001)
            sat_dims[si] = sat_dims[si] * scale

    var composite_id: String = "composite:" + anchor.canonical
    var members: Array = [_member_dict(anchor, anchor_dims, Vector3.ZERO, 0.0, "anchor", "floor", composite_id)]

    var alloc: Dictionary = _FurnitureLayout._COMPOSITE_SIDE_ALLOC.get(anchor.item_name, {})
    var floor_slots: Array = alloc.get("floor_slots", [])

    # Group floor slots by (side, satellite_type) for even distribution along a side.
    var slots_by_side_type: Dictionary = {}
    for slot in floor_slots:
        var key: String = "%s|%s" % [slot.side, slot.satellite_type]
        if not slots_by_side_type.has(key):
            slots_by_side_type[key] = []
        slots_by_side_type[key].append(slot)

    # Assign satellites to slots greedily.
    var emitted_satellite_indices: Dictionary = {}
    for key in slots_by_side_type:
        var slots_arr: Array = slots_by_side_type[key]
        var first: Dictionary = slots_arr[0]
        var sat_type: String = first.satellite_type

        # Collect unemitted satellite indices of matching type.
        var sat_indices: Array = []
        for si in range(satellites.size()):
            if emitted_satellite_indices.has(si): continue
            if satellites[si].item_name != sat_type: continue
            sat_indices.append(si)
        if sat_indices.is_empty(): continue

        var to_place: int = min(slots_arr.size(), sat_indices.size())
        for i in range(to_place):
            var si: int = sat_indices[i]
            var slot: Dictionary = slots_arr[i]
            var offset_yaw: Array = _floor_slot_offset_yaw(
                slot.side, i, to_place, anchor_dims, sat_dims[si], sat_type)
            var local_offset: Vector3 = offset_yaw[0]
            var local_yaw: float = offset_yaw[1]
            members.append(_member_dict(
                satellites[si], sat_dims[si], local_offset, local_yaw,
                "satellite", "floor", composite_id))
            emitted_satellite_indices[si] = true

    # Compute bbox covering all floor members.
    var bbox_min_x := -anchor_dims.x / 2.0
    var bbox_max_x :=  anchor_dims.x / 2.0
    var bbox_min_z := -anchor_dims.z / 2.0
    var bbox_max_z :=  anchor_dims.z / 2.0
    for m in members:
        if m.role == "anchor": continue
        var mx: float = m.local_offset.x
        var mz: float = m.local_offset.z
        var mdx: float = m.dims.x
        var mdz: float = m.dims.z
        # Axis-aligned footprint depends on local_yaw (0/90/180/270).
        var fp_x: float
        var fp_z: float
        if int(m.local_yaw) % 180 == 0:
            fp_x = mdx; fp_z = mdz
        else:
            fp_x = mdz; fp_z = mdx
        bbox_min_x = min(bbox_min_x, mx - fp_x / 2.0)
        bbox_max_x = max(bbox_max_x, mx + fp_x / 2.0)
        bbox_min_z = min(bbox_min_z, mz - fp_z / 2.0)
        bbox_max_z = max(bbox_max_z, mz + fp_z / 2.0)

    var bbox := Vector2(bbox_max_x - bbox_min_x, bbox_max_z - bbox_min_z)

    return {
        "root_position":    Vector3.ZERO,
        "root_yaw":         0.0,
        "bbox":             bbox,
        "world_footprint":  Vector2.ZERO,
        "members":          members,
        "strategy":         "",
        "dropped":          false,
    }

# Computes (local_offset, local_yaw) for a floor-slot satellite in
# composite-local frame (anchor centre at origin, anchor aligned with +Z front).
# Side enum: long_a (+Z), long_b (-Z), short_1 (+X), short_2 (-X), front_u,
# center_u. front_u / center_u implemented in later tasks.
static func _floor_slot_offset_yaw(
    side: String, slot_index: int, total_slots: int,
    anchor_dims: Vector3, satellite_dims: Vector3, satellite_type: String
) -> Array:
    # For long_a / long_b, chairs straddle the anchor edge (chair-back under table).
    # For other satellite types (nightstand, side-table, etc.), non-chair flush is
    # applied in later tasks. This task handles chairs on long sides only.
    var offset: Vector3 = Vector3.ZERO
    var yaw: float = 0.0
    var anchor_x: float = anchor_dims.x
    var anchor_z: float = anchor_dims.z
    match side:
        "long_a":
            # +Z side of anchor. Chair faces -Z (yaw = 180).
            var fx: float = (float(slot_index + 1) / float(total_slots + 1)) * anchor_x - anchor_x / 2.0
            offset = Vector3(fx, 0.0, anchor_z / 2.0)
            yaw = 180.0
        "long_b":
            # -Z side of anchor. Chair faces +Z (yaw = 0).
            var fx2: float = (float(slot_index + 1) / float(total_slots + 1)) * anchor_x - anchor_x / 2.0
            offset = Vector3(fx2, 0.0, -anchor_z / 2.0)
            yaw = 0.0
        _:
            # short_1, short_2, front_u, center_u — implemented in later tasks.
            pass
    return [offset, yaw]
```

- [ ] **Step 4: Run tests, verify pass**

Expected: both new tests PASS. (`test_compose_composite_anchor_only_baseline` also still PASSes — it doesn't exercise slots.)

- [ ] **Step 5: Commit**

```bash
git add phase2/scripts/FurnitureComposite.gd phase2/tests/test_furniture_composite.gd
git commit -m "$(cat <<'EOF'
phase2.5.1: compose_composite long_a/long_b slots + chair-under-table rescale

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 10: `compose_composite` short_1 / short_2 + nightstand-to-bed rescale + non-chair flush outset

**Files:**
- Modify: `phase2/scripts/FurnitureComposite.gd`
- Modify: `phase2/tests/test_furniture_composite.gd`

- [ ] **Step 1: Write the failing tests**

Append:

```gdscript
func test_compose_composite_dinner_table_short_end_chairs():
    # Dinner-table has 6 chair slots (4 long + 2 short). With 6 chairs, all slots fill.
    var anchor := _member("kin::tbl", "dinner-table", 5000, true, "Surface", "big")
    var chairs := []
    for i in range(6):
        chairs.append(_member("kin::ch%d" % i, "dining-chair", 100, true, "Seating", "small"))
    var group := _composite_group(anchor, chairs)
    var unit := FurnitureComposite.compose_composite(group, 10.0, {})
    assert_eq(unit.members.size(), 7)
    # 4 chairs on long sides (yaw 0 or 180), 2 chairs on short ends (yaw 90 or 270).
    var short_chairs := 0
    for i in range(1, 7):
        var y: float = unit.members[i].local_yaw
        if abs(y - 90.0) < 0.01 or abs(y - 270.0) < 0.01:
            short_chairs += 1
            # Short-end chair X offset at ±anchor.dims.x/2.
            var ox: float = unit.members[i].local_offset.x
            assert_true(abs(abs(ox) - unit.members[0].dims.x / 2.0) < 0.5,
                "short-end chair X offset %f near anchor edge" % ox)
    assert_eq(short_chairs, 2)

func test_compose_composite_single_bed_nightstand_flush_and_rescale():
    var bed := _member("kin::bed", "single-bed", 5000, true, "Sleeping", "big")
    var ns := _member("kin::ns", "nightstand", 500, true, "Surface", "small")
    var group := _composite_group(bed, [ns])
    var unit := FurnitureComposite.compose_composite(group, 10.0, {})
    assert_eq(unit.members.size(), 2)
    var bed_m := unit.members[0]
    var ns_m := unit.members[1]
    # Nightstand on short_1 (+X side). Non-chair satellite → flush outset.
    # Nightstand's OUTER edge at anchor_x/2 + ns.fp_x/2. So its centre is at
    # anchor_x/2 + ns.fp_x/2. Under yaw=270°, fp_x = ns.dims.z.
    var expected_x := bed_m.dims.x / 2.0 + ns_m.dims.z / 2.0
    assert_almost_eq(ns_m.local_offset.x, expected_x, 0.01,
        "nightstand flush to anchor edge on +X side")
    # Nightstand-to-bed height rescale per spec §5.2: 0.98 * ns.y = 0.8 * bed.y.
    var target_ns_y := 0.8 * bed_m.dims.y / 0.98
    assert_almost_eq(ns_m.dims.y, target_ns_y, 0.01,
        "nightstand y rescaled so its top meets bed mattress top")
```

- [ ] **Step 2: Run tests, verify fail**

Expected: both FAIL.

- [ ] **Step 3: Implement short_1 / short_2 + rescales + flush outset**

In `phase2/scripts/FurnitureComposite.gd`, extend `compose_composite` to apply the nightstand-to-bed rescale BEFORE the chair-under-table block. Add to `compose_composite` after the satellite dims loop:

```gdscript
    # Nightstand-to-bed rescale: so nightstand's top (0.98 × ns.y) meets bed's
    # mattress top (0.8 × bed.y). Applied before chair-under-table rescale.
    if anchor.item_name == "single-bed" or anchor.item_name == "twin-bed":
        for si in range(satellites.size()):
            if satellites[si].item_name != "nightstand": continue
            var target_y: float = 0.8 * anchor_dims.y / 0.98
            sat_dims[si] = Vector3(sat_dims[si].x, target_y, sat_dims[si].z)
```

Replace the `_floor_slot_offset_yaw` function with:

```gdscript
static func _floor_slot_offset_yaw(
    side: String, slot_index: int, total_slots: int,
    anchor_dims: Vector3, satellite_dims: Vector3, satellite_type: String
) -> Array:
    var offset: Vector3 = Vector3.ZERO
    var yaw: float = 0.0
    var anchor_x: float = anchor_dims.x
    var anchor_z: float = anchor_dims.z
    # satellite's axis-aligned footprint after its local_yaw.
    var sat_fp_x: float; var sat_fp_z: float

    match side:
        "long_a":
            var fx: float = (float(slot_index + 1) / float(total_slots + 1)) * anchor_x - anchor_x / 2.0
            offset = Vector3(fx, 0.0, anchor_z / 2.0)
            yaw = 180.0
        "long_b":
            var fx2: float = (float(slot_index + 1) / float(total_slots + 1)) * anchor_x - anchor_x / 2.0
            offset = Vector3(fx2, 0.0, -anchor_z / 2.0)
            yaw = 0.0
        "short_1":
            # +X side of anchor. Satellite faces -X (yaw = 270).
            yaw = 270.0
            sat_fp_x = satellite_dims.z  # after 270° rotation
            sat_fp_z = satellite_dims.x
            var fz: float = (float(slot_index + 1) / float(total_slots + 1)) * anchor_z - anchor_z / 2.0
            var cx: float = anchor_x / 2.0
            # Non-chair satellites sit FLUSH against the anchor edge (outward
            # half-footprint offset). Chairs straddle the edge.
            if satellite_type != "dining-chair":
                cx += sat_fp_x / 2.0
            offset = Vector3(cx, 0.0, fz)
        "short_2":
            yaw = 90.0
            sat_fp_x = satellite_dims.z
            sat_fp_z = satellite_dims.x
            var fz2: float = (float(slot_index + 1) / float(total_slots + 1)) * anchor_z - anchor_z / 2.0
            var cx2: float = -anchor_x / 2.0
            if satellite_type != "dining-chair":
                cx2 -= sat_fp_x / 2.0
            offset = Vector3(cx2, 0.0, fz2)
        _:
            # front_u, center_u — implemented in later tasks.
            pass
    return [offset, yaw]
```

- [ ] **Step 4: Run tests, verify pass**

Expected: both new tests + earlier tests PASS.

- [ ] **Step 5: Commit**

```bash
git add phase2/scripts/FurnitureComposite.gd phase2/tests/test_furniture_composite.gd
git commit -m "$(cat <<'EOF'
phase2.5.1: compose_composite short_1/short_2 slots + nightstand-to-bed rescale + non-chair flush

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 11: `compose_composite` front_u armchair slots

**Files:**
- Modify: `phase2/scripts/FurnitureComposite.gd`
- Modify: `phase2/tests/test_furniture_composite.gd`

- [ ] **Step 1: Write the failing test**

Append:

```gdscript
func test_compose_composite_couch_u_set_two_armchairs():
    var couch := _member("kin::sofa", "couch", 5000, true, "Seating", "big")
    var a1 := _member("kin::a1", "armchair", 400, true, "Seating", "small")
    var a2 := _member("kin::a2", "armchair", 400, true, "Seating", "small")
    var group := _composite_group(couch, [a1, a2])
    var unit := FurnitureComposite.compose_composite(group, 10.0, {})
    assert_eq(unit.members.size(), 3)
    var couch_m := unit.members[0]
    # Both armchairs should sit on the +Z side of the couch (front_u),
    # flanking on ±X near the couch's short ends, facing inward.
    var arm_members := [unit.members[1], unit.members[2]]
    var left_found := false
    var right_found := false
    for a in arm_members:
        assert_eq(a.item_name, "armchair")
        assert_true(a.local_offset.z > 0.0, "armchair in front of couch (+Z)")
        if a.local_offset.x < 0.0:
            left_found = true
            assert_almost_eq(a.local_yaw, 90.0, 0.01,
                "left armchair faces +X toward U centerline")
        if a.local_offset.x > 0.0:
            right_found = true
            assert_almost_eq(a.local_yaw, 270.0, 0.01,
                "right armchair faces -X toward U centerline")
    assert_true(left_found and right_found,
        "couch U-set has one left armchair and one right armchair")
    # Bbox extends on +Z side to cover armchairs.
    assert_true(unit.bbox.y > couch_m.dims.z,
        "composite bbox extends beyond couch depth on Z axis")
```

- [ ] **Step 2: Run test, verify fail**

Expected: FAIL (front_u not yet handled).

- [ ] **Step 3: Implement front_u**

Add to `phase2/scripts/FurnitureComposite.gd`:

```gdscript
const DEFAULT_FRONT_U_GAP: float = 0.5
```

In `_floor_slot_offset_yaw`, add a case for `front_u` before the `_:` fallback:

```gdscript
        "front_u":
            # Armchair flanking couch on the +Z side, at ±anchor_x/2.
            # slot 0 = left (-X), yaw 90 (faces +X toward centerline).
            # slot 1 = right (+X), yaw 270 (faces -X toward centerline).
            var front_u_gap: float = DEFAULT_FRONT_U_GAP
            var sat_depth_after_rotation: float = satellite_dims.x  # yaw 90/270 → depth was x
            var ofz: float = anchor_z / 2.0 + front_u_gap + sat_depth_after_rotation / 2.0
            var ofx: float
            if slot_index == 0:
                ofx = -anchor_x / 2.0
                yaw = 90.0
            else:
                ofx = anchor_x / 2.0
                yaw = 270.0
            offset = Vector3(ofx, 0.0, ofz)
```

The `compose_composite` function also needs to thread `tuning` into `_floor_slot_offset_yaw` so `front_u_gap` can be HUD-tuned. Update the call site and signature:

```gdscript
# In compose_composite, change the call to:
var offset_yaw: Array = _floor_slot_offset_yaw(
    slot.side, i, to_place, anchor_dims, sat_dims[si], sat_type, tuning)
```

```gdscript
# Update the function signature:
static func _floor_slot_offset_yaw(
    side: String, slot_index: int, total_slots: int,
    anchor_dims: Vector3, satellite_dims: Vector3, satellite_type: String,
    tuning: Dictionary
) -> Array:
    ...
```

And in the `front_u` case, read `front_u_gap` from tuning:

```gdscript
        "front_u":
            var front_u_gap: float = float(tuning.get("front_u_gap", DEFAULT_FRONT_U_GAP))
            ...
```

- [ ] **Step 4: Run tests, verify pass**

Expected: new test + earlier tests PASS.

- [ ] **Step 5: Commit**

```bash
git add phase2/scripts/FurnitureComposite.gd phase2/tests/test_furniture_composite.gd
git commit -m "$(cat <<'EOF'
phase2.5.1: compose_composite front_u armchair slots for couch U-set

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 12: `compose_composite` center_u coffee-table slot

**Files:**
- Modify: `phase2/scripts/FurnitureComposite.gd`
- Modify: `phase2/tests/test_furniture_composite.gd`

- [ ] **Step 1: Write the failing test**

Append:

```gdscript
func test_compose_composite_couch_u_set_with_coffee_table():
    var couch := _member("kin::sofa", "couch", 5000, true, "Seating", "big")
    var a1 := _member("kin::a1", "armchair", 400, true, "Seating", "small")
    var a2 := _member("kin::a2", "armchair", 400, true, "Seating", "small")
    var ct := _member("kin::ct", "coffee-table", 1500, true, "Surface", "big")
    var group := _composite_group(couch, [a1, a2, ct])
    var unit := FurnitureComposite.compose_composite(group, 10.0, {})
    assert_eq(unit.members.size(), 4)
    # Find the coffee-table member.
    var ct_m: Dictionary = {}
    for m in unit.members:
        if m.item_name == "coffee-table": ct_m = m
    assert_false(ct_m.is_empty(), "coffee-table satellite present")
    assert_eq(ct_m.local_yaw, 0.0, "coffee-table aligned with couch long axis")
    # Coffee-table centered on X, in front of couch (+Z).
    assert_almost_eq(ct_m.local_offset.x, 0.0, 0.01, "coffee-table centered in X")
    assert_true(ct_m.local_offset.z > 0.0, "coffee-table in front of couch (+Z)")

func test_compose_composite_couch_u_set_without_coffee_table():
    # Same as prior but no coffee-table in group: center_u stays empty.
    var couch := _member("kin::sofa", "couch", 5000, true, "Seating", "big")
    var a1 := _member("kin::a1", "armchair", 400, true, "Seating", "small")
    var a2 := _member("kin::a2", "armchair", 400, true, "Seating", "small")
    var group := _composite_group(couch, [a1, a2])
    var unit := FurnitureComposite.compose_composite(group, 10.0, {})
    assert_eq(unit.members.size(), 3, "no coffee-table placed when none available")
```

- [ ] **Step 2: Run tests, verify fail**

Expected: FAIL (center_u not yet handled).

- [ ] **Step 3: Implement center_u**

Add near `DEFAULT_FRONT_U_GAP`:

```gdscript
const DEFAULT_CENTER_U_GAP: float = 0.3
```

Add a `center_u` case in `_floor_slot_offset_yaw`:

```gdscript
        "center_u":
            # Coffee-table centered in X, in front of couch by its depth + gap.
            var center_u_gap: float = float(tuning.get("center_u_gap", DEFAULT_CENTER_U_GAP))
            # Satellite local_yaw = 0 → footprint z = satellite_dims.z.
            var ctz: float = anchor_z / 2.0 + center_u_gap + satellite_dims.z / 2.0
            offset = Vector3(0.0, 0.0, ctz)
            yaw = 0.0
```

- [ ] **Step 4: Run tests, verify pass**

Expected: both new tests + earlier tests PASS.

- [ ] **Step 5: Commit**

```bash
git add phase2/scripts/FurnitureComposite.gd phase2/tests/test_furniture_composite.gd
git commit -m "$(cat <<'EOF'
phase2.5.1: compose_composite center_u coffee-table slot for couch U-set

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 13: `compose_composite` direct tabletop_slots

**Files:**
- Modify: `phase2/scripts/FurnitureComposite.gd`
- Modify: `phase2/tests/test_furniture_composite.gd`

- [ ] **Step 1: Write the failing test**

Append:

```gdscript
func test_compose_composite_palace_table_with_tabletop_plants():
    # Palace-long-table has tabletop_slots (any × 2). Two plants file-kin with it.
    var tbl := _member("kin::ptbl", "palace-long-table", 8000, true, "Surface", "big")
    var p1 := _member("kin::p1", "plant-pot", 100, true, "Accent", "small")
    var p2 := _member("kin::p2", "plant-pot", 100, true, "Accent", "small")
    var group := _composite_group(tbl, [p1, p2])
    var unit := FurnitureComposite.compose_composite(group, 10.0, {})
    assert_eq(unit.members.size(), 3)
    var tbl_m := unit.members[0]
    for i in range(1, 3):
        var p := unit.members[i]
        assert_eq(p.vertical, "tabletop")
        # Plant y = anchor dims y.
        assert_almost_eq(p.local_offset.y, tbl_m.dims.y, 0.001)
        # Plants distributed along X axis inside anchor's x extent.
        assert_true(abs(p.local_offset.x) < tbl_m.dims.x / 2.0,
            "plant X offset inside anchor X extent")
        # Centered on Z.
        assert_almost_eq(p.local_offset.z, 0.0, 0.01)
```

- [ ] **Step 2: Run test, verify fail**

Expected: FAIL (tabletop_slots not yet processed).

- [ ] **Step 3: Implement tabletop_slots handling**

In `compose_composite`, after the `floor_slots` loop and before the bbox computation, add:

```gdscript
    # Process anchor's direct tabletop_slots.
    var tabletop_slots: Array = alloc.get("tabletop_slots", [])
    for ts in tabletop_slots:
        var pool_type: String = ts.satellite_type  # "any" or a specific item
        var max_n: int = int(ts.max_count)

        # Collect eligible satellites not yet emitted.
        var candidates: Array = []
        for si in range(satellites.size()):
            if emitted_satellite_indices.has(si): continue
            if pool_type != "any" and satellites[si].item_name != pool_type: continue
            candidates.append(si)
        if candidates.is_empty(): continue

        var n_to_place: int = min(candidates.size(), max_n)
        for i in range(n_to_place):
            var si: int = candidates[i]
            var tpos: Vector3 = _tabletop_slot_offset(
                ts.axis, i, n_to_place, anchor_dims, sat_dims[si])
            members.append(_member_dict(
                satellites[si], sat_dims[si], tpos, 0.0,
                "satellite", "tabletop", composite_id))
            emitted_satellite_indices[si] = true
```

Add the helper:

```gdscript
# Tabletop offset: distributes satellites along an axis on top of the anchor.
# axis == "x": spread along X, centered on Z; axis == "z": opposite.
# Y = anchor_dims.y (satellite sits on the anchor's top surface).
static func _tabletop_slot_offset(
    axis: String, slot_index: int, total_slots: int,
    anchor_dims: Vector3, satellite_dims: Vector3
) -> Vector3:
    var fraction: float = float(slot_index + 1) / float(total_slots + 1)
    if axis == "x":
        var cx: float = fraction * anchor_dims.x - anchor_dims.x / 2.0
        return Vector3(cx, anchor_dims.y, 0.0)
    else:
        var cz: float = fraction * anchor_dims.z - anchor_dims.z / 2.0
        return Vector3(0.0, anchor_dims.y, cz)
```

- [ ] **Step 4: Run tests, verify pass**

Expected: new test + earlier tests PASS.

- [ ] **Step 5: Commit**

```bash
git add phase2/scripts/FurnitureComposite.gd phase2/tests/test_furniture_composite.gd
git commit -m "$(cat <<'EOF'
phase2.5.1: compose_composite direct tabletop_slots for anchor

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 14: `compose_composite` nested tabletop filling (depth 1)

**Files:**
- Modify: `phase2/scripts/FurnitureComposite.gd`
- Modify: `phase2/tests/test_furniture_composite.gd`

- [ ] **Step 1: Write the failing test**

Append:

```gdscript
func test_compose_composite_plant_on_coffee_table_in_couch_u_set():
    # Couch U-set includes a coffee-table; plant file-kin with the couch also
    # lands on the coffee-table's tabletop_slot via nested filling.
    var couch := _member("kin::sofa", "couch", 5000, true, "Seating", "big")
    var a1 := _member("kin::a1", "armchair", 400, true, "Seating", "small")
    var a2 := _member("kin::a2", "armchair", 400, true, "Seating", "small")
    var ct := _member("kin::ct", "coffee-table", 1500, true, "Surface", "big")
    var plant := _member("kin::p", "plant-pot", 100, true, "Accent", "small")
    var group := _composite_group(couch, [a1, a2, ct, plant])
    var unit := FurnitureComposite.compose_composite(group, 10.0, {})
    assert_eq(unit.members.size(), 5, "couch + 2 armchairs + coffee-table + plant on coffee-table")
    # Find the plant.
    var plant_m: Dictionary = {}
    var ct_m: Dictionary = {}
    for m in unit.members:
        if m.item_name == "plant-pot": plant_m = m
        if m.item_name == "coffee-table": ct_m = m
    assert_false(plant_m.is_empty())
    assert_false(ct_m.is_empty())
    assert_eq(plant_m.vertical, "tabletop")
    # Plant Y is coffee-table.dims.y (not couch.dims.y).
    assert_almost_eq(plant_m.local_offset.y, ct_m.dims.y, 0.001)
    # Plant XZ centered on coffee-table XZ.
    assert_almost_eq(plant_m.local_offset.x, ct_m.local_offset.x, 0.01)
    assert_almost_eq(plant_m.local_offset.z, ct_m.local_offset.z, 0.01)
```

- [ ] **Step 2: Run test, verify fail**

Expected: FAIL (nested filling not yet implemented — plant has no home).

- [ ] **Step 3: Implement nested tabletop filling**

After the anchor's `tabletop_slots` loop in `compose_composite`, add:

```gdscript
    # Nested tabletop filling — Surface-family floor satellites with their
    # own tabletop_slots in ALLOC get their tabletop slots filled one level deep.
    # We walk members collected so far; new members appended during iteration
    # don't recurse (depth 1).
    var frozen_members_count: int = members.size()
    for mi in range(1, frozen_members_count):  # skip anchor at 0
        var sat_member: Dictionary = members[mi]
        if sat_member.vertical != "floor": continue
        if sat_member.family != "Surface": continue
        if not _FurnitureLayout._COMPOSITE_SIDE_ALLOC.has(sat_member.item_name): continue
        var sat_alloc: Dictionary = _FurnitureLayout._COMPOSITE_SIDE_ALLOC[sat_member.item_name]
        var sat_tabletop_slots: Array = sat_alloc.get("tabletop_slots", [])
        for ts in sat_tabletop_slots:
            var pool_type: String = ts.satellite_type
            var max_n: int = int(ts.max_count)
            var candidates: Array = []
            for si in range(satellites.size()):
                if emitted_satellite_indices.has(si): continue
                if pool_type != "any" and satellites[si].item_name != pool_type: continue
                candidates.append(si)
            if candidates.is_empty(): continue
            var n_to_place: int = min(candidates.size(), max_n)
            for i in range(n_to_place):
                var si: int = candidates[i]
                var sub_off: Vector3 = _tabletop_slot_offset(
                    ts.axis, i, n_to_place,
                    sat_member.dims, sat_dims[si])
                # Compose-local position = satellite's composite-local offset
                # + sub_off relative to satellite's own origin.
                var nested_offset := Vector3(
                    sat_member.local_offset.x + sub_off.x,
                    sub_off.y,     # tabletop y is satellite.dims.y (absolute)
                    sat_member.local_offset.z + sub_off.z,
                )
                members.append(_member_dict(
                    satellites[si], sat_dims[si], nested_offset, 0.0,
                    "satellite", "tabletop", composite_id))
                emitted_satellite_indices[si] = true
```

- [ ] **Step 4: Run tests, verify pass**

Expected: new test + earlier tests PASS.

- [ ] **Step 5: Commit**

```bash
git add phase2/scripts/FurnitureComposite.gd phase2/tests/test_furniture_composite.gd
git commit -m "$(cat <<'EOF'
phase2.5.1: compose_composite nested tabletop filling (one level deep)

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

# Phase C — FurnitureGrouping cross-kin redistribution (generalised)

## Task 15: Generalise cross-kin redistribution for plant-pot / vase / book-stack / magazine-stack

**Files:**
- Modify: `phase2/scripts/FurnitureGrouping.gd` (add new redistribution pass after `_redistribute_chairs`)
- Modify: `phase2/tests/test_furniture_grouping.gd` (add tabletop redistribution tests)

- [ ] **Step 1: Write the failing tests**

Append to `phase2/tests/test_furniture_grouping.gd`:

```gdscript
func test_cross_kin_plant_pulled_into_empty_tabletop_slot():
    # File A has a dining-table (chairs kin-composites into place).
    # File B has a plant-pot (no surface kin, scatters by default).
    # Cross-kin redistribution pulls the plant into the table's tabletop.
    var funcs = [
        {"canonical": "A.ts::tbl", "bytes": 5000, "called": true},
        {"canonical": "A.ts::ch1", "bytes": 100, "called": true},
        {"canonical": "A.ts::ch2", "bytes": 100, "called": true},
        {"canonical": "B.ts::plant", "bytes": 150, "called": true},
    ]
    var assignment = _build_assignment(funcs, {
        "A.ts::tbl":   {"tier": "big",   "item_name": "dinner-table"},
        "A.ts::ch1":   {"tier": "small", "item_name": "dining-chair"},
        "A.ts::ch2":   {"tier": "small", "item_name": "dining-chair"},
        "B.ts::plant": {"tier": "small", "item_name": "plant-pot"},
    })
    var groups = FurnitureGrouping.group_room(funcs, assignment)
    # Expect 1 composite (table + chairs + plant). Plant pulled across kin.
    var composites := []
    for g in groups:
        if g.tier == "composite": composites.append(g)
    assert_eq(composites.size(), 1)
    var composite = composites[0]
    var plant_found := false
    for s in composite.satellites:
        if s.item_name == "plant-pot":
            plant_found = true
            assert_eq(s.kin_key, "B.ts", "cross-kin plant retains original kin_key")
    assert_true(plant_found)

func test_cross_kin_book_stack_pulled_into_bookshelf_tabletop():
    var funcs = [
        {"canonical": "A.ts::shelf", "bytes": 5000, "called": true},
        {"canonical": "B.ts::bs",    "bytes": 200, "called": true},
    ]
    var assignment = _build_assignment(funcs, {
        "A.ts::shelf": {"tier": "big",   "item_name": "bookshelf"},
        "B.ts::bs":    {"tier": "small", "item_name": "book-stack"},
    })
    var groups = FurnitureGrouping.group_room(funcs, assignment)
    # Shelf alone can't composite (needs ≥ 2 file-kin); becomes scatter or
    # cluster. But cross-kin pulls book-stack into its tabletop_slots,
    # upgrading it to composite.
    var composites := []
    for g in groups:
        if g.tier == "composite": composites.append(g)
    assert_eq(composites.size(), 1)
    var found_bs := false
    for s in composites[0].satellites:
        if s.item_name == "book-stack": found_bs = true
    assert_true(found_bs, "book-stack cross-kin pulled to bookshelf")
```

- [ ] **Step 2: Run tests, verify fail**

Expected: both FAIL (redistribution doesn't cover these items yet).

- [ ] **Step 3: Implement generalised cross-kin redistribution**

Add to `phase2/scripts/FurnitureGrouping.gd` (before `_redistribute_chairs` or as the next pass after it):

```gdscript
# Items eligible for cross-kin pull into composite anchor slots beyond chairs.
# Must match a slot's satellite_type (either exact or "any" tabletop).
const CROSS_KIN_REDISTRIBUTION_ITEMS := [
    "plant-pot", "vase", "book-stack", "magazine-stack",
    "armchair", "coffee-table",
]

# Generalised cross-kin redistribution. Runs after _redistribute_chairs.
# Pulls standalone items (scatter / cluster non-anchor) of the listed types
# into composite anchors' available slots in the same room.
# Retains each item's original kin_key.
static func _redistribute_tabletop_items(groups: Array) -> Array:
    # Step 1 — extract free items from non-composite groups.
    var free_items_by_type: Dictionary = {}
    var working: Array = []
    for g in groups:
        if g.tier == "composite":
            working.append(g)
            continue
        # Non-composite group: pull standalone items of eligible types.
        if CROSS_KIN_REDISTRIBUTION_ITEMS.has(g.anchor.item_name) and g.satellites.is_empty():
            # Lone anchor that's a cross-kin candidate — pull it.
            # Coffee-table exception: only pull if it has no own satellites (which
            # is satisfied here because g.satellites is empty AND g is not composite).
            var key: String = g.anchor.item_name
            if not free_items_by_type.has(key): free_items_by_type[key] = []
            free_items_by_type[key].append(g.anchor)
            continue
        # Otherwise: keep group as-is; extract eligible satellites.
        var kept_sats: Array = []
        for s in g.satellites:
            if CROSS_KIN_REDISTRIBUTION_ITEMS.has(s.item_name):
                var key2: String = s.item_name
                if not free_items_by_type.has(key2): free_items_by_type[key2] = []
                free_items_by_type[key2].append(s)
            else:
                kept_sats.append(s)
        if kept_sats.size() == g.satellites.size():
            working.append(g)
        elif kept_sats.is_empty():
            working.append(_scatter_group(g.anchor))
        else:
            working.append({
                "tier": g.tier,
                "kinship": g.kinship,
                "anchor": g.anchor,
                "satellites": kept_sats,
            })

    if free_items_by_type.is_empty():
        return working

    # Step 2 — for each composite in working, fill empty slots from free_items.
    for gi in range(working.size()):
        var g = working[gi]
        if g.tier != "composite": continue
        var alloc: Dictionary = _FurnitureLayout._COMPOSITE_SIDE_ALLOC.get(g.anchor.item_name, {})

        # Collect this composite's current per-type satellite counts.
        var current_by_type: Dictionary = {}
        for s in g.satellites:
            current_by_type[s.item_name] = current_by_type.get(s.item_name, 0) + 1

        # Walk floor + tabletop slots. For each, determine spare capacity by type.
        var updated_sats: Array = g.satellites.duplicate()
        var slots := []
        slots.append_array(alloc.get("floor_slots", []))
        # tabletop slots handled with pool_type = "any" too.
        for ts in alloc.get("tabletop_slots", []):
            slots.append({
                "side": "centre_tabletop",
                "satellite_type": ts.satellite_type,
                "max_count": int(ts.max_count),
            })

        # Aggregate spare per satellite_type (or per "any" tabletop).
        for slot in slots:
            var req_type: String = slot.satellite_type
            if req_type == "any":
                # "any" tabletop: try each eligible type.
                var max_n: int = int(slot.get("max_count", 1))
                var placed: int = 0
                # Count any-tabletop items already in satellites matching this anchor's
                # tabletop pool (heuristic: tabletop-eligible items already at this anchor).
                # For simplicity: fill up to max_n with CROSS_KIN_REDISTRIBUTION_ITEMS
                # that aren't already present in updated_sats as tabletop-bound.
                while placed < max_n:
                    var picked: Dictionary = {}
                    for t in ["plant-pot", "vase", "book-stack", "magazine-stack"]:
                        if free_items_by_type.has(t) and not free_items_by_type[t].is_empty():
                            picked = free_items_by_type[t].pop_front()
                            break
                    if picked.is_empty(): break
                    updated_sats.append(picked)
                    placed += 1
            else:
                # Specific type slot. Check if already filled.
                var existing: int = int(current_by_type.get(req_type, 0))
                var slot_capacity: int = 1  # floor slots are singletons
                if existing >= slot_capacity: continue
                # Fill from free pool if available.
                if free_items_by_type.has(req_type) and not free_items_by_type[req_type].is_empty():
                    var pick: Dictionary = free_items_by_type[req_type].pop_front()
                    updated_sats.append(pick)
                    current_by_type[req_type] = existing + 1

        if updated_sats.size() != g.satellites.size():
            working[gi] = {
                "tier": "composite",
                "kinship": g.kinship,
                "anchor": g.anchor,
                "satellites": updated_sats,
            }

    # Step 3 — re-absorb any remaining free items back as scatter groups
    # (they didn't find a home).
    for type_key in free_items_by_type:
        for m in free_items_by_type[type_key]:
            working.append(_scatter_group(m))

    return working
```

Also add the preload at the top (near line 6):

```gdscript
const _FurnitureLayout = preload("res://scripts/FurnitureLayout.gd")
```

Wire it into `group_room` — replace the last three lines:

```gdscript
    # Pass 4 — room-level chair redistribution.
    groups = _redistribute_chairs(groups)
    # Pass 5 — generalised tabletop / armchair / coffee-table redistribution.
    groups = _redistribute_tabletop_items(groups)
    return groups
```

- [ ] **Step 4: Run tests**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
  -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit 2>&1 | tail -30
```

Expected: new tests PASS. Some existing grouping tests may need minor updates if they assumed scatter/cluster outcomes that now become composites — update them to match.

- [ ] **Step 5: Commit**

```bash
git add phase2/scripts/FurnitureGrouping.gd phase2/tests/test_furniture_grouping.gd
git commit -m "$(cat <<'EOF'
phase2.5.1: generalise cross-kin redistribution for tabletop items

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 16: Extend cross-kin redistribution for armchair → couch front_u

**Files:**
- Modify: `phase2/tests/test_furniture_grouping.gd`

- [ ] **Step 1: Write the failing test**

Append:

```gdscript
func test_cross_kin_armchair_pulled_into_couch_front_u():
    var funcs = [
        {"canonical": "A.ts::sofa", "bytes": 5000, "called": true},
        {"canonical": "B.ts::a1",   "bytes": 400, "called": true},
        {"canonical": "C.ts::a2",   "bytes": 400, "called": true},
    ]
    var assignment = _build_assignment(funcs, {
        "A.ts::sofa": {"tier": "big",   "item_name": "couch"},
        "B.ts::a1":   {"tier": "small", "item_name": "armchair"},
        "C.ts::a2":   {"tier": "small", "item_name": "armchair"},
    })
    var groups = FurnitureGrouping.group_room(funcs, assignment)
    var composites := []
    for g in groups:
        if g.tier == "composite": composites.append(g)
    # Couch alone has no file-kin satellites → it starts as scatter, then the
    # cross-kin pass pulls both armchairs in.
    assert_eq(composites.size(), 1)
    assert_eq(composites[0].anchor.item_name, "couch")
    var n_armchairs := 0
    for s in composites[0].satellites:
        if s.item_name == "armchair": n_armchairs += 1
    assert_eq(n_armchairs, 2, "both armchairs cross-kin pulled into couch")
```

- [ ] **Step 2: Run test, verify it already passes**

Armchair is in `CROSS_KIN_REDISTRIBUTION_ITEMS` from Task 15. In the redistribution pass, the couch's scatter group (lone anchor) needs to upgrade to composite when free armchairs are available.

The Task 15 code treats a lone couch scatter group as "not a composite; extract eligible satellites" — but the couch itself isn't a satellite here, it's an anchor. The code correctly KEEPS the couch scatter group in `working` (because `g.anchor.item_name == "couch"` is NOT in `CROSS_KIN_REDISTRIBUTION_ITEMS`, so the `if` on line checking `CROSS_KIN_REDISTRIBUTION_ITEMS.has(g.anchor.item_name)` is false). But in Step 2, the code only iterates `working` for groups with `tier == "composite"` — scatter groups are skipped!

So the couch stays as scatter, armchairs don't get pulled. Test FAILs.

Expected: FAIL with "composites.size() expected 1 but was 0".

- [ ] **Step 3: Extend the pass to upgrade scatter anchors into composites**

In `_redistribute_tabletop_items` Step 2, change the loop to consider ALL groups (scatter / cluster / composite) where the anchor is in `_COMPOSITE_SIDE_ALLOC`. If free satellites exist that the anchor can host, upgrade scatter → composite.

Replace the `if g.tier != "composite": continue` check in Step 2 of the pass with:

```gdscript
        # Accept any group whose anchor is a valid composite anchor (has
        # ALLOC entry). Upgrade scatter/cluster to composite when cross-kin
        # pulls satellites in.
        if not _FurnitureLayout._COMPOSITE_SIDE_ALLOC.has(g.anchor.item_name):
            continue
        var was_composite: bool = (g.tier == "composite")
```

At the end of the block, change the upgrade write:

```gdscript
        if updated_sats.size() != g.satellites.size():
            working[gi] = {
                "tier": "composite",
                "kinship": g.kinship,
                "anchor": g.anchor,
                "satellites": updated_sats,
            }
```

This already upgrades to composite regardless of input tier; the new `if` at top now lets scatter groups in.

- [ ] **Step 4: Run tests, verify pass**

Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add phase2/scripts/FurnitureGrouping.gd phase2/tests/test_furniture_grouping.gd
git commit -m "$(cat <<'EOF'
phase2.5.1: cross-kin redistribution upgrades scatter anchors to composites

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 17: Cross-kin redistribution for lone coffee-table (not pulled if own composite)

**Files:**
- Modify: `phase2/tests/test_furniture_grouping.gd`

- [ ] **Step 1: Write the failing tests**

Append:

```gdscript
func test_lone_coffee_table_pulled_into_couch_center_u():
    var funcs = [
        {"canonical": "A.ts::sofa", "bytes": 5000, "called": true},
        {"canonical": "B.ts::ct",   "bytes": 1500, "called": true},
    ]
    var assignment = _build_assignment(funcs, {
        "A.ts::sofa": {"tier": "big", "item_name": "couch"},
        "B.ts::ct":   {"tier": "big", "item_name": "coffee-table"},
    })
    var groups = FurnitureGrouping.group_room(funcs, assignment)
    var composites := []
    for g in groups:
        if g.tier == "composite": composites.append(g)
    # Couch + coffee-table → composite with coffee-table as center_u satellite.
    assert_eq(composites.size(), 1)
    var couch_c := composites[0]
    var ct_found := false
    for s in couch_c.satellites:
        if s.item_name == "coffee-table": ct_found = true
    assert_true(ct_found, "lone coffee-table pulled into couch's composite")

func test_coffee_table_with_own_composite_not_pulled():
    # Coffee-table with its own file-kin plant forms its own composite.
    # Cross-kin pass should NOT steal it for the couch.
    var funcs = [
        {"canonical": "A.ts::sofa", "bytes": 5000, "called": true},
        {"canonical": "B.ts::ct",   "bytes": 1500, "called": true},
        {"canonical": "B.ts::plant","bytes": 100,  "called": true},
    ]
    var assignment = _build_assignment(funcs, {
        "A.ts::sofa":  {"tier": "big",   "item_name": "couch"},
        "B.ts::ct":    {"tier": "big",   "item_name": "coffee-table"},
        "B.ts::plant": {"tier": "small", "item_name": "plant-pot"},
    })
    var groups = FurnitureGrouping.group_room(funcs, assignment)
    var composites := []
    for g in groups:
        if g.tier == "composite": composites.append(g)
    # Expect 2 composites: couch (no satellites) and coffee-table+plant.
    assert_eq(composites.size(), 2)
    var couch_composite: Dictionary = {}
    var ct_composite: Dictionary = {}
    for c in composites:
        if c.anchor.item_name == "couch": couch_composite = c
        if c.anchor.item_name == "coffee-table": ct_composite = c
    assert_false(couch_composite.is_empty())
    assert_false(ct_composite.is_empty())
    # Couch composite has NO coffee-table satellite.
    for s in couch_composite.satellites:
        assert_ne(s.item_name, "coffee-table")
    # Coffee-table composite has the plant.
    var plant_present := false
    for s in ct_composite.satellites:
        if s.item_name == "plant-pot": plant_present = true
    assert_true(plant_present)
```

- [ ] **Step 2: Run tests**

The first test likely PASSES already (coffee-table in `CROSS_KIN_REDISTRIBUTION_ITEMS`). The second may FAIL if the redistribution incorrectly pulls the coffee-table away from its own composite.

Expected: first PASS, second FAIL (if redistribution takes the coffee-table anchor).

- [ ] **Step 3: Refine redistribution to skip anchors with their own satellites**

In `_redistribute_tabletop_items` Step 1 (extracting free items), the current code pulls a lone anchor only when `g.satellites.is_empty()`. But a group where `g.anchor` is a coffee-table AND g is a COMPOSITE (with its own plant satellites) — the code already routes it to `working` unchanged via the first branch.

The subtle case: coffee-table with its own file-kin becomes a COMPOSITE group (Pass 1 of grouping). In Step 1 of redistribution, we see `g.tier == "composite"` and append to `working` as-is. The coffee-table is NOT a free item. Good.

Second test should pass based on this reasoning. If it doesn't, the bug is elsewhere — check whether Pass 1 creates the coffee-table composite correctly first.

If both tests now pass, continue.

If the second test fails, add a guard in Step 1 of redistribution:

```gdscript
        # Lone anchor that's a cross-kin candidate — pull it, BUT skip if
        # the anchor has its own satellites (already a composite).
        if CROSS_KIN_REDISTRIBUTION_ITEMS.has(g.anchor.item_name) and g.satellites.is_empty():
            var key: String = g.anchor.item_name
            if not free_items_by_type.has(key): free_items_by_type[key] = []
            free_items_by_type[key].append(g.anchor)
            continue
```

This guard (already present per Task 15) ensures only empty scatter groups contribute. Composite groups route intact.

- [ ] **Step 4: Run tests, verify both pass**

Expected: both PASS.

- [ ] **Step 5: Commit**

```bash
git add phase2/scripts/FurnitureGrouping.gd phase2/tests/test_furniture_grouping.gd
git commit -m "$(cat <<'EOF'
phase2.5.1: cross-kin redistribution preserves coffee-table's own composite

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

# Phase D — FurniturePlacer.gd (new module)

## Task 18: Create `FurniturePlacer.gd` skeleton + `_mirror_yaw` helper

**Files:**
- Create: `phase2/scripts/FurniturePlacer.gd`
- Create: `phase2/tests/test_furniture_placer.gd`

- [ ] **Step 1: Write the failing test**

Create `phase2/tests/test_furniture_placer.gd`:

```gdscript
extends GutTest

const FurniturePlacer = preload("res://scripts/FurniturePlacer.gd")

func test_mirror_yaw_east_xflip():
    # East (sign_x > 0): X-flip → world_yaw = 360 - local_yaw (mod 360).
    assert_almost_eq(FurniturePlacer._mirror_yaw(0.0, 1), 0.0, 0.001)
    assert_almost_eq(FurniturePlacer._mirror_yaw(90.0, 1), 270.0, 0.001)
    assert_almost_eq(FurniturePlacer._mirror_yaw(180.0, 1), 180.0, 0.001)
    assert_almost_eq(FurniturePlacer._mirror_yaw(270.0, 1), 90.0, 0.001)

func test_mirror_yaw_west_zflip():
    # West (sign_x < 0): Z-flip → world_yaw = 180 - local_yaw (mod 360).
    assert_almost_eq(FurniturePlacer._mirror_yaw(0.0, -1), 180.0, 0.001)
    assert_almost_eq(FurniturePlacer._mirror_yaw(90.0, -1), 90.0, 0.001)
    assert_almost_eq(FurniturePlacer._mirror_yaw(180.0, -1), 0.0, 0.001)
    assert_almost_eq(FurniturePlacer._mirror_yaw(270.0, -1), 270.0, 0.001)
```

- [ ] **Step 2: Run test, verify fail**

Expected: parse error (`FurniturePlacer.gd` doesn't exist).

- [ ] **Step 3: Create the module skeleton**

Create `phase2/scripts/FurniturePlacer.gd`:

```gdscript
# Phase 2.5.1 furniture placer. Pure functions; takes composed FurnitureUnits
# and assigns room-local (root_position, root_yaw, world_footprint) per
# strategy. Strategy dispatch driven by anchor's wall_affinity.
#
# Placement order: wall-huggers → centre-spiral → cluster + scatter.
# Within each tier: bytes desc. Units that fail placement get dropped=true.
extends RefCounted

const _FurnitureLayout = preload("res://scripts/FurnitureLayout.gd")

# -----------------------------------------------------------------------------
# Geometry helpers — used by renderer + placer + tests.
# -----------------------------------------------------------------------------

# Mirror a room-local yaw to world yaw per sign_x.
# East (X-flip, sign_x > 0): world = 360 - local.
# West (Z-flip, sign_x < 0): world = 180 - local.
static func _mirror_yaw(local_yaw: float, sign_x: int) -> float:
    if sign_x > 0:
        return fposmod(360.0 - local_yaw, 360.0)
    else:
        return fposmod(180.0 - local_yaw, 360.0)

# Transform a room-local anchor-centre point to world-anchor-centre per sign_x.
static func _mirror_position(
    room_local_anchor_centre: Vector3,
    sign_x: int,
    hall_edge_x: float,
    z_start: float,
    room_dims: Vector2
) -> Vector3:
    var wx: float
    var wz: float
    if sign_x > 0:
        wx = hall_edge_x + room_dims.x - room_local_anchor_centre.x
        wz = z_start + room_local_anchor_centre.z
    else:
        wx = hall_edge_x - room_dims.x + room_local_anchor_centre.x
        wz = z_start + room_dims.y - room_local_anchor_centre.z
    return Vector3(wx, 0.0, wz)

# -----------------------------------------------------------------------------
# Public entry: place(units, room_dims, obstacles, doorways, tuning)
# -----------------------------------------------------------------------------
static func place(units: Array, room_dims: Vector2, obstacles: Array,
                  doorways: Array, tuning: Dictionary) -> Array:
    push_error("FurniturePlacer.place not yet implemented")
    return units
```

- [ ] **Step 4: Run tests, verify pass**

Expected: both `_mirror_yaw` tests PASS.

- [ ] **Step 5: Commit**

```bash
git add phase2/scripts/FurniturePlacer.gd phase2/tests/test_furniture_placer.gd
git commit -m "$(cat <<'EOF'
phase2.5.1: scaffold FurniturePlacer with _mirror_yaw + _mirror_position helpers

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 19: Scatter strategy

**Files:**
- Modify: `phase2/scripts/FurniturePlacer.gd`
- Modify: `phase2/tests/test_furniture_placer.gd`

- [ ] **Step 1: Write the failing test**

Append to `phase2/tests/test_furniture_placer.gd`:

```gdscript
const FurnitureComposite = preload("res://scripts/FurnitureComposite.gd")

func _synth_member(canonical: String, item_name: String, bytes: int) -> Dictionary:
    return {
        "canonical": canonical, "item_name": item_name, "bytes": bytes,
        "called": true, "family": "", "tier": "small",
        "size_modulation": 1.0, "kin_key": canonical,
    }

func test_scatter_single_unit_placed_in_room():
    var member := _synth_member("foo::a", "side-table", 500)
    var unit := FurnitureComposite.compose_scatter(member, 10.0, {})
    var placed: Array = FurniturePlacer.place(
        [unit], Vector2(10.0, 10.0), [], [], {})
    assert_eq(placed.size(), 1)
    var p: Dictionary = placed[0]
    assert_false(p.dropped)
    assert_eq(p.strategy, "scatter")
    # Position is within the room with wall padding.
    var x: float = p.root_position.x
    var z: float = p.root_position.z
    var fp: Vector2 = p.world_footprint
    assert_true(x - fp.x / 2.0 >= 0.0 and x + fp.x / 2.0 <= 10.0,
        "unit fits within room X")
    assert_true(z - fp.y / 2.0 >= 0.0 and z + fp.y / 2.0 <= 10.0,
        "unit fits within room Z")

func test_scatter_no_overlap_between_units():
    var units: Array = []
    for i in range(3):
        var m := _synth_member("foo::%d" % i, "side-table", 500)
        units.append(FurnitureComposite.compose_scatter(m, 10.0, {}))
    var placed: Array = FurniturePlacer.place(units, Vector2(15.0, 15.0), [], [], {})
    var non_dropped: Array = []
    for p in placed:
        if not p.dropped: non_dropped.append(p)
    # Verify no-overlap between non-dropped units.
    for i in range(non_dropped.size()):
        for j in range(i + 1, non_dropped.size()):
            var a: Dictionary = non_dropped[i]
            var b: Dictionary = non_dropped[j]
            var ax := a.root_position.x - a.world_footprint.x / 2.0
            var az := a.root_position.z - a.world_footprint.y / 2.0
            var aw := a.world_footprint.x
            var ad := a.world_footprint.y
            var bx := b.root_position.x - b.world_footprint.x / 2.0
            var bz := b.root_position.z - b.world_footprint.y / 2.0
            var bw := b.world_footprint.x
            var bd := b.world_footprint.y
            var ox := (ax < bx + bw) and (bx < ax + aw)
            var oz := (az < bz + bd) and (bz < az + ad)
            assert_false(ox and oz, "units %d and %d overlap" % [i, j])
```

- [ ] **Step 2: Run tests, verify fail**

Expected: FAIL (place still stub).

- [ ] **Step 3: Implement scatter strategy + basic place dispatch**

In `phase2/scripts/FurniturePlacer.gd`, replace the `place` stub and add helpers:

```gdscript
const WALL_PADDING: float = 0.2
const ITEM_GAP: float = 0.3
const MAX_RETRIES: int = 32

static func place(units: Array, room_dims: Vector2, obstacles: Array,
                  doorways: Array, tuning: Dictionary) -> Array:
    var placed: Array = []
    var forbidden: Array = []
    forbidden.append_array(obstacles)
    forbidden.append_array(doorways)

    # For now: place all units via scatter. Wall-hugger / centre-spiral
    # strategies added in subsequent tasks.
    var sorted_units: Array = units.duplicate()
    sorted_units.sort_custom(func(a, b):
        var ba: int = 0
        for m in a.members: ba += int(m.bytes)
        var bb: int = 0
        for m in b.members: bb += int(m.bytes)
        return ba > bb
    )

    for u in sorted_units:
        var p: Dictionary = _place_scatter(u, room_dims, forbidden, placed)
        placed.append(p)

    return placed

# Scatter: hash-driven (x, z) with WALL_PADDING, random yaw_idx, retry on collision.
# The unit's root_yaw is hash-picked; world_footprint derived from bbox after yaw.
static func _place_scatter(unit: Dictionary, room_dims: Vector2,
                            forbidden: Array, already_placed: Array) -> Dictionary:
    var out: Dictionary = unit.duplicate(true)
    var anchor_canonical: String = unit.members[0].canonical
    var seeds: Array = _FurnitureLayout._seeds_from_canonical(anchor_canonical)
    var x_seed: float = seeds[0]
    var z_seed: float = seeds[1]
    var yaw_seed: float = seeds[2]
    var yaw_idx: int = int(floor(yaw_seed * 4.0))
    var yaw: float = float(yaw_idx) * 90.0

    var bbox_x: float = unit.bbox.x
    var bbox_z: float = unit.bbox.y
    var fp_x: float = bbox_x if yaw_idx % 2 == 0 else bbox_z
    var fp_z: float = bbox_z if yaw_idx % 2 == 0 else bbox_x

    var min_x: float = WALL_PADDING + fp_x / 2.0
    var max_x: float = room_dims.x - WALL_PADDING - fp_x / 2.0
    var min_z: float = WALL_PADDING + fp_z / 2.0
    var max_z: float = room_dims.y - WALL_PADDING - fp_z / 2.0
    if min_x > max_x or min_z > max_z:
        out.dropped = true
        out.strategy = "scatter"
        return out

    for retry in range(MAX_RETRIES):
        var cx: float = min_x + x_seed * (max_x - min_x)
        var cz: float = min_z + z_seed * (max_z - min_z)
        if not _collides(cx, cz, fp_x, fp_z, already_placed, forbidden):
            out.root_position = Vector3(cx, 0.0, cz)
            out.root_yaw = yaw
            out.world_footprint = Vector2(fp_x, fp_z)
            out.strategy = "scatter"
            out.dropped = false
            return out
        var r = _FurnitureLayout._retry_seeds(x_seed, z_seed, retry)
        x_seed = r[0]; z_seed = r[1]

    out.dropped = true
    out.strategy = "scatter"
    return out

# Collision check. A unit's centre + footprint vs. already-placed unit centres,
# plus forbidden Rect2 obstacles (whose position is a corner).
static func _collides(cx: float, cz: float, fp_x: float, fp_z: float,
                      placed: Array, forbidden: Array) -> bool:
    var ax: float = cx - fp_x / 2.0
    var az: float = cz - fp_z / 2.0
    var aw: float = fp_x + ITEM_GAP
    var ad: float = fp_z + ITEM_GAP
    for p in placed:
        if p.get("dropped", false): continue
        var bx: float = p.root_position.x - p.world_footprint.x / 2.0
        var bz: float = p.root_position.z - p.world_footprint.y / 2.0
        var bw: float = p.world_footprint.x + ITEM_GAP
        var bd: float = p.world_footprint.y + ITEM_GAP
        if (ax < bx + bw) and (bx < ax + aw) and (az < bz + bd) and (bz < az + ad):
            return true
    for rect in forbidden:
        var rx1: float = rect.position.x
        var rz1: float = rect.position.y
        var rx2: float = rx1 + rect.size.x
        var rz2: float = rz1 + rect.size.y
        if (ax < rx2) and (rx1 < ax + fp_x) and (az < rz2) and (rz1 < az + fp_z):
            return true
    return false
```

- [ ] **Step 4: Run tests, verify pass**

Expected: both new tests PASS.

- [ ] **Step 5: Commit**

```bash
git add phase2/scripts/FurniturePlacer.gd phase2/tests/test_furniture_placer.gd
git commit -m "$(cat <<'EOF'
phase2.5.1: FurniturePlacer scatter strategy

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 20: WallHugger strategy (outer wall first, short walls fallback)

**Files:**
- Modify: `phase2/scripts/FurniturePlacer.gd`
- Modify: `phase2/tests/test_furniture_placer.gd`

- [ ] **Step 1: Write the failing test**

Append:

```gdscript
func _synth_wall_unit(item_name: String) -> Dictionary:
    var member := _synth_member("kin::%s" % item_name, item_name, 5000)
    member.tier = "big"
    member.family = "Sleeping" if item_name.ends_with("-bed") else "Storage"
    return FurnitureComposite.compose_scatter(member, 10.0, {})

func test_wall_hugger_outer_wall_first():
    # A wardrobe is wall_affinity "wall". It should flush against room-local x=0.
    var unit := _synth_wall_unit("wardrobe")
    var placed: Array = FurniturePlacer.place(
        [unit], Vector2(20.0, 20.0), [], [], {})
    assert_eq(placed.size(), 1)
    var p: Dictionary = placed[0]
    assert_eq(p.strategy, "wall-hugger")
    # Wall-hugger on outer wall → root_yaw = 90.
    assert_almost_eq(p.root_yaw, 90.0, 0.01)
    # Anchor back flush to x=0. Anchor centre at x=anchor.d/2 (post-rotation).
    var anchor_m: Dictionary = p.members[0]
    assert_almost_eq(p.root_position.x, anchor_m.dims.z / 2.0, 0.01,
        "wall-hugger anchor centre at anchor.z/2 room-local")

func test_wall_hugger_two_units_second_takes_short_wall():
    var u1 := _synth_wall_unit("wardrobe")
    var u2 := _synth_wall_unit("dresser")
    # Give each unit a dominant-enough bbox that neither fits on the outer wall
    # at the same z-range. With a 20x20 room, both have bbox roughly 2x3 units
    # after rotation — plenty of outer wall room for both actually. To force
    # short-wall fallback we need to narrow the room. Use a 6x20 room.
    var placed: Array = FurniturePlacer.place(
        [u1, u2], Vector2(6.0, 20.0), [], [], {})
    # Both should still place somewhere; at least one of them should be on a
    # wall (outer x=0 or short walls z=0 or z=z_width).
    var wall_hugger_count := 0
    for p in placed:
        if p.strategy == "wall-hugger": wall_hugger_count += 1
    assert_true(wall_hugger_count >= 1,
        "at least one unit placed via wall-hugger strategy")
```

- [ ] **Step 2: Run tests, verify fail**

Expected: FAIL (wall-hugger strategy not yet implemented).

- [ ] **Step 3: Implement wall-hugger + update place() dispatch**

In `phase2/scripts/FurniturePlacer.gd`, add:

```gdscript
# Wall-hugger: anchor's back (composite-local -Z) flush to chosen wall.
# Outer (x=0) preferred; falls through to short walls (z=0, z=z_width).
# On full failure: scatter; if scatter also fails: dropped=true.
static func _place_wall_hugger(unit: Dictionary, room_dims: Vector2,
                                forbidden: Array, already_placed: Array) -> Dictionary:
    var out: Dictionary = unit.duplicate(true)
    var anchor_m: Dictionary = unit.members[0]
    var anchor_canonical: String = anchor_m.canonical
    var anchor_dims: Vector3 = anchor_m.dims

    var seeds: Array = _FurnitureLayout._seeds_from_canonical(anchor_canonical)
    var z_hash: float = seeds[1]
    var x_hash: float = seeds[0]

    # Try outer wall (x=0), then z=0, then z=z_width.
    var candidates := [
        {"wall": "outer", "yaw": 90.0},
        {"wall": "z0",    "yaw": 0.0},
        {"wall": "z1",    "yaw": 180.0},
    ]
    for cand in candidates:
        var yaw: float = cand.yaw
        # Axis-aligned footprint after yaw.
        var fp_x: float
        var fp_z: float
        if int(yaw) % 180 == 0:
            fp_x = unit.bbox.x; fp_z = unit.bbox.y
        else:
            fp_x = unit.bbox.y; fp_z = unit.bbox.x

        # Anchor centre position depending on wall.
        var cx: float; var cz: float
        match cand.wall:
            "outer":
                cx = anchor_dims.z / 2.0  # back of anchor flush to x=0
                var min_cz := WALL_PADDING + fp_z / 2.0
                var max_cz := room_dims.y - WALL_PADDING - fp_z / 2.0
                if min_cz > max_cz: continue
                cz = min_cz + z_hash * (max_cz - min_cz)
            "z0":
                cz = anchor_dims.z / 2.0
                var min_cx := WALL_PADDING + fp_x / 2.0
                var max_cx := room_dims.x - WALL_PADDING - fp_x / 2.0
                if min_cx > max_cx: continue
                cx = min_cx + x_hash * (max_cx - min_cx)
            "z1":
                cz = room_dims.y - anchor_dims.z / 2.0
                var min_cx2 := WALL_PADDING + fp_x / 2.0
                var max_cx2 := room_dims.x - WALL_PADDING - fp_x / 2.0
                if min_cx2 > max_cx2: continue
                cx = min_cx2 + x_hash * (max_cx2 - min_cx2)
        if not _collides(cx, cz, fp_x, fp_z, already_placed, forbidden):
            out.root_position = Vector3(cx, 0.0, cz)
            out.root_yaw = yaw
            out.world_footprint = Vector2(fp_x, fp_z)
            out.strategy = "wall-hugger"
            out.dropped = false
            return out

    # All walls exhausted — fall through to scatter.
    var scatter_out: Dictionary = _place_scatter(unit, room_dims, forbidden, already_placed)
    scatter_out.strategy = "wall-hugger"  # mark origin
    return scatter_out
```

Update `place` to dispatch by strategy. Replace the scatter-all loop with:

```gdscript
static func place(units: Array, room_dims: Vector2, obstacles: Array,
                  doorways: Array, tuning: Dictionary) -> Array:
    var forbidden: Array = []
    forbidden.append_array(obstacles)
    forbidden.append_array(doorways)

    # Classify each unit by anchor's wall_affinity.
    var wall_units: Array = []
    var other_units: Array = []
    for u in units:
        var aff: String = _FurnitureLayout._WALL_AFFINITY.get(u.members[0].item_name, "any")
        match aff:
            "wall":   wall_units.append(u)
            _:        other_units.append(u)  # center + any → scatter for now

    # Bytes-desc sort within each tier.
    var by_bytes = func(a, b):
        var ba: int = 0
        for m in a.members: ba += int(m.bytes)
        var bb: int = 0
        for m in b.members: bb += int(m.bytes)
        return ba > bb
    wall_units.sort_custom(by_bytes)
    other_units.sort_custom(by_bytes)

    var placed: Array = []
    for u in wall_units:
        placed.append(_place_wall_hugger(u, room_dims, forbidden, placed))
    for u in other_units:
        placed.append(_place_scatter(u, room_dims, forbidden, placed))

    return placed
```

- [ ] **Step 4: Run tests, verify pass**

Expected: new tests + earlier tests PASS.

- [ ] **Step 5: Commit**

```bash
git add phase2/scripts/FurniturePlacer.gd phase2/tests/test_furniture_placer.gd
git commit -m "$(cat <<'EOF'
phase2.5.1: FurniturePlacer wall-hugger strategy (outer + short-wall fallback)

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 21: CentreSpiral strategy

**Files:**
- Modify: `phase2/scripts/FurniturePlacer.gd`
- Modify: `phase2/tests/test_furniture_placer.gd`

- [ ] **Step 1: Write the failing test**

Append:

```gdscript
func _synth_center_unit(canonical: String) -> Dictionary:
    var member := _synth_member(canonical, "dinner-table", 5000)
    member.tier = "big"
    member.family = "Surface"
    return FurnitureComposite.compose_scatter(member, 10.0, {})

func test_center_spiral_single_unit_near_room_centre():
    var unit := _synth_center_unit("A.ts::tbl")
    var placed: Array = FurniturePlacer.place(
        [unit], Vector2(20.0, 20.0), [], [], {})
    assert_eq(placed.size(), 1)
    var p: Dictionary = placed[0]
    assert_eq(p.strategy, "centre-spiral")
    # i=0 → r=0 → at centre.
    assert_almost_eq(p.root_position.x, 10.0, 0.5)
    assert_almost_eq(p.root_position.z, 10.0, 0.5)

func test_center_spiral_multi_unit_distributed():
    var units: Array = []
    for i in range(3):
        units.append(_synth_center_unit("A.ts::tbl%d" % i))
    var placed: Array = FurniturePlacer.place(
        [units[0], units[1], units[2]], Vector2(30.0, 30.0), [], [], {})
    # All three placed, none dropped, none at exactly the same point.
    var positions := []
    for p in placed:
        assert_false(p.dropped)
        assert_eq(p.strategy, "centre-spiral")
        positions.append(Vector2(p.root_position.x, p.root_position.z))
    assert_true(positions[0].distance_to(positions[1]) > 0.5)
    assert_true(positions[0].distance_to(positions[2]) > 0.5)
    assert_true(positions[1].distance_to(positions[2]) > 0.5)
```

- [ ] **Step 2: Run tests, verify fail**

Expected: FAIL — centre-seekers currently fall through scatter.

- [ ] **Step 3: Implement CentreSpiral + wire into dispatch**

Add to `phase2/scripts/FurniturePlacer.gd`:

```gdscript
const DEFAULT_CENTRE_SPIRAL_STEP: float = 2.0
const DEFAULT_SPIRAL_RETRY_STEP: float = 1.0
const GOLDEN_ANGLE_DEG: float = 137.5077640500378  # 360° × (1 − 1/φ)

static func _place_centre_spiral(
    unit: Dictionary, spiral_index: int, room_dims: Vector2,
    forbidden: Array, already_placed: Array, tuning: Dictionary
) -> Dictionary:
    var out: Dictionary = unit.duplicate(true)
    var anchor_canonical: String = unit.members[0].canonical
    var seeds: Array = _FurnitureLayout._seeds_from_canonical(anchor_canonical)
    var yaw_seed: float = seeds[2]
    var yaw_idx: int = int(floor(yaw_seed * 4.0))
    var yaw: float = float(yaw_idx) * 90.0

    var bbox_x: float = unit.bbox.x
    var bbox_z: float = unit.bbox.y
    var fp_x: float = bbox_x if yaw_idx % 2 == 0 else bbox_z
    var fp_z: float = bbox_z if yaw_idx % 2 == 0 else bbox_x

    var room_centre := Vector2(room_dims.x / 2.0, room_dims.y / 2.0)
    var step: float = float(tuning.get("centre_spiral_step", DEFAULT_CENTRE_SPIRAL_STEP))
    var retry_step: float = float(tuning.get("spiral_retry_step", DEFAULT_SPIRAL_RETRY_STEP))

    var r: float = step * sqrt(float(spiral_index))
    var theta_deg: float = float(spiral_index) * GOLDEN_ANGLE_DEG
    var theta_rad: float = deg_to_rad(theta_deg)

    for retry in range(MAX_RETRIES):
        var cx: float = room_centre.x + r * cos(theta_rad)
        var cz: float = room_centre.y + r * sin(theta_rad)
        # Clamp to room bounds.
        var min_cx: float = WALL_PADDING + fp_x / 2.0
        var max_cx: float = room_dims.x - WALL_PADDING - fp_x / 2.0
        var min_cz: float = WALL_PADDING + fp_z / 2.0
        var max_cz: float = room_dims.y - WALL_PADDING - fp_z / 2.0
        cx = clamp(cx, min_cx, max_cx)
        cz = clamp(cz, min_cz, max_cz)
        if not _collides(cx, cz, fp_x, fp_z, already_placed, forbidden):
            out.root_position = Vector3(cx, 0.0, cz)
            out.root_yaw = yaw
            out.world_footprint = Vector2(fp_x, fp_z)
            out.strategy = "centre-spiral"
            out.dropped = false
            return out
        r += retry_step

    # Spiral exhausted — scatter fallback.
    var s_out: Dictionary = _place_scatter(unit, room_dims, forbidden, already_placed)
    s_out.strategy = "centre-spiral"
    return s_out
```

Update `place()` dispatch to bucket centre-seekers separately:

```gdscript
static func place(units: Array, room_dims: Vector2, obstacles: Array,
                  doorways: Array, tuning: Dictionary) -> Array:
    var forbidden: Array = []
    forbidden.append_array(obstacles)
    forbidden.append_array(doorways)

    var wall_units: Array = []
    var center_units: Array = []
    var other_units: Array = []
    for u in units:
        var aff: String = _FurnitureLayout._WALL_AFFINITY.get(u.members[0].item_name, "any")
        match aff:
            "wall":   wall_units.append(u)
            "center": center_units.append(u)
            _:        other_units.append(u)

    var by_bytes = func(a, b):
        var ba: int = 0
        for m in a.members: ba += int(m.bytes)
        var bb: int = 0
        for m in b.members: bb += int(m.bytes)
        return ba > bb
    wall_units.sort_custom(by_bytes)
    center_units.sort_custom(by_bytes)
    other_units.sort_custom(by_bytes)

    var placed: Array = []
    for u in wall_units:
        placed.append(_place_wall_hugger(u, room_dims, forbidden, placed))
    for i in range(center_units.size()):
        placed.append(_place_centre_spiral(center_units[i], i, room_dims, forbidden, placed, tuning))
    for u in other_units:
        placed.append(_place_scatter(u, room_dims, forbidden, placed))

    return placed
```

- [ ] **Step 4: Run tests, verify pass**

Expected: new tests + earlier tests PASS.

- [ ] **Step 5: Commit**

```bash
git add phase2/scripts/FurniturePlacer.gd phase2/tests/test_furniture_placer.gd
git commit -m "$(cat <<'EOF'
phase2.5.1: FurniturePlacer centre-spiral strategy (golden-angle distribution)

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

# Phase E — FurnitureLayout as thin orchestrator

## Task 22: Rewrite `FurnitureLayout.layout_room` as orchestrator (and delete old code)

**Files:**
- Modify: `phase2/scripts/FurnitureLayout.gd` (major rewrite)
- Modify: `phase2/tests/test_furniture_layout.gd` (update test assertions to unit shape)

- [ ] **Step 1: Update test expectations to unit shape**

Replace every test in `phase2/tests/test_furniture_layout.gd` that asserts on `entry.position` / `entry.yaw` / `entry.dims` / `entry.footprint` to assert on unit shape instead. Focused edit — below is a guide. The helper `_layout_via_assignment` already returns the layout output; now it's `Array[FurnitureUnit]`.

For each test, translate:
- `entries.size() == N` → `units.size() == N_units; sum of members across units == N`. For single-function scatter tests, `units.size() == N` (each function = own unit).
- `entries[i].position` → `units[i].root_position` (anchor centre world-room-local).
- `entries[i].yaw` → `units[i].root_yaw`.
- `entries[i].dims` → `units[i].members[0].dims` (anchor dims).
- `entries[i].footprint` → `units[i].world_footprint`.

Example migration for `test_layout_single_function_in_bounds`:

```gdscript
func test_layout_single_function_in_bounds():
    var funcs = [{"canonical": "foo::a", "bytes": 100, "called": true}]
    var room = {
        "functions": funcs,
        "z_width": 10.0, "x_depth": 10.0,
    }
    var assignment = _build_assignment(funcs, {"foo::a": {"tier": "small", "item_name": "side-table"}})
    var units = _layout_via_assignment(room, 10.0, assignment, [Rect2(0, 0, 2.0, 10.0)], 8.0)
    assert_eq(units.size(), 1)
    var u = units[0]
    assert_true(u.has("root_position"))
    assert_true(u.has("root_yaw"))
    assert_true(u.has("world_footprint"))
    assert_eq(u.members.size(), 1)
    var m = u.members[0]
    assert_true(m.has("canonical"))
    assert_true(m.has("dims"))
    assert_true(m.has("called"))
```

Similarly port `test_layout_no_overlap`, `test_layout_deterministic`, and `test_layout_uses_empty_corners_behind_shallow_boxes`. Delete `test_plants_attract_to_tables` entirely — the attract post-pass no longer exists; a plant function without file-kin composite now scatters on the floor. Replace with a new test `test_plant_without_composite_scatters_on_floor` asserting the plant is a 1-member unit with vertical "floor":

```gdscript
func test_plant_without_composite_scatters_on_floor():
    var funcs = [{"canonical": "A.ts::plant", "bytes": 100, "called": true}]
    var room = {"functions": funcs, "z_width": 10.0, "x_depth": 10.0}
    var assignment = _build_assignment(funcs, {
        "A.ts::plant": {"tier": "small", "item_name": "plant-pot"},
    })
    var units = _layout_via_assignment(room, 10.0, assignment, [], 8.0)
    assert_eq(units.size(), 1)
    assert_eq(units[0].members.size(), 1)
    assert_eq(units[0].members[0].vertical, "floor",
        "standalone plant scatters on floor, not on a tabletop")
```

- [ ] **Step 2: Run tests, verify they fail against the old layout output**

Expected: all the updated tests FAIL (old `layout_room` still returns `Array[Entry]`).

- [ ] **Step 3: Rewrite `FurnitureLayout.layout_room` as an orchestrator**

In `phase2/scripts/FurnitureLayout.gd`:

1. Delete the old `layout_room` body and all helpers: `_place_composite`, `_place_cluster`, `_place_scatter`, `_place_plant`, `_place_cluster_satellite`, `_composite_satellite_positions`, `_rotate_footprint_local`, `_satellites_with_dims`, `_composite_satellite_capacities`, `_composite_chair_reserve`. Also delete `TABLETOP_ITEMS`, `_is_tabletop_item`. Keep `compute_calibration`, `WALL_PADDING`, `ITEM_GAP`, `MAX_RETRIES`, `CHAIR_MARGIN`, `ASPECTS`, `_COMPOSITE_SIDE_ALLOC`, `_WALL_AFFINITY`, `compute_dims_tiered`, `_seeds_from_canonical`, `_retry_seeds`, `_rect_collides`.

2. Add new orchestrator:

```gdscript
const _FurnitureComposite = preload("res://scripts/FurnitureComposite.gd")
const _FurniturePlacer = preload("res://scripts/FurniturePlacer.gd")

# layout_room — thin orchestrator.
# group → compose → place → return Array[FurnitureUnit].
# Consumers read units directly; the renderer iterates and builds Node3D subtrees.
static func layout_room(
    groups: Array,
    bpv: float,
    box_obstacles: Array,
    room_h: float,
    doorways: Array = [],
    room_dims: Vector2 = Vector2.ZERO,
    tuning: Dictionary = {}
) -> Array:
    if groups.is_empty():
        return []
    assert(room_dims.x > 0.0 and room_dims.y > 0.0,
        "room_dims must be positive")

    # Compose each group into a FurnitureUnit.
    var units: Array = []
    for g in groups:
        match g.tier:
            "composite":
                units.append(_FurnitureComposite.compose_composite(g, bpv, tuning))
            "cluster":
                units.append(_FurnitureComposite.compose_cluster(g, bpv, tuning))
            _:  # scatter
                units.append(_FurnitureComposite.compose_scatter(g.anchor, bpv, tuning))

    # Cap each unit's member heights to room_h - 0.4 (same clamp as pre-refactor).
    for u in units:
        for m in u.members:
            if m.dims.y > room_h - 0.4:
                var new_h := room_h - 0.4
                var ratio := new_h / m.dims.y
                var factor := 1.0 / sqrt(max(ratio, 0.001))
                m.dims = Vector3(m.dims.x * factor, new_h, m.dims.z * factor)

    # Place units in room via strategy dispatch.
    return _FurniturePlacer.place(units, room_dims, box_obstacles, doorways, tuning)
```

- [ ] **Step 4: Run tests, verify pass**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
  -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit 2>&1 | tail -30
```

Expected: all tests PASS. The renderer may still break until Task 23; smoke test via headless runs would error. That's fine — we're tracking test pass, not headless renderer smoke.

- [ ] **Step 5: Commit**

```bash
git add phase2/scripts/FurnitureLayout.gd phase2/tests/test_furniture_layout.gd
git commit -m "$(cat <<'EOF'
phase2.5.1: FurnitureLayout becomes thin orchestrator over composite + placer

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

# Phase F — PalaceRenderer rewrite

## Task 23: Rewrite `_populate_room_furniture` to iterate units + build Node3D subtrees

**Files:**
- Modify: `phase2/scripts/PalaceRenderer.gd` (rewrite `_populate_room_furniture`, lines ~805-928)

- [ ] **Step 1: Look up current line range**

```bash
grep -n "_populate_room_furniture" phase2/scripts/PalaceRenderer.gd
```

Confirm the function spans roughly lines 805-928. Note the start and end precisely for the next step.

- [ ] **Step 2: Replace the function**

Replace `_populate_room_furniture` with:

```gdscript
# Populates the room with furniture via FurnitureLayout's Array[FurnitureUnit]
# output. One Node3D pivot per unit, member children inherit local transform.
# The world mirror applies ONCE per unit root, never per member — per-entry
# yaw correction and the pre-pass are deleted.
func _populate_room_furniture(
    room: Dictionary,
    hall_edge_x: float,
    sign_x: int,
    z_start: float,
    box_obstacles: Array
) -> void:
    if room.get("functions", []).is_empty():
        return

    var doorways: Array = []
    if _door_clear_depth > 0.0:
        var door_z_local: float = float(room.z_width) * DOOR_STAGGER
        var door_half: float = DOOR_W / 2.0 + DOOR_CLEAR_MARGIN
        doorways.append(Rect2(
            float(room.x_depth) - _door_clear_depth,
            door_z_local - door_half,
            _door_clear_depth,
            door_half * 2.0,
        ))

    var groups: Array = _FurnitureGrouping.group_room(room.get("functions", []), _furniture_assignment)
    if not _composite_enable:
        # Same cluster-override as before — treat composites as clusters when
        # the HUD checkbox disables them.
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

    var room_dims := Vector2(float(room.x_depth), float(room.z_width))
    var tuning: Dictionary = {
        "cluster_bias_strength":       _cluster_bias_strength,
        "cluster_bias_radius_factor":  _cluster_bias_radius_factor,
        "small_tier_size_variation":   _small_tier_size_variation,
        # New HUD knobs (plumbed in later if needed).
        "front_u_gap":                 _front_u_gap,
        "center_u_gap":                _center_u_gap,
        "centre_spiral_step":          _centre_spiral_step,
        "spiral_retry_step":           _spiral_retry_step,
    }

    var units: Array = _FurnitureLayout.layout_room(
        groups, _furniture_bpv, box_obstacles, ROOM_H, doorways, room_dims, tuning)

    for unit in units:
        if unit.get("dropped", false): continue

        var world_pos: Vector3 = _FurniturePlacer._mirror_position(
            unit.root_position, sign_x, hall_edge_x, z_start, room_dims)
        var world_yaw: float = _FurniturePlacer._mirror_yaw(unit.root_yaw, sign_x)

        var parent := Node3D.new()
        parent.name = "FurnitureUnit"
        parent.position = Vector3(world_pos.x, 0.005, world_pos.z)
        parent.rotation_degrees = Vector3(0, world_yaw, 0)
        _palace_root.add_child(parent)

        for m in unit.members:
            var traits: Dictionary = _FurnitureTraits.traits_for(
                m.canonical, m.item_name, bool(m.called))
            var mesh: Node3D = _FurnitureMesh.build(
                m.item_name, m.dims, traits, _furniture_label_scale)
            mesh.position = Vector3(-m.dims.x / 2.0, 0.0, -m.dims.z / 2.0)

            var child := Node3D.new()
            child.name = m.item_name
            child.position = m.local_offset
            child.rotation_degrees = Vector3(0, m.local_yaw, 0)
            child.add_child(mesh)
            parent.add_child(child)
```

- [ ] **Step 3: Add the required preloads and HUD variables**

At the top of `phase2/scripts/PalaceRenderer.gd` (near existing preloads), add:

```gdscript
const _FurniturePlacer = preload("res://scripts/FurniturePlacer.gd")
```

Add HUD-knob class variables near existing ones (search for `_cluster_bias_strength` and group them):

```gdscript
var _front_u_gap: float = 0.5
var _center_u_gap: float = 0.3
var _centre_spiral_step: float = 2.0
var _spiral_retry_step: float = 1.0
```

- [ ] **Step 4: Run headless smoke + full GUT suite**

```bash
# Full tests — should all still pass.
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
  -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit 2>&1 | tail -20

# Headless smoke — loads a scene, rebuilds, exits. Should not error.
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 --quit-after 3 2>&1 | tail -20
```

Expected: tests green; smoke exits with "Exiting..." and no script errors.

- [ ] **Step 5: Commit**

```bash
git add phase2/scripts/PalaceRenderer.gd
git commit -m "$(cat <<'EOF'
phase2.5.1: renderer iterates FurnitureUnits; one transform per unit root

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

# Phase G — Smoke and calibration

## Task 24: Visual smoke against cardano + opnet corpora + HUD calibration

**Files:** Visual check only. No code changes unless calibration requires knob-default updates.

- [ ] **Step 1: Regenerate the scenes with current analyzer**

```bash
cd /home/mwaddip/projects/codepalace/analyzers/ts
npm run --silent analyze -- /home/mwaddip/projects/blockhost/blockhost-engine-cardano \
  > /home/mwaddip/projects/codepalace/phase2/data/cardano-scene.json
npm run --silent analyze -- /home/mwaddip/projects/blockhost/blockhost-engine-opnet \
  > /home/mwaddip/projects/codepalace/phase2/data/opnet-scene.json
cd /home/mwaddip/projects/codepalace
```

- [ ] **Step 2: Open the renderer in the editor (not headless)**

User runs Godot with hot-reload; don't ask them to restart. Confirm with user that the scene loads, both corpora render, and walk-through reads correctly. Areas to inspect:

- **Composite rooms** — desk+chair, dining sets, beds with nightstands, couch+side-table/mag-stack. Chairs face the table consistently regardless of east/west hallway side.
- **U-set composites** — any couch rooms. Armchairs flank on front_u; optional coffee-table centred; optional plant on the coffee-table.
- **Wall-huggers** — wardrobes, desks, beds against outer walls with back to wall.
- **Centre-seekers** — dinner-tables, regular-tables, palace-long-tables spaced out (no clumping at centre).
- **Plants/vases/stacks** — present on tables and surfaces via composites or nested tabletop; standalone plant functions scatter on the floor (no attract).
- **Lamps** — always floor-standing (no longer on beds/nightstands).

- [ ] **Step 3: Tune defaults if needed**

If `centre_spiral_step`, `spiral_retry_step`, `front_u_gap`, or `center_u_gap` need visual adjustment, iterate via HUD sliders. When a sweet-spot is found, update the defaults in source:

- `_WALL_HUGGER_*` constants in `FurniturePlacer.gd`
- `DEFAULT_CENTRE_SPIRAL_STEP` / `DEFAULT_SPIRAL_RETRY_STEP` in `FurniturePlacer.gd`
- `DEFAULT_FRONT_U_GAP` / `DEFAULT_CENTER_U_GAP` in `FurnitureComposite.gd`

Preserve existing 0.35 / 0.11 / 2.0 / 1.45 / 1.45 / 10 sweet-spot defaults from earlier calibration unless they visibly need revisiting.

- [ ] **Step 4: Final commit (if any defaults updated or scene.jsons changed)**

```bash
git add phase2/data/cardano-scene.json phase2/data/opnet-scene.json
git add phase2/scripts/FurnitureComposite.gd phase2/scripts/FurniturePlacer.gd
git commit -m "$(cat <<'EOF'
phase2.5.1: regenerate scenes + tune composite-unit refactor defaults

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Summary of changes by the end

- **New modules:** `FurnitureComposite.gd`, `FurniturePlacer.gd`, with contracts + ~30 test cases.
- **Major rewrite:** `FurnitureLayout.gd` becomes a thin orchestrator; `PalaceRenderer._populate_room_furniture` iterates units with one transform per unit root.
- **Extended:** `FurnitureGrouping.gd` cross-kin redistribution covers plant-pot / vase / book-stack / magazine-stack / armchair / lone-coffee-table.
- **Config:** `_COMPOSITE_SIDE_ALLOC` drops lamp slots from beds, adds `front_u` + `center_u` to couch. `HOST_WHITELIST` + `CAPACITY` drop lamp entries, add armchair + coffee-table as couch satellites. New `_WALL_AFFINITY` dict.
- **Deleted:** `_place_composite`, `_place_cluster`, `_place_scatter`, `_place_plant`, `_place_cluster_satellite`, `_composite_satellite_positions` (room-coord version), `_rotate_footprint_local`, `_satellites_with_dims`, `_composite_satellite_capacities`, `_composite_chair_reserve`, `TABLETOP_ITEMS`, `_is_tabletop_item`. Renderer pre-pass + per-entry yaw correction + `look_at` block all gone.
- **Yaw mirror:** `_mirror_yaw(local, sign_x)` — per-axis formula (360−y east, 180−y west) applied **once** per unit root. Children inherit via Godot's scene tree.

Tests: +~30–40 GUT cases across new test files plus ~8 new cross-kin cases in grouping. Total GUT count moves from 209 → ~250.
