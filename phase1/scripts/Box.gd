# A dep box: a floor-to-ceiling cuboid. Regular or sealed variant.
extends Node3D

@export var label_text: String = ""
@export var sealed: bool = false
@export var used_exports: int = 0
@export var total_exports_or_null = null
@export var bytes: int = 0

var _mesh: MeshInstance3D
var _label: Label3D

func _ready():
    _mesh = $MeshInstance3D
    _label = $Label3D
    _apply_material()
    _update_label()

func set_size(side_voxels: int, height_voxels: int) -> void:
    var box_mesh: BoxMesh = _mesh.mesh as BoxMesh
    box_mesh.size = Vector3(side_voxels, height_voxels, side_voxels)
    _mesh.position = Vector3(side_voxels / 2.0, height_voxels / 2.0, side_voxels / 2.0)
    _label.position = Vector3(side_voxels / 2.0, height_voxels + 0.5, side_voxels / 2.0)

func _apply_material() -> void:
    var mat = StandardMaterial3D.new()
    if sealed:
        mat.albedo_color = Color(0.15, 0.15, 0.18)   # dark, opaque
        mat.roughness = 0.9
    else:
        mat.albedo_color = Color(0.72, 0.56, 0.38)   # cardboard brown
        mat.roughness = 0.6
    _mesh.material_override = mat

func _update_label() -> void:
    if sealed:
        _label.text = label_text + "\n[sealed]"
    else:
        var total_str = str(total_exports_or_null) if total_exports_or_null != null else "?"
        _label.text = "%s\n%d / %s used" % [label_text, used_exports, total_str]
