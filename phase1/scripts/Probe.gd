@tool
extends SceneTree

func _init():
	var loader = load("res://scripts/SceneLoader.gd").new()
	var r = loader.load_scene("res://data/scene.json")
	if not r.ok:
		printerr("load failed: ", r.errors)
		quit(1)
		return
	var layout = load("res://scripts/RoomLayout.gd").new()
	for room_data in r.scene["rooms"]:
		var L = layout.compute_layout(room_data, r.scene["scale"])
		print("%s: side=%d  boxes=%d  floor_area=%d" % [room_data["id"], L["side_length"], L["boxes"].size(), L["floor_area_voxels"]])
	quit(0)
