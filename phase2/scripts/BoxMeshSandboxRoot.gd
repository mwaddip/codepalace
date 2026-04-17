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
