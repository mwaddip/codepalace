# Phase 2 renderer: consumes a v1 scene.json and lays out its leaf rooms on a
# single hallway corridor. Sub-hallways are walked through — their contained
# rooms become siblings on the one corridor ("only rooms for now"; floors /
# nested hallways come later).
#
# Room sizing: each room's floor is square, with side length derived from
# code_bytes via a knob-tunable sqrt scale. Clamp at SIDE_MIN so tiny rooms
# stay walkable.
#
# Visual language inherited from phase 1 (colors, wall/floor thickness,
# alternating east/west doors, dark threshold strips).
extends Node3D

# --- Scene source ---
const SCENE_JSON_PATH := "res://data/cardano-scene.json"

# --- Hallway cross-section ---
const ROOM_W: float  = 8.0
const ROOM_H: float  = 8.0
const WALL_T: float  = 0.4
const FLOOR_T: float = 0.1

# --- Door sizing + placement rule ---
const DOOR_W: float = 1.8
const DOOR_H: float = 3.0
const DOOR_STAGGER: float = 0.25

# --- Sizing: (code_bytes + dep_bytes) → floor side in voxels ---
# side = LOG_SIDE_K * ln(total / bytes_per_voxel) ^ LOG_SIDE_P
#
# Two knobs:
# - LOG_SIDE_K scales every room uniformly (bigger number → bigger
#   rooms everywhere; doesn't change ratios).
# - LOG_SIDE_P is the "drama" exponent. 1.0 is pure log (flat spread
#   at the high end). >1 makes big rooms pull further ahead of mid
#   rooms — caricature. <1 flattens further.
#
# bytes_per_voxel (scene.scale) is the reference point: totals below
# it clamp to SIDE_MIN.
const SIDE_MIN: float    = 4.0
const LOG_SIDE_K: float  = 0.8
const LOG_SIDE_P: float  = 2.0
var _bytes_per_voxel: float = 100.0  # overwritten in _ready from scene.scale

# --- Colours ---
const C_FLOOR_HALL = Color(0.42, 0.32, 0.22)
const C_WALL       = Color(0.86, 0.80, 0.72)
const C_THRESHOLD  = Color(0.22, 0.19, 0.15)

const C_FLOOR_ROOM_PALETTE = [
	Color(0.58, 0.44, 0.28),
	Color(0.62, 0.48, 0.28),
	Color(0.55, 0.40, 0.30),
	Color(0.60, 0.46, 0.32),
]

# --- Derived at runtime ---
var _rooms: Array = []          # flattened leaf rooms, each with z_width/x_depth/label
var _east: Array = []           # room refs assigned to the east side
var _west: Array = []           # room refs assigned to the west side
var _max_depth: float = 0.0     # max x_depth among all rooms (for camera framing)
var _hall_d: float = 0.0        # hallway length (z-axis)

func _ready() -> void:
	var scene_data := _load_scene_json(SCENE_JSON_PATH)
	if scene_data.is_empty():
		push_error("Failed to load scene.json at %s" % SCENE_JSON_PATH)
		return
	var scale_dict = scene_data.get("scale", {})
	_bytes_per_voxel = float(scale_dict.get("bytes_per_voxel", 10.0))
	_rooms = _flatten_rooms(scene_data.root)
	print("Loaded %d rooms (bytes_per_voxel=%.1f)" % [_rooms.size(), _bytes_per_voxel])
	_assign_sides()
	_compute_hallway_metrics()

	_setup_world_env()
	_setup_light()
	_build_hallway_and_rooms()
	_setup_camera()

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

# Walk the tree, collecting every node whose kind == "room".
# Sub-hallways and hallways are recursed into but not themselves drawn.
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
		# Dep boxes take floor space too — the "room you're actually
		# renting" mode. Linear sum, no log scaling, so a room that
		# imports 2 MB of deps is visibly a warehouse.
		var dep_bytes := 0.0
		var deps = node.get("deps", [])
		if deps is Array:
			for d in deps:
				if d is Dictionary:
					dep_bytes += float(d.get("bytes", 0))
		var total_bytes = code_bytes + dep_bytes
		var side = _side_for_bytes(total_bytes)
		out.append({
			"id":         node.get("id", "?"),
			"label":      node.get("label", "?"),
			"z_width":    side,
			"x_depth":    side,
			"code_bytes": code_bytes,
			"dep_bytes":  dep_bytes,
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
# Naive alternating (i%2) ignores size — one side runs out while the
# other keeps going. Biggest-first greedy (LPT) balances perfectly but
# turns the corridor into a size-descending pyramid and destroys
# variety. Middle way: iterate rooms in tree-walk order (varied sizes
# appear as they occur in the source tree) and drop each onto whichever
# side is currently shorter. Variety is preserved; residual imbalance
# is bounded by ~the largest single room's size.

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
	var cam = load("res://scripts/CameraController.gd").new()
	add_child(cam)
	var hall_centre_x = _max_depth + WALL_T + ROOM_W / 2.0
	var centre = Vector3(hall_centre_x, ROOM_H / 2.0, _hall_d / 2.0)
	var extent = max(_hall_d, 2.0 * _max_depth + ROOM_W)
	cam.set_orbit(centre, extent * 1.3, extent * 1.0)

# ---------- top-level build ----------

func _build_hallway_and_rooms() -> void:
	var hallway_x0 = _max_depth + WALL_T
	var east_doors = _compute_door_positions(_east, DOOR_STAGGER)
	var west_doors = _compute_door_positions(_west, 1.0 - DOOR_STAGGER)

	_build_hallway_floor(hallway_x0, _hall_d)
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
	add_child(f)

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
# sign_x = +1 for east (rooms extend into +x), -1 for west.

func _build_side(hall_x0: float, rooms: Array, sign_x: int) -> void:
	if rooms.is_empty(): return
	var hall_edge_x = hall_x0 + (ROOM_W + WALL_T if sign_x > 0 else -WALL_T)
	var z_cursor := 0.0
	for i in rooms.size():
		var r = rooms[i]
		_draw_side_room(
			hall_edge_x, sign_x, z_cursor, float(r.z_width), float(r.x_depth), r.label, i
		)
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
	# Label flat on the floor, centered in the room.
	# pixel_size scales with the smaller room dimension so labels stay
	# proportional (tiny rooms get tiny text; big rooms get big text).
	var label_pixel_size = max(0.03, min(x_depth, z_width) / 300.0)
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

# ---------- primitives ----------

func _place_wall(centre: Vector3, size: Vector3) -> void:
	var w = MeshInstance3D.new()
	var bm = BoxMesh.new()
	bm.size = size
	w.mesh = bm
	w.position = centre
	w.material_override = _mat(C_WALL)
	add_child(w)

func _place_floor(centre: Vector3, size: Vector3, color: Color) -> void:
	var m = MeshInstance3D.new()
	var bm = BoxMesh.new()
	bm.size = size
	m.mesh = bm
	m.position = centre
	m.material_override = _mat(color)
	add_child(m)

func _place_label(pos: Vector3, text: String, pixel_size: float = 0.08) -> void:
	var l = Label3D.new()
	l.text = text
	l.position = pos
	l.pixel_size = pixel_size
	l.double_sided = true
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(l)

func _place_label_on_floor(pos: Vector3, text: String, pixel_size: float) -> void:
	var l = Label3D.new()
	l.text = text
	l.position = pos
	l.pixel_size = pixel_size
	l.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	# Flat on the floor with reading direction along the world diagonal
	# that matches the iso-camera's screen-horizontal at yaw=45°.
	var reading := Vector3(0.7071, 0, -0.7071)
	var normal := Vector3.UP
	var up_on_floor := normal.cross(reading)
	l.basis = Basis(reading, up_on_floor, normal)
	add_child(l)

func _place_threshold(wall_x: float, door_z: float) -> void:
	const STRIP_HEIGHT: float = 0.04
	const STRIP_WIDTH_X: float = 1.4
	var m = MeshInstance3D.new()
	var bm = BoxMesh.new()
	bm.size = Vector3(STRIP_WIDTH_X, STRIP_HEIGHT, DOOR_W)
	m.mesh = bm
	m.position = Vector3(wall_x, STRIP_HEIGHT / 2.0, door_z)
	m.material_override = _mat(C_THRESHOLD)
	add_child(m)

func _place_threshold_rotated(door_x: float, wall_z: float) -> void:
	const STRIP_HEIGHT: float = 0.04
	const STRIP_WIDTH_Z: float = 1.4
	var m = MeshInstance3D.new()
	var bm = BoxMesh.new()
	bm.size = Vector3(DOOR_W, STRIP_HEIGHT, STRIP_WIDTH_Z)
	m.mesh = bm
	m.position = Vector3(door_x, STRIP_HEIGHT / 2.0, wall_z)
	m.material_override = _mat(C_THRESHOLD)
	add_child(m)

func _mat(color: Color) -> StandardMaterial3D:
	var mat = StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.75
	return mat
