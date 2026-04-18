# Orbital orthographic isometric camera.
#   Left-drag : pan (moves the orbit target in the ground plane)
#   Wheel     : zoom
#   W A S D   : pan the orbit target (W=forward, S=back, A=left, D=right — relative to current yaw)
#   Q / E     : orbit around the target (yaw) — hold to rotate continuously
extends Camera3D

@export var zoom_min: float = 5.0
@export var zoom_max: float = 1000.0
@export var zoom_step: float = 1.2
@export var pan_speed: float = 1.0
@export var key_pan_speed: float = 30.0  # world-units per second at size == 1
@export var rotate_speed_deg: float = 90.0
@export var tween_duration: float = 0.45

var _target: Vector3 = Vector3.ZERO
var _yaw: float      = deg_to_rad(45.0)
var _pitch: float    = deg_to_rad(30.0)
var _distance: float = 50.0

var _dragging: bool = false
var _drag_last: Vector2 = Vector2.ZERO
var _active_tween: Tween = null

func _ready() -> void:
	projection = PROJECTION_ORTHOGONAL
	_apply_orbit()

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

	# WASD: pan the orbit target in the ground plane relative to yaw.
	# Scale by orthographic size so pan speed feels consistent across zoom levels.
	var move_fwd := 0.0
	var move_right := 0.0
	# `forward` points from target → camera, so pressing W (move camera's view
	# forward = target away from the camera) subtracts it.
	if Input.is_key_pressed(KEY_W):
		move_fwd -= 1.0
	if Input.is_key_pressed(KEY_S):
		move_fwd += 1.0
	if Input.is_key_pressed(KEY_D):
		move_right += 1.0
	if Input.is_key_pressed(KEY_A):
		move_right -= 1.0
	if move_fwd != 0.0 or move_right != 0.0:
		var forward := Vector3(sin(_yaw), 0, cos(_yaw))
		var right := Vector3(cos(_yaw), 0, -sin(_yaw))
		var step: float = key_pan_speed * size * 0.02 * delta
		_target += forward * move_fwd * step + right * move_right * step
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
		var right = Vector3(cos(_yaw), 0, -sin(_yaw))
		var forward = Vector3(sin(_yaw), 0, cos(_yaw))
		var world_shift = -right * delta.x * size * 0.0015 * pan_speed \
						- forward * delta.y * size * 0.0015 * pan_speed
		_target += world_shift
		_apply_orbit()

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
