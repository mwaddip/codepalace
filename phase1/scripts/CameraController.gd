# Orbital orthographic isometric camera.
#   Left-drag : pan (moves the orbit target in the ground plane)
#   Wheel     : zoom
#   Q / E     : orbit around the target (yaw) — hold to rotate continuously
#
# The camera always looks at _target from a fixed pitch (elevation angle),
# a configurable yaw, and a configurable distance. Panning moves the target;
# Q/E rotates around it; zoom scales orthographic size.
extends Camera3D

@export var zoom_min: float = 5.0
@export var zoom_max: float = 500.0
@export var zoom_step: float = 1.2
@export var pan_speed: float = 1.0
@export var rotate_speed_deg: float = 90.0   # degrees per second when Q/E held
@export var tween_duration: float = 0.45

# Orbit parameters — all computed relative to _target
var _target: Vector3 = Vector3.ZERO
var _yaw: float      = deg_to_rad(45.0)   # around Y; 45° = classic iso
var _pitch: float    = deg_to_rad(30.0)   # elevation above horizontal
var _distance: float = 50.0               # world units from target

var _dragging: bool = false
var _drag_last: Vector2 = Vector2.ZERO
var _active_tween: Tween = null

func _ready() -> void:
    projection = PROJECTION_ORTHOGONAL
    _apply_orbit()

# Call once after instancing to set where the camera looks at and how zoomed.
func set_orbit(target: Vector3, distance: float, orthographic_size: float) -> void:
    _target = target
    _distance = distance
    size = orthographic_size
    _apply_orbit()

func _process(delta: float) -> void:
    var yaw_delta := 0.0
    if Input.is_key_pressed(KEY_Q):
        yaw_delta += deg_to_rad(rotate_speed_deg) * delta
    if Input.is_key_pressed(KEY_E):
        yaw_delta -= deg_to_rad(rotate_speed_deg) * delta
    if yaw_delta != 0.0:
        _yaw += yaw_delta
        _apply_orbit()

func _unhandled_input(event: InputEvent) -> void:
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
        # Pan: move _target in the ground plane, camera-relative.
        # "right" is perpendicular to look direction in XZ; "forward" is the
        # XZ-projected look direction. Both derived from _yaw.
        var right = Vector3(cos(_yaw), 0, -sin(_yaw))
        var forward = Vector3(sin(_yaw), 0, cos(_yaw))
        var world_shift = -right * delta.x * size * 0.0015 * pan_speed \
                        + forward * delta.y * size * 0.0015 * pan_speed
        _target += world_shift
        _apply_orbit()

# Tween the orbit target + zoom to a room/item. Driven by tween_method so
# _apply_orbit() fires every frame and the camera recomputes from state.
func focus_on(target_position: Vector3, target_size: float) -> void:
    if _active_tween and _active_tween.is_valid():
        _active_tween.kill()
    var start_target = _target
    var end_target = target_position
    var start_size = size
    var end_size = clamp(target_size * 2.5, zoom_min, zoom_max)
    _active_tween = create_tween()
    _active_tween.tween_method(func(t: float) -> void:
        _target = start_target.lerp(end_target, t)
        size = lerpf(start_size, end_size, t)
        _apply_orbit()
    , 0.0, 1.0, tween_duration)

func _apply_orbit() -> void:
    var cp = cos(_pitch)
    var sp = sin(_pitch)
    var offset = _distance * Vector3(cp * sin(_yaw), sp, cp * cos(_yaw))
    global_position = _target + offset
    look_at(_target, Vector3.UP)
