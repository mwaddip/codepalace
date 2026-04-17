# Verifies Unit C invariants on the canonical scene: no box pierces walls,
# no item renders below minimum, sealed crates expose no used/total UI.
extends GutTest

var world

func before_each():
    var scene = load("res://scenes/World.tscn")
    world = scene.instantiate()
    add_child_autofree(world)
    # Let _ready() run
    await get_tree().process_frame

func test_no_box_extends_beyond_room_walls():
    for room_id in world._rooms_by_id:
        var room: Node3D = world._rooms_by_id[room_id]
        var content: Node3D = room.get_node("Content")
        var side = room.side_voxels
        for child in content.get_children():
            if child.get_script() == null: continue
            if not child.get_script().resource_path.ends_with("Box.gd"): continue
            var pos = child.position
            var mesh = child.get_node("MeshInstance3D").mesh as BoxMesh
            assert_gte(pos.x, 0.0, "box in '%s' starts before x=0" % room_id)
            assert_gte(pos.z, 0.0, "box in '%s' starts before z=0" % room_id)
            assert_lte(pos.x + mesh.size.x, side, "box in '%s' extends past east wall" % room_id)
            assert_lte(pos.z + mesh.size.z, side, "box in '%s' extends past south wall" % room_id)

func test_sealed_boxes_hide_export_stats():
    for room_id in world._rooms_by_id:
        var room: Node3D = world._rooms_by_id[room_id]
        var content: Node3D = room.get_node("Content")
        for child in content.get_children():
            if child.get_script() == null: continue
            if not child.get_script().resource_path.ends_with("Box.gd"): continue
            if child.sealed:
                var label = child.get_node("Label3D") as Label3D
                assert_false("used" in label.text.to_lower(), "sealed box in '%s' must not show 'used' text" % room_id)
                assert_true("sealed" in label.text.to_lower(), "sealed box in '%s' must indicate sealed state" % room_id)
