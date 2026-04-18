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

func test_build_wear_abandoned_attaches_overlay():
    var n = FurnitureMesh.build("armchair", Vector3(1, 1.3, 1.1), _traits("Seating", "abandoned"))
    var has_overlay = false
    for child in n.get_children():
        if child.name == "DustLayer" or child.name == "Cobweb":
            has_overlay = true; break
    assert_true(has_overlay, "expected DustLayer or Cobweb child for abandoned wear")
    n.queue_free()

func test_build_no_overlay_when_not_abandoned():
    var n = FurnitureMesh.build("armchair", Vector3(1, 1.3, 1.1), _traits("Seating", "lived-in"))
    for child in n.get_children():
        assert_true(child.name != "DustLayer" and child.name != "Cobweb",
            "non-abandoned wear should not attach overlay, found %s" % child.name)
    n.queue_free()

func test_surface_item_gets_tabletop_plant():
    var n = FurnitureMesh.build("desk", Vector3(1.6, 0.6, 1.0), _traits("Surface", "pristine", "desk"))
    var has_plant = false
    for child in n.get_children():
        if child.name == "TabletopPlant":
            has_plant = true; break
    assert_true(has_plant, "Surface family items should host a TabletopPlant")
    n.queue_free()

func test_non_surface_item_has_no_tabletop_plant():
    for fam in ["Seating", "Storage", "Accent"]:
        var n = FurnitureMesh.build("armchair", Vector3(1, 1, 1), _traits(fam))
        for child in n.get_children():
            assert_true(child.name != "TabletopPlant",
                "%s items should not host a TabletopPlant" % fam)
        n.queue_free()

func test_tabletop_plant_sits_above_body_top():
    var dims = Vector3(1.6, 0.6, 1.0)
    var n = FurnitureMesh.build("desk", dims, _traits("Surface", "pristine", "desk"))
    var plant: MeshInstance3D = null
    for c in n.get_children():
        if c.name == "TabletopPlant":
            plant = c; break
    assert_not_null(plant)
    # Plant bottom face should be at or above dims.y (the table top).
    var plant_bottom_y = plant.position.y - (plant.mesh as BoxMesh).size.y / 2.0
    assert_true(plant_bottom_y >= dims.y - 0.001,
        "plant bottom %f should rest on table top %f" % [plant_bottom_y, dims.y])
    n.queue_free()

func test_build_dims_match_bounding_prism():
    var dims = Vector3(2.0, 3.0, 1.5)
    var n = FurnitureMesh.build("couch", dims, _traits("Seating", "pristine", "couch"))
    var body: MeshInstance3D = null
    for c in n.get_children():
        if c is MeshInstance3D and c.name == "Body":
            body = c; break
    assert_not_null(body, "expected MeshInstance3D named Body")
    var bm := body.mesh as BoxMesh
    assert_not_null(bm)
    assert_almost_eq(bm.size.x, dims.x, 0.01)
    assert_almost_eq(bm.size.y, dims.y, 0.01)
    assert_almost_eq(bm.size.z, dims.z, 0.01)
    n.queue_free()
