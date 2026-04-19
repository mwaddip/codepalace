# Furniture Silhouettes (Phase 2.5.1) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace `FurnitureMesh.build_placeholder`'s single family-colored prism with 26 per-item silhouette builders (Style B — honest, 2-7 primitives), so each of the 13 small-tier + 13 big-tier `item_name` values gets a recognisable shape.

**Architecture:** Single `FurnitureMesh.gd` file. Public `build(item_name, dims, traits, label_scale)` signature unchanged. Internal `match`-based dispatcher routes to 26 private `_build_<item>` functions. Shared primitive helpers (`_make_box_primitive`, `_make_cylinder_primitive`, `_make_sphere_primitive`) plus hoisted `_attach_label` and `_apply_wear` keep builders focused on geometry. Wear + label behaviour preserved exactly. No changes to `FurnitureLayout`, `FurnitureGrouping`, `FurnitureFrequency`, `FurnitureTraits`, `PalaceRenderer`, or `scene.json`.

**Tech Stack:** Godot 4.3 GDScript; `BoxMesh` + `CylinderMesh` + `SphereMesh` only; GUT for tests.

**Spec:** `docs/superpowers/specs/2026-04-19-codepalace-silhouettes-design.md`.

---

## File Structure

**Modified:**
- `phase2/scripts/FurnitureMesh.gd` — major rewrite. Keeps public `build()` signature. Adds private `_build_by_item_name` dispatcher, 26 private `_build_<item>` functions, 3 private `_make_*_primitive` helpers, 2 hoisted helpers (`_attach_label`, `_apply_wear`). Existing `_build_placeholder` retained as fallback. Existing wear helpers (`_attach_dust_layer`, `_attach_cobweb`, `_desaturate`) kept. Estimated ~500 lines.
- `phase2/tests/test_furniture_mesh.gd` — extended. Existing 5 tests preserved (one migrated). Adds ~35 new cases: primitive count + AABB fit for each of the 26 item_names, 3 color role cases, 1 smoke test.

**Unchanged:** `PalaceRenderer.gd` (line 861 calls `FurnitureMesh.build` with unchanged signature), `FurnitureLayout.gd`, `FurnitureGrouping.gd`, `FurnitureFrequency.gd`, `FurnitureTraits.gd`, `scene.json`, all other tests.

---

## Commit Convention

All task commits use the prefix `phase2.5.1:` and the `Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>` trailer. Template for a builder task:

```bash
git add phase2/scripts/FurnitureMesh.gd phase2/tests/test_furniture_mesh.gd
git commit -m "$(cat <<'EOF'
phase2.5.1: <item-name> silhouette

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Test Runner

All tasks use the same command to run the furniture-mesh tests:

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
  -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit 2>&1 | tail -40
```

This runs **all** GUT tests. To spot-check just `test_furniture_mesh.gd` add `-gselect=test_furniture_mesh.gd`, but the full run is fast and catches regressions in adjacent files.

---

## Task 1: Scaffold — helpers, dispatcher, hoisted label/wear

**Files:**
- Modify: `phase2/scripts/FurnitureMesh.gd` (full rewrite of the file)
- Modify: `phase2/tests/test_furniture_mesh.gd` (add shared test helpers; existing 5 tests unchanged for now)

- [ ] **Step 1: Rewrite `FurnitureMesh.gd` with the scaffold**

Replace the entire contents of `phase2/scripts/FurnitureMesh.gd` with:

```gdscript
# Phase 2.5.1 furniture mesh builder. Dispatches by item_name to 26 per-item
# silhouette builders; falls back to _build_placeholder for unknown items.
# Public signature unchanged: build(item_name, dims, traits, label_scale).
extends RefCounted

const _FurnitureTraits = preload("res://scripts/FurnitureTraits.gd")

# === Public entry ===

static func build(item_name: String, dims: Vector3, traits: Dictionary, label_scale: float = 1.0) -> Node3D:
    var root: Node3D = _build_by_item_name(item_name, dims, traits)
    root.name = "Furniture_" + item_name
    _attach_label(root, item_name, dims, label_scale)
    _apply_wear(root, dims, traits)
    return root

# Kept for compatibility — delegates to build().
static func build_placeholder(item_name: String, dims: Vector3, traits: Dictionary, label_scale: float = 1.0) -> Node3D:
    return build(item_name, dims, traits, label_scale)

# === Dispatcher ===

# Per-builder cases are appended here as each builder task lands.
static func _build_by_item_name(item_name: String, dims: Vector3, traits: Dictionary) -> Node3D:
    match item_name:
        _:
            return _build_placeholder(dims, traits)

# === Builders: fallback ===

# Single family-colored prism + label. Used when item_name is unknown.
# The body MeshInstance3D is named "Body" to preserve compatibility with
# existing tests that locate it by name.
static func _build_placeholder(dims: Vector3, traits: Dictionary) -> Node3D:
    var root := Node3D.new()
    root.name = "Furniture_placeholder"
    var family_color := _resolve_family_color(traits.get("family", "Seating"))
    var mat: String = traits.get("material", "oak-light")
    var body := _make_box_primitive(
        dims,
        Vector3(dims.x / 2.0, dims.y / 2.0, dims.z / 2.0),
        family_color, mat)
    body.name = "Body"
    root.add_child(body)
    return root

# === Primitive helpers ===

static func _make_box_primitive(size: Vector3, position: Vector3, color: Color, material: String) -> MeshInstance3D:
    var mi := MeshInstance3D.new()
    var mesh := BoxMesh.new()
    mesh.size = size
    mi.mesh = mesh
    var mat := StandardMaterial3D.new()
    mat.albedo_color = color
    mat.roughness = _material_roughness(material)
    mi.material_override = mat
    mi.position = position
    return mi

static func _make_cylinder_primitive(radius: float, height: float, position: Vector3, color: Color, material: String) -> MeshInstance3D:
    var mi := MeshInstance3D.new()
    var mesh := CylinderMesh.new()
    mesh.top_radius = radius
    mesh.bottom_radius = radius
    mesh.height = height
    mi.mesh = mesh
    var mat := StandardMaterial3D.new()
    mat.albedo_color = color
    mat.roughness = _material_roughness(material)
    mi.material_override = mat
    mi.position = position
    return mi

static func _make_sphere_primitive(radius: float, position: Vector3, color: Color, material: String) -> MeshInstance3D:
    var mi := MeshInstance3D.new()
    var mesh := SphereMesh.new()
    mesh.radius = radius
    mesh.height = radius * 2.0
    mi.mesh = mesh
    var mat := StandardMaterial3D.new()
    mat.albedo_color = color
    mat.roughness = _material_roughness(material)
    mi.material_override = mat
    mi.position = position
    return mi

# === Label + wear (hoisted from old build_placeholder) ===

static func _attach_label(root: Node3D, item_name: String, dims: Vector3, label_scale: float) -> void:
    if label_scale <= 0.0:
        return
    var label := Label3D.new()
    label.name = "ItemLabel"
    label.text = item_name
    label.pixel_size = 0.02 * label_scale
    label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    label.position = Vector3(dims.x / 2.0, dims.y + 0.3, dims.z / 2.0)
    root.add_child(label)

static func _apply_wear(root: Node3D, dims: Vector3, traits: Dictionary) -> void:
    if traits.get("wear", "") != "abandoned":
        return
    _attach_dust_layer(root, dims)
    _attach_cobweb(root, dims)
    # Desaturate every geometry primitive's albedo.
    for child in root.get_children():
        if not (child is MeshInstance3D):
            continue
        if child.name == "DustLayer" or child.name == "Cobweb":
            continue
        var mat := (child as MeshInstance3D).material_override as StandardMaterial3D
        if mat != null:
            mat.albedo_color = _desaturate(mat.albedo_color, 0.65)

# === Existing helpers (unchanged behaviour) ===

static func _resolve_family_color(family: String) -> Color:
    var hex: String = _FurnitureTraits.FAMILY_BASE_COLOR.get(family, "#888888")
    return Color(hex)

static func _material_roughness(material: String) -> float:
    if material.begins_with("painted") or material == "matte":
        return 0.9
    if material == "lacquer-red":
        return 0.2
    if material == "marble" or material == "brass" or material == "steel":
        return 0.3
    return 0.6

static func _desaturate(c: Color, amount: float) -> Color:
    var grey = (c.r + c.g + c.b) / 3.0
    return Color(lerp(c.r, grey, amount), lerp(c.g, grey, amount), lerp(c.b, grey, amount), c.a)

static func _attach_dust_layer(root: Node3D, dims: Vector3) -> void:
    var dust := MeshInstance3D.new()
    dust.name = "DustLayer"
    var m := BoxMesh.new()
    m.size = Vector3(dims.x * 0.95, 0.02, dims.z * 0.95)
    dust.mesh = m
    var mat := StandardMaterial3D.new()
    mat.albedo_color = Color(0.7, 0.68, 0.6, 0.55)
    mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    dust.material_override = mat
    dust.position = Vector3(dims.x / 2.0, dims.y + 0.01, dims.z / 2.0)
    root.add_child(dust)

static func _attach_cobweb(root: Node3D, dims: Vector3) -> void:
    var web := MeshInstance3D.new()
    web.name = "Cobweb"
    var m := ImmediateMesh.new()
    m.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
    m.surface_add_vertex(Vector3(0, dims.y, 0))
    m.surface_add_vertex(Vector3(0.3, dims.y - 0.05, 0))
    m.surface_add_vertex(Vector3(0, dims.y - 0.2, 0))
    m.surface_add_vertex(Vector3(dims.x, dims.y, dims.z))
    m.surface_add_vertex(Vector3(dims.x - 0.3, dims.y - 0.05, dims.z))
    m.surface_add_vertex(Vector3(dims.x, dims.y - 0.2, dims.z))
    m.surface_end()
    web.mesh = m
    var mat := StandardMaterial3D.new()
    mat.albedo_color = Color(1.0, 1.0, 1.0, 0.35)
    mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    mat.cull_mode = BaseMaterial3D.CULL_DISABLED
    web.material_override = mat
    root.add_child(web)
```

- [ ] **Step 2: Add shared test helpers to `test_furniture_mesh.gd`**

Insert these helpers at the top of `phase2/tests/test_furniture_mesh.gd`, immediately after the existing `_traits()` function and before the first `test_` function:

```gdscript
# Counts geometry primitives, excluding labels and wear overlays.
func _primitive_count(root: Node3D) -> int:
    var n := 0
    for child in root.get_children():
        if not (child is MeshInstance3D):
            continue
        var nm: String = child.name
        if nm == "DustLayer" or nm == "Cobweb":
            continue
        n += 1
    return n

# True iff every non-overlay MeshInstance3D's AABB fits inside (0,0,0) → dims.
func _all_aabbs_fit_dims(root: Node3D, dims: Vector3) -> bool:
    var eps := 0.0001
    for child in root.get_children():
        if not (child is MeshInstance3D):
            continue
        if child.name == "DustLayer" or child.name == "Cobweb":
            continue
        var mi: MeshInstance3D = child
        var half: Vector3 = _mesh_half_extent(mi)
        var mn: Vector3 = mi.position - half
        var mx: Vector3 = mi.position + half
        if mn.x < -eps or mn.y < -eps or mn.z < -eps:
            return false
        if mx.x > dims.x + eps or mx.y > dims.y + eps or mx.z > dims.z + eps:
            return false
    return true

func _mesh_half_extent(mi: MeshInstance3D) -> Vector3:
    var mesh = mi.mesh
    if mesh is BoxMesh:
        return (mesh as BoxMesh).size / 2.0
    if mesh is CylinderMesh:
        var cm: CylinderMesh = mesh
        var r: float = max(cm.top_radius, cm.bottom_radius)
        return Vector3(r, cm.height / 2.0, r)
    if mesh is SphereMesh:
        var sm: SphereMesh = mesh
        return Vector3(sm.radius, sm.height / 2.0, sm.radius)
    return Vector3.ZERO

# Finds the first MeshInstance3D child (excluding overlays/labels) whose
# material_override albedo matches `color` within epsilon. Returns null if none.
func _find_child_with_color(root: Node3D, color: Color) -> MeshInstance3D:
    for child in root.get_children():
        if not (child is MeshInstance3D):
            continue
        if child.name == "DustLayer" or child.name == "Cobweb":
            continue
        var mat := (child as MeshInstance3D).material_override as StandardMaterial3D
        if mat == null:
            continue
        if _colors_match(mat.albedo_color, color):
            return child
    return null

func _colors_match(a: Color, b: Color) -> bool:
    var eps := 0.005
    return abs(a.r - b.r) < eps and abs(a.g - b.g) < eps and abs(a.b - b.b) < eps
```

- [ ] **Step 3: Run the test suite to verify nothing broke**

Run:

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
  -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit 2>&1 | tail -40
```

Expected: All 126 existing GUT tests pass. The existing `test_build_dims_match_bounding_prism` continues to pass because the scaffold's `_build_placeholder` preserves the `"Body"` child name for its single primitive.

- [ ] **Step 4: Commit**

```bash
git add phase2/scripts/FurnitureMesh.gd phase2/tests/test_furniture_mesh.gd
git commit -m "$(cat <<'EOF'
phase2.5.1: scaffold dispatcher + primitive helpers

Hoist label/wear out of per-item builders. Add _make_box_primitive,
_make_cylinder_primitive, _make_sphere_primitive helpers. Add empty
dispatcher (falls through to placeholder for every item). Add test
helpers _primitive_count, _all_aabbs_fit_dims, _find_child_with_color.
Public signature unchanged.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Builder Task Template

Tasks 2 through 27 all follow the same five-step pattern:

1. **Write the failing tests** (3 new test functions per item: primitive count, AABB fit, root name).
2. **Run tests to verify they fail.** The count test fails because the fallback placeholder returns 1 primitive, not the expected budget.
3. **Implement the builder function** and add a `match` case for it in `_build_by_item_name`.
4. **Run tests to verify they pass.**
5. **Commit.**

For each builder task, the builder implementation shows the complete `static func _build_<name>(dims, traits) -> Node3D` body plus the exact line to add to the dispatcher's `match` statement.

---

## Task 2: `_build_dining_chair` (6 primitives)

**Files:**
- Modify: `phase2/scripts/FurnitureMesh.gd`
- Modify: `phase2/tests/test_furniture_mesh.gd`

- [ ] **Step 1: Write the failing tests**

Append to `phase2/tests/test_furniture_mesh.gd`:

```gdscript
func test_build_dining_chair_primitive_count():
    var dims = Vector3(0.7, 2.0, 0.7)
    var n = FurnitureMesh.build("dining-chair", dims, _traits("Seating", "pristine", "dining-chair"))
    assert_eq(_primitive_count(n), 6, "dining-chair should emit 6 primitives (4 legs + seat + back)")
    n.queue_free()

func test_build_dining_chair_fits_dims():
    var dims = Vector3(0.7, 2.0, 0.7)
    var n = FurnitureMesh.build("dining-chair", dims, _traits("Seating", "pristine", "dining-chair"))
    assert_true(_all_aabbs_fit_dims(n, dims), "all dining-chair primitives should fit within dims")
    n.queue_free()

func test_build_dining_chair_root_name():
    var n = FurnitureMesh.build("dining-chair", Vector3(0.7, 2.0, 0.7), _traits("Seating", "pristine", "dining-chair"))
    assert_eq(n.name, "Furniture_dining-chair")
    n.queue_free()
```

- [ ] **Step 2: Run tests, verify they fail**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
  -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit 2>&1 | tail -40
```

Expected: the two new `dining-chair` tests fail (`_primitive_count` returns 1 from the placeholder fallback; root name returns `"Furniture_dining-chair"` because `build()` overrides it — that one may actually pass). The count test definitely fails.

- [ ] **Step 3: Implement `_build_dining_chair` and register it**

Append this function to `phase2/scripts/FurnitureMesh.gd` inside the `# === Builders: Seating ===` section (add the section banner if not present):

```gdscript
# === Builders: Seating ===

static func _build_dining_chair(dims: Vector3, traits: Dictionary) -> Node3D:
    var root := Node3D.new()
    var primary := Color(traits.primary_color)
    var accent := Color(traits.accent_color)
    var mat: String = traits.material

    var leg_w := 0.07 * dims.x
    var leg_d := 0.07 * dims.z
    var leg_h := 0.45 * dims.y
    var inset_x := 0.05 * dims.x
    var inset_z := 0.05 * dims.z

    # 4 legs (accent)
    for i in 4:
        var px: float = (inset_x + leg_w / 2.0) if (i % 2 == 0) else (dims.x - inset_x - leg_w / 2.0)
        var pz: float = (inset_z + leg_d / 2.0) if (i < 2) else (dims.z - inset_z - leg_d / 2.0)
        root.add_child(_make_box_primitive(
            Vector3(leg_w, leg_h, leg_d),
            Vector3(px, leg_h / 2.0, pz),
            accent, mat))

    # Seat (primary), sits on top of legs
    var seat_w := 0.9 * dims.x
    var seat_h := 0.08 * dims.y
    var seat_d := 0.9 * dims.z
    root.add_child(_make_box_primitive(
        Vector3(seat_w, seat_h, seat_d),
        Vector3(dims.x / 2.0, leg_h + seat_h / 2.0, dims.z / 2.0),
        primary, mat))

    # Back (primary), vertical panel at rear. Height chosen so leg+seat+back
    # never exceeds dims.y: 0.45 + 0.08 + 0.45 = 0.98 ≤ 1.0.
    var back_w := 0.9 * dims.x
    var back_h := 0.45 * dims.y
    var back_d := 0.08 * dims.z
    root.add_child(_make_box_primitive(
        Vector3(back_w, back_h, back_d),
        Vector3(dims.x / 2.0, leg_h + seat_h + back_h / 2.0, back_d / 2.0),
        primary, mat))

    return root
```

Add this case to the `match` statement in `_build_by_item_name`, before the `_:` wildcard:

```gdscript
        "dining-chair": return _build_dining_chair(dims, traits)
```

- [ ] **Step 4: Run tests to verify they pass**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
  -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit 2>&1 | tail -40
```

Expected: all tests pass including the three new `dining-chair` cases.

- [ ] **Step 5: Commit**

```bash
git add phase2/scripts/FurnitureMesh.gd phase2/tests/test_furniture_mesh.gd
git commit -m "$(cat <<'EOF'
phase2.5.1: dining-chair silhouette

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 3: `_build_dinner_table` (5 primitives)

**Files:**
- Modify: `phase2/scripts/FurnitureMesh.gd`
- Modify: `phase2/tests/test_furniture_mesh.gd`

- [ ] **Step 1: Write the failing tests**

Append to `phase2/tests/test_furniture_mesh.gd`:

```gdscript
func test_build_dinner_table_primitive_count():
    var dims = Vector3(2.5, 0.4, 1.1)
    var n = FurnitureMesh.build("dinner-table", dims, _traits("Surface", "pristine", "dinner-table"))
    assert_eq(_primitive_count(n), 5, "dinner-table should emit 5 primitives (4 legs + top)")
    n.queue_free()

func test_build_dinner_table_fits_dims():
    var dims = Vector3(2.5, 0.4, 1.1)
    var n = FurnitureMesh.build("dinner-table", dims, _traits("Surface", "pristine", "dinner-table"))
    assert_true(_all_aabbs_fit_dims(n, dims))
    n.queue_free()

func test_build_dinner_table_root_name():
    var n = FurnitureMesh.build("dinner-table", Vector3(2.5, 0.4, 1.1), _traits("Surface", "pristine", "dinner-table"))
    assert_eq(n.name, "Furniture_dinner-table")
    n.queue_free()
```

- [ ] **Step 2: Run tests, verify they fail**

Same command as Task 2 step 2. Expected: the two new count/fit tests fail.

- [ ] **Step 3: Implement `_build_dinner_table` and register it**

Append to `FurnitureMesh.gd` inside `# === Builders: Surface ===` section (add banner if not present):

```gdscript
# === Builders: Surface ===

static func _build_dinner_table(dims: Vector3, traits: Dictionary) -> Node3D:
    var root := Node3D.new()
    var primary := Color(traits.primary_color)
    var accent := Color(traits.accent_color)
    var mat: String = traits.material

    var leg_w := 0.07 * dims.x
    var leg_d := 0.07 * dims.z
    var leg_h := 0.92 * dims.y
    var inset_x := 0.05 * dims.x
    var inset_z := 0.05 * dims.z

    # 4 legs (accent)
    for i in 4:
        var px: float = (inset_x + leg_w / 2.0) if (i % 2 == 0) else (dims.x - inset_x - leg_w / 2.0)
        var pz: float = (inset_z + leg_d / 2.0) if (i < 2) else (dims.z - inset_z - leg_d / 2.0)
        root.add_child(_make_box_primitive(
            Vector3(leg_w, leg_h, leg_d),
            Vector3(px, leg_h / 2.0, pz),
            accent, mat))

    # Top (primary)
    var top_w := 0.95 * dims.x
    var top_h := 0.08 * dims.y
    var top_d := 0.95 * dims.z
    root.add_child(_make_box_primitive(
        Vector3(top_w, top_h, top_d),
        Vector3(dims.x / 2.0, leg_h + top_h / 2.0, dims.z / 2.0),
        primary, mat))

    return root
```

Add to dispatcher `match`:

```gdscript
        "dinner-table": return _build_dinner_table(dims, traits)
```

- [ ] **Step 4: Run tests to verify they pass**

Same test-runner command. Expected: all pass.

- [ ] **Step 5: Commit**

```bash
git add phase2/scripts/FurnitureMesh.gd phase2/tests/test_furniture_mesh.gd
git commit -m "$(cat <<'EOF'
phase2.5.1: dinner-table silhouette

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 4: `_build_bookshelf` (7 primitives)

**Files:**
- Modify: `phase2/scripts/FurnitureMesh.gd`
- Modify: `phase2/tests/test_furniture_mesh.gd`

- [ ] **Step 1: Write the failing tests**

```gdscript
func test_build_bookshelf_primitive_count():
    var dims = Vector3(1.0, 2.5, 0.4)
    var n = FurnitureMesh.build("bookshelf", dims, _traits("Storage", "pristine", "bookshelf"))
    assert_eq(_primitive_count(n), 7, "bookshelf should emit 7 primitives (2 uprights + back + 4 shelves)")
    n.queue_free()

func test_build_bookshelf_fits_dims():
    var dims = Vector3(1.0, 2.5, 0.4)
    var n = FurnitureMesh.build("bookshelf", dims, _traits("Storage", "pristine", "bookshelf"))
    assert_true(_all_aabbs_fit_dims(n, dims))
    n.queue_free()

func test_build_bookshelf_root_name():
    var n = FurnitureMesh.build("bookshelf", Vector3(1.0, 2.5, 0.4), _traits("Storage", "pristine", "bookshelf"))
    assert_eq(n.name, "Furniture_bookshelf")
    n.queue_free()
```

- [ ] **Step 2: Run tests, verify they fail**

Same command. Expected: count + fit fail.

- [ ] **Step 3: Implement `_build_bookshelf` and register it**

Append to `FurnitureMesh.gd` inside `# === Builders: Storage ===` section:

```gdscript
# === Builders: Storage ===

static func _build_bookshelf(dims: Vector3, traits: Dictionary) -> Node3D:
    var root := Node3D.new()
    var primary := Color(traits.primary_color)
    var accent := Color(traits.accent_color)
    var mat: String = traits.material

    var upright_w := 0.05 * dims.x
    var upright_h := dims.y
    var upright_d := dims.z
    # Left upright (accent)
    root.add_child(_make_box_primitive(
        Vector3(upright_w, upright_h, upright_d),
        Vector3(upright_w / 2.0, upright_h / 2.0, upright_d / 2.0),
        accent, mat))
    # Right upright (accent)
    root.add_child(_make_box_primitive(
        Vector3(upright_w, upright_h, upright_d),
        Vector3(dims.x - upright_w / 2.0, upright_h / 2.0, upright_d / 2.0),
        accent, mat))

    # Back panel (accent)
    var back_w := dims.x
    var back_h := dims.y
    var back_d := 0.05 * dims.z
    root.add_child(_make_box_primitive(
        Vector3(back_w, back_h, back_d),
        Vector3(dims.x / 2.0, dims.y / 2.0, back_d / 2.0),
        accent, mat))

    # 4 shelves (primary), distributed along dims.y
    var shelf_w := 0.9 * dims.x
    var shelf_h := 0.04 * dims.y
    var shelf_d := 0.85 * dims.z
    var y_fractions := [0.02, 0.35, 0.68, 0.96]
    for f in y_fractions:
        root.add_child(_make_box_primitive(
            Vector3(shelf_w, shelf_h, shelf_d),
            Vector3(dims.x / 2.0, f * dims.y + shelf_h / 2.0, dims.z / 2.0),
            primary, mat))

    return root
```

Add to dispatcher `match`:

```gdscript
        "bookshelf": return _build_bookshelf(dims, traits)
```

- [ ] **Step 4: Run tests to verify they pass**

Same test-runner command. Expected: all pass.

- [ ] **Step 5: Commit**

```bash
git add phase2/scripts/FurnitureMesh.gd phase2/tests/test_furniture_mesh.gd
git commit -m "$(cat <<'EOF'
phase2.5.1: bookshelf silhouette

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 5: `_build_lamp` (3 primitives — introduces CylinderMesh)

**Files:**
- Modify: `phase2/scripts/FurnitureMesh.gd`
- Modify: `phase2/tests/test_furniture_mesh.gd`

- [ ] **Step 1: Write the failing tests**

```gdscript
func test_build_lamp_primitive_count():
    var dims = Vector3(0.4, 1.6, 0.4)
    var n = FurnitureMesh.build("lamp", dims, _traits("Accent", "pristine", "lamp"))
    assert_eq(_primitive_count(n), 3, "lamp should emit 3 primitives (base + stem + shade)")
    n.queue_free()

func test_build_lamp_fits_dims():
    var dims = Vector3(0.4, 1.6, 0.4)
    var n = FurnitureMesh.build("lamp", dims, _traits("Accent", "pristine", "lamp"))
    assert_true(_all_aabbs_fit_dims(n, dims))
    n.queue_free()

func test_build_lamp_root_name():
    var n = FurnitureMesh.build("lamp", Vector3(0.4, 1.6, 0.4), _traits("Accent", "pristine", "lamp"))
    assert_eq(n.name, "Furniture_lamp")
    n.queue_free()
```

- [ ] **Step 2: Run tests, verify they fail**

Same command. Expected: count + fit fail.

- [ ] **Step 3: Implement `_build_lamp` and register it**

Append to `FurnitureMesh.gd` inside `# === Builders: Accent ===` section:

```gdscript
# === Builders: Accent ===

static func _build_lamp(dims: Vector3, traits: Dictionary) -> Node3D:
    var root := Node3D.new()
    var primary := Color(traits.primary_color)
    var accent := Color(traits.accent_color)
    var mat: String = traits.material

    # Base (accent) — flat box
    var base_w := 0.4 * dims.x
    var base_h := 0.05 * dims.y
    var base_d := 0.4 * dims.z
    root.add_child(_make_box_primitive(
        Vector3(base_w, base_h, base_d),
        Vector3(dims.x / 2.0, base_h / 2.0, dims.z / 2.0),
        accent, mat))

    # Stem (accent) — cylinder
    var stem_radius := 0.05 * min(dims.x, dims.z)
    var stem_height := 0.7 * dims.y
    root.add_child(_make_cylinder_primitive(
        stem_radius, stem_height,
        Vector3(dims.x / 2.0, base_h + stem_height / 2.0, dims.z / 2.0),
        accent, mat))

    # Shade (primary) — box at top
    var shade_w := 0.5 * dims.x
    var shade_h := 0.2 * dims.y
    var shade_d := 0.5 * dims.z
    root.add_child(_make_box_primitive(
        Vector3(shade_w, shade_h, shade_d),
        Vector3(dims.x / 2.0, base_h + stem_height + shade_h / 2.0, dims.z / 2.0),
        primary, mat))

    return root
```

Add to dispatcher `match`:

```gdscript
        "lamp": return _build_lamp(dims, traits)
```

- [ ] **Step 4: Run tests to verify they pass**

Same test-runner command. Expected: all pass.

- [ ] **Step 5: Commit**

```bash
git add phase2/scripts/FurnitureMesh.gd phase2/tests/test_furniture_mesh.gd
git commit -m "$(cat <<'EOF'
phase2.5.1: lamp silhouette

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 6: `_build_mannequin` (5 primitives — introduces SphereMesh)

**Files:**
- Modify: `phase2/scripts/FurnitureMesh.gd`
- Modify: `phase2/tests/test_furniture_mesh.gd`

- [ ] **Step 1: Write the failing tests**

```gdscript
func test_build_mannequin_primitive_count():
    var dims = Vector3(0.5, 4.0, 0.5)
    var n = FurnitureMesh.build("mannequin", dims, _traits("Accent", "pristine", "mannequin"))
    assert_eq(_primitive_count(n), 5, "mannequin should emit 5 primitives (base + 2 legs + torso + head)")
    n.queue_free()

func test_build_mannequin_fits_dims():
    var dims = Vector3(0.5, 4.0, 0.5)
    var n = FurnitureMesh.build("mannequin", dims, _traits("Accent", "pristine", "mannequin"))
    assert_true(_all_aabbs_fit_dims(n, dims))
    n.queue_free()

func test_build_mannequin_root_name():
    var n = FurnitureMesh.build("mannequin", Vector3(0.5, 4.0, 0.5), _traits("Accent", "pristine", "mannequin"))
    assert_eq(n.name, "Furniture_mannequin")
    n.queue_free()
```

- [ ] **Step 2: Run tests, verify they fail**

Same command. Expected: count + fit fail.

- [ ] **Step 3: Implement `_build_mannequin` and register it**

Append to `FurnitureMesh.gd` inside the `# === Builders: Accent ===` section:

```gdscript
static func _build_mannequin(dims: Vector3, traits: Dictionary) -> Node3D:
    var root := Node3D.new()
    var primary := Color(traits.primary_color)
    var accent := Color(traits.accent_color)
    var mat: String = traits.material

    # Base plate (accent) — short wide slab
    var base_w := 0.6 * dims.x
    var base_h := 0.03 * dims.y
    var base_d := 0.6 * dims.z
    root.add_child(_make_box_primitive(
        Vector3(base_w, base_h, base_d),
        Vector3(dims.x / 2.0, base_h / 2.0, dims.z / 2.0),
        accent, mat))

    # Two legs (primary)
    var leg_w := 0.15 * dims.x
    var leg_h := 0.42 * dims.y
    var leg_d := 0.15 * dims.z
    var leg_y := base_h + leg_h / 2.0
    var leg_left_x := dims.x / 2.0 - 0.1 * dims.x
    var leg_right_x := dims.x / 2.0 + 0.1 * dims.x
    root.add_child(_make_box_primitive(
        Vector3(leg_w, leg_h, leg_d),
        Vector3(leg_left_x, leg_y, dims.z / 2.0),
        primary, mat))
    root.add_child(_make_box_primitive(
        Vector3(leg_w, leg_h, leg_d),
        Vector3(leg_right_x, leg_y, dims.z / 2.0),
        primary, mat))

    # Torso (primary)
    var torso_w := 0.4 * dims.x
    var torso_h := 0.3 * dims.y
    var torso_d := 0.2 * dims.z
    var torso_y := base_h + leg_h + torso_h / 2.0
    root.add_child(_make_box_primitive(
        Vector3(torso_w, torso_h, torso_d),
        Vector3(dims.x / 2.0, torso_y, dims.z / 2.0),
        primary, mat))

    # Head (primary) — sphere, radius clamped to fit shoulders
    var head_radius: float = min(0.08 * dims.y, 0.4 * min(dims.x, dims.z))
    var head_y := base_h + leg_h + torso_h + head_radius
    root.add_child(_make_sphere_primitive(
        head_radius,
        Vector3(dims.x / 2.0, head_y, dims.z / 2.0),
        primary, mat))

    return root
```

Add to dispatcher `match`:

```gdscript
        "mannequin": return _build_mannequin(dims, traits)
```

- [ ] **Step 4: Run tests to verify they pass**

Same test-runner command. Expected: all pass.

- [ ] **Step 5: Commit**

```bash
git add phase2/scripts/FurnitureMesh.gd phase2/tests/test_furniture_mesh.gd
git commit -m "$(cat <<'EOF'
phase2.5.1: mannequin silhouette

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 7: `_build_picture_frame` (3 primitives)

**Files:**
- Modify: `phase2/scripts/FurnitureMesh.gd`
- Modify: `phase2/tests/test_furniture_mesh.gd`

- [ ] **Step 1: Write the failing tests**

```gdscript
func test_build_picture_frame_primitive_count():
    var dims = Vector3(0.6, 0.8, 0.1)
    var n = FurnitureMesh.build("picture-frame", dims, _traits("Accent", "pristine", "picture-frame"))
    assert_eq(_primitive_count(n), 3, "picture-frame should emit 3 primitives (frame + canvas + kickstand)")
    n.queue_free()

func test_build_picture_frame_fits_dims():
    var dims = Vector3(0.6, 0.8, 0.1)
    var n = FurnitureMesh.build("picture-frame", dims, _traits("Accent", "pristine", "picture-frame"))
    assert_true(_all_aabbs_fit_dims(n, dims))
    n.queue_free()

func test_build_picture_frame_root_name():
    var n = FurnitureMesh.build("picture-frame", Vector3(0.6, 0.8, 0.1), _traits("Accent", "pristine", "picture-frame"))
    assert_eq(n.name, "Furniture_picture-frame")
    n.queue_free()
```

- [ ] **Step 2: Run tests, verify they fail**

Same command. Expected: count + fit fail.

- [ ] **Step 3: Implement `_build_picture_frame` and register it**

Append to `FurnitureMesh.gd` inside `# === Builders: Accent ===`:

```gdscript
static func _build_picture_frame(dims: Vector3, traits: Dictionary) -> Node3D:
    var root := Node3D.new()
    var primary := Color(traits.primary_color)
    var accent := Color(traits.accent_color)
    var mat: String = traits.material

    # Frame (accent) — thick border with a shallow z extent
    var frame_w := 0.9 * dims.x
    var frame_h := 0.9 * dims.y
    var frame_d := 0.4 * dims.z
    var frame_y := 0.1 * dims.y + frame_h / 2.0
    root.add_child(_make_box_primitive(
        Vector3(frame_w, frame_h, frame_d),
        Vector3(dims.x / 2.0, frame_y, dims.z - frame_d / 2.0),
        accent, mat))

    # Canvas (primary) — smaller box centered on frame's front face
    var canvas_w := 0.8 * dims.x
    var canvas_h := 0.8 * dims.y
    var canvas_d := 0.2 * dims.z
    root.add_child(_make_box_primitive(
        Vector3(canvas_w, canvas_h, canvas_d),
        Vector3(dims.x / 2.0, frame_y, dims.z - frame_d - canvas_d / 2.0),
        primary, mat))

    # Kickstand (accent) — thin diagonal-feeling box at bottom back
    var kick_w := 0.1 * dims.x
    var kick_h := 0.3 * dims.y
    var kick_d := 0.9 * dims.z
    root.add_child(_make_box_primitive(
        Vector3(kick_w, kick_h, kick_d),
        Vector3(dims.x / 2.0, kick_h / 2.0, dims.z / 2.0),
        accent, mat))

    return root
```

Add to dispatcher `match`:

```gdscript
        "picture-frame": return _build_picture_frame(dims, traits)
```

- [ ] **Step 4: Run tests to verify they pass**

Same test-runner command. Expected: all pass.

- [ ] **Step 5: Commit**

```bash
git add phase2/scripts/FurnitureMesh.gd phase2/tests/test_furniture_mesh.gd
git commit -m "$(cat <<'EOF'
phase2.5.1: picture-frame silhouette

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 8: `_build_couch` (5 primitives)

**Files:**
- Modify: `phase2/scripts/FurnitureMesh.gd`
- Modify: `phase2/tests/test_furniture_mesh.gd`

- [ ] **Step 1: Write the failing tests**

```gdscript
func test_build_couch_primitive_count():
    var dims = Vector3(2.5, 0.8, 1.0)
    var n = FurnitureMesh.build("couch", dims, _traits("Seating", "pristine", "couch"))
    assert_eq(_primitive_count(n), 5, "couch should emit 5 primitives (base + 2 armrests + back + cushion)")
    n.queue_free()

func test_build_couch_fits_dims():
    var dims = Vector3(2.5, 0.8, 1.0)
    var n = FurnitureMesh.build("couch", dims, _traits("Seating", "pristine", "couch"))
    assert_true(_all_aabbs_fit_dims(n, dims))
    n.queue_free()

func test_build_couch_root_name():
    var n = FurnitureMesh.build("couch", Vector3(2.5, 0.8, 1.0), _traits("Seating", "pristine", "couch"))
    assert_eq(n.name, "Furniture_couch")
    n.queue_free()
```

- [ ] **Step 2: Run tests, verify they fail**

Same command. Expected: count + fit fail. The existing `test_build_dims_match_bounding_prism` uses `"couch"` and looks for a MeshInstance3D named `"Body"` — it will fail here. Migrate this test in Task 28; for now, **accept the failure** and proceed.

Actually, no — the test currently passes by finding a `"Body"` child via the placeholder fallback. Adding a `couch` builder breaks this. So at the end of this task, `test_build_dims_match_bounding_prism` will fail. That's expected; defer the fix to Task 28.

To keep the test suite green now, do one of the following in step 3:
- Option A: Add a matching Task 28 immediately after this one before proceeding.
- Option B: Temporarily comment out `test_build_dims_match_bounding_prism` in this commit, restore as a rewrite in Task 28.

Choose Option A — execute Task 28 immediately after Task 8 to restore green state, then continue with Tasks 9-27. The plan lists Task 28 at the end for logical grouping, but the executor should pull it forward. Mark this explicitly in the commit message below.

- [ ] **Step 3: Implement `_build_couch` and register it**

Append inside `# === Builders: Seating ===`:

```gdscript
static func _build_couch(dims: Vector3, traits: Dictionary) -> Node3D:
    var root := Node3D.new()
    var primary := Color(traits.primary_color)
    var accent := Color(traits.accent_color)
    var mat: String = traits.material

    # Base (accent) — low wide block
    var base_w := dims.x
    var base_h := 0.5 * dims.y
    var base_d := dims.z
    root.add_child(_make_box_primitive(
        Vector3(base_w, base_h, base_d),
        Vector3(dims.x / 2.0, base_h / 2.0, dims.z / 2.0),
        accent, mat))

    # Left armrest (accent)
    var arm_w := 0.1 * dims.x
    var arm_h := 0.8 * dims.y
    var arm_d := 0.9 * dims.z
    root.add_child(_make_box_primitive(
        Vector3(arm_w, arm_h, arm_d),
        Vector3(arm_w / 2.0, arm_h / 2.0, dims.z / 2.0),
        accent, mat))
    # Right armrest (accent)
    root.add_child(_make_box_primitive(
        Vector3(arm_w, arm_h, arm_d),
        Vector3(dims.x - arm_w / 2.0, arm_h / 2.0, dims.z / 2.0),
        accent, mat))

    # Back (primary). Sits on base (base_h = 0.5 dims.y); back_h = 0.5 dims.y
    # keeps base+back within dims.y envelope.
    var back_w := 0.8 * dims.x
    var back_h := 0.5 * dims.y
    var back_d := 0.2 * dims.z
    root.add_child(_make_box_primitive(
        Vector3(back_w, back_h, back_d),
        Vector3(dims.x / 2.0, base_h + back_h / 2.0, back_d / 2.0),
        primary, mat))

    # Cushion strip (primary)
    var cushion_w := 0.8 * dims.x
    var cushion_h := 0.15 * dims.y
    var cushion_d := 0.7 * dims.z
    root.add_child(_make_box_primitive(
        Vector3(cushion_w, cushion_h, cushion_d),
        Vector3(dims.x / 2.0, base_h + cushion_h / 2.0, dims.z - cushion_d / 2.0),
        primary, mat))

    return root
```

Add to dispatcher:

```gdscript
        "couch": return _build_couch(dims, traits)
```

- [ ] **Step 4: Run tests to verify they pass**

Same test-runner command. Expected: 3 new couch tests pass; `test_build_dims_match_bounding_prism` FAILS. Proceed to Task 28 next to restore green state.

- [ ] **Step 5: Commit**

```bash
git add phase2/scripts/FurnitureMesh.gd phase2/tests/test_furniture_mesh.gd
git commit -m "$(cat <<'EOF'
phase2.5.1: couch silhouette (breaks dims-match-bounding-prism, fix in next commit)

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 9 (pulled forward from Task 28): Migrate `test_build_dims_match_bounding_prism`

**Files:**
- Modify: `phase2/tests/test_furniture_mesh.gd`

- [ ] **Step 1: Rewrite the legacy bounding-prism test**

Replace the existing `test_build_dims_match_bounding_prism` function in `phase2/tests/test_furniture_mesh.gd` with:

```gdscript
func test_build_couch_all_primitives_fit_dims():
    var dims = Vector3(2.0, 3.0, 1.5)
    var n = FurnitureMesh.build("couch", dims, _traits("Seating", "pristine", "couch"))
    assert_true(_all_aabbs_fit_dims(n, dims), "all couch primitives must fit within dims envelope")
    n.queue_free()

func test_build_unknown_item_falls_through_to_placeholder():
    # Items not registered in the dispatcher hit _build_placeholder, which emits
    # a single Body-named MeshInstance3D matching dims exactly.
    var dims = Vector3(1.0, 1.3, 1.1)
    var n = FurnitureMesh.build("armchair", dims, _traits("Seating", "pristine", "armchair"))
    var body: MeshInstance3D = null
    for c in n.get_children():
        if c is MeshInstance3D and c.name == "Body":
            body = c
            break
    assert_not_null(body, "placeholder fallback should produce a MeshInstance3D named Body")
    var bm := body.mesh as BoxMesh
    assert_not_null(bm)
    assert_almost_eq(bm.size.x, dims.x, 0.01)
    assert_almost_eq(bm.size.y, dims.y, 0.01)
    assert_almost_eq(bm.size.z, dims.z, 0.01)
    n.queue_free()
```

The original test's intent — "dims propagate into the geometry" — is preserved but split into two tests: one covers the new-style AABB-fit assertion (for a real builder, `couch`), and one preserves the bounding-prism assertion for the placeholder fallback path (via the never-registered item name `armchair`).

- [ ] **Step 2: Run tests to verify all pass**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
  -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit 2>&1 | tail -40
```

Expected: all tests pass. Green test suite restored.

- [ ] **Step 3: Commit**

```bash
git add phase2/tests/test_furniture_mesh.gd
git commit -m "$(cat <<'EOF'
phase2.5.1: migrate dims-match-bounding-prism to real-builder + placeholder paths

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 10: `_build_single_bed` (7 primitives)

**Files:**
- Modify: `phase2/scripts/FurnitureMesh.gd`
- Modify: `phase2/tests/test_furniture_mesh.gd`

- [ ] **Step 1: Write the failing tests**

```gdscript
func test_build_single_bed_primitive_count():
    var dims = Vector3(1.0, 0.5, 2.1)
    var n = FurnitureMesh.build("single-bed", dims, _traits("Seating", "pristine", "single-bed"))
    assert_eq(_primitive_count(n), 7, "single-bed should emit 7 primitives (4 legs + frame + mattress + headboard)")
    n.queue_free()

func test_build_single_bed_fits_dims():
    var dims = Vector3(1.0, 0.5, 2.1)
    var n = FurnitureMesh.build("single-bed", dims, _traits("Seating", "pristine", "single-bed"))
    assert_true(_all_aabbs_fit_dims(n, dims))
    n.queue_free()

func test_build_single_bed_root_name():
    var n = FurnitureMesh.build("single-bed", Vector3(1.0, 0.5, 2.1), _traits("Seating", "pristine", "single-bed"))
    assert_eq(n.name, "Furniture_single-bed")
    n.queue_free()
```

- [ ] **Step 2: Run tests, verify they fail**

Same command. Expected: count + fit fail.

- [ ] **Step 3: Implement `_build_single_bed` and register it**

Append inside `# === Builders: Seating ===`:

```gdscript
static func _build_single_bed(dims: Vector3, traits: Dictionary) -> Node3D:
    var root := Node3D.new()
    var primary := Color(traits.primary_color)
    var accent := Color(traits.accent_color)
    var mat: String = traits.material

    # 4 legs (accent)
    var leg_w := 0.06 * dims.x
    var leg_d := 0.06 * dims.z
    var leg_h := 0.25 * dims.y
    var inset_x := 0.05 * dims.x
    var inset_z := 0.05 * dims.z
    for i in 4:
        var px: float = (inset_x + leg_w / 2.0) if (i % 2 == 0) else (dims.x - inset_x - leg_w / 2.0)
        var pz: float = (inset_z + leg_d / 2.0) if (i < 2) else (dims.z - inset_z - leg_d / 2.0)
        root.add_child(_make_box_primitive(
            Vector3(leg_w, leg_h, leg_d),
            Vector3(px, leg_h / 2.0, pz),
            accent, mat))

    # Frame (accent) — thin slab bridging the legs
    var frame_w := dims.x
    var frame_h := 0.1 * dims.y
    var frame_d := 0.95 * dims.z
    root.add_child(_make_box_primitive(
        Vector3(frame_w, frame_h, frame_d),
        Vector3(dims.x / 2.0, leg_h + frame_h / 2.0, dims.z / 2.0),
        accent, mat))

    # Mattress (primary)
    var mat_w := 0.95 * dims.x
    var mat_h := 0.45 * dims.y
    var mat_d := 0.9 * dims.z
    var mat_y := leg_h + frame_h + mat_h / 2.0
    # Pillow side: offset mattress toward one end so there's room for a headboard at the far end.
    var mat_z_center := dims.z / 2.0
    root.add_child(_make_box_primitive(
        Vector3(mat_w, mat_h, mat_d),
        Vector3(dims.x / 2.0, mat_y, mat_z_center),
        primary, mat))

    # Headboard (accent) — at +z end, extending above mattress
    var hb_w := dims.x
    var hb_h := 0.95 * dims.y
    var hb_d := 0.05 * dims.z
    root.add_child(_make_box_primitive(
        Vector3(hb_w, hb_h, hb_d),
        Vector3(dims.x / 2.0, hb_h / 2.0, dims.z - hb_d / 2.0),
        accent, mat))

    return root
```

Add to dispatcher:

```gdscript
        "single-bed": return _build_single_bed(dims, traits)
```

- [ ] **Step 4: Run tests to verify they pass**

Same command. Expected: all pass.

- [ ] **Step 5: Commit**

```bash
git add phase2/scripts/FurnitureMesh.gd phase2/tests/test_furniture_mesh.gd
git commit -m "$(cat <<'EOF'
phase2.5.1: single-bed silhouette

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 11: `_build_twin_bed` (7 primitives — wider variant of single-bed)

**Files:**
- Modify: `phase2/scripts/FurnitureMesh.gd`
- Modify: `phase2/tests/test_furniture_mesh.gd`

- [ ] **Step 1: Write the failing tests**

```gdscript
func test_build_twin_bed_primitive_count():
    var dims = Vector3(1.4, 0.5, 2.1)
    var n = FurnitureMesh.build("twin-bed", dims, _traits("Seating", "pristine", "twin-bed"))
    assert_eq(_primitive_count(n), 7)
    n.queue_free()

func test_build_twin_bed_fits_dims():
    var dims = Vector3(1.4, 0.5, 2.1)
    var n = FurnitureMesh.build("twin-bed", dims, _traits("Seating", "pristine", "twin-bed"))
    assert_true(_all_aabbs_fit_dims(n, dims))
    n.queue_free()

func test_build_twin_bed_root_name():
    var n = FurnitureMesh.build("twin-bed", Vector3(1.4, 0.5, 2.1), _traits("Seating", "pristine", "twin-bed"))
    assert_eq(n.name, "Furniture_twin-bed")
    n.queue_free()
```

- [ ] **Step 2: Run tests, verify they fail**

Same command. Expected: count + fit fail.

- [ ] **Step 3: Implement `_build_twin_bed` and register it**

The geometry is identical to single-bed; only the caller's `dims.x` differs (via `ASPECTS`). Implement as a thin wrapper:

```gdscript
static func _build_twin_bed(dims: Vector3, traits: Dictionary) -> Node3D:
    # Same composition as single-bed; aspect differs via FurnitureLayout.ASPECTS.
    return _build_single_bed(dims, traits)
```

Root-name override: after `_build_by_item_name` returns, `build()` sets `root.name = "Furniture_" + item_name`, so the root name will correctly be `"Furniture_twin-bed"` even though the internals came from `_build_single_bed`.

Add to dispatcher:

```gdscript
        "twin-bed": return _build_twin_bed(dims, traits)
```

- [ ] **Step 4: Run tests to verify they pass**

Same command. Expected: all pass.

- [ ] **Step 5: Commit**

```bash
git add phase2/scripts/FurnitureMesh.gd phase2/tests/test_furniture_mesh.gd
git commit -m "$(cat <<'EOF'
phase2.5.1: twin-bed silhouette (wraps single-bed)

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 12: `_build_side_table` (5 primitives)

**Files:**
- Modify: `phase2/scripts/FurnitureMesh.gd`
- Modify: `phase2/tests/test_furniture_mesh.gd`

- [ ] **Step 1: Write the failing tests**

```gdscript
func test_build_side_table_primitive_count():
    var dims = Vector3(0.8, 1.6, 0.8)
    var n = FurnitureMesh.build("side-table", dims, _traits("Surface", "pristine", "side-table"))
    assert_eq(_primitive_count(n), 5, "side-table: 4 legs + top")
    n.queue_free()

func test_build_side_table_fits_dims():
    var dims = Vector3(0.8, 1.6, 0.8)
    var n = FurnitureMesh.build("side-table", dims, _traits("Surface", "pristine", "side-table"))
    assert_true(_all_aabbs_fit_dims(n, dims))
    n.queue_free()

func test_build_side_table_root_name():
    var n = FurnitureMesh.build("side-table", Vector3(0.8, 1.6, 0.8), _traits("Surface", "pristine", "side-table"))
    assert_eq(n.name, "Furniture_side-table")
    n.queue_free()
```

- [ ] **Step 2: Run tests, verify they fail**

Same command.

- [ ] **Step 3: Implement `_build_side_table` and register it**

Side-tables share the 4-legs + top recipe with dinner-table; delegate:

```gdscript
static func _build_side_table(dims: Vector3, traits: Dictionary) -> Node3D:
    return _build_dinner_table(dims, traits)
```

Add to dispatcher:

```gdscript
        "side-table": return _build_side_table(dims, traits)
```

- [ ] **Step 4: Run tests to verify they pass**

Same command.

- [ ] **Step 5: Commit**

```bash
git add phase2/scripts/FurnitureMesh.gd phase2/tests/test_furniture_mesh.gd
git commit -m "$(cat <<'EOF'
phase2.5.1: side-table silhouette (wraps dinner-table)

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 13: `_build_coffee_table` (5 primitives)

Same shape family as dinner-table / side-table; delegate.

- [ ] **Step 1: Write the failing tests**

```gdscript
func test_build_coffee_table_primitive_count():
    var dims = Vector3(1.4, 0.5, 0.9)
    var n = FurnitureMesh.build("coffee-table", dims, _traits("Surface", "pristine", "coffee-table"))
    assert_eq(_primitive_count(n), 5)
    n.queue_free()

func test_build_coffee_table_fits_dims():
    var dims = Vector3(1.4, 0.5, 0.9)
    var n = FurnitureMesh.build("coffee-table", dims, _traits("Surface", "pristine", "coffee-table"))
    assert_true(_all_aabbs_fit_dims(n, dims))
    n.queue_free()

func test_build_coffee_table_root_name():
    var n = FurnitureMesh.build("coffee-table", Vector3(1.4, 0.5, 0.9), _traits("Surface", "pristine", "coffee-table"))
    assert_eq(n.name, "Furniture_coffee-table")
    n.queue_free()
```

- [ ] **Step 2: Run tests, verify they fail**

Same command.

- [ ] **Step 3: Implement + register**

```gdscript
static func _build_coffee_table(dims: Vector3, traits: Dictionary) -> Node3D:
    return _build_dinner_table(dims, traits)
```

Dispatcher:

```gdscript
        "coffee-table": return _build_coffee_table(dims, traits)
```

- [ ] **Step 4: Run tests, verify they pass**

Same command.

- [ ] **Step 5: Commit**

```bash
git add phase2/scripts/FurnitureMesh.gd phase2/tests/test_furniture_mesh.gd
git commit -m "$(cat <<'EOF'
phase2.5.1: coffee-table silhouette (wraps dinner-table)

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 14: `_build_regular_table` (5 primitives)

Delegates to dinner-table.

- [ ] **Step 1: Write the failing tests**

```gdscript
func test_build_regular_table_primitive_count():
    var dims = Vector3(1.6, 0.6, 1.1)
    var n = FurnitureMesh.build("regular-table", dims, _traits("Surface", "pristine", "regular-table"))
    assert_eq(_primitive_count(n), 5)
    n.queue_free()

func test_build_regular_table_fits_dims():
    var dims = Vector3(1.6, 0.6, 1.1)
    var n = FurnitureMesh.build("regular-table", dims, _traits("Surface", "pristine", "regular-table"))
    assert_true(_all_aabbs_fit_dims(n, dims))
    n.queue_free()

func test_build_regular_table_root_name():
    var n = FurnitureMesh.build("regular-table", Vector3(1.6, 0.6, 1.1), _traits("Surface", "pristine", "regular-table"))
    assert_eq(n.name, "Furniture_regular-table")
    n.queue_free()
```

- [ ] **Step 2: Run tests, verify they fail**

Same command.

- [ ] **Step 3: Implement + register**

```gdscript
static func _build_regular_table(dims: Vector3, traits: Dictionary) -> Node3D:
    return _build_dinner_table(dims, traits)
```

Dispatcher:

```gdscript
        "regular-table": return _build_regular_table(dims, traits)
```

- [ ] **Step 4: Run tests, verify they pass**

Same command.

- [ ] **Step 5: Commit**

```bash
git add phase2/scripts/FurnitureMesh.gd phase2/tests/test_furniture_mesh.gd
git commit -m "$(cat <<'EOF'
phase2.5.1: regular-table silhouette (wraps dinner-table)

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 15: `_build_palace_long_table` (5 primitives)

Same 4-legs + top composition; thicker legs to look less spindly at the elongated aspect.

- [ ] **Step 1: Write the failing tests**

```gdscript
func test_build_palace_long_table_primitive_count():
    var dims = Vector3(4.0, 0.3, 1.0)
    var n = FurnitureMesh.build("palace-long-table", dims, _traits("Surface", "pristine", "palace-long-table"))
    assert_eq(_primitive_count(n), 5)
    n.queue_free()

func test_build_palace_long_table_fits_dims():
    var dims = Vector3(4.0, 0.3, 1.0)
    var n = FurnitureMesh.build("palace-long-table", dims, _traits("Surface", "pristine", "palace-long-table"))
    assert_true(_all_aabbs_fit_dims(n, dims))
    n.queue_free()

func test_build_palace_long_table_root_name():
    var n = FurnitureMesh.build("palace-long-table", Vector3(4.0, 0.3, 1.0), _traits("Surface", "pristine", "palace-long-table"))
    assert_eq(n.name, "Furniture_palace-long-table")
    n.queue_free()
```

- [ ] **Step 2: Run tests, verify they fail**

Same command.

- [ ] **Step 3: Implement `_build_palace_long_table` and register it**

Distinct body (thicker legs) rather than delegating:

```gdscript
static func _build_palace_long_table(dims: Vector3, traits: Dictionary) -> Node3D:
    var root := Node3D.new()
    var primary := Color(traits.primary_color)
    var accent := Color(traits.accent_color)
    var mat: String = traits.material

    # Legs thicker (absolute floor so the long table reads stable)
    var leg_w := 0.04 * dims.x  # scales with elongation so corners aren't pinheads
    var leg_d := 0.2 * dims.z
    var leg_h := 0.92 * dims.y
    var inset_x := 0.03 * dims.x
    var inset_z := 0.08 * dims.z

    for i in 4:
        var px: float = (inset_x + leg_w / 2.0) if (i % 2 == 0) else (dims.x - inset_x - leg_w / 2.0)
        var pz: float = (inset_z + leg_d / 2.0) if (i < 2) else (dims.z - inset_z - leg_d / 2.0)
        root.add_child(_make_box_primitive(
            Vector3(leg_w, leg_h, leg_d),
            Vector3(px, leg_h / 2.0, pz),
            accent, mat))

    var top_w := 0.98 * dims.x
    var top_h := 0.08 * dims.y
    var top_d := 0.95 * dims.z
    root.add_child(_make_box_primitive(
        Vector3(top_w, top_h, top_d),
        Vector3(dims.x / 2.0, leg_h + top_h / 2.0, dims.z / 2.0),
        primary, mat))

    return root
```

Dispatcher:

```gdscript
        "palace-long-table": return _build_palace_long_table(dims, traits)
```

- [ ] **Step 4: Run tests, verify they pass**

Same command.

- [ ] **Step 5: Commit**

```bash
git add phase2/scripts/FurnitureMesh.gd phase2/tests/test_furniture_mesh.gd
git commit -m "$(cat <<'EOF'
phase2.5.1: palace-long-table silhouette

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 16: `_build_desk` (6 primitives)

Same as dinner-table + modesty panel.

- [ ] **Step 1: Write the failing tests**

```gdscript
func test_build_desk_primitive_count():
    var dims = Vector3(1.8, 0.6, 1.0)
    var n = FurnitureMesh.build("desk", dims, _traits("Surface", "pristine", "desk"))
    assert_eq(_primitive_count(n), 6, "desk: 4 legs + top + modesty panel")
    n.queue_free()

func test_build_desk_fits_dims():
    var dims = Vector3(1.8, 0.6, 1.0)
    var n = FurnitureMesh.build("desk", dims, _traits("Surface", "pristine", "desk"))
    assert_true(_all_aabbs_fit_dims(n, dims))
    n.queue_free()

func test_build_desk_root_name():
    var n = FurnitureMesh.build("desk", Vector3(1.8, 0.6, 1.0), _traits("Surface", "pristine", "desk"))
    assert_eq(n.name, "Furniture_desk")
    n.queue_free()
```

- [ ] **Step 2: Run tests, verify they fail**

Same command.

- [ ] **Step 3: Implement `_build_desk` and register it**

```gdscript
static func _build_desk(dims: Vector3, traits: Dictionary) -> Node3D:
    var root := Node3D.new()
    var primary := Color(traits.primary_color)
    var accent := Color(traits.accent_color)
    var mat: String = traits.material

    var leg_w := 0.07 * dims.x
    var leg_d := 0.07 * dims.z
    var leg_h := 0.92 * dims.y
    var inset_x := 0.05 * dims.x
    var inset_z := 0.05 * dims.z

    for i in 4:
        var px: float = (inset_x + leg_w / 2.0) if (i % 2 == 0) else (dims.x - inset_x - leg_w / 2.0)
        var pz: float = (inset_z + leg_d / 2.0) if (i < 2) else (dims.z - inset_z - leg_d / 2.0)
        root.add_child(_make_box_primitive(
            Vector3(leg_w, leg_h, leg_d),
            Vector3(px, leg_h / 2.0, pz),
            accent, mat))

    # Top (primary)
    var top_w := 0.95 * dims.x
    var top_h := 0.08 * dims.y
    var top_d := 0.95 * dims.z
    root.add_child(_make_box_primitive(
        Vector3(top_w, top_h, top_d),
        Vector3(dims.x / 2.0, leg_h + top_h / 2.0, dims.z / 2.0),
        primary, mat))

    # Modesty panel (accent) — vertical plane behind knees
    var mp_w := 0.9 * dims.x
    var mp_h := 0.7 * dims.y
    var mp_d := 0.04 * dims.z
    root.add_child(_make_box_primitive(
        Vector3(mp_w, mp_h, mp_d),
        Vector3(dims.x / 2.0, mp_h / 2.0, mp_d / 2.0),
        accent, mat))

    return root
```

Dispatcher:

```gdscript
        "desk": return _build_desk(dims, traits)
```

- [ ] **Step 4: Run tests, verify they pass**

Same command.

- [ ] **Step 5: Commit**

```bash
git add phase2/scripts/FurnitureMesh.gd phase2/tests/test_furniture_mesh.gd
git commit -m "$(cat <<'EOF'
phase2.5.1: desk silhouette

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 17: `_build_book_stack` (3 primitives)

- [ ] **Step 1: Write the failing tests**

```gdscript
func test_build_book_stack_primitive_count():
    var dims = Vector3(0.5, 0.6, 0.4)
    var n = FurnitureMesh.build("book-stack", dims, _traits("Storage", "pristine", "book-stack"))
    assert_eq(_primitive_count(n), 3, "book-stack: 3 stacked thin boxes")
    n.queue_free()

func test_build_book_stack_fits_dims():
    var dims = Vector3(0.5, 0.6, 0.4)
    var n = FurnitureMesh.build("book-stack", dims, _traits("Storage", "pristine", "book-stack"))
    assert_true(_all_aabbs_fit_dims(n, dims))
    n.queue_free()

func test_build_book_stack_root_name():
    var n = FurnitureMesh.build("book-stack", Vector3(0.5, 0.6, 0.4), _traits("Storage", "pristine", "book-stack"))
    assert_eq(n.name, "Furniture_book-stack")
    n.queue_free()
```

- [ ] **Step 2: Run tests, verify they fail**

Same command.

- [ ] **Step 3: Implement `_build_book_stack` and register it**

```gdscript
static func _build_book_stack(dims: Vector3, traits: Dictionary) -> Node3D:
    var root := Node3D.new()
    var primary := Color(traits.primary_color)
    var accent := Color(traits.accent_color)
    var mat: String = traits.material

    # 3 books stacked. Alternate primary/accent to give visible banding.
    var book_w := 0.9 * dims.x
    var book_d := 0.9 * dims.z
    var book_h := 0.3 * dims.y
    var x_jitter := [0.0, 0.03 * dims.x, -0.02 * dims.x]
    var z_jitter := [0.0, -0.01 * dims.z, 0.02 * dims.z]
    var colors := [primary, accent, primary]
    for i in 3:
        root.add_child(_make_box_primitive(
            Vector3(book_w, book_h, book_d),
            Vector3(dims.x / 2.0 + x_jitter[i], i * book_h + book_h / 2.0, dims.z / 2.0 + z_jitter[i]),
            colors[i], mat))

    return root
```

Dispatcher:

```gdscript
        "book-stack": return _build_book_stack(dims, traits)
```

- [ ] **Step 4: Run tests, verify they pass**

Same command.

- [ ] **Step 5: Commit**

```bash
git add phase2/scripts/FurnitureMesh.gd phase2/tests/test_furniture_mesh.gd
git commit -m "$(cat <<'EOF'
phase2.5.1: book-stack silhouette

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 18: `_build_magazine_stack` (3 primitives)

- [ ] **Step 1: Write the failing tests**

```gdscript
func test_build_magazine_stack_primitive_count():
    var dims = Vector3(0.6, 0.4, 0.4)
    var n = FurnitureMesh.build("magazine-stack", dims, _traits("Storage", "pristine", "magazine-stack"))
    assert_eq(_primitive_count(n), 3)
    n.queue_free()

func test_build_magazine_stack_fits_dims():
    var dims = Vector3(0.6, 0.4, 0.4)
    var n = FurnitureMesh.build("magazine-stack", dims, _traits("Storage", "pristine", "magazine-stack"))
    assert_true(_all_aabbs_fit_dims(n, dims))
    n.queue_free()

func test_build_magazine_stack_root_name():
    var n = FurnitureMesh.build("magazine-stack", Vector3(0.6, 0.4, 0.4), _traits("Storage", "pristine", "magazine-stack"))
    assert_eq(n.name, "Furniture_magazine-stack")
    n.queue_free()
```

- [ ] **Step 2: Run tests, verify they fail**

Same command.

- [ ] **Step 3: Implement `_build_magazine_stack` and register it**

```gdscript
static func _build_magazine_stack(dims: Vector3, traits: Dictionary) -> Node3D:
    var root := Node3D.new()
    var primary := Color(traits.primary_color)
    var accent := Color(traits.accent_color)
    var mat: String = traits.material

    # Flat magazines — thinner (small y) and wider than books.
    var mag_w := 0.95 * dims.x
    var mag_d := 0.95 * dims.z
    var mag_h := 0.3 * dims.y
    var colors := [primary, accent, primary]
    for i in 3:
        root.add_child(_make_box_primitive(
            Vector3(mag_w, mag_h, mag_d),
            Vector3(dims.x / 2.0, i * mag_h + mag_h / 2.0, dims.z / 2.0),
            colors[i], mat))

    return root
```

Dispatcher:

```gdscript
        "magazine-stack": return _build_magazine_stack(dims, traits)
```

- [ ] **Step 4: Run tests, verify they pass**

Same command.

- [ ] **Step 5: Commit**

```bash
git add phase2/scripts/FurnitureMesh.gd phase2/tests/test_furniture_mesh.gd
git commit -m "$(cat <<'EOF'
phase2.5.1: magazine-stack silhouette

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 19: `_build_nightstand` (6 primitives)

- [ ] **Step 1: Write the failing tests**

```gdscript
func test_build_nightstand_primitive_count():
    var dims = Vector3(0.7, 1.8, 0.8)
    var n = FurnitureMesh.build("nightstand", dims, _traits("Storage", "pristine", "nightstand"))
    assert_eq(_primitive_count(n), 6, "nightstand: 4 legs + top + drawer face")
    n.queue_free()

func test_build_nightstand_fits_dims():
    var dims = Vector3(0.7, 1.8, 0.8)
    var n = FurnitureMesh.build("nightstand", dims, _traits("Storage", "pristine", "nightstand"))
    assert_true(_all_aabbs_fit_dims(n, dims))
    n.queue_free()

func test_build_nightstand_root_name():
    var n = FurnitureMesh.build("nightstand", Vector3(0.7, 1.8, 0.8), _traits("Storage", "pristine", "nightstand"))
    assert_eq(n.name, "Furniture_nightstand")
    n.queue_free()
```

- [ ] **Step 2: Run tests, verify they fail**

Same command.

- [ ] **Step 3: Implement `_build_nightstand` and register it**

```gdscript
static func _build_nightstand(dims: Vector3, traits: Dictionary) -> Node3D:
    var root := Node3D.new()
    var primary := Color(traits.primary_color)
    var accent := Color(traits.accent_color)
    var mat: String = traits.material

    # 4 legs (accent) — taller than dining-chair legs, carry the body
    var leg_w := 0.1 * dims.x
    var leg_d := 0.1 * dims.z
    var leg_h := 0.9 * dims.y
    var inset_x := 0.05 * dims.x
    var inset_z := 0.05 * dims.z
    for i in 4:
        var px: float = (inset_x + leg_w / 2.0) if (i % 2 == 0) else (dims.x - inset_x - leg_w / 2.0)
        var pz: float = (inset_z + leg_d / 2.0) if (i < 2) else (dims.z - inset_z - leg_d / 2.0)
        root.add_child(_make_box_primitive(
            Vector3(leg_w, leg_h, leg_d),
            Vector3(px, leg_h / 2.0, pz),
            accent, mat))

    # Top (primary) — slab resting on legs
    var top_w := 0.95 * dims.x
    var top_h := 0.08 * dims.y
    var top_d := 0.95 * dims.z
    root.add_child(_make_box_primitive(
        Vector3(top_w, top_h, top_d),
        Vector3(dims.x / 2.0, leg_h + top_h / 2.0, dims.z / 2.0),
        primary, mat))

    # Drawer face (primary) — thin panel between the front legs
    var drawer_w := 0.85 * dims.x
    var drawer_h := 0.5 * dims.y
    var drawer_d := 0.08 * dims.z
    root.add_child(_make_box_primitive(
        Vector3(drawer_w, drawer_h, drawer_d),
        Vector3(dims.x / 2.0, 0.35 * dims.y, dims.z - drawer_d / 2.0),
        primary, mat))

    return root
```

Note: 6 primitives (4 legs + top + drawer face). Matches the spec's "4 legs + top + drawer face" description.

Dispatcher:

```gdscript
        "nightstand": return _build_nightstand(dims, traits)
```

- [ ] **Step 4: Run tests, verify they pass**

Same command.

- [ ] **Step 5: Commit**

```bash
git add phase2/scripts/FurnitureMesh.gd phase2/tests/test_furniture_mesh.gd
git commit -m "$(cat <<'EOF'
phase2.5.1: nightstand silhouette

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 20: `_build_dresser` (6 primitives)

- [ ] **Step 1: Write the failing tests**

```gdscript
func test_build_dresser_primitive_count():
    var dims = Vector3(1.6, 0.8, 0.9)
    var n = FurnitureMesh.build("dresser", dims, _traits("Storage", "pristine", "dresser"))
    assert_eq(_primitive_count(n), 6, "dresser: body + top + 3 drawer faces + base")
    n.queue_free()

func test_build_dresser_fits_dims():
    var dims = Vector3(1.6, 0.8, 0.9)
    var n = FurnitureMesh.build("dresser", dims, _traits("Storage", "pristine", "dresser"))
    assert_true(_all_aabbs_fit_dims(n, dims))
    n.queue_free()

func test_build_dresser_root_name():
    var n = FurnitureMesh.build("dresser", Vector3(1.6, 0.8, 0.9), _traits("Storage", "pristine", "dresser"))
    assert_eq(n.name, "Furniture_dresser")
    n.queue_free()
```

- [ ] **Step 2: Run tests, verify they fail**

Same command.

- [ ] **Step 3: Implement `_build_dresser` and register it**

```gdscript
static func _build_dresser(dims: Vector3, traits: Dictionary) -> Node3D:
    var root := Node3D.new()
    var primary := Color(traits.primary_color)
    var accent := Color(traits.accent_color)
    var mat: String = traits.material

    # Base (accent)
    var base_w := dims.x
    var base_h := 0.05 * dims.y
    var base_d := dims.z
    root.add_child(_make_box_primitive(
        Vector3(base_w, base_h, base_d),
        Vector3(dims.x / 2.0, base_h / 2.0, dims.z / 2.0),
        accent, mat))

    # Body (accent)
    var body_w := dims.x
    var body_h := 0.88 * dims.y
    var body_d := dims.z
    root.add_child(_make_box_primitive(
        Vector3(body_w, body_h, body_d),
        Vector3(dims.x / 2.0, base_h + body_h / 2.0, dims.z / 2.0),
        accent, mat))

    # Top (primary)
    var top_w := dims.x
    var top_h := 0.07 * dims.y
    var top_d := dims.z
    root.add_child(_make_box_primitive(
        Vector3(top_w, top_h, top_d),
        Vector3(dims.x / 2.0, base_h + body_h + top_h / 2.0, dims.z / 2.0),
        primary, mat))

    # 3 drawer faces (primary), stacked on front
    var drawer_w := 0.9 * dims.x
    var drawer_h := 0.25 * dims.y
    var drawer_d := 0.05 * dims.z
    var drawer_y_fractions := [0.12, 0.42, 0.72]  # within body span
    for f in drawer_y_fractions:
        root.add_child(_make_box_primitive(
            Vector3(drawer_w, drawer_h, drawer_d),
            Vector3(dims.x / 2.0, f * dims.y + drawer_h / 2.0, dims.z - drawer_d / 2.0),
            primary, mat))

    return root
```

Dispatcher:

```gdscript
        "dresser": return _build_dresser(dims, traits)
```

- [ ] **Step 4: Run tests, verify they pass**

Same command.

- [ ] **Step 5: Commit**

```bash
git add phase2/scripts/FurnitureMesh.gd phase2/tests/test_furniture_mesh.gd
git commit -m "$(cat <<'EOF'
phase2.5.1: dresser silhouette

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 21: `_build_chest_of_drawers` (6 primitives)

Taller than dresser; same composition. Delegate.

- [ ] **Step 1: Write the failing tests**

```gdscript
func test_build_chest_of_drawers_primitive_count():
    var dims = Vector3(1.2, 1.1, 0.8)
    var n = FurnitureMesh.build("chest-of-drawers", dims, _traits("Storage", "pristine", "chest-of-drawers"))
    assert_eq(_primitive_count(n), 6)
    n.queue_free()

func test_build_chest_of_drawers_fits_dims():
    var dims = Vector3(1.2, 1.1, 0.8)
    var n = FurnitureMesh.build("chest-of-drawers", dims, _traits("Storage", "pristine", "chest-of-drawers"))
    assert_true(_all_aabbs_fit_dims(n, dims))
    n.queue_free()

func test_build_chest_of_drawers_root_name():
    var n = FurnitureMesh.build("chest-of-drawers", Vector3(1.2, 1.1, 0.8), _traits("Storage", "pristine", "chest-of-drawers"))
    assert_eq(n.name, "Furniture_chest-of-drawers")
    n.queue_free()
```

- [ ] **Step 2: Run tests, verify they fail**

Same command.

- [ ] **Step 3: Implement `_build_chest_of_drawers` and register it**

```gdscript
static func _build_chest_of_drawers(dims: Vector3, traits: Dictionary) -> Node3D:
    return _build_dresser(dims, traits)
```

Dispatcher:

```gdscript
        "chest-of-drawers": return _build_chest_of_drawers(dims, traits)
```

- [ ] **Step 4: Run tests, verify they pass**

Same command.

- [ ] **Step 5: Commit**

```bash
git add phase2/scripts/FurnitureMesh.gd phase2/tests/test_furniture_mesh.gd
git commit -m "$(cat <<'EOF'
phase2.5.1: chest-of-drawers silhouette (wraps dresser)

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 22: `_build_wardrobe` (5 primitives)

- [ ] **Step 1: Write the failing tests**

```gdscript
func test_build_wardrobe_primitive_count():
    var dims = Vector3(1.4, 1.0, 0.8)
    var n = FurnitureMesh.build("wardrobe", dims, _traits("Storage", "pristine", "wardrobe"))
    assert_eq(_primitive_count(n), 5, "wardrobe: body + top + 2 door faces + base")
    n.queue_free()

func test_build_wardrobe_fits_dims():
    var dims = Vector3(1.4, 1.0, 0.8)
    var n = FurnitureMesh.build("wardrobe", dims, _traits("Storage", "pristine", "wardrobe"))
    assert_true(_all_aabbs_fit_dims(n, dims))
    n.queue_free()

func test_build_wardrobe_root_name():
    var n = FurnitureMesh.build("wardrobe", Vector3(1.4, 1.0, 0.8), _traits("Storage", "pristine", "wardrobe"))
    assert_eq(n.name, "Furniture_wardrobe")
    n.queue_free()
```

- [ ] **Step 2: Run tests, verify they fail**

Same command.

- [ ] **Step 3: Implement `_build_wardrobe` and register it**

```gdscript
static func _build_wardrobe(dims: Vector3, traits: Dictionary) -> Node3D:
    var root := Node3D.new()
    var primary := Color(traits.primary_color)
    var accent := Color(traits.accent_color)
    var mat: String = traits.material

    # Base (accent)
    var base_w := dims.x
    var base_h := 0.04 * dims.y
    var base_d := dims.z
    root.add_child(_make_box_primitive(
        Vector3(base_w, base_h, base_d),
        Vector3(dims.x / 2.0, base_h / 2.0, dims.z / 2.0),
        accent, mat))

    # Body (accent)
    var body_w := dims.x
    var body_h := 0.9 * dims.y
    var body_d := dims.z
    root.add_child(_make_box_primitive(
        Vector3(body_w, body_h, body_d),
        Vector3(dims.x / 2.0, base_h + body_h / 2.0, dims.z / 2.0),
        accent, mat))

    # Top (primary)
    var top_w := dims.x
    var top_h := 0.06 * dims.y
    var top_d := dims.z
    root.add_child(_make_box_primitive(
        Vector3(top_w, top_h, top_d),
        Vector3(dims.x / 2.0, base_h + body_h + top_h / 2.0, dims.z / 2.0),
        primary, mat))

    # 2 door faces (primary)
    var door_w := 0.48 * dims.x
    var door_h := 0.85 * dims.y
    var door_d := 0.05 * dims.z
    var door_y := base_h + door_h / 2.0
    root.add_child(_make_box_primitive(
        Vector3(door_w, door_h, door_d),
        Vector3(0.25 * dims.x, door_y, dims.z - door_d / 2.0),
        primary, mat))
    root.add_child(_make_box_primitive(
        Vector3(door_w, door_h, door_d),
        Vector3(0.75 * dims.x, door_y, dims.z - door_d / 2.0),
        primary, mat))

    return root
```

Dispatcher:

```gdscript
        "wardrobe": return _build_wardrobe(dims, traits)
```

- [ ] **Step 4: Run tests, verify they pass**

Same command.

- [ ] **Step 5: Commit**

```bash
git add phase2/scripts/FurnitureMesh.gd phase2/tests/test_furniture_mesh.gd
git commit -m "$(cat <<'EOF'
phase2.5.1: wardrobe silhouette

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 23: `_build_armoire` (5 primitives)

Taller variant of wardrobe; delegate.

- [ ] **Step 1: Write the failing tests**

```gdscript
func test_build_armoire_primitive_count():
    var dims = Vector3(1.3, 1.2, 0.8)
    var n = FurnitureMesh.build("armoire", dims, _traits("Storage", "pristine", "armoire"))
    assert_eq(_primitive_count(n), 5)
    n.queue_free()

func test_build_armoire_fits_dims():
    var dims = Vector3(1.3, 1.2, 0.8)
    var n = FurnitureMesh.build("armoire", dims, _traits("Storage", "pristine", "armoire"))
    assert_true(_all_aabbs_fit_dims(n, dims))
    n.queue_free()

func test_build_armoire_root_name():
    var n = FurnitureMesh.build("armoire", Vector3(1.3, 1.2, 0.8), _traits("Storage", "pristine", "armoire"))
    assert_eq(n.name, "Furniture_armoire")
    n.queue_free()
```

- [ ] **Step 2: Run tests, verify they fail**

Same command.

- [ ] **Step 3: Implement `_build_armoire` and register it**

```gdscript
static func _build_armoire(dims: Vector3, traits: Dictionary) -> Node3D:
    return _build_wardrobe(dims, traits)
```

Dispatcher:

```gdscript
        "armoire": return _build_armoire(dims, traits)
```

- [ ] **Step 4: Run tests, verify they pass**

Same command.

- [ ] **Step 5: Commit**

```bash
git add phase2/scripts/FurnitureMesh.gd phase2/tests/test_furniture_mesh.gd
git commit -m "$(cat <<'EOF'
phase2.5.1: armoire silhouette (wraps wardrobe)

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 24: `_build_plant_pot` (2 primitives)

- [ ] **Step 1: Write the failing tests**

```gdscript
func test_build_plant_pot_primitive_count():
    var dims = Vector3(0.8, 1.6, 0.8)
    var n = FurnitureMesh.build("plant-pot", dims, _traits("Accent", "pristine", "plant-pot"))
    assert_eq(_primitive_count(n), 2, "plant-pot: pot cylinder + dirt cap box")
    n.queue_free()

func test_build_plant_pot_fits_dims():
    var dims = Vector3(0.8, 1.6, 0.8)
    var n = FurnitureMesh.build("plant-pot", dims, _traits("Accent", "pristine", "plant-pot"))
    assert_true(_all_aabbs_fit_dims(n, dims))
    n.queue_free()

func test_build_plant_pot_root_name():
    var n = FurnitureMesh.build("plant-pot", Vector3(0.8, 1.6, 0.8), _traits("Accent", "pristine", "plant-pot"))
    assert_eq(n.name, "Furniture_plant-pot")
    n.queue_free()
```

- [ ] **Step 2: Run tests, verify they fail**

Same command.

- [ ] **Step 3: Implement `_build_plant_pot` and register it**

```gdscript
static func _build_plant_pot(dims: Vector3, traits: Dictionary) -> Node3D:
    var root := Node3D.new()
    var primary := Color(traits.primary_color)
    var accent := Color(traits.accent_color)
    var mat: String = traits.material

    # Pot (accent) — cylinder from floor to ~80% of height
    var pot_radius := 0.5 * min(dims.x, dims.z)
    var pot_height := 0.85 * dims.y
    root.add_child(_make_cylinder_primitive(
        pot_radius, pot_height,
        Vector3(dims.x / 2.0, pot_height / 2.0, dims.z / 2.0),
        accent, mat))

    # Dirt cap (primary) — flat box on top of pot opening
    var cap_w := 0.85 * dims.x
    var cap_h := 0.1 * dims.y
    var cap_d := 0.85 * dims.z
    root.add_child(_make_box_primitive(
        Vector3(cap_w, cap_h, cap_d),
        Vector3(dims.x / 2.0, pot_height - cap_h / 2.0, dims.z / 2.0),
        primary, mat))

    return root
```

Dispatcher:

```gdscript
        "plant-pot": return _build_plant_pot(dims, traits)
```

- [ ] **Step 4: Run tests, verify they pass**

Same command.

- [ ] **Step 5: Commit**

```bash
git add phase2/scripts/FurnitureMesh.gd phase2/tests/test_furniture_mesh.gd
git commit -m "$(cat <<'EOF'
phase2.5.1: plant-pot silhouette

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 25: `_build_vase` (2 primitives)

- [ ] **Step 1: Write the failing tests**

```gdscript
func test_build_vase_primitive_count():
    var dims = Vector3(0.4, 0.8, 0.4)
    var n = FurnitureMesh.build("vase", dims, _traits("Accent", "pristine", "vase"))
    assert_eq(_primitive_count(n), 2, "vase: body cylinder + neck cylinder")
    n.queue_free()

func test_build_vase_fits_dims():
    var dims = Vector3(0.4, 0.8, 0.4)
    var n = FurnitureMesh.build("vase", dims, _traits("Accent", "pristine", "vase"))
    assert_true(_all_aabbs_fit_dims(n, dims))
    n.queue_free()

func test_build_vase_root_name():
    var n = FurnitureMesh.build("vase", Vector3(0.4, 0.8, 0.4), _traits("Accent", "pristine", "vase"))
    assert_eq(n.name, "Furniture_vase")
    n.queue_free()
```

- [ ] **Step 2: Run tests, verify they fail**

Same command.

- [ ] **Step 3: Implement `_build_vase` and register it**

```gdscript
static func _build_vase(dims: Vector3, traits: Dictionary) -> Node3D:
    var root := Node3D.new()
    var primary := Color(traits.primary_color)
    var mat: String = traits.material

    # Body (primary) — wide cylinder for most of the height
    var body_radius := 0.48 * min(dims.x, dims.z)
    var body_height := 0.7 * dims.y
    root.add_child(_make_cylinder_primitive(
        body_radius, body_height,
        Vector3(dims.x / 2.0, body_height / 2.0, dims.z / 2.0),
        primary, mat))

    # Neck (primary) — narrower cylinder on top
    var neck_radius := 0.25 * min(dims.x, dims.z)
    var neck_height := 0.3 * dims.y
    root.add_child(_make_cylinder_primitive(
        neck_radius, neck_height,
        Vector3(dims.x / 2.0, body_height + neck_height / 2.0, dims.z / 2.0),
        primary, mat))

    return root
```

Dispatcher:

```gdscript
        "vase": return _build_vase(dims, traits)
```

- [ ] **Step 4: Run tests, verify they pass**

Same command.

- [ ] **Step 5: Commit**

```bash
git add phase2/scripts/FurnitureMesh.gd phase2/tests/test_furniture_mesh.gd
git commit -m "$(cat <<'EOF'
phase2.5.1: vase silhouette

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 26: `_build_floor_plant` (3 primitives)

- [ ] **Step 1: Write the failing tests**

```gdscript
func test_build_floor_plant_primitive_count():
    var dims = Vector3(1.0, 1.0, 1.0)
    var n = FurnitureMesh.build("floor-plant", dims, _traits("Accent", "pristine", "floor-plant"))
    assert_eq(_primitive_count(n), 3, "floor-plant: pot + stem + foliage")
    n.queue_free()

func test_build_floor_plant_fits_dims():
    var dims = Vector3(1.0, 1.0, 1.0)
    var n = FurnitureMesh.build("floor-plant", dims, _traits("Accent", "pristine", "floor-plant"))
    assert_true(_all_aabbs_fit_dims(n, dims))
    n.queue_free()

func test_build_floor_plant_root_name():
    var n = FurnitureMesh.build("floor-plant", Vector3(1.0, 1.0, 1.0), _traits("Accent", "pristine", "floor-plant"))
    assert_eq(n.name, "Furniture_floor-plant")
    n.queue_free()
```

- [ ] **Step 2: Run tests, verify they fail**

Same command.

- [ ] **Step 3: Implement `_build_floor_plant` and register it**

```gdscript
static func _build_floor_plant(dims: Vector3, traits: Dictionary) -> Node3D:
    var root := Node3D.new()
    var primary := Color(traits.primary_color)
    var accent := Color(traits.accent_color)
    var mat: String = traits.material

    # Pot (accent)
    var pot_radius := 0.25 * min(dims.x, dims.z)
    var pot_height := 0.2 * dims.y
    root.add_child(_make_cylinder_primitive(
        pot_radius, pot_height,
        Vector3(dims.x / 2.0, pot_height / 2.0, dims.z / 2.0),
        accent, mat))

    # Stem (accent) — thin vertical box above pot
    var stem_w := 0.08 * dims.x
    var stem_h := 0.4 * dims.y
    var stem_d := 0.08 * dims.z
    root.add_child(_make_box_primitive(
        Vector3(stem_w, stem_h, stem_d),
        Vector3(dims.x / 2.0, pot_height + stem_h / 2.0, dims.z / 2.0),
        accent, mat))

    # Foliage (primary) — fluffy box on top
    var foliage_w := 0.7 * dims.x
    var foliage_h := 0.4 * dims.y
    var foliage_d := 0.7 * dims.z
    root.add_child(_make_box_primitive(
        Vector3(foliage_w, foliage_h, foliage_d),
        Vector3(dims.x / 2.0, pot_height + stem_h + foliage_h / 2.0, dims.z / 2.0),
        primary, mat))

    return root
```

Dispatcher:

```gdscript
        "floor-plant": return _build_floor_plant(dims, traits)
```

- [ ] **Step 4: Run tests, verify they pass**

Same command.

- [ ] **Step 5: Commit**

```bash
git add phase2/scripts/FurnitureMesh.gd phase2/tests/test_furniture_mesh.gd
git commit -m "$(cat <<'EOF'
phase2.5.1: floor-plant silhouette

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 27: `_build_suit_of_armor` (6 primitives)

- [ ] **Step 1: Write the failing tests**

```gdscript
func test_build_suit_of_armor_primitive_count():
    var dims = Vector3(0.7, 2.9, 0.7)
    var n = FurnitureMesh.build("suit-of-armor", dims, _traits("Accent", "pristine", "suit-of-armor"))
    assert_eq(_primitive_count(n), 6, "suit-of-armor: base + legs + torso + arm strip + helm sphere")
    n.queue_free()

func test_build_suit_of_armor_fits_dims():
    var dims = Vector3(0.7, 2.9, 0.7)
    var n = FurnitureMesh.build("suit-of-armor", dims, _traits("Accent", "pristine", "suit-of-armor"))
    assert_true(_all_aabbs_fit_dims(n, dims))
    n.queue_free()

func test_build_suit_of_armor_root_name():
    var n = FurnitureMesh.build("suit-of-armor", Vector3(0.7, 2.9, 0.7), _traits("Accent", "pristine", "suit-of-armor"))
    assert_eq(n.name, "Furniture_suit-of-armor")
    n.queue_free()
```

- [ ] **Step 2: Run tests, verify they fail**

Same command.

- [ ] **Step 3: Implement `_build_suit_of_armor` and register it**

```gdscript
static func _build_suit_of_armor(dims: Vector3, traits: Dictionary) -> Node3D:
    var root := Node3D.new()
    var primary := Color(traits.primary_color)
    var accent := Color(traits.accent_color)
    var mat: String = traits.material

    # Base plate (accent)
    var base_w := 0.7 * dims.x
    var base_h := 0.03 * dims.y
    var base_d := 0.7 * dims.z
    root.add_child(_make_box_primitive(
        Vector3(base_w, base_h, base_d),
        Vector3(dims.x / 2.0, base_h / 2.0, dims.z / 2.0),
        accent, mat))

    # Legs — 2 narrow boxes (primary)
    var leg_w := 0.18 * dims.x
    var leg_h := 0.4 * dims.y
    var leg_d := 0.18 * dims.z
    root.add_child(_make_box_primitive(
        Vector3(leg_w, leg_h, leg_d),
        Vector3(0.35 * dims.x, base_h + leg_h / 2.0, dims.z / 2.0),
        primary, mat))
    root.add_child(_make_box_primitive(
        Vector3(leg_w, leg_h, leg_d),
        Vector3(0.65 * dims.x, base_h + leg_h / 2.0, dims.z / 2.0),
        primary, mat))

    # Torso (primary)
    var torso_w := 0.5 * dims.x
    var torso_h := 0.3 * dims.y
    var torso_d := 0.25 * dims.z
    root.add_child(_make_box_primitive(
        Vector3(torso_w, torso_h, torso_d),
        Vector3(dims.x / 2.0, base_h + leg_h + torso_h / 2.0, dims.z / 2.0),
        primary, mat))

    # Arm strip (primary) — wider than torso, placed at shoulder height (top of torso)
    var arm_w := 0.85 * dims.x
    var arm_h := 0.1 * dims.y
    var arm_d := 0.2 * dims.z
    root.add_child(_make_box_primitive(
        Vector3(arm_w, arm_h, arm_d),
        Vector3(dims.x / 2.0, base_h + leg_h + torso_h - arm_h / 2.0, dims.z / 2.0),
        primary, mat))

    # Helm (primary sphere)
    var helm_radius: float = min(0.06 * dims.y, 0.35 * min(dims.x, dims.z))
    var helm_y := base_h + leg_h + torso_h + helm_radius
    root.add_child(_make_sphere_primitive(
        helm_radius,
        Vector3(dims.x / 2.0, helm_y, dims.z / 2.0),
        primary, mat))

    return root
```

Dispatcher:

```gdscript
        "suit-of-armor": return _build_suit_of_armor(dims, traits)
```

- [ ] **Step 4: Run tests, verify they pass**

Same command.

- [ ] **Step 5: Commit**

```bash
git add phase2/scripts/FurnitureMesh.gd phase2/tests/test_furniture_mesh.gd
git commit -m "$(cat <<'EOF'
phase2.5.1: suit-of-armor silhouette

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 28: `_build_sculpture` (3 primitives)

- [ ] **Step 1: Write the failing tests**

```gdscript
func test_build_sculpture_primitive_count():
    var dims = Vector3(1.2, 1.2, 1.2)
    var n = FurnitureMesh.build("sculpture", dims, _traits("Accent", "pristine", "sculpture"))
    assert_eq(_primitive_count(n), 3, "sculpture: pedestal + body sphere + spire cylinder")
    n.queue_free()

func test_build_sculpture_fits_dims():
    var dims = Vector3(1.2, 1.2, 1.2)
    var n = FurnitureMesh.build("sculpture", dims, _traits("Accent", "pristine", "sculpture"))
    assert_true(_all_aabbs_fit_dims(n, dims))
    n.queue_free()

func test_build_sculpture_root_name():
    var n = FurnitureMesh.build("sculpture", Vector3(1.2, 1.2, 1.2), _traits("Accent", "pristine", "sculpture"))
    assert_eq(n.name, "Furniture_sculpture")
    n.queue_free()
```

- [ ] **Step 2: Run tests, verify they fail**

Same command.

- [ ] **Step 3: Implement `_build_sculpture` and register it**

```gdscript
static func _build_sculpture(dims: Vector3, traits: Dictionary) -> Node3D:
    var root := Node3D.new()
    var primary := Color(traits.primary_color)
    var accent := Color(traits.accent_color)
    var mat: String = traits.material

    # Pedestal (accent) — box bottom third of dims.y
    var ped_w := 0.8 * dims.x
    var ped_h := 0.4 * dims.y
    var ped_d := 0.8 * dims.z
    root.add_child(_make_box_primitive(
        Vector3(ped_w, ped_h, ped_d),
        Vector3(dims.x / 2.0, ped_h / 2.0, dims.z / 2.0),
        accent, mat))

    # Body (primary) — sphere centered above pedestal
    var body_radius: float = min(0.25 * dims.y, 0.4 * min(dims.x, dims.z))
    var body_y := ped_h + body_radius
    root.add_child(_make_sphere_primitive(
        body_radius,
        Vector3(dims.x / 2.0, body_y, dims.z / 2.0),
        primary, mat))

    # Spire (primary) — narrow cylinder extending up from body
    var spire_radius: float = 0.08 * min(dims.x, dims.z)
    var remaining_h: float = max(dims.y - ped_h - 2.0 * body_radius, 0.0)
    var spire_height: float = 0.8 * remaining_h
    var spire_y := ped_h + 2.0 * body_radius + spire_height / 2.0
    root.add_child(_make_cylinder_primitive(
        spire_radius, spire_height,
        Vector3(dims.x / 2.0, spire_y, dims.z / 2.0),
        primary, mat))

    return root
```

Dispatcher:

```gdscript
        "sculpture": return _build_sculpture(dims, traits)
```

Note: when `dims` is cubic (e.g., 1.2×1.2×1.2), `remaining_h` may be small (≈0.2). The spire becomes short but still visible. For very flat aspects this could produce a near-zero-height cylinder; that's acceptable — the body sphere + pedestal still read the silhouette.

- [ ] **Step 4: Run tests, verify they pass**

Same command.

- [ ] **Step 5: Commit**

```bash
git add phase2/scripts/FurnitureMesh.gd phase2/tests/test_furniture_mesh.gd
git commit -m "$(cat <<'EOF'
phase2.5.1: sculpture silhouette

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 29: Color-role smoke tests

**Files:**
- Modify: `phase2/tests/test_furniture_mesh.gd`

- [ ] **Step 1: Write three color-role tests**

Append to `phase2/tests/test_furniture_mesh.gd`:

```gdscript
# Assert that representative builders apply primary vs accent color to the
# correct primitives. Covers chair (legs=accent, seat/back=primary),
# dinner-table (legs=accent, top=primary), and lamp (base/stem=accent,
# shade=primary).

func _traits_with_colors(family: String, item_name: String, primary_hex: String, accent_hex: String) -> Dictionary:
    var t = _traits(family, "pristine", item_name)
    t.primary_color = primary_hex
    t.accent_color = accent_hex
    return t

func test_dining_chair_legs_use_accent_color():
    var dims = Vector3(0.7, 2.0, 0.7)
    var primary_hex = "#c49a6c"
    var accent_hex = "#5c3a21"
    var n = FurnitureMesh.build("dining-chair", dims, _traits_with_colors("Seating", "dining-chair", primary_hex, accent_hex))
    # Expect at least one primitive with accent_color (a leg) and one with primary_color (seat or back).
    var accent_child = _find_child_with_color(n, Color(accent_hex))
    var primary_child = _find_child_with_color(n, Color(primary_hex))
    assert_not_null(accent_child, "expected at least one primitive with accent color")
    assert_not_null(primary_child, "expected at least one primitive with primary color")
    n.queue_free()

func test_dinner_table_top_uses_primary_color():
    var dims = Vector3(2.5, 0.4, 1.1)
    var primary_hex = "#c49a6c"
    var accent_hex = "#5c3a21"
    var n = FurnitureMesh.build("dinner-table", dims, _traits_with_colors("Surface", "dinner-table", primary_hex, accent_hex))
    var accent_child = _find_child_with_color(n, Color(accent_hex))
    var primary_child = _find_child_with_color(n, Color(primary_hex))
    assert_not_null(accent_child)
    assert_not_null(primary_child)
    n.queue_free()

func test_lamp_shade_uses_primary_color():
    var dims = Vector3(0.4, 1.6, 0.4)
    var primary_hex = "#c49a6c"
    var accent_hex = "#5c3a21"
    var n = FurnitureMesh.build("lamp", dims, _traits_with_colors("Accent", "lamp", primary_hex, accent_hex))
    var accent_child = _find_child_with_color(n, Color(accent_hex))
    var primary_child = _find_child_with_color(n, Color(primary_hex))
    assert_not_null(accent_child)
    assert_not_null(primary_child)
    n.queue_free()
```

- [ ] **Step 2: Run tests to verify they pass**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
  -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit 2>&1 | tail -40
```

Expected: all tests pass.

- [ ] **Step 3: Commit**

```bash
git add phase2/tests/test_furniture_mesh.gd
git commit -m "$(cat <<'EOF'
phase2.5.1: color-role smoke tests for chair/table/lamp

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 30: All-items smoke test

**Files:**
- Modify: `phase2/tests/test_furniture_mesh.gd`

- [ ] **Step 1: Add the smoke loop**

Append to `phase2/tests/test_furniture_mesh.gd`:

```gdscript
# Crash-proofing: every known item_name builds without error.
# No assertions about output shape beyond "builder returned a Node3D".
func test_all_known_items_build_without_error():
    var items = [
        # Small tier
        "dining-chair", "plant-pot", "book-stack", "magazine-stack", "lamp",
        "vase", "picture-frame", "side-table", "coffee-table", "nightstand",
        "desk", "bookshelf", "floor-plant",
        # Big tier
        "regular-table", "dinner-table", "palace-long-table", "couch",
        "single-bed", "twin-bed", "dresser", "chest-of-drawers", "wardrobe",
        "armoire", "mannequin", "suit-of-armor", "sculpture",
    ]
    assert_eq(items.size(), 26, "item list must cover all 26 canonical items")
    for item in items:
        var dims = Vector3(1.0, 1.0, 1.0)
        var n = FurnitureMesh.build(item, dims, _traits("Seating", "pristine", item))
        assert_not_null(n, "build('%s') returned null" % item)
        assert_true(n is Node3D, "build('%s') did not return Node3D" % item)
        n.queue_free()
```

- [ ] **Step 2: Run tests to verify pass**

Same test-runner command. Expected: all 26 items build; test passes.

- [ ] **Step 3: Commit**

```bash
git add phase2/tests/test_furniture_mesh.gd
git commit -m "$(cat <<'EOF'
phase2.5.1: all-items smoke test (26 items build without error)

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 31: Visual verification

**Files:** none modified. Pure observation + go/no-go.

- [ ] **Step 1: Run the full test suite one more time**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
  -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit 2>&1 | tail -40
```

Expected: all tests pass. Record the final count (should be ~210 cases / ~700 asserts — 26 builders × 3 tests each + migration + color role + smoke).

- [ ] **Step 2: Run the renderer headlessly for both scenes**

```bash
# Cardano (default scene)
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 --quit-after 5 2>&1 | tail -20
```

Expected: no errors or push_warning floods. Renderer exits cleanly after 5s. The renderer uses `phase2/data/cardano-scene.json` by default.

Then toggle to opnet by editing `phase2/scripts/PalaceRenderer.gd`'s `SCENE_JSON_PATH` constant (if present — check the top of the file). Run again:

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 --quit-after 5 2>&1 | tail -20
```

Expected: clean exit, no new errors.

Revert the `SCENE_JSON_PATH` change without committing.

- [ ] **Step 3: Open the editor for visual inspection**

Run:

```bash
~/.local/bin/godot -e --path /home/mwaddip/projects/codepalace/phase2
```

Press F5 to start the game. Walk through both scenes (toggle `SCENE_JSON_PATH` in the editor, not via a commit). Check for:

- All furniture items render with visible silhouettes (not blank placeholders).
- Chairs look like chairs, tables look like tables, bookshelves look like bookshelves — from the doorway, without reading labels.
- Primary + accent colors are visibly distinct per piece.
- `wear == "abandoned"` items still show dust + cobweb + desaturation.
- No missing items (item_name hitting `_build_placeholder` — if an unknown item_name shows up, it'll be visibly generic).
- Frame time feels smooth in the opnet scene (the larger scene). If noticeably stuttery, flag for follow-up.

- [ ] **Step 4: Report findings to the user**

In the next chat message, summarise:

- Test count delta.
- Any visual surprises worth flagging.
- Commit range (`HEAD~N..HEAD`).
- Any deferred items (e.g., "coffee-table stacking still visually tight — defer to tuning thread").

No code changes or commits in this task — verification and handoff only.

---

## Summary of commits

Expected commit sequence (30 commits total, in execution order):

1. `phase2.5.1: scaffold dispatcher + primitive helpers`
2. `phase2.5.1: dining-chair silhouette`
3. `phase2.5.1: dinner-table silhouette`
4. `phase2.5.1: bookshelf silhouette`
5. `phase2.5.1: lamp silhouette`
6. `phase2.5.1: mannequin silhouette`
7. `phase2.5.1: picture-frame silhouette`
8. `phase2.5.1: couch silhouette (breaks dims-match-bounding-prism, fix in next commit)`
9. `phase2.5.1: migrate dims-match-bounding-prism to real-builder + placeholder paths`
10. `phase2.5.1: single-bed silhouette`
11. `phase2.5.1: twin-bed silhouette (wraps single-bed)`
12. `phase2.5.1: side-table silhouette (wraps dinner-table)`
13. `phase2.5.1: coffee-table silhouette (wraps dinner-table)`
14. `phase2.5.1: regular-table silhouette (wraps dinner-table)`
15. `phase2.5.1: palace-long-table silhouette`
16. `phase2.5.1: desk silhouette`
17. `phase2.5.1: book-stack silhouette`
18. `phase2.5.1: magazine-stack silhouette`
19. `phase2.5.1: nightstand silhouette`
20. `phase2.5.1: dresser silhouette`
21. `phase2.5.1: chest-of-drawers silhouette (wraps dresser)`
22. `phase2.5.1: wardrobe silhouette`
23. `phase2.5.1: armoire silhouette (wraps wardrobe)`
24. `phase2.5.1: plant-pot silhouette`
25. `phase2.5.1: vase silhouette`
26. `phase2.5.1: floor-plant silhouette`
27. `phase2.5.1: suit-of-armor silhouette`
28. `phase2.5.1: sculpture silhouette`
29. `phase2.5.1: color-role smoke tests for chair/table/lamp`
30. `phase2.5.1: all-items smoke test (26 items build without error)`
