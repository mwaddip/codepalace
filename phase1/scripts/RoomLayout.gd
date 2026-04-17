# Computes room floor area from contents per spec §3.3.
# Also provides a placement algorithm (called later).
class_name RoomLayout extends RefCounted

# Return shape: {
#   floor_area_voxels: int,
#   height_voxels: int,
#   function_footprints: Array[int],  # parallel to room.functions
#   box_footprints: Array[int],       # parallel to room.deps
# }
func compute_dimensions(room: Dictionary, scale: Dictionary) -> Dictionary:
    var bpv: int = int(scale["bytes_per_voxel"])
    var mvpi: int = int(scale["min_voxels_per_item"])
    var rhv: int = int(scale["room_height_voxels"])
    var wpv: int = int(scale["walking_padding_voxels"])
    var min_floor: int = mvpi * mvpi

    var function_footprints: Array = []
    var functions_total: int = 0
    for f in room.get("functions", []):
        var fb: int = int(f.get("bytes", 0))
        var fp: int = max(min_floor, int(ceil(float(fb) / bpv / rhv)))
        function_footprints.append(fp)
        functions_total += fp

    var box_footprints: Array = []
    var boxes_total: int = 0
    for d in room.get("deps", []):
        var db: int = int(d.get("bytes", 0))
        var bp: int = max(min_floor, int(ceil(float(db) / bpv / rhv)))
        box_footprints.append(bp)
        boxes_total += bp

    # Required floors include padding around each item
    var functions_floor: int = functions_total + wpv * function_footprints.size()
    var boxes_floor: int = boxes_total + wpv * box_footprints.size()
    var floor_area: int = max(functions_floor, boxes_floor) + wpv  # perimeter pad

    return {
        "floor_area_voxels": floor_area,
        "height_voxels": rhv,
        "function_footprints": function_footprints,
        "box_footprints": box_footprints,
    }
