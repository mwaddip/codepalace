# Unit B — validates scene JSON against v0 schema (spec §3, §5.1, §5.2).
class_name SchemaValidator extends RefCounted

const C = preload("res://scripts/Constants.gd")

func validate(scene) -> Dictionary:
    var errors: Array = []
    if typeof(scene) != TYPE_DICTIONARY:
        errors.append("scene must be a JSON object")
        return {"ok": false, "errors": errors}

    # Top-level shape
    _require_field(scene, "version", errors)
    _require_field(scene, "scale", errors)
    _require_field(scene, "project", errors)
    _require_field(scene, "rooms", errors)

    # Version match
    if scene.has("version") and scene["version"] != C.SCHEMA_VERSION:
        errors.append("version must be '%s', got '%s'" % [C.SCHEMA_VERSION, scene["version"]])

    if scene.has("scale"):
        _validate_scale(scene["scale"], errors)

    if scene.has("project"):
        _validate_project(scene["project"], errors)

    if scene.has("rooms"):
        _validate_rooms(scene["rooms"], errors)

    if errors.is_empty():
        return {"ok": true, "errors": [], "scene": scene}
    else:
        return {"ok": false, "errors": errors}

func _validate_scale(scale, errors: Array) -> void:
    if typeof(scale) != TYPE_DICTIONARY:
        errors.append("scale must be an object")
        return
    _require_positive_int(scale, "bytes_per_voxel", 1, errors)
    _require_positive_int(scale, "min_voxels_per_item", 1, errors)
    _require_positive_int(scale, "room_height_voxels", 1, errors)
    _require_positive_int(scale, "walking_padding_voxels", 0, errors)

func _require_positive_int(d: Dictionary, field: String, minimum: int, errors: Array) -> void:
    if not d.has(field):
        errors.append("scale.%s is required" % field)
        return
    var v = d[field]
    if typeof(v) != TYPE_INT and typeof(v) != TYPE_FLOAT:
        errors.append("scale.%s must be an integer" % field)
        return
    if int(v) < minimum:
        errors.append("scale.%s must be >= %d, got %d" % [field, minimum, int(v)])

func _require_field(d: Dictionary, field: String, errors: Array) -> void:
    if not d.has(field):
        errors.append("missing required field: %s" % field)

func _validate_rooms(rooms, errors: Array) -> void:
    if typeof(rooms) != TYPE_ARRAY:
        errors.append("rooms must be an array")
        return
    var seen_ids: Dictionary = {}
    for i in rooms.size():
        var room = rooms[i]
        if typeof(room) != TYPE_DICTIONARY:
            errors.append("rooms[%d] must be an object" % i)
            continue
        if not room.has("id") or typeof(room["id"]) != TYPE_STRING:
            errors.append("rooms[%d].id is required and must be a string" % i)
            continue
        var id = room["id"]
        if seen_ids.has(id):
            errors.append("duplicate room id: '%s'" % id)
        seen_ids[id] = true

func _validate_project(project, errors: Array) -> void:
    if typeof(project) != TYPE_DICTIONARY:
        errors.append("project must be an object")
        return
    if not project.has("name") or typeof(project["name"]) != TYPE_STRING:
        errors.append("project.name is required and must be a string")
    if not project.has("ecosystem"):
        errors.append("project.ecosystem is required")
    elif not C.ALLOWED_ECOSYSTEMS.has(project["ecosystem"]):
        errors.append("project.ecosystem must be one of %s, got '%s'" % [str(C.ALLOWED_ECOSYSTEMS), project["ecosystem"]])
