# Phase 2 renderer: consumes a v1 scene.json and lays out its leaf rooms on a
# single hallway corridor. Sub-hallways are walked through — their contained
# rooms become siblings on the one corridor ("only rooms for now"; floors /
# nested hallways come later).
#
# All generated geometry lives under `_palace_root` so the sizing-knob HUD
# can rebuild the palace on every slider change without disturbing the
# camera, light, or UI.
#
# Visual language inherited from phase 1 (colors, wall/floor thickness,
# alternating east/west doors, dark threshold strips).
extends Node3D

# --- Scene source ---
const SCENE_JSON_PATH := "res://data/opnet-scene.json"

# --- Hallway cross-section ---
# ROOM_W is the hallway corridor width (misnamed historically — left as-is
# to avoid churn; it is NOT the room's width, which comes from z_width/x_depth).
const ROOM_W: float  = 12.0
const ROOM_H: float  = 8.0
const WALL_T: float  = 0.4
const FLOOR_T: float = 0.1

# --- Door sizing + placement rule ---
# Door height = 80% of ROOM_H (6.4 voxels). Width scales to keep the
# original 0.6 width-to-height aspect ratio.
const DOOR_W: float = 3.84
const DOOR_H: float = 6.4
const DOOR_STAGGER: float = 0.25

# Walkable clearance reserved in front of each door for furniture avoidance.
# Depth = voxels kept clear from the front wall going back into the room.
# Margin = extra along-wall slack beyond the literal DOOR_W jamb.
const DOOR_CLEAR_DEPTH: float = 2.0
const DOOR_CLEAR_MARGIN: float = 0.3

# --- Sizing: (code_bytes + dep_bytes) → floor side in voxels ---
# side = LOG_SIDE_K * ln(total / bytes_per_voxel) ^ LOG_SIDE_P
#
# Mutable so the HUD sliders can adjust them live.
const SIDE_MIN: float    = 4.0
var LOG_SIDE_K: float    = 1.45
var LOG_SIDE_P: float    = 1.45
var _bytes_per_voxel: float = 10.0  # overwritten in _ready from scene.scale

# --- Box rendering ---
const _BoxLayout = preload("res://scripts/BoxLayout.gd")
const _BoxTraits = preload("res://scripts/BoxTraits.gd")
const _BoxMesh   = preload("res://scripts/BoxMesh.gd")

const BOX_CEILING_CLEARANCE: float = 0.4
const BOX_WALL_PADDING:      float = 0.2

var _fill_factor:    float = 0.35
var _box_bpv:        float = 1.0
var _inter_box_gap:  float = 2.0

# --- Furniture rendering ---
const _FurnitureLayout   = preload("res://scripts/FurnitureLayout.gd")
const _FurnitureGrouping = preload("res://scripts/FurnitureGrouping.gd")
const _FurnitureTraits   = preload("res://scripts/FurnitureTraits.gd")
const _FurnitureMesh     = preload("res://scripts/FurnitureMesh.gd")
const _FurnitureFrequency = preload("res://scripts/FurnitureFrequency.gd")

const FURNITURE_FILL_FACTOR_DEFAULT: float = 0.11
const LARGE_THRESHOLD_DEFAULT: float = 90.0

var _furniture_fill_factor: float = FURNITURE_FILL_FACTOR_DEFAULT
var _large_threshold: float = LARGE_THRESHOLD_DEFAULT
var _small_tier_size_variation: float = 0.0
var _furniture_bpv: float = 1.0
var _furniture_assignment: Dictionary = {}

# --- Label pixel_size multipliers (1.0 = default, 0 = hide) ---
var _room_label_scale: float = 1.0
var _box_label_scale: float = 1.0
var _furniture_label_scale: float = 1.0

# --- Doorway clearance depth (voxels kept clear in front of each door) ---
var _door_clear_depth: float = DOOR_CLEAR_DEPTH

# --- Perspective FOV (0 = orthographic). Pushing above 0 switches the
#     camera into perspective projection at that FOV — walls reveal their
#     inside faces as you pan. 50 is the user-calibrated sweet spot. ---
var _perspective_fov: float = 50.0

# --- Natural-pairs tuning (Task 8+) ---
var _cluster_bias_strength: float = 0.7
var _cluster_bias_radius_factor: float = 2.5
var _composite_enable: bool = true

# --- Colours ---
const C_FLOOR_HALL = Color(0.42, 0.32, 0.22)
const C_WALL       = Color(0.86, 0.80, 0.72)
const C_THRESHOLD  = Color(0.22, 0.19, 0.15)
const C_CARPET     = Color(0.58, 0.12, 0.14)  # deep warm red
const C_CARPET_TRIM = Color(0.85, 0.68, 0.22)  # warm gold lining

const C_FLOOR_ROOM_PALETTE = [
	Color(0.58, 0.44, 0.28),
	Color(0.62, 0.48, 0.28),
	Color(0.55, 0.40, 0.30),
	Color(0.60, 0.46, 0.32),
]

# --- Derived at runtime ---
var _rooms: Array = []
var _east: Array = []
var _west: Array = []
var _max_depth: float = 0.0
var _hall_d: float = 0.0

# --- Stable (set up once, survive rebuilds) ---
var _scene_data: Dictionary = {}
var _palace_root: Node3D
var _cam: Node3D
var _k_value_label: Label
var _p_value_label: Label
var _bpv_value_label: Label
var _ff_value_label: Label
var _gap_value_label: Label
var _furn_ff_value_label: Label
var _large_threshold_value_label: Label
var _stsv_value_label: Label
var _room_lbl_value_label: Label
var _box_lbl_value_label: Label
var _furn_lbl_value_label: Label
var _door_clear_value_label: Label
var _perspective_value_label: Label
var _cluster_bias_value_label: Label
var _cluster_radius_value_label: Label
var _composite_enable_checkbox: CheckBox

func _ready() -> void:
	_scene_data = _load_scene_json(SCENE_JSON_PATH)
	if _scene_data.is_empty():
		push_error("Failed to load scene.json at %s" % SCENE_JSON_PATH)
		return
	var scale_dict = _scene_data.get("scale", {})
	_bytes_per_voxel = float(scale_dict.get("bytes_per_voxel", 100.0))

	_setup_world_env()
	_setup_light()
	_setup_camera()
	_palace_root = Node3D.new()
	add_child(_palace_root)
	_build_ui()
	_rebuild_palace()
	# Initial camera frame — _rebuild_palace no longer resets the orbit on
	# each call, so do it once here at startup. After this the user's pan/
	# zoom/yaw survives every dial tweak.
	_update_camera_orbit()
	if _cam != null and _cam.has_method("set_perspective_fov"):
		_cam.set_perspective_fov(_perspective_fov)

# ---------- rebuild pipeline ----------

func _rebuild_palace() -> void:
	# Tear down the previous palace but keep env/light/camera/UI.
	for c in _palace_root.get_children():
		c.queue_free()
	# Re-collect rooms (sizes recompute based on current K/P/bpv).
	_rooms = _flatten_rooms(_scene_data.root)
	_assign_sides()
	var box_layout := _BoxLayout.new()
	_box_bpv = box_layout.compute_calibration(_rooms, _fill_factor, ROOM_H)
	# Furniture calibration: gather unique functions across all rooms, then
	# assign each to (tier, item_name) via threshold-driven frequency, and
	# derive a furniture bytes-per-voxel.
	var unique_funcs := _gather_unique_functions(_rooms)
	_furniture_assignment = _FurnitureFrequency.assign_for_scene(unique_funcs, _large_threshold)
	_furniture_bpv = _FurnitureLayout.compute_calibration(
		_rooms, _furniture_fill_factor, ROOM_H)
	_compute_hallway_metrics()
	_build_hallway_and_rooms()

func _gather_unique_functions(rooms: Array) -> Array:
	var seen: Dictionary = {}
	for r in rooms:
		for f in r.get("functions", []):
			var c = f["canonical"]
			if not seen.has(c):
				seen[c] = {"canonical": c, "bytes": float(f.get("bytes", 0))}
	return seen.values()

# ---------- scene.json loading ----------

func _load_scene_json(path: String) -> Dictionary:
	var f = FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("Cannot open %s" % path)
		return {}
	var text := f.get_as_text()
	f.close()
	var parsed = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("scene.json did not parse to a dict")
		return {}
	return parsed

func _flatten_rooms(node: Variant) -> Array:
	var out: Array = []
	_collect_rooms_recursive(node, out)
	return out

func _collect_rooms_recursive(node: Variant, out: Array) -> void:
	if typeof(node) != TYPE_DICTIONARY:
		return
	var kind = node.get("kind", "")
	if kind == "room":
		var code_bytes := float(node.get("code_bytes", 0))
		var dep_bytes := 0.0
		var deps = node.get("deps", [])
		if deps is Array:
			for d in deps:
				if d is Dictionary:
					dep_bytes += float(d.get("bytes", 0))
		var total_bytes = code_bytes + dep_bytes
		var side = _side_for_bytes(total_bytes)
		var functions = node.get("functions", [])
		out.append({
			"id":         node.get("id", "?"),
			"label":      node.get("label", "?"),
			"z_width":    side,
			"x_depth":    side,
			"code_bytes": code_bytes,
			"dep_bytes":  dep_bytes,
			"deps":       (deps if deps is Array else []),
			"functions":  (functions if functions is Array else []),
		})
		return
	var children = node.get("children", null)
	if children is Array:
		for c in children:
			_collect_rooms_recursive(c, out)

func _side_for_bytes(bytes: float) -> float:
	var ratio = max(1.0, bytes / _bytes_per_voxel)
	return max(SIDE_MIN, ceil(LOG_SIDE_K * pow(log(ratio), LOG_SIDE_P)))

# ---------- side assignment: greedy-least-sum in walk order ----------

func _assign_sides() -> void:
	_east.clear()
	_west.clear()
	var east_sum := 0.0
	var west_sum := 0.0
	for r in _rooms:
		if east_sum <= west_sum:
			_east.append(r)
			east_sum += float(r.z_width)
		else:
			_west.append(r)
			west_sum += float(r.z_width)

func _compute_hallway_metrics() -> void:
	_max_depth = 0.0
	for r in _rooms:
		_max_depth = max(_max_depth, float(r.x_depth))
	var east_total := _sum_z_widths(_east)
	var west_total := _sum_z_widths(_west)
	_hall_d = max(east_total, west_total)

func _sum_z_widths(rooms: Array) -> float:
	var total := 0.0
	for r in rooms:
		total += float(r.z_width)
	return total

# ---------- environment, light, camera ----------

func _setup_world_env() -> void:
	var env = Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.58, 0.62, 0.68)
	env.ambient_light_energy = 0.55
	var we = WorldEnvironment.new()
	we.environment = env
	add_child(we)

func _setup_light() -> void:
	var light = DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-58, 32, 0)
	light.light_energy = 1.2
	light.shadow_enabled = true
	add_child(light)

func _setup_camera() -> void:
	_cam = load("res://scripts/CameraController.gd").new()
	add_child(_cam)

func _update_camera_orbit() -> void:
	if _cam == null:
		return
	var hall_centre_x = _max_depth + WALL_T + ROOM_W / 2.0
	var centre = Vector3(hall_centre_x, ROOM_H / 2.0, _hall_d / 2.0)
	var extent = max(_hall_d, 2.0 * _max_depth + ROOM_W)
	_cam.set_orbit(centre, extent * 1.3, extent * 1.0)

# ---------- HUD sliders ----------

func _build_ui() -> void:
	var layer = CanvasLayer.new()
	add_child(layer)

	var panel = PanelContainer.new()
	panel.offset_left = 16
	panel.offset_top = 16
	panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_KEEP_SIZE)
	panel.position = Vector2(16, 16)
	layer.add_child(panel)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	panel.add_child(vbox)

	var title = Label.new()
	title.text = "Sizing knobs"
	vbox.add_child(title)

	_k_value_label  = _add_knob_row(vbox, "LOG_SIDE_K", LOG_SIDE_K, 0.1, 3.0, 0.05, _on_k_changed)
	_p_value_label  = _add_knob_row(vbox, "LOG_SIDE_P", LOG_SIDE_P, 0.5, 4.0, 0.05, _on_p_changed)
	_bpv_value_label = _add_knob_row(vbox, "bytes/voxel", _bytes_per_voxel, 10.0, 1000.0, 10.0, _on_bpv_changed)
	_ff_value_label = _add_knob_row(vbox, "fill_factor", _fill_factor, 0.05, 0.95, 0.05, _on_ff_changed)
	_gap_value_label = _add_knob_row(vbox, "box gap", _inter_box_gap, 0.05, 3.0, 0.05, _on_gap_changed)
	_furn_ff_value_label = _add_knob_row(vbox, "furniture fill", _furniture_fill_factor, 0.05, 0.50, 0.01, _on_furn_ff_changed)
	_large_threshold_value_label = _add_knob_row(vbox, "large threshold", _large_threshold, 0.0, 100.0, 1.0, _on_large_threshold_changed)
	_stsv_value_label = _add_knob_row(vbox, "small-tier size var", _small_tier_size_variation, 0.0, 1.0, 0.05, _on_stsv_changed)
	_room_lbl_value_label = _add_knob_row(vbox, "room label", _room_label_scale, 0.0, 3.0, 0.05, _on_room_lbl_changed)
	_box_lbl_value_label = _add_knob_row(vbox, "box label", _box_label_scale, 0.0, 3.0, 0.05, _on_box_lbl_changed)
	_furn_lbl_value_label = _add_knob_row(vbox, "furn label", _furniture_label_scale, 0.0, 3.0, 0.05, _on_furn_lbl_changed)
	_door_clear_value_label = _add_knob_row(vbox, "door clear", _door_clear_depth, 0.0, 6.0, 0.1, _on_door_clear_changed)
	_perspective_value_label = _add_knob_row(vbox, "perspective", _perspective_fov, 0.0, 60.0, 1.0, _on_perspective_changed)
	_cluster_bias_value_label = _add_knob_row(vbox, "cluster bias", _cluster_bias_strength, 0.0, 1.0, 0.05, _on_cluster_bias_changed)
	_cluster_radius_value_label = _add_knob_row(vbox, "cluster radius", _cluster_bias_radius_factor, 1.0, 5.0, 0.1, _on_cluster_radius_changed)
	_composite_enable_checkbox = _add_toggle_row(vbox, "composites on", _composite_enable, _on_composite_enable_changed)

func _add_toggle_row(parent: Node, name: String, value: bool, cb: Callable) -> CheckBox:
	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var label = Label.new()
	label.text = name
	label.custom_minimum_size.x = 110
	row.add_child(label)
	var cb_node = CheckBox.new()
	cb_node.button_pressed = value
	cb_node.toggled.connect(cb)
	row.add_child(cb_node)
	parent.add_child(row)
	return cb_node

func _add_knob_row(parent: Node, name: String, value: float, vmin: float, vmax: float, step: float, cb: Callable) -> Label:
	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var label = Label.new()
	label.text = name
	label.custom_minimum_size.x = 110
	row.add_child(label)
	var slider = HSlider.new()
	slider.min_value = vmin
	slider.max_value = vmax
	slider.step = step
	slider.value = value
	slider.custom_minimum_size = Vector2(220, 20)
	slider.value_changed.connect(cb)
	row.add_child(slider)
	var vlabel = Label.new()
	vlabel.text = "%.2f" % value
	vlabel.custom_minimum_size.x = 60
	row.add_child(vlabel)
	parent.add_child(row)
	return vlabel

func _on_k_changed(v: float) -> void:
	LOG_SIDE_K = v
	_k_value_label.text = "%.2f" % v
	_rebuild_palace()

func _on_p_changed(v: float) -> void:
	LOG_SIDE_P = v
	_p_value_label.text = "%.2f" % v
	_rebuild_palace()

func _on_bpv_changed(v: float) -> void:
	_bytes_per_voxel = v
	_bpv_value_label.text = "%.0f" % v
	_rebuild_palace()

func _on_ff_changed(v: float) -> void:
	_fill_factor = v
	_ff_value_label.text = "%.2f" % v
	_rebuild_palace()

func _on_gap_changed(v: float) -> void:
	_inter_box_gap = v
	_gap_value_label.text = "%.2f" % v
	_rebuild_palace()

func _on_furn_ff_changed(v: float) -> void:
	_furniture_fill_factor = v
	_furn_ff_value_label.text = "%.2f" % v
	_rebuild_palace()

func _on_large_threshold_changed(v: float) -> void:
	_large_threshold = v
	_large_threshold_value_label.text = "%.0f" % v
	_rebuild_palace()

func _on_stsv_changed(v: float) -> void:
	_small_tier_size_variation = v
	_stsv_value_label.text = "%.2f" % v
	_rebuild_palace()

func _on_room_lbl_changed(v: float) -> void:
	_room_label_scale = v
	_room_lbl_value_label.text = "%.2f" % v
	_rebuild_palace()

func _on_box_lbl_changed(v: float) -> void:
	_box_label_scale = v
	_box_lbl_value_label.text = "%.2f" % v
	_rebuild_palace()

func _on_furn_lbl_changed(v: float) -> void:
	_furniture_label_scale = v
	_furn_lbl_value_label.text = "%.2f" % v
	_rebuild_palace()

func _on_door_clear_changed(v: float) -> void:
	_door_clear_depth = v
	_door_clear_value_label.text = "%.2f" % v
	_rebuild_palace()

func _on_perspective_changed(v: float) -> void:
	_perspective_fov = v
	_perspective_value_label.text = "%.0f" % v
	if _cam != null and _cam.has_method("set_perspective_fov"):
		_cam.set_perspective_fov(v)

func _on_cluster_bias_changed(v: float) -> void:
	_cluster_bias_strength = v
	_cluster_bias_value_label.text = "%.2f" % v
	_rebuild_palace()

func _on_cluster_radius_changed(v: float) -> void:
	_cluster_bias_radius_factor = v
	_cluster_radius_value_label.text = "%.2f" % v
	_rebuild_palace()

func _on_composite_enable_changed(pressed: bool) -> void:
	_composite_enable = pressed
	_rebuild_palace()

# ---------- top-level build ----------

func _build_hallway_and_rooms() -> void:
	var hallway_x0 = _max_depth + WALL_T
	var east_doors = _compute_door_positions(_east, DOOR_STAGGER)
	var west_doors = _compute_door_positions(_west, 1.0 - DOOR_STAGGER)

	_build_hallway_floor(hallway_x0, _hall_d)
	_build_hallway_carpet(hallway_x0, _hall_d)
	_build_short_wall_with_door(hallway_x0, -WALL_T / 2.0)
	_build_short_wall_with_door(hallway_x0, _hall_d + WALL_T / 2.0)
	_build_long_wall_with_doors(hallway_x0 + ROOM_W + WALL_T / 2.0, east_doors, _hall_d)
	_build_long_wall_with_doors(hallway_x0 - WALL_T / 2.0, west_doors, _hall_d)

	_build_side(hallway_x0, _east, +1)
	_build_side(hallway_x0, _west, -1)

	for dz in east_doors:
		_place_threshold(hallway_x0 + ROOM_W + WALL_T / 2.0, dz)
	for dz in west_doors:
		_place_threshold(hallway_x0 - WALL_T / 2.0, dz)
	var door_x = hallway_x0 + ROOM_W / 2.0
	_place_threshold_rotated(door_x, -WALL_T / 2.0)
	_place_threshold_rotated(door_x, _hall_d + WALL_T / 2.0)

func _compute_door_positions(rooms: Array, stagger: float) -> Array:
	var doors: Array = []
	var z_cursor := 0.0
	for r in rooms:
		doors.append(z_cursor + stagger * float(r.z_width))
		z_cursor += float(r.z_width)
	return doors

# ---------- hallway structural ----------

func _build_hallway_floor(hall_x0: float, hall_d: float) -> void:
	var f = MeshInstance3D.new()
	var bm = BoxMesh.new()
	bm.size = Vector3(ROOM_W, FLOOR_T, hall_d)
	f.mesh = bm
	f.position = Vector3(hall_x0 + ROOM_W / 2.0, -FLOOR_T / 2.0, hall_d / 2.0)
	f.material_override = _mat(C_FLOOR_HALL)
	_palace_root.add_child(f)

# Red carpet running the full corridor length, centred on the hallway's long axis.
# Width matches DOOR_W so the carpet reads as flowing through the N/S doors.
# Two thin gold lining strips sit along the two long edges, slightly taller
# than the carpet itself so they protrude as visible trim from above.
func _build_hallway_carpet(hall_x0: float, hall_d: float) -> void:
	const CARPET_THICKNESS: float = 0.04
	const TRIM_THICKNESS:   float = 0.06
	const TRIM_WIDTH:       float = 0.18
	var cx: float = hall_x0 + ROOM_W / 2.0

	# Red carpet body.
	var c = MeshInstance3D.new()
	var bm = BoxMesh.new()
	bm.size = Vector3(DOOR_W, CARPET_THICKNESS, hall_d)
	c.mesh = bm
	c.position = Vector3(cx, CARPET_THICKNESS / 2.0, hall_d / 2.0)
	c.material_override = _mat(C_CARPET)
	_palace_root.add_child(c)

	# Gold trim along each long edge — protrudes above the carpet top.
	for sign_x in [-1.0, 1.0]:
		var t = MeshInstance3D.new()
		var tbm = BoxMesh.new()
		tbm.size = Vector3(TRIM_WIDTH, TRIM_THICKNESS, hall_d)
		t.mesh = tbm
		t.position = Vector3(
			cx + sign_x * (DOOR_W / 2.0 - TRIM_WIDTH / 2.0),
			TRIM_THICKNESS / 2.0,
			hall_d / 2.0,
		)
		t.material_override = _mat(C_CARPET_TRIM)
		_palace_root.add_child(t)

func _build_short_wall_with_door(hall_x0: float, z_centre: float) -> void:
	var door_x = hall_x0 + ROOM_W / 2.0
	var gap_start = door_x - DOOR_W / 2.0
	var gap_end = door_x + DOOR_W / 2.0
	var x_start = hall_x0 - WALL_T
	var x_end = hall_x0 + ROOM_W + WALL_T

	if gap_start > x_start:
		var len1 = gap_start - x_start
		_place_wall(
			Vector3(x_start + len1 / 2.0, ROOM_H / 2.0, z_centre),
			Vector3(len1, ROOM_H, WALL_T)
		)
	if gap_end < x_end:
		var len2 = x_end - gap_end
		_place_wall(
			Vector3(gap_end + len2 / 2.0, ROOM_H / 2.0, z_centre),
			Vector3(len2, ROOM_H, WALL_T)
		)
	if DOOR_H < ROOM_H:
		var lintel_h = ROOM_H - DOOR_H
		_place_wall(
			Vector3(door_x, DOOR_H + lintel_h / 2.0, z_centre),
			Vector3(DOOR_W, lintel_h, WALL_T)
		)

func _build_long_wall_with_doors(x_centre: float, door_z_list: Array, hall_d: float) -> void:
	var cursor_z := 0.0
	for door_z in door_z_list:
		var gap_start = door_z - DOOR_W / 2.0
		var gap_end = door_z + DOOR_W / 2.0
		if gap_start > cursor_z:
			var seg_len = gap_start - cursor_z
			_place_wall(
				Vector3(x_centre, ROOM_H / 2.0, cursor_z + seg_len / 2.0),
				Vector3(WALL_T, ROOM_H, seg_len)
			)
		if DOOR_H < ROOM_H:
			var lintel_h = ROOM_H - DOOR_H
			_place_wall(
				Vector3(x_centre, DOOR_H + lintel_h / 2.0, door_z),
				Vector3(WALL_T, lintel_h, DOOR_W)
			)
		cursor_z = gap_end
	if cursor_z < hall_d:
		var seg_len = hall_d - cursor_z
		_place_wall(
			Vector3(x_centre, ROOM_H / 2.0, cursor_z + seg_len / 2.0),
			Vector3(WALL_T, ROOM_H, seg_len)
		)

# ---------- rooms on one side ----------

func _build_side(hall_x0: float, rooms: Array, sign_x: int) -> void:
	if rooms.is_empty(): return
	var hall_edge_x = hall_x0 + (ROOM_W + WALL_T if sign_x > 0 else -WALL_T)
	var z_cursor := 0.0
	for i in rooms.size():
		var r = rooms[i]
		_draw_side_room(
			hall_edge_x, sign_x, z_cursor, float(r.z_width), float(r.x_depth), r.label, i
		)
		var box_obstacles: Array = _populate_room_boxes(r, hall_edge_x, sign_x, z_cursor)
		_populate_room_furniture(r, hall_edge_x, sign_x, z_cursor, box_obstacles)
		z_cursor += float(r.z_width)
	_draw_side_partitions(hall_edge_x, sign_x, rooms)

func _draw_side_room(hall_edge_x: float, sign_x: int, z_start: float, z_width: float, x_depth: float, label: String, palette_i: int) -> void:
	var floor_color = C_FLOOR_ROOM_PALETTE[palette_i % C_FLOOR_ROOM_PALETTE.size()]
	var floor_x_center = hall_edge_x + sign_x * x_depth / 2.0
	_place_floor(
		Vector3(floor_x_center, -FLOOR_T / 2.0, z_start + z_width / 2.0),
		Vector3(x_depth, FLOOR_T, z_width),
		floor_color
	)
	var outer_wall_x = hall_edge_x + sign_x * (x_depth + WALL_T / 2.0)
	_place_wall(
		Vector3(outer_wall_x, ROOM_H / 2.0, z_start + z_width / 2.0),
		Vector3(WALL_T, ROOM_H, z_width)
	)
	var label_pixel_size = max(0.03, min(x_depth, z_width) / 300.0) * _room_label_scale
	if label_pixel_size > 0.0:
		_place_label_on_floor(
			Vector3(floor_x_center, 0.05, z_start + z_width / 2.0),
			label,
			label_pixel_size
		)

func _draw_side_partitions(hall_edge_x: float, sign_x: int, rooms: Array) -> void:
	var n = rooms.size()
	var boundaries: Array = [0.0]
	var acc := 0.0
	for r in rooms:
		acc += float(r.z_width)
		boundaries.append(acc)
	for i in boundaries.size():
		var depth: float
		if i == 0:
			depth = float(rooms[0].x_depth)
		elif i == n:
			depth = float(rooms[n - 1].x_depth)
		else:
			var left = float(rooms[i - 1].x_depth)
			var right = float(rooms[i].x_depth)
			depth = max(left, right)
		var z_centre: float
		if i == 0:
			z_centre = boundaries[i] - WALL_T / 2.0
		elif i == n:
			z_centre = boundaries[i] + WALL_T / 2.0
		else:
			z_centre = boundaries[i]
		var x_start = hall_edge_x
		var x_end = hall_edge_x + sign_x * (depth + WALL_T)
		var x_centre = (x_start + x_end) / 2.0
		var x_size = abs(x_end - x_start)
		_place_wall(
			Vector3(x_centre, ROOM_H / 2.0, z_centre),
			Vector3(x_size, ROOM_H, WALL_T)
		)

# ---------- primitives (all attach to _palace_root so rebuilds clear them) ----------

func _place_wall(centre: Vector3, size: Vector3) -> void:
	var w = MeshInstance3D.new()
	var bm = BoxMesh.new()
	bm.size = size
	w.mesh = bm
	w.position = centre
	w.material_override = _mat(C_WALL)
	_palace_root.add_child(w)

func _place_floor(centre: Vector3, size: Vector3, color: Color) -> void:
	var m = MeshInstance3D.new()
	var bm = BoxMesh.new()
	bm.size = size
	m.mesh = bm
	m.position = centre
	m.material_override = _mat(color)
	_palace_root.add_child(m)

func _place_label(pos: Vector3, text: String, pixel_size: float = 0.08) -> void:
	var l = Label3D.new()
	l.text = text
	l.position = pos
	l.pixel_size = pixel_size
	l.double_sided = true
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_palace_root.add_child(l)

func _place_label_on_floor(pos: Vector3, text: String, pixel_size: float) -> void:
	var l = Label3D.new()
	l.text = text
	l.position = pos
	l.pixel_size = pixel_size
	l.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var reading := Vector3(0.7071, 0, -0.7071)
	var normal := Vector3.UP
	var up_on_floor := normal.cross(reading)
	l.basis = Basis(reading, up_on_floor, normal)
	_palace_root.add_child(l)

func _place_threshold(wall_x: float, door_z: float) -> void:
	const STRIP_HEIGHT: float = 0.04
	const STRIP_WIDTH_X: float = 1.4
	var m = MeshInstance3D.new()
	var bm = BoxMesh.new()
	bm.size = Vector3(STRIP_WIDTH_X, STRIP_HEIGHT, DOOR_W)
	m.mesh = bm
	m.position = Vector3(wall_x, STRIP_HEIGHT / 2.0, door_z)
	m.material_override = _mat(C_THRESHOLD)
	_palace_root.add_child(m)

func _place_threshold_rotated(door_x: float, wall_z: float) -> void:
	const STRIP_HEIGHT: float = 0.04
	const STRIP_WIDTH_Z: float = 1.4
	var m = MeshInstance3D.new()
	var bm = BoxMesh.new()
	bm.size = Vector3(DOOR_W, STRIP_HEIGHT, STRIP_WIDTH_Z)
	m.mesh = bm
	m.position = Vector3(door_x, STRIP_HEIGHT / 2.0, wall_z)
	m.material_override = _mat(C_THRESHOLD)
	_palace_root.add_child(m)

func _mat(color: Color) -> StandardMaterial3D:
	var mat = StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.75
	return mat

# ---------- box population ----------

func _populate_room_boxes(room: Dictionary, hall_edge_x: float, sign_x: int, z_start: float) -> Array:
	var obstacles: Array = []
	if room.get("deps", []).is_empty():
		return obstacles
	var box_layout := _BoxLayout.new()
	var traits := _BoxTraits.new()
	var box_mesh := _BoxMesh.new()
	# Wall clearance scales as half the inter-box gap so every box side has
	# a comparable breath: box↔box = gap, box↔wall = gap/2 on each box (total gap between adjacent boxes with a wall between them).
	var wall_pad: float = max(BOX_WALL_PADDING, _inter_box_gap / 2.0)
	var layouts: Array = box_layout.layout_room(
		room, _box_bpv, ROOM_H, BOX_CEILING_CLEARANCE, wall_pad, _inter_box_gap
	)
	# Lifted-item placement constants must match BoxMesh._attach_lifted_items.
	const LIFTED_ITEM_SIZE: float = 0.4
	const LIFTED_ITEM_GAP:  float = 0.15
	const LIFTED_ITEM_PITCH: float = LIFTED_ITEM_SIZE + LIFTED_ITEM_GAP
	const LIFTED_START_GAP: float = 0.2
	var x_depth: float = float(room.x_depth)
	for l in layouts:
		var dep_id: String = String(l.dep.get("id", ""))
		var t: Dictionary = traits.traits_for(dep_id, bool(l.dep.get("sealed", false)))

		# How many lifted items can fit between this box's front face and the
		# room's front wall, given wall padding. Cap at plan's max of 6. Also
		# refuse items on narrow boxes where they'd straddle the along-wall
		# edge (box dims.x < item size).
		var space_past_box: float = x_depth - (l.position.x + l.dims.y) - wall_pad
		var fits_by_depth: int = max(0, int((space_past_box - LIFTED_START_GAP) / LIFTED_ITEM_PITCH))
		var fits_by_width: bool = l.dims.x >= LIFTED_ITEM_SIZE
		var max_lifted: int = min(6, fits_by_depth) if fits_by_width else 0

		var inner: Node3D = box_mesh.build(l.dep, l.dims, t, _box_label_scale, max_lifted)

		# Local layout coords: position.x = back-wall offset (back→front),
		#                     position.z = wall-axis offset (left→right as you walk in).
		# Translate to world for the room's side:
		#   East room (sign_x=+1): back wall at x = hall_edge_x + x_depth, "left" = north (low z).
		#   West room (sign_x=-1): back wall at x = hall_edge_x - x_depth, "left" = south (high z).
		var z_width: float = float(room.z_width)
		var world_x: float
		var world_z: float
		if sign_x > 0:
			world_x = hall_edge_x + x_depth - l.position.x - l.dims.y
			world_z = z_start + l.position.z
		else:
			world_x = hall_edge_x - x_depth + l.position.x
			world_z = z_start + z_width - l.position.z - l.dims.x

		# Wrap the box in a pivot node positioned at the box's footprint centre so
		# the hash-driven Y rotation pivots around the centre, not a corner.
		# (BoxMesh's own local origin is still the near-left-bottom corner.)
		var pivot := Node3D.new()
		pivot.position = Vector3(
			world_x + l.dims.y / 2.0,
			0.005,  # lift 5 mm above the floor to dodge Z-fight
			world_z + l.dims.x / 2.0,
		)
		pivot.rotation_degrees = Vector3(0, traits.rotation_y_deg_for(dep_id), 0)
		inner.position = Vector3(-l.dims.y / 2.0, 0.0, -l.dims.x / 2.0)
		pivot.add_child(inner)
		_palace_root.add_child(pivot)

		# Per-box obstacle rect in room-local (x=depth-from-back, z=along-wall)
		# — includes any lifted items' extent so furniture skirts those too.
		var box_depth: float = l.dims.y
		if max_lifted > 0:
			var used = l.dep.get("used_exports")
			var total = l.dep.get("total_exports")
			if not bool(l.dep.get("sealed", false)) and used != null and total != null and int(used) < int(total):
				var placed_lifted: int = clampi(int(total) - int(used), 0, max_lifted)
				if placed_lifted > 0:
					box_depth = l.dims.y + LIFTED_START_GAP + float(placed_lifted) * LIFTED_ITEM_PITCH
		obstacles.append(Rect2(l.position.x, l.position.z, box_depth, l.dims.x))

	return obstacles

# Populates the non-box floor with furniture (functions[]) per room.
func _populate_room_furniture(
	room: Dictionary,
	hall_edge_x: float,
	sign_x: int,
	z_start: float,
	box_obstacles: Array
) -> void:
	if room.get("functions", []).is_empty():
		return

	# Doorway clearance in room-local coords. The door sits on the front wall
	# (x = x_depth). In layout-local z, both sides use z_width * DOOR_STAGGER
	# because the west side mirrors z before reaching world space.
	var doorways: Array = []
	if _door_clear_depth > 0.0:
		var door_z_local: float = float(room.z_width) * DOOR_STAGGER
		var door_half: float = DOOR_W / 2.0 + DOOR_CLEAR_MARGIN
		doorways.append(Rect2(
			float(room.x_depth) - _door_clear_depth,
			door_z_local - door_half,
			_door_clear_depth,
			door_half * 2.0,
		))

	var groups: Array = _FurnitureGrouping.group_room(room.get("functions", []), _furniture_assignment)
	if not _composite_enable:
		var remapped: Array = []
		for g in groups:
			if g.tier == "composite":
				remapped.append({
					"tier": "cluster",
					"kinship": g.kinship,
					"anchor": g.anchor,
					"satellites": g.satellites,
				})
			else:
				remapped.append(g)
		groups = remapped
	var room_dims = Vector2(float(room.x_depth), float(room.z_width))
	var tuning: Dictionary = {
		"cluster_bias_strength": _cluster_bias_strength,
		"cluster_bias_radius_factor": _cluster_bias_radius_factor,
		"small_tier_size_variation": _small_tier_size_variation,
	}
	var entries: Array = _FurnitureLayout.layout_room(
		groups, _furniture_bpv, box_obstacles, ROOM_H, doorways, room_dims, tuning)

	var x_depth: float = float(room.x_depth)
	var z_width: float = float(room.z_width)

	# Pre-pass: compute world pivot positions so composite satellites can
	# look toward their anchor's world position, independent of sign_x mirror
	# gotchas. The entry→world math is local to this loop but the satellite's
	# yaw depends on the anchor's world pivot, so we stage positions first.
	var pivot_positions: Array = []
	var anchor_pos_by_composite: Dictionary = {}
	for e_pre in entries:
		var fp_x_pre: float = float(e_pre["footprint"].x)
		var fp_z_pre: float = float(e_pre["footprint"].y)
		var wx_pre: float
		var wz_pre: float
		if sign_x > 0:
			wx_pre = hall_edge_x + x_depth - e_pre["position"].x - fp_x_pre
			wz_pre = z_start + e_pre["position"].z
		else:
			wx_pre = hall_edge_x - x_depth + e_pre["position"].x
			wz_pre = z_start + z_width - e_pre["position"].z - fp_z_pre
		var pp: Vector3 = Vector3(
			wx_pre + fp_x_pre / 2.0,
			float(e_pre["position"].y) + 0.005,
			wz_pre + fp_z_pre / 2.0,
		)
		pivot_positions.append(pp)
		if e_pre.get("composite_role", "") == "anchor":
			var cid_pre: String = e_pre.get("composite_id", "")
			if cid_pre != "":
				anchor_pos_by_composite[cid_pre] = pp

	for i in range(entries.size()):
		var e: Dictionary = entries[i]
		var canonical: String = e["canonical"]
		var ass: Dictionary = _furniture_assignment.get(canonical, {"tier": "small", "item_name": "dining-chair"})
		var item_name: String = ass.item_name
		var traits: Dictionary = _FurnitureTraits.traits_for(
			canonical, item_name, bool(e["called"]))
		var mesh_node: Node3D = _FurnitureMesh.build(
			traits.item_name, e["dims"], traits, _furniture_label_scale)

		# Pivot at the rotated footprint's centre so yaw rotates cleanly.
		var pivot := Node3D.new()
		pivot.name = "FurniturePivot"
		pivot.position = pivot_positions[i]

		# Default yaw: empirical `180 - local_yaw` mirror. Works for
		# non-composite items (scatter, cluster, composite anchors).
		var world_yaw: float = fposmod(180.0 - float(e["yaw"]), 360.0)

		# Composite floor satellites look toward their anchor's world
		# pivot. Snap along whichever world axis dominates the direction
		# to the anchor, so a chair that sits on the long side of a
		# table always faces perpendicular to that long side — even if
		# the slot positions (with their pre-existing `cr/2` stagger)
		# give a diagonal raw direction that round-to-90 would snap
		# into the wrong quadrant. Tabletop satellites (on_host=true)
		# keep the mirror formula.
		if e.get("composite_role", "") == "satellite" and not e.get("on_host", false):
			var cid: String = e.get("composite_id", "")
			if anchor_pos_by_composite.has(cid):
				var anchor_pp: Vector3 = anchor_pos_by_composite[cid]
				var dx: float = anchor_pp.x - pivot.position.x
				var dz: float = anchor_pp.z - pivot.position.z
				if dx * dx + dz * dz > 0.0001:
					if abs(dx) > abs(dz):
						world_yaw = 90.0 if dx > 0.0 else 270.0
					else:
						world_yaw = 0.0 if dz > 0.0 else 180.0

		pivot.rotation_degrees = Vector3(0, world_yaw, 0)
		# mesh_node offset is in the pivot's pre-rotation frame. After yaw
		# rotates, the mesh's unrotated AABB centres on the pivot.
		mesh_node.position = Vector3(-e["dims"].x / 2.0, 0.0, -e["dims"].z / 2.0)
		pivot.add_child(mesh_node)
		_palace_root.add_child(pivot)
