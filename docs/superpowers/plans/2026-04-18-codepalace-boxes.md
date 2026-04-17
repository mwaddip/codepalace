# CodePalace Boxes Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Render `room.deps[]` from scene.json v1 as physical boxes against the back wall of each room in the phase-2 Godot renderer, with sealed-vs-open visuals and no-overflow calibration.

**Architecture:** Three new pure-function units (BoxTraits, calibration pass, layout pass) drive a fourth rendering unit (BoxMesh) that builds Godot meshes. Existing `PalaceRenderer.gd` orchestrates the new units in its rebuild pipeline. Calibration anchors on the densest-dep room (max `Σ dep.bytes / room_volume`) with a HUD-tunable `fill_factor` so no box ever overflows its room. SHA-256 trait slots are ported from the TS analyzer for cross-frontend visual parity.

**Tech Stack:** GDScript, Godot 4.3 (`HashingContext` for SHA-256, `BoxMesh`/`Label3D` for primitives), GUT for headless unit tests, existing `phase2/data/cardano-scene.json` as the live calibration corpus.

**Spec:** `docs/superpowers/specs/2026-04-18-codepalace-boxes-design.md` (companion design doc with full DbC contracts).

---

## File structure

**New files:**

| Path | Responsibility |
|---|---|
| `phase2/scripts/BoxTraits.gd` | SHA-256 hash → 8 trait slots; palette tables for slots 1–7; `traits_for(dep_id, sealed)` returns palette-resolved traits with sealed override. Pure functions, no scene state. |
| `phase2/scripts/BoxLayout.gd` | `compute_calibration(rooms, fill_factor) → bpv` (Unit A) and `layout_room(room, bpv, sign_x) → Array[BoxLayout]` (Unit B). Pure functions. |
| `phase2/scripts/BoxMesh.gd` | `build(dims, traits, label) → Node3D`. Visual primitive — open-box vs sealed-crate variants, front-face Label3D. |
| `phase2/tests/test_box_traits.gd` | GUT tests for BoxTraits (hash parity with TS, slot extraction, palette resolution, sealed override). |
| `phase2/tests/test_box_calibration.gd` | GUT tests for `BoxLayout.compute_calibration`. |
| `phase2/tests/test_box_layout.gd` | GUT tests for `BoxLayout.layout_room`. |
| `phase2/tests/.gitkeep` | Mirrors phase 1 convention. |
| `phase2/.gitignore` | Mirror of `phase1/.gitignore` so the GUT addon and tests stay tracked but Godot caches don't. |
| `phase2/addons/gut/` | GUT framework, copied from `phase1/addons/gut/`. |

**Modified files:**

| Path | Change |
|---|---|
| `phase2/scripts/PalaceRenderer.gd` | Add `_compute_box_calibration()` orchestration call in `_rebuild_palace()`; extend `_collect_rooms_recursive` to retain `deps` per room; add `_populate_room_boxes(room, hall_edge_x, sign_x, z_start)` called from `_build_side`; add `fill_factor` HUD slider with rebuild callback; reserve `var _box_bpv: float`. |

**Untouched (verify before submitting):**

- `analyzers/ts/` — no changes. `used_exports`/`total_exports` stay null.
- `phase2/data/cardano-scene.json` — no changes.
- `phase1/` — frozen; no changes.

---

## Task 1: Add GUT testing framework to phase 2

**Files:**
- Copy: `phase1/addons/gut/` → `phase2/addons/gut/`
- Create: `phase2/.gitignore`
- Create: `phase2/tests/.gitkeep`

**Why:** Phase 2 currently has no test infrastructure. The next several tasks rely on TDD; this gates them.

- [ ] **Step 1: Copy the GUT addon from phase 1 to phase 2**

```bash
cp -r /home/mwaddip/projects/codepalace/phase1/addons /home/mwaddip/projects/codepalace/phase2/addons
```

- [ ] **Step 2: Create the tests directory with a placeholder**

```bash
mkdir -p /home/mwaddip/projects/codepalace/phase2/tests
touch /home/mwaddip/projects/codepalace/phase2/tests/.gitkeep
```

- [ ] **Step 3: Mirror phase 1's `.gitignore` into phase 2**

Write `phase2/.gitignore` with the exact contents:

```
# Godot 4+ specific ignores
.godot/
*.import
.import/

# Imported translations (automatically generated)
export.cfg
export_presets.cfg

# Mono-specific ignores
.mono/
data_*/
mono_crash.*.json
```

- [ ] **Step 4: Add a sentinel test that just verifies the runner works**

Create `phase2/tests/test_sentinel.gd`:

```gdscript
extends GutTest

func test_runner_works():
    assert_true(true, "GUT runner is functional in phase 2")
```

- [ ] **Step 5: Run the sentinel test headless**

Run from the repo root:

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
```

Expected: `1 passing` (or similar GUT success line). Exit code 0.

If the runner errors with `Cannot find gut_cmdln.gd`, the addon copy is incomplete — recheck Step 1.

- [ ] **Step 6: Commit**

```bash
cd /home/mwaddip/projects/codepalace
git add phase2/addons phase2/tests phase2/.gitignore
git commit -m "$(cat <<'EOF'
phase2: add GUT test framework (mirror of phase1 setup)

Copies the GUT addon from phase1/addons into phase2/addons and
adds a sentinel test to verify the headless runner. Phase 2.4
(boxes) work begins from here with TDD on pure-function units.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 2: BoxTraits — SHA-256 hash and slot extraction

**Files:**
- Create: `phase2/scripts/BoxTraits.gd`
- Create: `phase2/tests/test_box_traits.gd` (initial version, extended in tasks 3 & 4)

**Why:** Trait derivation is the foundation of the box visuals. The TS analyzer (`analyzers/ts/src/hash.ts`) already implements this; we port to GDScript and verify byte-for-byte parity using pinned fixtures so the two frontends produce identical visuals for the same dep id.

The TS algorithm:
1. Compute SHA-256 of input as UTF-8 bytes.
2. Take first 8 bytes (16 hex chars) as the hash output.
3. For each of the first 8 bytes, take the high nibble (bits 7..4) as the slot index. Result: 8 integers in [0, 15].

- [ ] **Step 1: Write the failing test for hash + slot extraction**

Create `phase2/tests/test_box_traits.gd`:

```gdscript
extends GutTest

var T

func before_each():
    T = load("res://scripts/BoxTraits.gd").new()

# --- traits_hash ---

func test_hash_is_stable():
    assert_eq(T.traits_hash("foo"), T.traits_hash("foo"))

func test_hash_differs_for_different_inputs():
    assert_ne(T.traits_hash("foo"), T.traits_hash("bar"))

func test_hash_returns_16_hex_chars():
    var h = T.traits_hash("anything")
    assert_eq(h.length(), 16)
    assert_true(h.is_valid_hex_number(), "should be valid hex")

# Parity fixtures: values computed via
#   node -e "console.log(crypto.createHash('sha256').update(s,'utf8').digest('hex').slice(0,16))"
# These pin GDScript output to TS analyzer output exactly.

func test_hash_matches_ts_for_at_noble_curves():
    assert_eq(T.traits_hash("@noble/curves"), "8731790030dfc67e")

func test_hash_matches_ts_for_cmttk():
    assert_eq(T.traits_hash("cmttk"), "df9510a5c6243ca3")

func test_hash_matches_ts_for_blockfrost():
    assert_eq(T.traits_hash("@blockfrost/blockfrost-js"), "d02052afb3c99438")

func test_hash_matches_ts_for_foo():
    assert_eq(T.traits_hash("foo"), "2c26b46b68ffc68f")

# --- traits_slots ---

func test_slots_returns_8_integers():
    var slots = T.traits_slots("example")
    assert_eq(slots.size(), 8)
    for s in slots:
        assert_true(s is int)
        assert_gte(s, 0)
        assert_lte(s, 15)

func test_slots_match_ts_for_at_noble_curves():
    assert_eq(T.traits_slots("@noble/curves"), [8, 3, 7, 0, 3, 13, 12, 7])

func test_slots_match_ts_for_cmttk():
    assert_eq(T.traits_slots("cmttk"), [13, 9, 1, 10, 12, 2, 3, 10])

func test_slots_match_ts_for_blockfrost():
    assert_eq(T.traits_slots("@blockfrost/blockfrost-js"), [13, 2, 5, 10, 11, 12, 9, 3])

func test_slots_match_ts_for_foo():
    assert_eq(T.traits_slots("foo"), [2, 2, 11, 6, 6, 15, 12, 8])

func test_slots_match_ts_for_bar():
    assert_eq(T.traits_slots("bar"), [15, 13, 2, 2, 13, 10, 6, 15])
```

- [ ] **Step 2: Run the test to verify it fails**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
```

Expected: FAIL — `BoxTraits.gd` does not exist yet, so `load()` returns null. GUT reports script load errors. Exit code non-zero.

- [ ] **Step 3: Implement BoxTraits.gd hash and slot functions**

Create `phase2/scripts/BoxTraits.gd`:

```gdscript
# Box trait derivation: SHA-256 of dep.id → 8 trait slot indices.
# Mirrors analyzers/ts/src/hash.ts byte-for-byte. Pure functions.
extends RefCounted

# Returns 16 hex chars (first 8 bytes) of SHA-256 of the input.
func traits_hash(input: String) -> String:
    var ctx := HashingContext.new()
    ctx.start(HashingContext.HASH_SHA256)
    ctx.update(input.to_utf8_buffer())
    var bytes := ctx.finish()  # PackedByteArray, 32 bytes
    var s := ""
    for i in range(8):
        s += "%02x" % bytes[i]
    return s

# Returns 8 integer slot values (each 0–15), one per byte's high nibble.
func traits_slots(input: String) -> Array:
    var ctx := HashingContext.new()
    ctx.start(HashingContext.HASH_SHA256)
    ctx.update(input.to_utf8_buffer())
    var bytes := ctx.finish()
    var slots: Array = []
    for i in range(8):
        slots.append(int(bytes[i]) >> 4)
    return slots
```

- [ ] **Step 4: Run the test to verify it passes**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
```

Expected: all `test_hash_*` and `test_slots_*` tests pass. Sentinel still passes. Exit code 0.

If hash output differs from the pinned TS values, the most likely cause is `to_utf8_buffer()` vs `to_ascii_buffer()`; double-check it's UTF-8.

- [ ] **Step 5: Commit**

```bash
cd /home/mwaddip/projects/codepalace
git add phase2/scripts/BoxTraits.gd phase2/tests/test_box_traits.gd
git commit -m "$(cat <<'EOF'
phase2: BoxTraits hash + slots (port of analyzers/ts/src/hash.ts)

SHA-256 of dep.id → first 8 bytes → high nibble per byte → 8 trait
slots in [0,15]. Pinned parity fixtures verify byte-for-byte match
with the TS analyzer for @noble/curves, cmttk, @blockfrost/*, etc.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 3: BoxTraits — palette tables for slots 1–7

**Files:**
- Modify: `phase2/scripts/BoxTraits.gd` (add palette constants)
- Modify: `phase2/tests/test_box_traits.gd` (add palette resolution tests)

**Why:** Each slot's integer value (0–15) indexes into a curated palette table per spec §4.3 / §8.2. Palettes are renderer-owned; the engineer should use the proposed taxonomy from the spec but the exact strings here are what the renderer will key off in Task 8/9.

- [ ] **Step 1: Write the failing tests for palette resolution**

Append to `phase2/tests/test_box_traits.gd`:

```gdscript
# --- palette tables ---

func test_all_palettes_are_size_16():
    # Spec §8.2 / §10.3: every palette must be exactly 16 entries
    # so the slot index can be used directly without modulo.
    assert_eq(T.PALETTE_GRAIN.size(), 16)
    assert_eq(T.PALETTE_STRAP.size(), 16)
    assert_eq(T.PALETTE_LABEL.size(), 16)
    assert_eq(T.PALETTE_SHAPE.size(), 16)
    assert_eq(T.PALETTE_ORIENT.size(), 16)
    assert_eq(T.PALETTE_WEAR.size(), 16)
    assert_eq(T.PALETTE_SEAL.size(), 16)

func test_grain_palette_includes_cardboard_and_wood():
    # We need both because open boxes are cardboard, sealed crates are wood.
    var has_cardboard := false
    var has_wood := false
    for entry in T.PALETTE_GRAIN:
        if String(entry).begins_with("cardboard"):
            has_cardboard = true
        if String(entry) in ["pine", "oak-light", "oak-dark", "walnut", "mahogany"]:
            has_wood = true
    assert_true(has_cardboard, "palette must have at least one cardboard variant")
    assert_true(has_wood, "palette must have at least one wood variant")

func test_seal_palette_has_open_and_taped_only_for_v1():
    # v1 supports open / taped. sealed-WASM is forced via override (see task 4),
    # not selected by hash. partially-open is reserved for future (must NOT
    # appear in v1 palette so it never accidentally renders).
    for entry in T.PALETTE_SEAL:
        assert_true(entry in ["open", "taped"],
            "v1 PALETTE_SEAL must contain only 'open' or 'taped', got: %s" % entry)

func test_shape_palette_has_cube_first():
    # Slot 4 == 0 should resolve to a cube so the most common visual is a normal moving box.
    assert_true(String(T.PALETTE_SHAPE[0]).begins_with("cube"),
        "PALETTE_SHAPE[0] should be a cube variant; got: %s" % T.PALETTE_SHAPE[0])
```

- [ ] **Step 2: Run the test to verify it fails**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
```

Expected: FAIL — palette constants not yet defined.

- [ ] **Step 3: Add palette constants to BoxTraits.gd**

Add at the top of `phase2/scripts/BoxTraits.gd` after `extends RefCounted`:

```gdscript
# --- Palette tables (spec §4.3, §8.2) ---
# All palettes are size 16 so the trait slot integer (0–15) indexes directly.

const PALETTE_GRAIN: Array = [
    "cardboard-light", "cardboard-medium", "cardboard-dark", "kraft",
    "pine", "oak-light", "oak-dark", "walnut",
    "mahogany", "plywood", "particle-board", "plastic-blue",
    "plastic-grey", "plastic-white", "metal-grey", "metal-rust",
]

const PALETTE_STRAP: Array = [
    "tape-tan", "tape-brown", "tape-grey", "tape-clear",
    "twine-natural", "twine-dyed", "rope-thin", "rope-thick",
    "strap-cloth-blue", "strap-cloth-green", "strap-leather", "strap-canvas",
    "wire-iron", "wire-copper", "band-paper", "band-printed",
]

const PALETTE_LABEL: Array = [
    "stamped-black", "stamped-red", "painted-white", "painted-yellow",
    "stenciled-black", "stenciled-orange", "handwritten-marker", "handwritten-pencil",
    "printed-thermal", "sticker-glossy", "sticker-matte", "sticker-torn",
    "embossed-foil", "kraft-tag", "masking-tape", "none",
]

# Slot 4 (Shape): 8 base aspects, each with two refinement variants.
# Each entry is a {ratio: Vector3, name: String} so the layout pass can
# read the aspect ratio directly without a string lookup.
# Aspect ratios: width × depth × height = 1.0 (cube case, others scaled).
const PALETTE_SHAPE: Array = [
    {"name": "cube-snug",       "ratio": Vector3(1.00, 1.00, 1.00)},
    {"name": "cube-loose",      "ratio": Vector3(1.05, 1.05, 0.91)},
    {"name": "rect-wide-1",     "ratio": Vector3(1.40, 0.85, 0.84)},
    {"name": "rect-wide-2",     "ratio": Vector3(1.55, 0.80, 0.81)},
    {"name": "rect-tall-1",     "ratio": Vector3(0.85, 0.85, 1.38)},
    {"name": "rect-tall-2",     "ratio": Vector3(0.80, 0.80, 1.56)},
    {"name": "long-low-1",      "ratio": Vector3(1.80, 0.75, 0.74)},
    {"name": "long-low-2",      "ratio": Vector3(2.00, 0.71, 0.70)},
    {"name": "flat-pancake-1",  "ratio": Vector3(1.60, 1.60, 0.39)},
    {"name": "flat-pancake-2",  "ratio": Vector3(1.80, 1.40, 0.40)},
    {"name": "square-tall-1",   "ratio": Vector3(0.90, 0.90, 1.23)},
    {"name": "square-tall-2",   "ratio": Vector3(0.95, 0.85, 1.24)},
    {"name": "narrow-cube-1",   "ratio": Vector3(0.78, 1.10, 1.17)},
    {"name": "narrow-cube-2",   "ratio": Vector3(0.75, 1.15, 1.16)},
    {"name": "broad-flat-1",    "ratio": Vector3(1.95, 1.30, 0.39)},
    {"name": "broad-flat-2",    "ratio": Vector3(2.10, 1.20, 0.40)},
]

# Slot 5 (Orientation): mostly upright, occasional sideways/tipped.
const PALETTE_ORIENT: Array = [
    "upright", "upright", "upright", "upright",
    "upright", "upright", "upright", "upright",
    "upright", "upright", "upright", "upright",
    "sideways-1", "sideways-2", "tipped-slight", "tipped-strong",
]

const PALETTE_WEAR: Array = [
    "pristine", "pristine", "pristine",
    "lightly-scuffed", "lightly-scuffed",
    "scuffed", "scuffed",
    "weathered", "weathered",
    "faded", "water-damaged", "corner-crushed", "corner-crushed",
    "dust-ringed", "dust-ringed", "label-peeling",
]

# Slot 7 (Seal): v1 supports open / taped only. sealed-WASM is forced
# via dep.sealed override (see traits_for); partially-open is reserved
# for the furniture phase and intentionally absent from the v1 palette.
const PALETTE_SEAL: Array = [
    "open", "open", "open", "open",
    "open", "open", "open", "open",
    "open", "open", "open", "open",
    "open", "open", "taped", "taped",
]
```

- [ ] **Step 4: Run the test to verify it passes**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
```

Expected: all palette tests pass; previous tests still green.

If `Vector3` doesn't serialize in the assert output, that's cosmetic — the comparison still works.

- [ ] **Step 5: Commit**

```bash
cd /home/mwaddip/projects/codepalace
git add phase2/scripts/BoxTraits.gd phase2/tests/test_box_traits.gd
git commit -m "$(cat <<'EOF'
phase2: BoxTraits palette tables for slots 1-7 (spec §4.3, §8.2)

7 palettes × 16 entries each. Slot 4 (Shape) carries Vector3 aspect
ratios so the layout pass reads dimensions directly. Slot 7 holds
only open/taped — sealed-WASM is forced via override, not hash; and
partially-open is reserved for the furniture phase.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 4: BoxTraits — `traits_for(dep_id, sealed)` with sealed override

**Files:**
- Modify: `phase2/scripts/BoxTraits.gd` (add `traits_for`)
- Modify: `phase2/tests/test_box_traits.gd` (add traits_for tests)

**Why:** This is the public composition function the rest of the renderer calls. It resolves all 7 slots from the hash, then unconditionally overrides slot 7 to `sealed-WASM` when the dep entry's `sealed` flag is true.

- [ ] **Step 1: Write the failing tests for traits_for**

Append to `phase2/tests/test_box_traits.gd`:

```gdscript
# --- traits_for (composition + sealed override) ---

func test_traits_for_returns_dictionary_with_all_slots():
    var t = T.traits_for("@noble/curves", false)
    var keys = ["grain", "strap", "label", "shape", "orient", "wear", "seal"]
    for k in keys:
        assert_true(t.has(k), "traits dict missing key: %s" % k)

func test_traits_for_resolves_via_palette():
    # Slots for "@noble/curves" are [8, 3, 7, 0, 3, 13, 12, 7].
    # Slot 0 (grain, idx 8) → PALETTE_GRAIN[8] == "mahogany"
    var t = T.traits_for("@noble/curves", false)
    assert_eq(t.grain, T.PALETTE_GRAIN[8])
    assert_eq(t.strap, T.PALETTE_STRAP[3])
    assert_eq(t.label, T.PALETTE_LABEL[7])
    assert_eq(t.shape, T.PALETTE_SHAPE[0])
    assert_eq(t.orient, T.PALETTE_ORIENT[3])
    assert_eq(t.wear, T.PALETTE_WEAR[13])
    assert_eq(t.seal, T.PALETTE_SEAL[12])

func test_traits_for_is_deterministic():
    var a = T.traits_for("cmttk", false)
    var b = T.traits_for("cmttk", false)
    assert_eq(a, b)

func test_sealed_true_forces_seal_to_sealed_wasm():
    var t = T.traits_for("@noble/curves", true)
    assert_eq(t.seal, "sealed-WASM")

func test_sealed_true_leaves_other_slots_hash_driven():
    # Other slots must still vary by hash even when sealed.
    var t = T.traits_for("@noble/curves", true)
    assert_eq(t.grain, T.PALETTE_GRAIN[8])
    assert_eq(t.shape, T.PALETTE_SHAPE[0])

func test_sealed_false_seal_comes_from_palette():
    var t = T.traits_for("@noble/curves", false)
    # PALETTE_SEAL[12] should be "open" (12 is in the open block)
    assert_eq(t.seal, "open")
    assert_ne(t.seal, "sealed-WASM")

func test_empty_dep_id_returns_valid_traits():
    # Don't crash on edge cases. SHA-256 of empty string is well-defined.
    var t = T.traits_for("", false)
    assert_true(t.has("grain"))
```

- [ ] **Step 2: Run the test to verify it fails**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
```

Expected: FAIL — `traits_for` not defined.

- [ ] **Step 3: Implement traits_for in BoxTraits.gd**

Append to `phase2/scripts/BoxTraits.gd`:

```gdscript
# Returns a dictionary of palette-resolved trait values for a dep.
# Slot 7 (seal) is overridden to "sealed-WASM" when sealed is true,
# regardless of the hash. All other slots are hash-driven.
func traits_for(dep_id: String, sealed: bool) -> Dictionary:
    var slots := traits_slots(dep_id)
    var seal_value: Variant = "sealed-WASM" if sealed else PALETTE_SEAL[slots[6]]
    return {
        "grain":  PALETTE_GRAIN[slots[0]],
        "strap":  PALETTE_STRAP[slots[1]],
        "label":  PALETTE_LABEL[slots[2]],
        "shape":  PALETTE_SHAPE[slots[3]],
        "orient": PALETTE_ORIENT[slots[4]],
        "wear":   PALETTE_WEAR[slots[5]],
        "seal":   seal_value,
    }
```

- [ ] **Step 4: Run the test to verify it passes**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
```

Expected: all traits_for tests pass; all earlier tests still green.

- [ ] **Step 5: Commit**

```bash
cd /home/mwaddip/projects/codepalace
git add phase2/scripts/BoxTraits.gd phase2/tests/test_box_traits.gd
git commit -m "$(cat <<'EOF'
phase2: BoxTraits.traits_for composition + sealed override

Hash → all 7 palette-resolved trait values in one dict. dep.sealed=true
forces slot 7 (seal) to 'sealed-WASM' regardless of hash; other slots
remain hash-driven so two sealed crates aren't visually identical.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 5: BoxLayout — calibration pass (`compute_calibration`)

**Files:**
- Create: `phase2/scripts/BoxLayout.gd` (initial version)
- Create: `phase2/tests/test_box_calibration.gd`

**Why:** Unit A from the spec — derives the global `box_bytes_per_voxel` from the densest-dep room. By construction, the densest room renders at `fill_factor × room_volume`; every other room fits with margin.

The room shape `(z_width, x_depth)` is the floor footprint in voxels. Room volume = `z_width × x_depth × ROOM_H`. Currently `ROOM_H = 8.0` per `PalaceRenderer.gd:21`.

- [ ] **Step 1: Write the failing tests**

Create `phase2/tests/test_box_calibration.gd`:

```gdscript
extends GutTest

var L
const ROOM_H := 8.0  # mirrors PalaceRenderer.gd

func before_each():
    L = load("res://scripts/BoxLayout.gd").new()

# Helper: build a minimal room dict the calibration pass cares about.
func _room(z: float, x: float, dep_bytes_total: float) -> Dictionary:
    var deps: Array = []
    if dep_bytes_total > 0:
        deps.append({"id": "d", "bytes": dep_bytes_total, "sealed": false})
    return {"z_width": z, "x_depth": x, "deps": deps}

func test_calibration_returns_positive_bpv_for_normal_input():
    var rooms = [_room(60, 60, 4_000_000), _room(20, 20, 100_000)]
    var bpv = L.compute_calibration(rooms, 0.75, ROOM_H)
    assert_gt(bpv, 0.0)

func test_calibration_makes_densest_room_fill_to_factor():
    # Room (60×60, 4MB deps) → volume = 60*60*8 = 28800 voxel³, density = 4e6/28800 ≈ 138.9
    # bpv = density / fill_factor = 138.9 / 0.75 ≈ 185.2
    # Total box volume in this room = 4e6 / 185.2 ≈ 21600 voxel³ = 0.75 × 28800 ✓
    var rooms = [_room(60, 60, 4_000_000)]
    var bpv = L.compute_calibration(rooms, 0.75, ROOM_H)
    var room_volume = 60.0 * 60.0 * ROOM_H
    var box_volume = 4_000_000.0 / bpv
    var fill = box_volume / room_volume
    assert_almost_eq(fill, 0.75, 0.001, "densest room should fill to fill_factor exactly")

func test_calibration_picks_highest_density_room_as_anchor():
    # Two rooms with same dep bytes but different floor areas: smaller room is denser.
    var rooms = [
        _room(60, 60, 1_000_000),  # density = 1e6 / 28800 ≈ 34.7
        _room(20, 20, 1_000_000),  # density = 1e6 / 3200 ≈ 312.5  ← denser
    ]
    var bpv = L.compute_calibration(rooms, 0.75, ROOM_H)
    var room_volume_dense = 20.0 * 20.0 * ROOM_H
    var box_volume_dense = 1_000_000.0 / bpv
    var fill_dense = box_volume_dense / room_volume_dense
    assert_almost_eq(fill_dense, 0.75, 0.001,
        "the smaller room (highest density) should be the calibration anchor")

func test_other_rooms_fit_strictly_below_fill_factor():
    var rooms = [
        _room(60, 60, 1_000_000),  # less dense
        _room(20, 20, 1_000_000),  # densest (anchor)
    ]
    var bpv = L.compute_calibration(rooms, 0.75, ROOM_H)
    var loose_room_volume = 60.0 * 60.0 * ROOM_H
    var loose_box_volume = 1_000_000.0 / bpv
    var fill_loose = loose_box_volume / loose_room_volume
    assert_lt(fill_loose, 0.75, "non-anchor rooms must fit strictly below the cap")

func test_no_deps_anywhere_returns_sentinel():
    # Per Unit A postcondition: returns a positive sentinel (1.0) when no room has deps.
    var rooms = [_room(20, 20, 0), _room(40, 40, 0)]
    var bpv = L.compute_calibration(rooms, 0.75, ROOM_H)
    assert_eq(bpv, 1.0)

func test_fill_factor_scales_inversely_with_bpv():
    # Halving fill_factor should double bpv (boxes shrink by half).
    var rooms = [_room(60, 60, 4_000_000)]
    var bpv_75 = L.compute_calibration(rooms, 0.75, ROOM_H)
    var bpv_375 = L.compute_calibration(rooms, 0.375, ROOM_H)
    assert_almost_eq(bpv_375 / bpv_75, 2.0, 0.001,
        "halving fill_factor should double bpv")

func test_summed_dep_bytes_drive_density():
    # Two deps in one room: density uses Σ bytes, not per-dep max.
    var room = {
        "z_width": 60.0, "x_depth": 60.0,
        "deps": [
            {"id": "a", "bytes": 2_000_000, "sealed": false},
            {"id": "b", "bytes": 2_000_000, "sealed": false},
        ],
    }
    var bpv = L.compute_calibration([room], 0.75, ROOM_H)
    var room_volume = 60.0 * 60.0 * ROOM_H
    var total_box_volume = (2_000_000.0 + 2_000_000.0) / bpv
    var fill = total_box_volume / room_volume
    assert_almost_eq(fill, 0.75, 0.001)
```

- [ ] **Step 2: Run the test to verify it fails**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
```

Expected: FAIL — `BoxLayout.gd` does not exist.

- [ ] **Step 3: Implement BoxLayout.compute_calibration**

Create `phase2/scripts/BoxLayout.gd`:

```gdscript
# Box layout: calibration pass (Unit A) + per-room layout pass (Unit B).
# Pure functions; no scene state.
extends RefCounted

# Unit A — Calibration pass.
# Returns the box_bytes_per_voxel that makes the densest-dep room render
# at exactly fill_factor of its room volume. Every other room is
# guaranteed to fit (its boxes occupy strictly less than fill_factor of
# its own volume).
#
# rooms: Array of dicts each containing z_width, x_depth, deps[].
# fill_factor: in (0, 1).
# room_h: room height in voxels (matches PalaceRenderer.ROOM_H).
#
# Returns 1.0 sentinel when no room has any deps.
func compute_calibration(rooms: Array, fill_factor: float, room_h: float) -> float:
    var max_density := 0.0
    for r in rooms:
        var floor_area: float = float(r.z_width) * float(r.x_depth)
        if floor_area <= 0.0:
            continue
        var room_volume: float = floor_area * room_h
        var dep_bytes_total := 0.0
        for d in r.get("deps", []):
            dep_bytes_total += float(d.get("bytes", 0))
        if dep_bytes_total <= 0.0:
            continue
        var density: float = dep_bytes_total / room_volume
        if density > max_density:
            max_density = density
    if max_density <= 0.0:
        return 1.0  # sentinel — no deps anywhere
    return max_density / fill_factor
```

- [ ] **Step 4: Run the test to verify it passes**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
```

Expected: all calibration tests pass; previous tests still green.

- [ ] **Step 5: Commit**

```bash
cd /home/mwaddip/projects/codepalace
git add phase2/scripts/BoxLayout.gd phase2/tests/test_box_calibration.gd
git commit -m "$(cat <<'EOF'
phase2: BoxLayout.compute_calibration (Unit A — no-overflow guarantee)

Derives box_bytes_per_voxel from the densest-dep room's bytes-per-volume
ratio so that room renders at fill_factor (default 0.75) of its volume.
By construction every other room fits with margin. Returns 1.0 sentinel
when no room has any deps.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 6: BoxLayout — geometry rule (volume → dims with cube-preferred + flatten)

**Files:**
- Modify: `phase2/scripts/BoxLayout.gd` (add `compute_box_dims`)
- Create: `phase2/tests/test_box_layout.gd` (geometry tests)

**Why:** Unit B's geometry sub-step (spec §5.2). Given a box's volume and its base aspect ratio (from PALETTE_SHAPE), produce `Vector3(width, depth, height)` such that:

- Product equals volume.
- Height ≤ `ROOM_H − ceiling_clearance`, with overflow redistributed to width/depth in the original ratio.
- Width ≤ `back_wall_length − wall_padding`, with secondary clamp.

Constants from spec §5.2: `ceiling_clearance = 0.4`, `wall_padding = 0.2` per side.

- [ ] **Step 1: Write the failing tests**

Create `phase2/tests/test_box_layout.gd`:

```gdscript
extends GutTest

var L

const ROOM_H := 8.0
const CEILING_CLEARANCE := 0.4
const WALL_PADDING := 0.2

func before_each():
    L = load("res://scripts/BoxLayout.gd").new()

# Cube ratio (slot 4 default).
func _cube() -> Vector3:
    return Vector3(1.0, 1.0, 1.0)

func test_small_cube_keeps_cube_proportions():
    # 27 voxel³ at cube ratio = 3×3×3.
    var dims = L.compute_box_dims(27.0, _cube(), ROOM_H, CEILING_CLEARANCE, 100.0, WALL_PADDING)
    assert_almost_eq(dims.x, 3.0, 0.001)
    assert_almost_eq(dims.y, 3.0, 0.001)
    assert_almost_eq(dims.z, 3.0, 0.001)

func test_volume_preserved_when_no_clamping():
    var dims = L.compute_box_dims(125.0, _cube(), ROOM_H, CEILING_CLEARANCE, 100.0, WALL_PADDING)
    assert_almost_eq(dims.x * dims.y * dims.z, 125.0, 0.01)

func test_height_clamps_at_ceiling_minus_clearance():
    # Volume = 1000 → cube would be 10×10×10. Ceiling cap = 8 - 0.4 = 7.6. Height should clamp.
    var dims = L.compute_box_dims(1000.0, _cube(), ROOM_H, CEILING_CLEARANCE, 100.0, WALL_PADDING)
    assert_almost_eq(dims.z, 7.6, 0.001, "height must clamp to ROOM_H - CEILING_CLEARANCE")

func test_clamped_height_redistributes_volume_to_floor():
    # Volume = 1000, height clamped to 7.6, so footprint = 1000/7.6 ≈ 131.6 voxel².
    # Cube ratio means width = depth = sqrt(131.6) ≈ 11.47.
    var dims = L.compute_box_dims(1000.0, _cube(), ROOM_H, CEILING_CLEARANCE, 100.0, WALL_PADDING)
    assert_almost_eq(dims.x * dims.y * dims.z, 1000.0, 0.01,
        "volume must be preserved after height clamp")
    assert_almost_eq(dims.x, dims.y, 0.001,
        "cube ratio implies width == depth even after flatten")

func test_pancake_aspect_stays_flat_at_small_volume():
    # flat-pancake-1 ratio (1.6, 1.6, 0.39): even small volume should stay short and wide.
    var pancake = Vector3(1.6, 1.6, 0.39)
    var dims = L.compute_box_dims(8.0, pancake, ROOM_H, CEILING_CLEARANCE, 100.0, WALL_PADDING)
    assert_lt(dims.z, dims.x, "pancake should be shorter than wide even when small")
    assert_almost_eq(dims.x * dims.y * dims.z, 8.0, 0.01)

func test_long_aspect_stays_long_at_small_volume():
    # long-low ratio (1.8, 0.75, 0.74): width should be largest.
    var long_low = Vector3(1.8, 0.75, 0.74)
    var dims = L.compute_box_dims(20.0, long_low, ROOM_H, CEILING_CLEARANCE, 100.0, WALL_PADDING)
    assert_gt(dims.x, dims.y, "long-low: width > depth")
    assert_gt(dims.x, dims.z, "long-low: width > height")

func test_width_clamps_to_wall_length_when_box_too_wide():
    # Wall length only 5 voxels; cube of volume 1000 wants 10 wide. Both width AND depth
    # absorb the volume from the secondary clamp.
    var dims = L.compute_box_dims(1000.0, _cube(), ROOM_H, CEILING_CLEARANCE, 5.0, WALL_PADDING)
    assert_lte(dims.x, 5.0 - WALL_PADDING * 2.0,
        "width must respect back_wall_length - 2*wall_padding")
    assert_almost_eq(dims.x * dims.y * dims.z, 1000.0, 0.01,
        "volume preserved through both clamps")

func test_zero_volume_returns_zero_dims():
    var dims = L.compute_box_dims(0.0, _cube(), ROOM_H, CEILING_CLEARANCE, 100.0, WALL_PADDING)
    assert_almost_eq(dims.x, 0.0, 0.001)
    assert_almost_eq(dims.y, 0.0, 0.001)
    assert_almost_eq(dims.z, 0.0, 0.001)
```

- [ ] **Step 2: Run the test to verify it fails**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
```

Expected: FAIL — `compute_box_dims` not defined.

- [ ] **Step 3: Implement compute_box_dims in BoxLayout.gd**

Append to `phase2/scripts/BoxLayout.gd`:

```gdscript
# Compute (width, depth, height) for one box per spec §5.2.
#   1. Normalize the aspect ratio so its product == 1 (cube == (1,1,1)).
#   2. Solve s such that s³ × ratio_product == volume; dim = s × ratio.
#   3. If height > ceiling cap, clamp height; redistribute volume to
#      width × depth in the original aspect proportion.
#   4. If width > wall cap, clamp width; redistribute volume to depth.
#
# volume          : box volume in voxel³ (bytes / box_bytes_per_voxel)
# aspect          : (width_ratio, depth_ratio, height_ratio) from PALETTE_SHAPE
# room_h          : ROOM_H from PalaceRenderer
# ceiling_clearance: voxels reserved between top of tallest box and ceiling
# back_wall_length: usable wall length for this box (caller supplies row's remaining width)
# wall_padding    : per-side padding kept clear of partition walls
func compute_box_dims(
    volume: float,
    aspect: Vector3,
    room_h: float,
    ceiling_clearance: float,
    back_wall_length: float,
    wall_padding: float
) -> Vector3:
    if volume <= 0.0:
        return Vector3.ZERO

    # Step 1: normalize aspect so product == 1.
    var product = aspect.x * aspect.y * aspect.z
    if product <= 0.0:
        return Vector3.ZERO
    var inv_cuberoot = pow(1.0 / product, 1.0 / 3.0)
    var ratio = aspect * inv_cuberoot

    # Step 2: solve scaling factor.
    var s = pow(volume, 1.0 / 3.0)
    var w = s * ratio.x
    var d = s * ratio.y
    var h = s * ratio.z

    # Step 3: height clamp + redistribute to floor.
    var h_cap = room_h - ceiling_clearance
    if h > h_cap:
        h = h_cap
        var floor_area = volume / h
        # Distribute floor_area between w and d in original w:d ratio.
        var wd_ratio = ratio.x / ratio.y
        d = sqrt(floor_area / wd_ratio)
        w = floor_area / d

    # Step 4: width clamp + redistribute to depth.
    var w_cap = back_wall_length - 2.0 * wall_padding
    if w > w_cap and w_cap > 0.0:
        w = w_cap
        d = volume / (w * h)

    return Vector3(w, d, h)
```

- [ ] **Step 4: Run the test to verify it passes**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
```

Expected: all geometry tests pass; everything earlier still green.

- [ ] **Step 5: Commit**

```bash
cd /home/mwaddip/projects/codepalace
git add phase2/scripts/BoxLayout.gd phase2/tests/test_box_layout.gd
git commit -m "$(cat <<'EOF'
phase2: BoxLayout.compute_box_dims (cube-preferred + ceiling/wall flatten)

Volume → (width, depth, height) per spec §5.2: small boxes stay cube-ish,
big boxes flatten to wide pancakes when their cube would breach ceiling
clearance, ultra-wide boxes secondary-clamp on wall length. Volume
preserved through every clamp. Aspect ratio (PALETTE_SHAPE entries) is
honored before scaling.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 7: BoxLayout — wall packing (`layout_room`)

**Files:**
- Modify: `phase2/scripts/BoxLayout.gd` (add `layout_room`)
- Modify: `phase2/tests/test_box_layout.gd` (add packing tests)

**Why:** Unit B's full pipeline. Sorts deps bytes-desc, calls `compute_box_dims` per dep, places boxes against the back wall in left-to-right order, starts a second row in front when wall length is exhausted. Output is a list of `BoxLayout` dicts the renderer can position-and-render directly.

Coordinate convention (matches `PalaceRenderer.gd:375` `_draw_side_room`):
- A room sits at `(hall_edge_x, 0, z_start)` to `(hall_edge_x + sign_x × x_depth, ROOM_H, z_start + z_width)`.
- Back wall = the long wall opposite the hallway. For an east-side room (sign_x = +1), it's at `x = hall_edge_x + x_depth`. For a west-side room (sign_x = -1), it's at `x = hall_edge_x - x_depth`.
- "Left as you walk in":
  - East room (entering from west): left = north (low Z).
  - West room (entering from east): left = south (high Z).

The layout pass returns positions in **room-local coordinates** rooted at the back-wall corner closest to "left as you walk in." The renderer integration (Task 10) translates these to world coordinates with sign_x mirroring.

- [ ] **Step 1: Write the failing tests for layout_room**

Append to `phase2/tests/test_box_layout.gd`:

```gdscript
# --- layout_room (wall packing) ---

func _room_with_deps(z_width: float, x_depth: float, deps: Array) -> Dictionary:
    return {"z_width": z_width, "x_depth": x_depth, "deps": deps}

func test_empty_deps_returns_empty_layout():
    var room = _room_with_deps(20, 20, [])
    var layouts = L.layout_room(room, 100.0, ROOM_H, CEILING_CLEARANCE, WALL_PADDING)
    assert_eq(layouts.size(), 0)

func test_one_dep_returns_one_layout():
    var room = _room_with_deps(20, 20, [{"id": "d", "bytes": 1000, "sealed": false}])
    var layouts = L.layout_room(room, 100.0, ROOM_H, CEILING_CLEARANCE, WALL_PADDING)
    assert_eq(layouts.size(), 1)

func test_layouts_sorted_bytes_descending():
    var deps = [
        {"id": "small",  "bytes":  1000, "sealed": false},
        {"id": "big",    "bytes": 50000, "sealed": false},
        {"id": "medium", "bytes": 10000, "sealed": false},
    ]
    var room = _room_with_deps(60, 60, deps)
    var layouts = L.layout_room(room, 100.0, ROOM_H, CEILING_CLEARANCE, WALL_PADDING)
    assert_eq(layouts[0].dep.id, "big")
    assert_eq(layouts[1].dep.id, "medium")
    assert_eq(layouts[2].dep.id, "small")

func test_layout_entry_has_position_dims_dep_keys():
    var room = _room_with_deps(20, 20, [{"id": "d", "bytes": 1000, "sealed": false}])
    var layouts = L.layout_room(room, 100.0, ROOM_H, CEILING_CLEARANCE, WALL_PADDING)
    var l = layouts[0]
    assert_true(l.has("position"), "layout must carry position")
    assert_true(l.has("dims"),     "layout must carry dims")
    assert_true(l.has("dep"),      "layout must carry the source dep dict")

func test_first_box_sits_at_back_wall_left_corner():
    # Position is room-local. The first (largest) box's footprint near-left corner is at z=padding, x_back_offset=padding.
    var room = _room_with_deps(60, 60, [{"id": "d", "bytes": 1000, "sealed": false}])
    var layouts = L.layout_room(room, 100.0, ROOM_H, CEILING_CLEARANCE, WALL_PADDING)
    var p = layouts[0].position
    # In the local frame: z is "along the wall"; back-wall offset is "into the room from the back wall."
    # Corner is at z = WALL_PADDING, back_offset = WALL_PADDING.
    assert_almost_eq(p.z, WALL_PADDING, 0.001, "first box hugs the left wall (with padding)")
    assert_almost_eq(p.x, WALL_PADDING, 0.001, "first box hugs the back wall (with padding)")

func test_boxes_pack_left_to_right_in_first_row():
    var deps = [
        {"id": "a", "bytes": 1000, "sealed": false},
        {"id": "b", "bytes":  900, "sealed": false},
    ]
    var room = _room_with_deps(60, 60, deps)
    var layouts = L.layout_room(room, 100.0, ROOM_H, CEILING_CLEARANCE, WALL_PADDING)
    # Both should be in row 0 (back_offset == WALL_PADDING).
    assert_almost_eq(layouts[0].position.x, WALL_PADDING, 0.001)
    assert_almost_eq(layouts[1].position.x, WALL_PADDING, 0.001)
    # Second box's z > first box's z by approximately the first box's width.
    assert_gt(layouts[1].position.z, layouts[0].position.z)

func test_overflow_starts_second_row_in_front():
    # Many small deps that together exceed the back wall length.
    # Force into multiple rows by giving short z_width.
    var deps = []
    for i in range(20):
        deps.append({"id": "d%d" % i, "bytes": 100, "sealed": false})
    var room = _room_with_deps(5.0, 60.0, deps)  # narrow room (short back wall)
    var layouts = L.layout_room(room, 1.0, ROOM_H, CEILING_CLEARANCE, WALL_PADDING)
    var rows := {}
    for l in layouts:
        var key = "%.2f" % l.position.x
        rows[key] = true
    assert_gt(rows.size(), 1, "overflow should produce >1 distinct back_offset row")

func test_no_two_boxes_overlap():
    var deps = []
    for i in range(8):
        deps.append({"id": "d%d" % i, "bytes": 500, "sealed": false})
    var room = _room_with_deps(60, 60, deps)
    var layouts = L.layout_room(room, 10.0, ROOM_H, CEILING_CLEARANCE, WALL_PADDING)
    for i in range(layouts.size()):
        for j in range(i + 1, layouts.size()):
            assert_false(_overlap_xz(layouts[i], layouts[j]),
                "boxes %d and %d overlap" % [i, j])

func _overlap_xz(a: Dictionary, b: Dictionary) -> bool:
    var ax0 = a.position.x; var ax1 = a.position.x + a.dims.y  # dims.y is depth
    var az0 = a.position.z; var az1 = a.position.z + a.dims.x  # dims.x is width
    var bx0 = b.position.x; var bx1 = b.position.x + b.dims.y
    var bz0 = b.position.z; var bz1 = b.position.z + b.dims.x
    var sep_x = ax1 <= bx0 or bx1 <= ax0
    var sep_z = az1 <= bz0 or bz1 <= az0
    return not (sep_x or sep_z)

func test_all_boxes_within_room_footprint():
    var deps = []
    for i in range(8):
        deps.append({"id": "d%d" % i, "bytes": 500, "sealed": false})
    var room = _room_with_deps(40, 40, deps)
    var layouts = L.layout_room(room, 10.0, ROOM_H, CEILING_CLEARANCE, WALL_PADDING)
    for l in layouts:
        var z0 = l.position.z; var z1 = z0 + l.dims.x  # width along wall = z direction
        var x0 = l.position.x; var x1 = x0 + l.dims.y  # depth into room = x direction
        var y1 = l.dims.z  # height
        assert_gte(z0, 0.0)
        assert_lte(z1, 40.0 + 0.001)
        assert_gte(x0, 0.0)
        assert_lte(x1, 40.0 + 0.001)
        assert_lte(y1, ROOM_H + 0.001)
```

> **Coordinate note:** Layout returns `dims` as a `Vector3(width, depth, height)` per `compute_box_dims`. The packing logic positions boxes such that `position.z` is the wall-axis offset (along the back wall, "left as you walk in") and `position.x` is the back-wall-distance offset (into the room from the back wall). The renderer integration (Task 10) maps these into world coordinates using the room's `sign_x` and `z_start`.

- [ ] **Step 2: Run the test to verify it fails**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
```

Expected: FAIL — `layout_room` not defined.

- [ ] **Step 3: Implement layout_room in BoxLayout.gd**

Append to `phase2/scripts/BoxLayout.gd`:

```gdscript
const _BoxTraits = preload("res://scripts/BoxTraits.gd")

# Unit B — Per-room layout pass.
# Sorts deps bytes-desc, computes per-box dims, packs left-to-right
# along the back wall, starts new rows in front when wall length is exhausted.
#
# Returns Array of {position: Vector3, dims: Vector3, dep: Dictionary}.
# position is in room-local coordinates rooted at the back-wall "left" corner:
#   position.z = offset along the back wall (left → right)
#   position.x = offset perpendicular into the room (back wall → door)
#   position.y is always 0 (boxes sit on the floor)
# dims = (width_along_wall, depth_into_room, height) per compute_box_dims.
#
# The renderer caller is responsible for mirroring left/right via sign_x.
func layout_room(
    room: Dictionary,
    box_bpv: float,
    room_h: float,
    ceiling_clearance: float,
    wall_padding: float
) -> Array:
    var traits = _BoxTraits.new()
    var deps: Array = room.get("deps", [])
    if deps.is_empty():
        return []

    # Sort bytes-desc (stable insertion of ties acceptable).
    var sorted_deps = deps.duplicate()
    sorted_deps.sort_custom(func(a, b): return float(a.get("bytes", 0)) > float(b.get("bytes", 0)))

    var z_width: float = float(room.z_width)
    var x_depth: float = float(room.x_depth)
    var wall_len: float = z_width

    var layouts: Array = []
    var row_z_cursor: float = wall_padding   # leftmost free z within the current row
    var row_back_offset: float = wall_padding  # x distance from back wall to row's near edge
    var row_max_depth: float = 0.0  # tracks deepest box in current row, used to bump next row

    for dep in sorted_deps:
        var bytes: float = float(dep.get("bytes", 0))
        if bytes <= 0.0:
            continue

        # Resolve aspect from this dep's traits.
        var dep_id: String = String(dep.get("id", ""))
        var sealed: bool = bool(dep.get("sealed", false))
        var t: Dictionary = traits.traits_for(dep_id, sealed)
        var aspect: Vector3 = t.shape.ratio

        var volume: float = bytes / box_bpv
        var dims: Vector3 = compute_box_dims(
            volume, aspect, room_h, ceiling_clearance, wall_len, wall_padding
        )

        # If adding this box would exceed the row's wall length, advance to a new row.
        var row_remaining: float = wall_len - wall_padding - row_z_cursor
        if dims.x > row_remaining and row_z_cursor > wall_padding:
            row_back_offset += row_max_depth + 0.3  # inter_row_gap = 0.3
            row_z_cursor = wall_padding
            row_max_depth = 0.0
            # Recompute dims with the fresh row's full wall length.
            dims = compute_box_dims(
                volume, aspect, room_h, ceiling_clearance, wall_len, wall_padding
            )

        # If even a fresh row can't host this box (or remaining floor depth is too small),
        # the calibration contract has been violated. Push an error and skip.
        var floor_remaining: float = x_depth - wall_padding - row_back_offset
        if dims.y > floor_remaining:
            push_error("BoxLayout: box for dep '%s' overflows room (depth %.2f > floor remaining %.2f). Calibration is broken." % [dep_id, dims.y, floor_remaining])
            continue

        layouts.append({
            "position": Vector3(row_back_offset, 0.0, row_z_cursor),
            "dims":     dims,
            "dep":      dep,
        })

        row_z_cursor += dims.x
        if dims.y > row_max_depth:
            row_max_depth = dims.y

    return layouts
```

- [ ] **Step 4: Run the test to verify it passes**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
```

Expected: all packing tests pass; everything earlier still green.

If `test_no_two_boxes_overlap` fails, the most likely culprit is the row-advance condition: `row_z_cursor > wall_padding` is the guard against advancing on the very first box of a row.

- [ ] **Step 5: Commit**

```bash
cd /home/mwaddip/projects/codepalace
git add phase2/scripts/BoxLayout.gd phase2/tests/test_box_layout.gd
git commit -m "$(cat <<'EOF'
phase2: BoxLayout.layout_room — bytes-desc packing along back wall

One BoxLayout per dep. Sorts bytes desc, places left-to-right against
the back wall, starts a second row in front when wall length is
exhausted (inter_row_gap = 0.3 voxels). Aspect ratio comes from each
dep's PALETTE_SHAPE trait. push_error if calibration is broken
(should never happen — Unit A guarantees fit).

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 8: BoxMesh — open box (cardboard) primitive

**Files:**
- Create: `phase2/scripts/BoxMesh.gd`
- Create: `phase2/scenes/BoxMeshSandbox.tscn` *(temporary visual harness; deleted in Task 12)*

**Why:** First visual primitive. Builds the cardboard moving-box mesh given dims + traits + label. Verified by loading a sandbox scene that places one open box and inspecting it in the Godot editor.

For v1 the open box is a colored `BoxMesh` with:
- A solid albedo from `traits.grain` (cardboard-light/medium/dark/kraft → tan/brown shades).
- A darker top "interior" rectangle (signals open flaps without modeling actual flaps).
- A `Label3D` on the front face at `position.y = dims.y / 2` (mid-height).
- A thin tape-strip mesh (one rectangle) running across the front face for boxes whose `traits.seal == "taped"`; absent for `"open"`.

Modeling actual flaps is out of scope — visual fidelity comes from color/material + label + tape, not geometry.

- [ ] **Step 1: Create the BoxMesh.gd skeleton with open-box build path**

Create `phase2/scripts/BoxMesh.gd`:

```gdscript
# Builds Godot meshes for a single box. Two visual variants:
#   - open box (cardboard, label, optional tape strip)
#   - sealed crate (wooden planks, iron straps, hazard label) — Task 9
# Pure rendering; takes resolved trait values, not dep ids.
extends RefCounted

const _BoxTraits = preload("res://scripts/BoxTraits.gd")

# Maps grain palette entries to albedo colors.
const GRAIN_COLORS = {
    "cardboard-light":  Color(0.86, 0.72, 0.50),
    "cardboard-medium": Color(0.78, 0.62, 0.40),
    "cardboard-dark":   Color(0.65, 0.50, 0.32),
    "kraft":            Color(0.74, 0.58, 0.36),
    "pine":             Color(0.76, 0.62, 0.40),
    "oak-light":        Color(0.66, 0.50, 0.32),
    "oak-dark":         Color(0.45, 0.32, 0.20),
    "walnut":           Color(0.34, 0.22, 0.14),
    "mahogany":         Color(0.40, 0.20, 0.14),
    "plywood":          Color(0.78, 0.66, 0.46),
    "particle-board":   Color(0.62, 0.52, 0.40),
    "plastic-blue":     Color(0.32, 0.40, 0.62),
    "plastic-grey":     Color(0.55, 0.56, 0.58),
    "plastic-white":    Color(0.85, 0.85, 0.84),
    "metal-grey":       Color(0.50, 0.52, 0.56),
    "metal-rust":       Color(0.55, 0.32, 0.20),
}

const TAPE_COLOR := Color(0.80, 0.74, 0.55)  # generic tape; refined by strap palette later

# Builds one box. Returns a Node3D rooted at the box's near-left-bottom corner
# (so the caller can `node.position = layout.position` directly).
#
# dims  : Vector3(width_along_wall, depth_into_room, height)
# traits: from BoxTraits.traits_for
# label : the dep id / label string (may be empty)
func build(dims: Vector3, traits: Dictionary, label: String) -> Node3D:
    var root := Node3D.new()

    # Sealed crates use a different builder (Task 9).
    if traits.seal == "sealed-WASM":
        return _build_sealed(root, dims, traits, label)

    return _build_open(root, dims, traits, label)

func _build_open(root: Node3D, dims: Vector3, traits: Dictionary, label: String) -> Node3D:
    # Body — single colored box mesh.
    var body := MeshInstance3D.new()
    var bm := BoxMesh.new()
    bm.size = dims
    body.mesh = bm
    body.position = Vector3(dims.y / 2.0, dims.z / 2.0, dims.x / 2.0)  # center within local frame
    var color: Color = GRAIN_COLORS.get(traits.grain, Color(0.78, 0.62, 0.40))
    body.material_override = _mat(color, 0.85)
    root.add_child(body)

    # Open-top interior cap: a darker rectangle slightly inset from the top face.
    # Sits 0.02 voxels below the top to read as "open box, dark inside".
    var interior := MeshInstance3D.new()
    var inset := 0.10
    var ibm := BoxMesh.new()
    ibm.size = Vector3(max(dims.y - 2.0 * inset, 0.01), 0.04, max(dims.x - 2.0 * inset, 0.01))
    interior.mesh = ibm
    interior.position = Vector3(dims.y / 2.0, dims.z - 0.02, dims.x / 2.0)
    interior.material_override = _mat(Color(0.16, 0.11, 0.07), 0.95)
    root.add_child(interior)

    # Tape strip across the front face when traits.seal == "taped".
    if traits.seal == "taped":
        var tape := MeshInstance3D.new()
        var tbm := BoxMesh.new()
        tbm.size = Vector3(0.02, dims.z * 0.18, dims.x)
        tape.mesh = tbm
        tape.position = Vector3(0.0, dims.z * 0.55, dims.x / 2.0)
        tape.material_override = _mat(TAPE_COLOR, 0.7)
        root.add_child(tape)

    # Label3D on the front face (the face at local x = 0, facing -X).
    if label != "":
        var l := Label3D.new()
        l.text = label
        l.position = Vector3(-0.01, dims.z / 2.0, dims.x / 2.0)
        # Face -X (front of box).
        l.basis = Basis(Vector3.BACK, Vector3.UP, Vector3.LEFT)
        # Pixel size scales with box height so labels stay readable across box sizes.
        l.pixel_size = clamp(dims.z / 200.0, 0.01, 0.06)
        l.modulate = Color(0.18, 0.13, 0.08)
        l.no_depth_test = false
        root.add_child(l)

    return root

# Stub — Task 9 replaces this.
func _build_sealed(root: Node3D, dims: Vector3, traits: Dictionary, label: String) -> Node3D:
    # Placeholder: render as a dark box so we can see something while task 9 is pending.
    var body := MeshInstance3D.new()
    var bm := BoxMesh.new()
    bm.size = dims
    body.mesh = bm
    body.position = Vector3(dims.y / 2.0, dims.z / 2.0, dims.x / 2.0)
    body.material_override = _mat(Color(0.28, 0.18, 0.10), 0.9)
    root.add_child(body)
    return root

func _mat(color: Color, roughness: float) -> StandardMaterial3D:
    var m := StandardMaterial3D.new()
    m.albedo_color = color
    m.roughness = roughness
    return m
```

- [ ] **Step 2: Create a sandbox scene that renders one open box**

Create `phase2/scenes/BoxMeshSandbox.tscn` by writing this file content:

```
[gd_scene load_steps=3 format=3]

[ext_resource type="Script" path="res://scripts/BoxMeshSandboxRoot.gd" id="1"]

[node name="Root" type="Node3D"]
script = ExtResource("1")
```

Create `phase2/scripts/BoxMeshSandboxRoot.gd`:

```gdscript
# Temporary visual harness for BoxMesh iteration. Deleted in Task 12.
extends Node3D

const _BoxTraits = preload("res://scripts/BoxTraits.gd")
const _BoxMesh = preload("res://scripts/BoxMesh.gd")

func _ready() -> void:
    # Camera + light.
    var cam := Camera3D.new()
    cam.position = Vector3(8, 6, 8)
    cam.look_at(Vector3(2, 1.5, 2), Vector3.UP)
    add_child(cam)
    var light := DirectionalLight3D.new()
    light.rotation_degrees = Vector3(-50, 35, 0)
    light.light_energy = 1.1
    add_child(light)

    # Build one open box from a known dep id.
    var traits = _BoxTraits.new()
    var bm = _BoxMesh.new()
    var t = traits.traits_for("@noble/curves", false)
    var node = bm.build(Vector3(2.0, 1.5, 1.2), t, "@noble/curves")
    add_child(node)
```

- [ ] **Step 3: Run the sandbox in the open Godot window (live-reload)**

The user runs Godot with `-r` (per memory `feedback_godot_hot_reload.md`); they don't need to restart. To switch the running window to the sandbox scene, they can open it via the Godot editor's scene picker or run:

```bash
~/.local/bin/godot --path /home/mwaddip/projects/codepalace/phase2 res://scenes/BoxMeshSandbox.tscn
```

Expected: a single tan/brown box visible against the default Godot grey background. Front face has the label "@noble/curves".

If the box is invisible, the most likely cause is camera framing. Pull the camera back and re-aim.

- [ ] **Step 4: Headless smoke check (no script-parse errors)**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 --quit-after 2
```

Expected: clean exit (no errors about `BoxMesh.gd` or `BoxMeshSandboxRoot.gd` not parsing). Exit code 0.

- [ ] **Step 5: Commit**

```bash
cd /home/mwaddip/projects/codepalace
git add phase2/scripts/BoxMesh.gd phase2/scripts/BoxMeshSandboxRoot.gd phase2/scenes/BoxMeshSandbox.tscn
git commit -m "$(cat <<'EOF'
phase2: BoxMesh open-box builder + sandbox scene

Cardboard-coloured box with darker open-top inset, optional tape strip,
front-face Label3D scaled to box height. Grain palette → albedo color
table. Sandbox scene renders one box for visual iteration; will be
removed once integration into PalaceRenderer lands.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 9: BoxMesh — sealed crate (WASM) primitive

**Files:**
- Modify: `phase2/scripts/BoxMesh.gd` (replace `_build_sealed` stub)
- Modify: `phase2/scripts/BoxMeshSandboxRoot.gd` (add a sealed crate next to the open box)

**Why:** The whole point of the sealed visual is the *"you cannot see what's inside"* moment. The crate must read as visibly heavier and more ominous than an open box from any reasonable angle.

Strategy: same `BoxMesh` body but with darker wood albedo, a top-cap with iron-strap rectangles overlaid, vertical plank dividers as thin protruding ridges on the front face, and a hazard-stencil label (yellow-bordered rectangle with the package name).

- [ ] **Step 1: Replace `_build_sealed` in BoxMesh.gd**

Replace the `_build_sealed` function in `phase2/scripts/BoxMesh.gd` with:

```gdscript
func _build_sealed(root: Node3D, dims: Vector3, traits: Dictionary, label: String) -> Node3D:
    # Body — wooden box, darker than cardboard.
    var body := MeshInstance3D.new()
    var bm := BoxMesh.new()
    bm.size = dims
    body.mesh = bm
    body.position = Vector3(dims.y / 2.0, dims.z / 2.0, dims.x / 2.0)
    var wood: Color = GRAIN_COLORS.get(traits.grain, Color(0.40, 0.26, 0.16))
    # Force wood-tone darker if grain trait would be cardboard.
    if String(traits.grain).begins_with("cardboard"):
        wood = Color(0.40, 0.26, 0.16)
    body.material_override = _mat(wood, 0.92)
    root.add_child(body)

    # Vertical plank ridges on the front face — three thin protruding bars.
    var plank_count := 3
    for i in range(1, plank_count + 1):
        var ridge := MeshInstance3D.new()
        var rbm := BoxMesh.new()
        rbm.size = Vector3(0.02, dims.z * 0.96, 0.04)
        ridge.mesh = rbm
        var z_pos = dims.x * (float(i) / float(plank_count + 1))
        ridge.position = Vector3(0.0, dims.z / 2.0, z_pos)
        ridge.material_override = _mat(wood.darkened(0.35), 0.95)
        root.add_child(ridge)

    # Iron straps on the top — two thin dark bars across the depth.
    for s in [0.30, 0.70]:
        var strap := MeshInstance3D.new()
        var sbm := BoxMesh.new()
        sbm.size = Vector3(dims.y * 0.96, 0.04, 0.10)
        strap.mesh = sbm
        strap.position = Vector3(dims.y / 2.0, dims.z + 0.01, dims.x * s)
        strap.material_override = _mat(Color(0.10, 0.08, 0.06), 0.55)
        root.add_child(strap)

    # Hazard-stencil label panel — yellow border rectangle with the text.
    if label != "":
        var panel := MeshInstance3D.new()
        var pbm := BoxMesh.new()
        var panel_w := min(dims.z * 0.55, dims.x * 0.6)
        var panel_h := dims.z * 0.22
        pbm.size = Vector3(0.005, panel_h, panel_w)
        panel.mesh = pbm
        panel.position = Vector3(-0.01, dims.z * 0.45, dims.x / 2.0)
        var hazard := _mat(Color(0.0, 0.0, 0.0, 0.0), 1.0)
        hazard.albedo_color = Color(0.05, 0.04, 0.03)
        panel.material_override = hazard
        root.add_child(panel)

        var l := Label3D.new()
        l.text = "WASM\n" + label
        l.position = Vector3(-0.02, dims.z * 0.45, dims.x / 2.0)
        l.basis = Basis(Vector3.BACK, Vector3.UP, Vector3.LEFT)
        l.pixel_size = clamp(dims.z / 220.0, 0.01, 0.05)
        l.modulate = Color(0.92, 0.74, 0.18)
        l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
        root.add_child(l)

    return root
```

- [ ] **Step 2: Add a sealed crate to the sandbox scene**

Modify `phase2/scripts/BoxMeshSandboxRoot.gd`'s `_ready()` to add a second box after the first one. Replace the existing `_ready` body with:

```gdscript
func _ready() -> void:
    var cam := Camera3D.new()
    cam.position = Vector3(10, 7, 10)
    cam.look_at(Vector3(3, 1.5, 2), Vector3.UP)
    add_child(cam)
    var light := DirectionalLight3D.new()
    light.rotation_degrees = Vector3(-50, 35, 0)
    light.light_energy = 1.1
    add_child(light)

    var traits = _BoxTraits.new()
    var bm = _BoxMesh.new()

    # Open box (left)
    var open_t = traits.traits_for("@noble/curves", false)
    var open_node = bm.build(Vector3(2.0, 1.5, 1.2), open_t, "@noble/curves")
    open_node.position = Vector3(0, 0, 0)
    add_child(open_node)

    # Sealed crate (right)
    var sealed_t = traits.traits_for("@some/wasm-pkg", true)
    var sealed_node = bm.build(Vector3(2.0, 1.5, 1.2), sealed_t, "@some/wasm-pkg")
    sealed_node.position = Vector3(0, 0, 3.0)
    add_child(sealed_node)
```

- [ ] **Step 3: Reload the sandbox scene in Godot**

Per the hot-reload memory, the user can hit reload in their open window. Expected: two boxes side by side. The right one is darker, has 3 vertical plank ridges on the front, 2 iron straps across the top, and a yellow "WASM" label.

If the sealed crate looks identical to the open box, the most likely cause is `traits.seal` not being `"sealed-WASM"` — verify Task 4's `traits_for` correctly forces the override.

- [ ] **Step 4: Headless smoke check**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 --quit-after 2
```

Expected: clean exit, exit code 0.

- [ ] **Step 5: Commit**

```bash
cd /home/mwaddip/projects/codepalace
git add phase2/scripts/BoxMesh.gd phase2/scripts/BoxMeshSandboxRoot.gd
git commit -m "$(cat <<'EOF'
phase2: BoxMesh sealed-crate variant for WASM deps

Wooden body + 3 vertical plank ridges on the front + 2 iron straps on
the top + hazard-stencil yellow label reading 'WASM\\n<dep>'. Reads as
visibly heavier than open boxes from any reasonable angle. Triggered
when traits.seal == 'sealed-WASM' (forced by dep.sealed=true override).

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 10: Wire boxes into PalaceRenderer

**Files:**
- Modify: `phase2/scripts/PalaceRenderer.gd`

**Why:** Connect the new units (BoxTraits, BoxLayout, BoxMesh) into the existing rebuild pipeline. Three integration points:

1. `_collect_rooms_recursive` must retain `deps` per room (currently it discards them after summing into `dep_bytes`).
2. After room sizes are known, run `_compute_box_calibration` and store `_box_bpv`.
3. After each room is drawn in `_build_side`, call `_populate_room_boxes` to add box meshes inside the room volume.

- [ ] **Step 1: Read the current `_collect_rooms_recursive` to confirm the modification site**

```bash
sed -n '113,140p' /home/mwaddip/projects/codepalace/phase2/scripts/PalaceRenderer.gd
```

Confirm lines 113–140 match the version in this plan (the function body that builds room dicts).

- [ ] **Step 2: Add module-level constants and state in PalaceRenderer.gd**

In `phase2/scripts/PalaceRenderer.gd`, after the existing `_bytes_per_voxel` declaration (around line 35), insert:

```gdscript
# --- Box rendering ---
const _BoxLayout = preload("res://scripts/BoxLayout.gd")
const _BoxTraits = preload("res://scripts/BoxTraits.gd")
const _BoxMesh   = preload("res://scripts/BoxMesh.gd")

const BOX_CEILING_CLEARANCE: float = 0.4
const BOX_WALL_PADDING:      float = 0.2

var _fill_factor: float = 0.75
var _box_bpv:     float = 1.0
```

- [ ] **Step 3: Extend `_collect_rooms_recursive` to retain deps**

Modify the room-dict-construction in `_collect_rooms_recursive`. Find the existing block:

```gdscript
out.append({
    "id":         node.get("id", "?"),
    "label":      node.get("label", "?"),
    "z_width":    side,
    "x_depth":    side,
    "code_bytes": code_bytes,
    "dep_bytes":  dep_bytes,
})
```

Replace it with:

```gdscript
out.append({
    "id":         node.get("id", "?"),
    "label":      node.get("label", "?"),
    "z_width":    side,
    "x_depth":    side,
    "code_bytes": code_bytes,
    "dep_bytes":  dep_bytes,
    "deps":       (deps if deps is Array else []),
})
```

(`deps` is already in scope from earlier in the same function.)

- [ ] **Step 4: Insert calibration call into `_rebuild_palace`**

In `_rebuild_palace`, after `_assign_sides()`, insert:

```gdscript
    var box_layout := _BoxLayout.new()
    _box_bpv = box_layout.compute_calibration(_rooms, _fill_factor, ROOM_H)
```

The calibration uses the full `_rooms` array (all rooms, not just one side). It runs once per rebuild, before any room geometry is placed.

- [ ] **Step 5: Add `_populate_room_boxes` and call it from `_build_side`**

Append to the end of `phase2/scripts/PalaceRenderer.gd`:

```gdscript
# ---------- box population ----------

func _populate_room_boxes(room: Dictionary, hall_edge_x: float, sign_x: int, z_start: float) -> void:
    if room.get("deps", []).is_empty():
        return
    var box_layout := _BoxLayout.new()
    var traits := _BoxTraits.new()
    var box_mesh := _BoxMesh.new()
    var layouts: Array = box_layout.layout_room(
        room, _box_bpv, ROOM_H, BOX_CEILING_CLEARANCE, BOX_WALL_PADDING
    )
    for l in layouts:
        var t: Dictionary = traits.traits_for(String(l.dep.get("id", "")), bool(l.dep.get("sealed", false)))
        var node: Node3D = box_mesh.build(l.dims, t, String(l.dep.get("label", l.dep.get("id", ""))))

        # Local layout coords: position.x = back-wall offset (back→front),
        #                     position.z = wall-axis offset (left→right as you walk in).
        # Translate to world coords for the room's side:
        #   East room (sign_x=+1): back wall at x = hall_edge_x + x_depth, "left" = north (low z).
        #   West room (sign_x=-1): back wall at x = hall_edge_x - x_depth, "left" = south (high z).
        var x_depth: float = float(room.x_depth)
        var z_width: float = float(room.z_width)
        var world_x: float
        var world_z: float
        if sign_x > 0:
            # East: back wall is at hall_edge_x + x_depth; box footprint extends back toward hall_edge_x.
            world_x = hall_edge_x + x_depth - l.position.x - l.dims.y
            world_z = z_start + l.position.z
        else:
            # West: back wall is at hall_edge_x - x_depth; box footprint extends toward hall_edge_x.
            # "Left as you walk in" mirrors to high-z, so the layout's z is measured from the south end of the room.
            world_x = hall_edge_x - x_depth + l.position.x
            world_z = z_start + z_width - l.position.z - l.dims.x
        node.position = Vector3(world_x, 0.0, world_z)
        _palace_root.add_child(node)
```

Now wire it into the side-build loop. Find `_build_side` (around line 363) and locate the inside-of-loop block:

```gdscript
    for i in rooms.size():
        var r = rooms[i]
        _draw_side_room(
            hall_edge_x, sign_x, z_cursor, float(r.z_width), float(r.x_depth), r.label, i
        )
        z_cursor += float(r.z_width)
```

Replace it with:

```gdscript
    for i in rooms.size():
        var r = rooms[i]
        _draw_side_room(
            hall_edge_x, sign_x, z_cursor, float(r.z_width), float(r.x_depth), r.label, i
        )
        _populate_room_boxes(r, hall_edge_x, sign_x, z_cursor)
        z_cursor += float(r.z_width)
```

- [ ] **Step 6: Verify by reloading the cardano scene in the open Godot window**

The user can switch back from the sandbox scene to the main Palace scene and reload. Expected: every room with non-empty deps now has visible boxes against its outer wall. The `src/` room should show a single dominant box (4MB `@noble/curves`) plus smaller siblings.

If boxes appear floating, mis-positioned, or clipping into walls, double-check the world-coord translation in `_populate_room_boxes` — the east/west mirroring is the most error-prone part.

If the headless smoke check passes but the box appears outside the room footprint, instrument with a `print()` of `world_x, world_z, l.dims` for the first box in src/ and verify against the room's expected bounds.

- [ ] **Step 7: Headless smoke check**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 --quit-after 5
```

Expected: clean exit, no parse errors.

- [ ] **Step 8: Re-run all tests to ensure no regression**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
```

Expected: all GUT tests still passing; total count = sentinel + traits + calibration + layout tests.

- [ ] **Step 9: Commit**

```bash
cd /home/mwaddip/projects/codepalace
git add phase2/scripts/PalaceRenderer.gd
git commit -m "$(cat <<'EOF'
phase2: wire boxes into PalaceRenderer rebuild pipeline

_collect_rooms_recursive retains deps[]; _rebuild_palace calls
BoxLayout.compute_calibration after side assignment; _build_side calls
_populate_room_boxes per room which runs layout → traits → mesh and
attaches box Node3Ds to _palace_root. World-coord translation handles
east/west mirroring so 'left as you walk in' reads consistently.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 11: HUD — `fill_factor` slider

**Files:**
- Modify: `phase2/scripts/PalaceRenderer.gd` (extend `_build_ui` and add callback)

**Why:** The `fill_factor` is the user-facing tunable for box density. Live slider lets the user dial in the visual sweet spot the way `LOG_SIDE_K`/`P`/`bytes_per_voxel` already work.

- [ ] **Step 1: Add a label var and the slider row to `_build_ui`**

In `phase2/scripts/PalaceRenderer.gd`, near the other label vars (around line 60):

```gdscript
var _ff_value_label: Label
```

In `_build_ui` (around line 226), after the existing slider rows, add:

```gdscript
    _ff_value_label = _add_knob_row(vbox, "fill_factor", _fill_factor, 0.05, 0.95, 0.05, _on_ff_changed)
```

- [ ] **Step 2: Add the callback**

Append the callback alongside `_on_k_changed` etc. (around line 252):

```gdscript
func _on_ff_changed(v: float) -> void:
    _fill_factor = v
    _ff_value_label.text = "%.2f" % v
    _rebuild_palace()
```

- [ ] **Step 3: Verify in the open Godot window**

Reload the Palace scene. A new `fill_factor` slider appears in the HUD. Drag it from 0.05 to 0.95: boxes scale uniformly across the scene; the densest room is always the visual maximum and never overflows.

- [ ] **Step 4: Headless smoke check**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 --quit-after 2
```

Expected: clean exit.

- [ ] **Step 5: Commit**

```bash
cd /home/mwaddip/projects/codepalace
git add phase2/scripts/PalaceRenderer.gd
git commit -m "$(cat <<'EOF'
phase2: HUD slider for fill_factor (live box-density tuning)

Joins the existing K/P/bpv slider stack. Default 0.75. Range 0.05-0.95.
Each change triggers _rebuild_palace which re-derives _box_bpv from the
densest-dep room and re-lays out every room's boxes.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 12: Visual calibration, sandbox cleanup, memory updates

**Files:**
- Delete: `phase2/scenes/BoxMeshSandbox.tscn`
- Delete: `phase2/scripts/BoxMeshSandboxRoot.gd`
- Create: `~/.claude/projects/-home-mwaddip-projects-codepalace/memory/project_box_rendering.md`
- Modify: `~/.claude/projects/-home-mwaddip-projects-codepalace/memory/MEMORY.md`

**Why:** Final pass — calibrate `fill_factor` against the real corpus, lock in any palette tweaks the visual surfaced, remove the sandbox harness, and update memory so future sessions continue from the calibrated baseline.

- [ ] **Step 1: Live-iterate `fill_factor` against the cardano scene**

With Godot open on the Palace scene, drag `fill_factor` and find the value where:
- `src/` reads as *"this room is mostly @noble/curves"* — one giant box dominating the back wall.
- Other rooms with deps show visibly smaller box walls — proportional, not flat.
- Walking space remains (you can imagine moving through every room).

Record the chosen value. The default 0.75 may be right; 0.6–0.85 is the expected band.

If a palette entry produces an unreadable visual (e.g. label color clashes with wood), edit the relevant constant in `BoxTraits.gd` or `BoxMesh.gd` and reload. Re-run the GUT tests after any source edit:

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
```

- [ ] **Step 2: Update the default `fill_factor` constant if the calibrated value isn't 0.75**

In `phase2/scripts/PalaceRenderer.gd`, find:

```gdscript
var _fill_factor: float = 0.75
```

Replace `0.75` with the chosen value. (If the chosen value IS 0.75, skip this step.)

- [ ] **Step 3: Delete the sandbox harness**

```bash
rm /home/mwaddip/projects/codepalace/phase2/scenes/BoxMeshSandbox.tscn
rm /home/mwaddip/projects/codepalace/phase2/scripts/BoxMeshSandboxRoot.gd
```

If `phase2/scenes/` becomes empty after this, leave the empty directory in place — the main `Palace.tscn` lives there.

- [ ] **Step 4: Smoke + tests after cleanup**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 --quit-after 2 \
  && ~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
```

Expected: both runs succeed. The sandbox script's removal must not break anything (no other file imports it).

- [ ] **Step 5: Write the project memory**

Create `/home/mwaddip/.claude/projects/-home-mwaddip-projects-codepalace/memory/project_box_rendering.md`:

```markdown
---
name: Phase 2.4 box rendering — derived bpv, no overflow possible
description: BoxLayout calibrates box_bytes_per_voxel from the densest-dep room with HUD-tunable fill_factor; 4MB @noble/curves dominates src/ as designed; 12-task TDD plan executed
type: project
---
Phase 2.4 ships boxes against the back wall of every room. Spec at
`docs/superpowers/specs/2026-04-18-codepalace-boxes-design.md`; plan
at `docs/superpowers/plans/2026-04-18-codepalace-boxes.md`.

**Architecture.** Three pure-function units in GDScript:
- `phase2/scripts/BoxTraits.gd` — SHA-256 → 8 trait slots with palette tables (port of `analyzers/ts/src/hash.ts`, parity-tested against pinned TS fixtures).
- `phase2/scripts/BoxLayout.gd` — `compute_calibration` (densest-dep room → bpv) + `layout_room` (bytes-desc packing along back wall, multi-row growth).
- `phase2/scripts/BoxMesh.gd` — open-box vs sealed-crate visual variants.

Wired into `PalaceRenderer.gd` via `_populate_room_boxes` called from `_build_side`. HUD `fill_factor` slider joins the K/P/bpv stack.

**Calibrated `fill_factor` for cardano corpus:** <CHOSEN_VALUE>. Confirmed visually: `src/` dominated by `@noble/curves` (4MB) as a single giant box; other rooms proportional; walking space preserved.

**No-overflow guarantee.** `box_bytes_per_voxel = max_dep_density / fill_factor` derived per scene. Densest room renders at `fill_factor × room_volume`; every other room fits with margin. Recalibrates automatically for new corpora.

**Sealed crates.** Currently triggered only by analyzer's `.wasm` heuristic (`analyzers/ts/src/deps.ts::isSealed`). At time of writing, no dep in cardano-scene.json triggers it; the visual is verified via the (now-deleted) BoxMeshSandbox harness.

**How to apply.**
- Future furniture phase will populate `used_exports`/`total_exports` and unlock the partially-unpacked box visual (slot 7 reserved value, currently absent from PALETTE_SEAL).
- Re-tuning fill_factor: drag the HUD slider; reverting to <CHOSEN_VALUE> restores the sweet spot.
- Adding new corpora: calibration auto-adapts. If the densest room changes, `_box_bpv` recomputes on rebuild.
- Touching trait palettes: the 16-entry size invariant is checked by `test_all_palettes_are_size_16`. Don't break it.
```

Replace `<CHOSEN_VALUE>` with the calibrated number from Step 2.

- [ ] **Step 6: Add an entry to MEMORY.md**

In `/home/mwaddip/.claude/projects/-home-mwaddip-projects-codepalace/memory/MEMORY.md`, append a new line under the existing list:

```
- [Phase 2.4 box rendering shipped](project_box_rendering.md) — derived bpv calibration + sealed/open visuals; cardano sweet-spot fill_factor recorded
```

- [ ] **Step 7: Commit (combined: code cleanup + memory)**

```bash
cd /home/mwaddip/projects/codepalace
git add phase2/scripts/PalaceRenderer.gd
# Sandbox files were deleted via rm — git tracks the deletion.
git add -u phase2/scenes/ phase2/scripts/
git commit -m "$(cat <<'EOF'
phase2: lock fill_factor default and remove BoxMesh sandbox

Visual calibration against blockhost-engine-cardano completed; sandbox
harness removed now that integration is verified end-to-end. Project
memory records the chosen fill_factor and the no-overflow architecture.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

(Note: the memory file lives outside the project repo — it does not get committed here.)

- [ ] **Step 8: Final verification — full test run + visual smoke**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 --quit-after 3
```

Expected: tests all green, headless run clean. Then in the open Godot window, reload the Palace scene one final time and confirm the §13.2 success criteria from the spec:
- Walking into `src/` reveals "this room is mostly @noble/curves."
- Smaller rooms have proportionally smaller box walls.
- Sealed crates (none in cardano corpus, but the sandbox proved the visual) feel visibly heavier than open boxes.
- `fill_factor` slider feels intuitive — up = more crowded, down = more open.

---

## Spec coverage check (self-review)

| Spec section | Implemented in task |
|---|---|
| §3.1 In scope: one box per dep | Task 7 (one layout per dep) |
| §3.1 Linear bytes volume | Task 6 (`compute_box_dims` solves for s = volume^(1/3)) |
| §3.1 Cube-preferred + flatten | Task 6 (height clamp + redistribute) |
| §3.1 Back wall placement | Task 7 (room-local coords) + Task 10 (world translation) |
| §3.1 Bytes-desc, mirrored | Task 7 sort + Task 10 sign_x mirroring |
| §3.1 Multi-row growth | Task 7 (`row_back_offset`, `inter_row_gap`) |
| §3.1 Sealed-vs-open visual | Task 8 (open) + Task 9 (sealed) |
| §3.1 Derived `box_bytes_per_voxel` | Task 5 |
| §3.1 SHA-256 traits | Task 2 |
| §3.1 Trait palettes | Task 3 |
| §3.1 Front-face Label3D | Task 8 + Task 9 |
| §4 Visual language | Task 8 + Task 9 |
| §5 Geometry | Task 6 |
| §6 Calibration (no-overflow) | Task 5 |
| §7 Wall packing | Task 7 |
| §8 Trait derivation + palettes | Tasks 2, 3, 4 |
| §9 Pipeline integration | Task 10 |
| §10 Contracts (DbC) | All test files enforce per-unit pre/post |
| §11.1 Pure-function tests | Tests in tasks 2, 3, 4, 5, 6, 7 |
| §11.2 Visual verification | Tasks 8, 9, 10, 12 |
| §11.3 Headless smoke test | Tasks 8, 9, 10, 11, 12 |
| §13.1 Mechanical success | Task 12 final verification |
| §13.2 Experiential success | Task 12 final verification |
| §14.4 Memory update | Task 12 step 5 |

No gaps.

## Self-review notes

- **Type consistency:** `BoxLayout.layout_room` returns `Array` of dicts with keys `position` (Vector3), `dims` (Vector3), `dep` (Dictionary). `_populate_room_boxes` reads exactly those keys. ✓
- **Method signatures:** `BoxTraits.traits_for(dep_id, sealed) → Dictionary` referenced consistently in BoxLayout and PalaceRenderer. ✓
- **Constant names:** `BOX_CEILING_CLEARANCE`, `BOX_WALL_PADDING` defined in PalaceRenderer; same numeric values used in test fixtures (`CEILING_CLEARANCE = 0.4`, `WALL_PADDING = 0.2`). ✓
- **Pinned hash fixtures** verified by running `node -e "..."` while writing the plan. The renderer port must produce these exact hex outputs — if it doesn't, Task 2 step 4 fails immediately.
- **Sandbox harness lifecycle:** created in Task 8, used in Tasks 8 & 9, deleted in Task 12 step 3. The sandbox is the only place sealed crates are visually verified during plan execution (the cardano corpus has no `.wasm` deps); without the sandbox, regressions in `_build_sealed` would slip past the headless tests.
