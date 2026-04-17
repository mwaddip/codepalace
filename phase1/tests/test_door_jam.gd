extends GutTest

var J

func before_each():
    J = load("res://scripts/DoorJam.gd").new()

# A door is specified as: hinge position Vector2i, opening direction (facing
# into the room), width in voxels. Swing arc approximated as a width x width
# rect immediately inside the room, in front of the door.

func test_door_not_jammed_when_no_boxes_near():
    var door = {"hinge": Vector2i(0, 0), "width": 2, "swing_into": Vector2i(1, 0)}
    var boxes = [{"position": Vector2i(10, 10), "size": 4}]
    assert_false(J.is_jammed(door, boxes))

func test_door_jammed_when_box_in_swing_arc():
    var door = {"hinge": Vector2i(0, 0), "width": 2, "swing_into": Vector2i(1, 0)}
    # Box sits right where the door would open
    var boxes = [{"position": Vector2i(1, 0), "size": 2}]
    assert_true(J.is_jammed(door, boxes))

func test_door_jammed_when_box_partially_in_arc():
    var door = {"hinge": Vector2i(0, 0), "width": 2, "swing_into": Vector2i(1, 0)}
    var boxes = [{"position": Vector2i(2, 1), "size": 2}]
    assert_true(J.is_jammed(door, boxes))
