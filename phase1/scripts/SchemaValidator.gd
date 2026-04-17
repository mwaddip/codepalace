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
    # Pass 1: collect room ids and validate room bodies
    var seen_ids: Dictionary = {}
    for i in rooms.size():
        var room = rooms[i]
        if typeof(room) != TYPE_DICTIONARY:
            errors.append("rooms[%d] must be an object" % i)
            continue
        if not room.has("id") or typeof(room["id"]) != TYPE_STRING:
            errors.append("rooms[%d].id is required and must be a string" % i)
            continue
        var id: String = room["id"]
        if seen_ids.has(id):
            errors.append("duplicate room id: '%s'" % id)
        seen_ids[id] = true
        _validate_room_body(room, errors)
    # Pass 2: doors must resolve to known room ids
    for i in rooms.size():
        var room = rooms[i]
        if typeof(room) != TYPE_DICTIONARY:
            continue
        var rid = room.get("id", "<unknown>")
        _validate_doors(room.get("doors", []), rid, seen_ids, errors)

func _validate_doors(doors, rid: String, known_ids: Dictionary, errors: Array) -> void:
    if typeof(doors) != TYPE_ARRAY:
        errors.append("rooms[%s].doors must be an array" % rid)
        return
    for i in doors.size():
        var door = doors[i]
        if typeof(door) != TYPE_DICTIONARY:
            errors.append("rooms[%s].doors[%d] must be an object" % [rid, i])
            continue
        if not door.has("to") or typeof(door["to"]) != TYPE_STRING:
            errors.append("rooms[%s].doors[%d].to is required (string)" % [rid, i])
            continue
        if not known_ids.has(door["to"]):
            errors.append("rooms[%s].doors[%d].to='%s' does not resolve to any known room" % [rid, i, door["to"]])

func _validate_room_body(room: Dictionary, errors: Array) -> void:
    var rid = room.get("id", "<unknown>")
    _require_non_negative_int(room, "code_bytes", "rooms[%s].code_bytes" % rid, errors)
    _validate_deps(room.get("deps", []), rid, errors)
    _validate_functions(room, rid, errors)

func _validate_functions(room: Dictionary, rid: String, errors: Array) -> void:
    var functions = room.get("functions", [])
    if typeof(functions) != TYPE_ARRAY:
        errors.append("rooms[%s].functions must be an array" % rid)
        return
    var sum: int = 0
    for i in functions.size():
        var f = functions[i]
        if typeof(f) != TYPE_DICTIONARY:
            errors.append("rooms[%s].functions[%d] must be an object" % [rid, i])
            continue
        _require_non_negative_int(f, "bytes", "rooms[%s].functions[%d].bytes" % [rid, i], errors)
        if f.has("bytes") and (typeof(f["bytes"]) == TYPE_INT or typeof(f["bytes"]) == TYPE_FLOAT):
            sum += int(f["bytes"])
    var code_bytes = room.get("code_bytes", 0)
    if typeof(code_bytes) == TYPE_INT or typeof(code_bytes) == TYPE_FLOAT:
        if int(code_bytes) < sum:
            errors.append("rooms[%s].code_bytes (%d) < sum of function bytes (%d)" % [rid, int(code_bytes), sum])

func _validate_deps(deps, rid: String, errors: Array) -> void:
    if typeof(deps) != TYPE_ARRAY:
        errors.append("rooms[%s].deps must be an array" % rid)
        return
    var seen_dep_ids: Dictionary = {}
    for i in deps.size():
        var dep = deps[i]
        if typeof(dep) != TYPE_DICTIONARY:
            errors.append("rooms[%s].deps[%d] must be an object" % [rid, i])
            continue
        if not dep.has("id") or typeof(dep["id"]) != TYPE_STRING:
            errors.append("rooms[%s].deps[%d].id is required and must be a string" % [rid, i])
            continue
        var did: String = dep["id"]
        if seen_dep_ids.has(did):
            errors.append("duplicate dep id: '%s' within room '%s'" % [did, rid])
        seen_dep_ids[did] = true
        _require_non_negative_int(dep, "bytes", "rooms[%s].deps[%s].bytes" % [rid, did], errors)
        _validate_dep_exports(dep, rid, did, errors)

func _validate_dep_exports(dep: Dictionary, rid: String, did: String, errors: Array) -> void:
    var sealed = dep.get("sealed", false)
    var used = dep.get("used_exports", null)
    var total = dep.get("total_exports", null)

    # used_exports is always required, non-negative int
    if used == null or (typeof(used) != TYPE_INT and typeof(used) != TYPE_FLOAT):
        errors.append("rooms[%s].deps[%s].used_exports is required (integer)" % [rid, did])
    elif int(used) < 0:
        errors.append("rooms[%s].deps[%s].used_exports must be >= 0" % [rid, did])

    # total_exports: null only when sealed
    if sealed:
        if total != null:
            errors.append("rooms[%s].deps[%s]: sealed=true requires total_exports=null" % [rid, did])
    else:
        if total == null:
            errors.append("rooms[%s].deps[%s].total_exports is required when not sealed" % [rid, did])
        elif typeof(total) != TYPE_INT and typeof(total) != TYPE_FLOAT:
            errors.append("rooms[%s].deps[%s].total_exports must be an integer" % [rid, did])
        elif int(total) < 0:
            errors.append("rooms[%s].deps[%s].total_exports must be >= 0" % [rid, did])
        elif typeof(used) == TYPE_INT or typeof(used) == TYPE_FLOAT:
            if int(used) > int(total):
                errors.append("rooms[%s].deps[%s]: used_exports (%d) > total_exports (%d)" % [rid, did, int(used), int(total)])

func _require_non_negative_int(d: Dictionary, field: String, label: String, errors: Array) -> void:
    if not d.has(field):
        errors.append("%s is required" % label)
        return
    var v = d[field]
    if typeof(v) != TYPE_INT and typeof(v) != TYPE_FLOAT:
        errors.append("%s must be an integer" % label)
        return
    if int(v) < 0:
        errors.append("%s must be >= 0, got %d" % [label, int(v)])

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
