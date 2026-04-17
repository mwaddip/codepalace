# Top-level integration: loads scene.json, validates, instances rooms.
extends Node3D

@export var scene_json_path: String = "res://data/scene.json"
@export var grid_spacing: int = 6  # world units between adjacent rooms

var _rooms_by_id: Dictionary = {}
var _camera: Camera3D

func _ready():
    _camera = $Camera3D
    _load_and_render()

func _load_and_render() -> void:
    var loader = load("res://scripts/SceneLoader.gd").new()
    var result = loader.load_scene(scene_json_path)
    if not result.ok:
        push_error("Scene load failed:\n" + "\n".join(result.errors))
        return

    var scene: Dictionary = result.scene
    var scale: Dictionary = scene["scale"]
    var layout = load("res://scripts/RoomLayout.gd").new()
    var door_jam = load("res://scripts/DoorJam.gd").new()

    # Pass 1: compute all room layouts, find max side so the grid is regular.
    var room_layouts: Array = []
    var max_side: int = 1
    for room_data in scene["rooms"]:
        var rl = layout.compute_layout(room_data, scale)
        room_layouts.append(rl)
        max_side = max(max_side, int(rl["side_length"]))

    # Pass 2: instance rooms on a regular grid using max_side + spacing.
    var cols: int = int(ceil(sqrt(float(scene["rooms"].size()))))
    var cell: int = max_side + grid_spacing
    for i in scene["rooms"].size():
        var row_i: int = i / cols
        var col_i: int = i % cols
        _instance_room(scene["rooms"][i], room_layouts[i], col_i, row_i, cell, scale, door_jam)

    # Ambient fill so shadowed faces aren't pitch black
    var env = Environment.new()
    env.background_mode = Environment.BG_CLEAR_COLOR
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = Color(0.55, 0.58, 0.65)
    env.ambient_light_energy = 0.6
    var world_env = WorldEnvironment.new()
    world_env.environment = env
    add_child(world_env)

    # Directional light with shadows so walls and boxes read in 3D
    var light = DirectionalLight3D.new()
    light.rotation_degrees = Vector3(-55, 35, 0)
    light.light_energy = 1.2
    light.shadow_enabled = true
    add_child(light)

    # Frame the camera on the whole world — look at the grid centre from an
    # isometric offset, with orthographic size covering the full grid.
    var rows: int = int(ceil(float(scene["rooms"].size()) / cols))
    var world_width: float = float(cols * cell)
    var world_depth: float = float(rows * cell)
    var centre = Vector3(world_width * 0.5, 0, world_depth * 0.5)
    var extent: float = max(world_width, world_depth)
    var cam_dist: float = extent * 1.5
    _camera.global_position = centre + Vector3(cam_dist, cam_dist, cam_dist)
    _camera.look_at(centre, Vector3.UP)
    if _camera.has_method("set"):
        _camera.size = extent * 1.3

    # LOD: register all labels so they can be shown/hidden by zoom level
    var lod = load("res://scripts/LODController.gd").new()
    lod.camera_path = _camera.get_path()
    add_child(lod)
    # Register labels found on room/box/furniture instances
    for room_id in _rooms_by_id:
        var room: Node3D = _rooms_by_id[room_id]
        var room_label = room.get_node_or_null("Label3D")
        if room_label: lod.register_room_label(room_label)
        # Box and furniture labels are on the content children
        var content = room.get_node_or_null("Content")
        if content:
            for child in content.get_children():
                var cl = child.get_node_or_null("Label3D")
                if cl == null: continue
                if child.get_script() and child.get_script().resource_path.ends_with("Box.gd"):
                    lod.register_box_label(cl)
                else:
                    lod.register_furniture_label(cl)

func _instance_room(room_data: Dictionary, layout: Dictionary, col: int, row: int, cell: int, scale: Dictionary, door_jam) -> void:
    var room_scene = preload("res://scenes/Room.tscn")
    var box_scene = preload("res://scenes/Box.tscn")
    var furniture_scene = preload("res://scenes/Furniture.tscn")

    var room: Node3D = room_scene.instantiate()
    var side: int = layout["side_length"]
    room.label_text = room_data["label"]
    room.side_voxels = side
    room.height_voxels = layout["height_voxels"]
    # World position: regular grid with consistent cell = max_side + spacing
    room.position = Vector3(col * cell, 0, row * cell)
    add_child(room)
    _rooms_by_id[room_data["id"]] = room

    for placed in layout["boxes"]:
        var box: Node3D = box_scene.instantiate()
        box.label_text = placed["label"]
        box.sealed = placed["sealed"]
        box.used_exports = placed["used_exports"]
        box.total_exports_or_null = placed["total_exports"]
        box.bytes = placed["bytes"]
        room.add_box(box, placed["position"])
        box.set_size(placed["size"], layout["height_voxels"])

    for placed in layout["furniture"]:
        var f: Node3D = furniture_scene.instantiate()
        f.set_params(placed["shape"], placed["size"], placed["id"])
        room.add_furniture(f, placed["position"])

    # Door-jam check: for phase 1 we log jammed doors to the console
    # (visualization can be added under §6.4 tuning if the metaphor lands)
    for door_data in room_data.get("doors", []):
        # Put a notional door at the south wall center, swinging inward
        var door_def = {
            "hinge": Vector2i(side / 2, side - 1),
            "width": 2,
            "swing_into": Vector2i(0, -1),
        }
        var jammed = door_jam.is_jammed(door_def, layout["boxes"])
        if jammed:
            print("Door jammed in room '%s' → '%s'" % [room_data["id"], door_data["to"]])
