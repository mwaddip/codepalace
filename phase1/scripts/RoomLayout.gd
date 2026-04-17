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

    # A single large box must fit within the room side (with padding on each side).
    # If the largest box side exceeds the room side, grow the floor area to accommodate.
    # box_side = ceil(sqrt(footprint)), so the minimum room side = box_side + 2*wpv.
    for bp in box_footprints:
        var bs: int = max(1, int(ceil(sqrt(float(bp)))))
        var min_side: int = bs + 2 * wpv
        var min_area: int = min_side * min_side
        if min_area > floor_area:
            floor_area = min_area

    return {
        "floor_area_voxels": floor_area,
        "height_voxels": rhv,
        "function_footprints": function_footprints,
        "box_footprints": box_footprints,
    }

# Returns: {
#   floor_area_voxels, height_voxels, side_length,
#   boxes: Array[{id, position: Vector2i, size: int}],
#   furniture: Array[{id, position: Vector2i, size: int, shape: String}],
# }
func compute_layout(room: Dictionary, scale: Dictionary) -> Dictionary:
    var dims = compute_dimensions(room, scale)
    var wpv: int = int(scale["walking_padding_voxels"])

    # Use a preliminary side wide enough that the greedy row-packer can wrap.
    # We compute the actual bounding extents after placement and use those as
    # side_length so that room walls exactly contain everything placed.
    var prelim_side: int = int(ceil(sqrt(float(dims.floor_area_voxels))))

    # Square-ish room; floor is a side x side grid
    # Place boxes along the "back" wall (y = side - box_size) working rightward
    var boxes: Array = []
    var cursor_x: int = wpv
    var row_y: int = wpv  # top row = "back" of room
    var row_height: int = 0
    for i in room.get("deps", []).size():
        var d = room["deps"][i]
        var box_side: int = max(1, int(ceil(sqrt(float(dims.box_footprints[i])))))
        if cursor_x + box_side + wpv > prelim_side:
            # next row
            row_y += row_height + wpv
            row_height = 0
            cursor_x = wpv
        boxes.append({
            "id": d["id"],
            "position": Vector2i(cursor_x, row_y),
            "size": box_side,
            "sealed": d.get("sealed", false),
            "label": d.get("label", d["id"]),
            "used_exports": d.get("used_exports", 0),
            "total_exports": d.get("total_exports", null),
            "bytes": d.get("bytes", 0),
        })
        cursor_x += box_side + wpv
        row_height = max(row_height, box_side)

    # Furniture placed starting below the last box row
    var shapes = load("res://scripts/FurnitureShapes.gd").new()
    var furniture: Array = []
    var f_cursor_x: int = wpv
    var f_row_y: int = row_y + row_height + wpv
    var f_row_height: int = 0
    for i in room.get("functions", []).size():
        var f = room["functions"][i]
        var f_side: int = max(1, int(ceil(sqrt(float(dims.function_footprints[i])))))
        if f_cursor_x + f_side + wpv > prelim_side:
            f_row_y += f_row_height + wpv
            f_row_height = 0
            f_cursor_x = wpv
        furniture.append({
            "id": f["id"],
            "position": Vector2i(f_cursor_x, f_row_y),
            "size": f_side,
            "shape": shapes.shape_for_bytes(int(f.get("bytes", 0))),
            "bytes": int(f.get("bytes", 0)),
        })
        f_cursor_x += f_side + wpv
        f_row_height = max(f_row_height, f_side)

    # Compute actual bounding extents of placed items.
    # side_length = max X-extent and Z-extent across all boxes and furniture.
    var max_x: int = wpv
    var max_z: int = wpv
    for b in boxes:
        max_x = max(max_x, b.position.x + b.size)
        max_z = max(max_z, b.position.y + b.size)
    for f2 in furniture:
        max_x = max(max_x, f2.position.x + f2.size)
        max_z = max(max_z, f2.position.y + f2.size)
    # Add trailing padding so items don't touch the south/east wall.
    var side: int = max(max_x, max_z) + wpv

    return {
        "floor_area_voxels": dims.floor_area_voxels,
        "height_voxels": dims.height_voxels,
        "side_length": side,
        "boxes": boxes,
        "furniture": furniture,
    }
