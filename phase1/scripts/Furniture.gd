# A voxel-silhouette furniture piece. Shape selected by FurnitureShapes.
# 5 shapes: stool, chair, desk, bookshelf, folding_chair.
extends Node3D

@export var shape_name: String = "stool"
@export var label_text: String = ""
@export var voxel_budget: int = 1

var _parts: Array = []  # MeshInstance3D children
var _label: Label3D

func _ready():
    _label = $Label3D
    _build()

func set_params(shape: String, budget: int, label: String) -> void:
    shape_name = shape
    voxel_budget = budget
    label_text = label
    if is_inside_tree():
        _rebuild()
    else:
        _deferred_rebuild()

func _deferred_rebuild() -> void:
    call_deferred("_rebuild")

func _rebuild() -> void:
    for child in get_children():
        if child is MeshInstance3D:
            child.queue_free()
    _parts.clear()
    _build()

func _build() -> void:
    match shape_name:
        "stool":       _make_stool()
        "chair":       _make_chair()
        "desk":        _make_desk()
        "bookshelf":   _make_bookshelf()
        "folding_chair": _make_folding_chair()
        _:              _make_stool()
    _label.text = label_text
    _label.position = Vector3(0, 2.2, 0)

func _make_box(size: Vector3, offset: Vector3, color := Color(0.55, 0.45, 0.30)) -> void:
    var m = MeshInstance3D.new()
    var bm = BoxMesh.new()
    bm.size = size
    m.mesh = bm
    m.position = offset
    var mat = StandardMaterial3D.new()
    mat.albedo_color = color
    m.material_override = mat
    add_child(m)
    _parts.append(m)

func _make_stool() -> void:
    _make_box(Vector3(1, 0.8, 1), Vector3(0, 0.4, 0))

func _make_chair() -> void:
    _make_box(Vector3(1, 0.5, 1), Vector3(0, 0.25, 0))       # seat
    _make_box(Vector3(1, 1.0, 0.2), Vector3(0, 1.0, -0.4))   # back

func _make_desk() -> void:
    _make_box(Vector3(2, 0.2, 1), Vector3(0, 1.0, 0))                # surface
    _make_box(Vector3(0.2, 1.0, 0.2), Vector3(-0.8, 0.5, -0.4))      # leg
    _make_box(Vector3(0.2, 1.0, 0.2), Vector3(0.8, 0.5, -0.4))
    _make_box(Vector3(0.2, 1.0, 0.2), Vector3(-0.8, 0.5, 0.4))
    _make_box(Vector3(0.2, 1.0, 0.2), Vector3(0.8, 0.5, 0.4))

func _make_bookshelf() -> void:
    _make_box(Vector3(2, 3.0, 1), Vector3(0, 1.5, 0))
    # Shelf lines (thin darker boxes)
    for y in [0.8, 1.6, 2.4]:
        _make_box(Vector3(2.02, 0.08, 1.02), Vector3(0, y, 0), Color(0.35, 0.25, 0.15))

func _make_folding_chair() -> void:
    # Compact "folded" silhouette: a tall narrow cuboid
    _make_box(Vector3(0.5, 2.0, 0.5), Vector3(0, 1.0, 0))
