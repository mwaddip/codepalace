# Hides/shows labels based on camera orthographic size (zoom level).
# Zoomed out → only room labels. Mid → room + box labels. Zoomed in → all.
extends Node

@export var camera_path: NodePath
@export var zoom_threshold_mid: float = 80.0
@export var zoom_threshold_close: float = 30.0

var _camera: Camera3D
var _room_labels: Array = []
var _box_labels: Array = []
var _furniture_labels: Array = []

func register_room_label(l: Label3D) -> void: _room_labels.append(l)
func register_box_label(l: Label3D) -> void: _box_labels.append(l)
func register_furniture_label(l: Label3D) -> void: _furniture_labels.append(l)

func _ready():
    _camera = get_node(camera_path)

func _process(_dt):
    if _camera == null: return
    var s = _camera.size
    var show_box = s <= zoom_threshold_mid
    var show_furniture = s <= zoom_threshold_close
    for l in _room_labels: l.visible = true  # always visible
    for l in _box_labels: l.visible = show_box
    for l in _furniture_labels: l.visible = show_furniture
