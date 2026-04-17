# Loads a scene.json from disk, validates it, and returns a typed-enough result.
class_name SceneLoader extends RefCounted

func load_scene(path: String) -> Dictionary:
    var f = FileAccess.open(path, FileAccess.READ)
    if f == null:
        return {"ok": false, "errors": ["could not open file: %s" % path]}
    var text = f.get_as_text()
    f.close()

    var parsed = JSON.parse_string(text)
    if parsed == null:
        return {"ok": false, "errors": ["file is not valid JSON: %s" % path]}

    var validator = load("res://scripts/SchemaValidator.gd").new()
    return validator.validate(parsed)
