# Shared constants for CodePalace phase 1.
# Schema literals and default scale values per the spec §3.
class_name CpConstants extends RefCounted

# Schema version this codebase understands
const SCHEMA_VERSION = "0.1"

# Allowed project.ecosystem values
const ALLOWED_ECOSYSTEMS = ["typescript", "rust", "python"]

# Default scale values (spec §3.1, §8 open items)
const DEFAULT_BYTES_PER_VOXEL = 100
const DEFAULT_MIN_VOXELS_PER_ITEM = 1
const DEFAULT_ROOM_HEIGHT_VOXELS = 8
const DEFAULT_WALKING_PADDING_VOXELS = 2

# Furniture shape bucket thresholds (spec §4.5)
# (bytes, shape_name) — upper bound exclusive; first match wins
const FURNITURE_BUCKETS = [
    [300,    "stool"],
    [1000,   "chair"],
    [5000,   "desk"],
    [20000,  "bookshelf"],
    [INF,    "folding_chair"],  # everything above 20k
]
