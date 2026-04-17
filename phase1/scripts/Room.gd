# A room node. Floor + 4 walls (open-top so the iso camera can see in).
# Dimensions set at runtime from RoomLayout output.
extends Node3D

@export var label_text: String = ""
@export var side_voxels: int = 10
@export var height_voxels: int = 8

var _floor: MeshInstance3D
var _walls: Array = []
var _content: Node3D
var _label: Label3D

func _ready():
    _floor = $Floor
    _content = $Content
    _label = $Label3D
    _walls = [$Wall_North, $Wall_South, $Wall_East, $Wall_West]
    _apply_dimensions()

func set_dimensions(side: int, height: int) -> void:
    side_voxels = side
    height_voxels = height
    if is_inside_tree():
        _apply_dimensions()

func _apply_dimensions() -> void:
    var s = float(side_voxels)
    var h = float(height_voxels)
    # Floor
    (_floor.mesh as PlaneMesh).size = Vector2(s, s)
    _floor.position = Vector3(s / 2.0, 0, s / 2.0)
    # Walls: boxes on four sides (thickness tuned so walls read at room scale)
    var wt: float = 1.5
    _size_wall(_walls[0], Vector3(s, h, wt), Vector3(s / 2.0, h / 2.0, 0))             # north
    _size_wall(_walls[1], Vector3(s, h, wt), Vector3(s / 2.0, h / 2.0, s))              # south
    _size_wall(_walls[2], Vector3(wt, h, s), Vector3(s, h / 2.0, s / 2.0))              # east
    _size_wall(_walls[3], Vector3(wt, h, s), Vector3(0, h / 2.0, s / 2.0))              # west
    _label.position = Vector3(s / 2.0, h + 1.0, s / 2.0)
    _label.text = label_text

func _size_wall(wall: MeshInstance3D, size: Vector3, pos: Vector3) -> void:
    (wall.mesh as BoxMesh).size = size
    wall.position = pos

func add_box(box: Node3D, position_xz: Vector2i) -> void:
    box.position = Vector3(float(position_xz.x), 0, float(position_xz.y))
    _content.add_child(box)

func add_furniture(furniture: Node3D, position_xz: Vector2i) -> void:
    furniture.position = Vector3(float(position_xz.x) + 0.5, 0, float(position_xz.y) + 0.5)
    _content.add_child(furniture)
