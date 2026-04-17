# Maps a function's byte size to one of five voxel-silhouette shapes (spec §4.5).
# Deterministic: same input always yields same output.
class_name FurnitureShapes extends RefCounted

const C = preload("res://scripts/Constants.gd")

# Returns one of: "stool", "chair", "desk", "bookshelf", "folding_chair"
func shape_for_bytes(bytes: int) -> String:
    for bucket in C.FURNITURE_BUCKETS:
        var upper: float = bucket[0]
        var name: String = bucket[1]
        if float(bytes) < upper:
            return name
    return "folding_chair"  # unreachable if INF is the last sentinel; defensive
