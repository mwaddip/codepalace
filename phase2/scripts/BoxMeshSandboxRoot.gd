# Temporary visual harness for BoxMesh iteration. Deleted in Task 12.
extends Node3D

const _BoxTraits = preload("res://scripts/BoxTraits.gd")
const _BoxMesh = preload("res://scripts/BoxMesh.gd")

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
