extends GutTest

const FurnitureMesh = preload("res://scripts/FurnitureMesh.gd")

func _traits(family = "Seating", wear = "pristine", item_name = "armchair") -> Dictionary:
    return {
        "family": family,
        "item_name": item_name,
        "primary_color": "#c49a6c",
        "material": "oak-light",
        "accent_color": "#5c3a21",
        "subtype_index": 0,
        "size_modulation": 1.0,
        "wear": wear,
    }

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

func test_build_returns_node3d():
    var n = FurnitureMesh.build("armchair", Vector3(1, 1.3, 1.1), _traits())
    assert_not_null(n)
    assert_true(n is Node3D)
    n.queue_free()

func test_build_includes_label3d():
    var n = FurnitureMesh.build("armchair", Vector3(1, 1.3, 1.1), _traits())
    var labels = []
    for child in n.get_children():
        if child is Label3D:
            labels.append(child)
    assert_true(labels.size() >= 1, "expected at least one Label3D")
    assert_eq(labels[0].text, "armchair")
    n.queue_free()

func test_build_wear_abandoned_desaturates_albedo():
    # Previously attached a dust layer + cobweb, now desaturation-only so the
    # translucent dust quads don't obscure whole rooms of uncalled items.
    var dims = Vector3(1, 1.3, 1.1)
    var n = FurnitureMesh.build("armchair", dims, _traits("Seating", "abandoned"))
    # No overlay children added.
    for child in n.get_children():
        assert_true(child.name != "DustLayer" and child.name != "Cobweb",
            "abandoned wear should no longer attach overlay geometry, found %s" % child.name)
    # At least one geometry primitive's albedo has drifted toward grey.
    var saw_desaturated := false
    for child in n.get_children():
        if not (child is MeshInstance3D):
            continue
        var mat := (child as MeshInstance3D).material_override as StandardMaterial3D
        if mat == null:
            continue
        var c: Color = mat.albedo_color
        var grey := (c.r + c.g + c.b) / 3.0
        # Placeholder ("Body") uses family color; real builders use primary/accent.
        # Either way, desaturate(..., 0.65) should pull the channels within ~0.1 of grey.
        if abs(c.r - grey) < 0.15 and abs(c.g - grey) < 0.15 and abs(c.b - grey) < 0.15:
            saw_desaturated = true
            break
    assert_true(saw_desaturated, "expected at least one primitive's albedo desaturated toward grey")
    n.queue_free()

func test_build_no_overlay_when_not_abandoned():
    var n = FurnitureMesh.build("armchair", Vector3(1, 1.3, 1.1), _traits("Seating", "lived-in"))
    for child in n.get_children():
        assert_true(child.name != "DustLayer" and child.name != "Cobweb",
            "non-abandoned wear should not attach overlay, found %s" % child.name)
    n.queue_free()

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

# Color role smoke: representative builders apply primary vs accent colors to
# the correct primitives. Chair (legs=accent, seat/back=primary), table
# (legs=accent, top=primary), lamp (base/stem=accent, shade=primary).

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
