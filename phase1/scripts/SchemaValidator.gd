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

    if errors.is_empty():
        return {"ok": true, "errors": [], "scene": scene}
    else:
        return {"ok": false, "errors": errors}

func _require_field(d: Dictionary, field: String, errors: Array) -> void:
    if not d.has(field):
        errors.append("missing required field: %s" % field)
