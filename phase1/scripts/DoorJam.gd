# Computes door-jam state from placed boxes (spec §4.4, Unit C invariant 4).
# Jammed = the door's swing arc (a square of side=width, inside the room,
# in front of the door) intersects any box's footprint.
class_name DoorJam extends RefCounted

func is_jammed(door: Dictionary, boxes: Array) -> bool:
    var arc = swing_arc(door)
    for box in boxes:
        var b_rect = Rect2i(box["position"], Vector2i(box["size"], box["size"]))
        if _overlaps_inclusive(arc, b_rect):
            return true
    return false

# Rect2i.intersects is exclusive of touching edges in Godot 4.3.
# This helper treats touching edges as overlap (a door is jammed if any part
# of a box touches the swing arc, including the boundary).
func _overlaps_inclusive(a: Rect2i, b: Rect2i) -> bool:
    return (a.position.x <= b.position.x + b.size.x and
            b.position.x <= a.position.x + a.size.x and
            a.position.y <= b.position.y + b.size.y and
            b.position.y <= a.position.y + a.size.y)

func swing_arc(door: Dictionary) -> Rect2i:
    var hinge: Vector2i = door["hinge"]
    var width: int = door["width"]
    var swing_into: Vector2i = door["swing_into"]
    # Swing arc origin is at the hinge, extending into the room in the
    # direction swing_into. For simplicity the arc is a width x width square.
    var origin: Vector2i
    if swing_into.x > 0:
        origin = hinge
    elif swing_into.x < 0:
        origin = Vector2i(hinge.x - width, hinge.y)
    elif swing_into.y > 0:
        origin = hinge
    else:
        origin = Vector2i(hinge.x, hinge.y - width)
    return Rect2i(origin, Vector2i(width, width))
