# Orthographic isometric camera: pan (drag), zoom (wheel), click-focus on rooms.
extends Camera3D

@export var zoom_min: float = 5.0
@export var zoom_max: float = 500.0
@export var zoom_step: float = 1.2
@export var pan_speed: float = 1.0
@export var tween_duration: float = 0.45

var _dragging: bool = false
var _drag_last: Vector2 = Vector2.ZERO
var _active_tween: Tween = null

func _ready():
    projection = PROJECTION_ORTHOGONAL
    rotation_degrees = Vector3(-30, 45, 0)
    size = 40.0

func _unhandled_input(event):
    if event is InputEventMouseButton:
        if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
            size = clamp(size / zoom_step, zoom_min, zoom_max)
        elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
            size = clamp(size * zoom_step, zoom_min, zoom_max)
        elif event.button_index == MOUSE_BUTTON_LEFT:
            _dragging = event.pressed
            _drag_last = event.position
    elif event is InputEventMouseMotion and _dragging:
        var delta = event.position - _drag_last
        _drag_last = event.position
        # Move camera in world-space parallel to iso ground plane
        var right = Vector3(1, 0, 0).rotated(Vector3.UP, deg_to_rad(45))
        var forward = Vector3(0, 0, 1).rotated(Vector3.UP, deg_to_rad(45))
        var world_shift = -right * delta.x * size * 0.001 * pan_speed + forward * delta.y * size * 0.001 * pan_speed
        global_position += world_shift

func focus_on(target_position: Vector3, target_size: float) -> void:
    if _active_tween and _active_tween.is_valid():
        _active_tween.kill()
    _active_tween = create_tween().set_parallel(true)
    # Offset so the target is centered in the view
    var offset = Vector3(-target_size, target_size * 1.5, -target_size)
    _active_tween.tween_property(self, "global_position", target_position + offset, tween_duration)
    _active_tween.tween_property(self, "size", clamp(target_size * 2.5, zoom_min, zoom_max), tween_duration)
