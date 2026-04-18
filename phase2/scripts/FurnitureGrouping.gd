# Phase 2.6 function grouping. Pure functions; no Godot nodes touched.
# Consumes per-room {canonical, bytes, called} + assignment map, emits
# Array[Group]. Composability rules driven by HOST_WHITELIST + CAPACITY tables.
extends RefCounted

const _FurnitureTraits = preload("res://scripts/FurnitureTraits.gd")

# Spec §5.2 — per-satellite host whitelist.
const HOST_WHITELIST := {
    "dining-chair":   ["desk", "regular-table", "dinner-table", "palace-long-table"],
    "plant-pot":      ["side-table", "coffee-table", "nightstand", "desk", "bookshelf",
                       "regular-table", "dinner-table", "palace-long-table"],
    "vase":           ["side-table", "coffee-table", "nightstand", "desk", "bookshelf",
                       "regular-table", "dinner-table", "palace-long-table"],
    "book-stack":     ["bookshelf", "side-table", "nightstand", "coffee-table"],
    "magazine-stack": ["side-table", "coffee-table", "couch"],
    "lamp":           ["side-table", "nightstand", "desk"],
    "picture-frame":  ["side-table", "nightstand"],
    "side-table":     ["couch"],
    "nightstand":     ["single-bed", "twin-bed"],
}

# Spec §5.1 — per-anchor capacity table. Each anchor lists how many of each
# satellite type it can host. Missing keys = 0.
const CAPACITY := {
    "desk":              {"dining-chair": 1, "lamp": 1, "plant-pot": 1, "vase": 1},
    "side-table":        {"vase": 1, "plant-pot": 1, "lamp": 1, "picture-frame": 1, "book-stack": 1},
    "coffee-table":      {"vase": 1, "plant-pot": 1, "magazine-stack": 1, "book-stack": 1},
    "nightstand":        {"lamp": 1, "picture-frame": 1, "plant-pot": 1, "vase": 1, "book-stack": 1},
    "bookshelf":         {"book-stack": 4, "plant-pot": 1, "vase": 1},
    "regular-table":     {"dining-chair": 4, "vase": 1, "plant-pot": 1},
    "dinner-table":      {"dining-chair": 6, "vase": 1, "plant-pot": 1},
    "palace-long-table": {"dining-chair": 10, "vase": 2, "plant-pot": 2},
    "couch":             {"side-table": 1, "magazine-stack": 1},
    "single-bed":        {"nightstand": 1, "lamp": 1},
    "twin-bed":          {"nightstand": 2, "lamp": 2},
}

# Anchor priority for tiebreaking: bigger anchors preferred. Higher number = preferred.
const ANCHOR_PRIORITY := {
    "side-table": 1, "coffee-table": 1, "nightstand": 1, "desk": 1, "bookshelf": 1,
    "couch": 5, "single-bed": 5, "twin-bed": 5,
    "regular-table": 5, "dinner-table": 5, "palace-long-table": 6,
}

# group_room(functions, assignment) -> Array[Group]
# Pre: every fn has {canonical, bytes, called}; assignment covers all canonicals.
# Post: union of anchor + satellites == input functions (lossless, no dups).
static func group_room(functions: Array, assignment: Dictionary) -> Array:
    if functions.is_empty():
        return []
    var members = _enrich(functions, assignment)
    var groups: Array = []

    # Pass 1 — file-kin partition.
    var by_file: Dictionary = {}
    for m in members:
        var key = _file_key(m.canonical)
        if not by_file.has(key):
            by_file[key] = []
        by_file[key].append(m)

    var unassigned: Array = []
    for key in by_file:
        var part: Array = by_file[key]
        if part.size() >= 2:
            groups.append_array(_groups_from_partition(part, "file"))
        else:
            unassigned.append_array(part)

    # Pass 2 — dir-kin partition on leftover singletons.
    var by_dir: Dictionary = {}
    for m in unassigned:
        var key = _dir_key(m.canonical)
        if not by_dir.has(key):
            by_dir[key] = []
        by_dir[key].append(m)

    var still_unassigned: Array = []
    for key in by_dir:
        var part: Array = by_dir[key]
        if part.size() >= 2:
            groups.append_array(_groups_from_partition(part, "dir"))
        else:
            still_unassigned.append_array(part)

    # Pass 3 — scatter singletons.
    for m in still_unassigned:
        groups.append(_scatter_group(m))

    return groups

# -----------------------------------------------------------------------------
# Helpers
# -----------------------------------------------------------------------------

static func _enrich(functions: Array, assignment: Dictionary) -> Array:
    var out: Array = []
    for fn in functions:
        var canonical: String = fn.canonical
        var ass: Dictionary = assignment.get(canonical, {"tier": "small", "item_name": "dining-chair"})
        var item_name: String = ass.item_name
        var tier: String = ass.tier
        var traits: Dictionary = _FurnitureTraits.traits_for(canonical, item_name, bool(fn.called))
        out.append({
            "canonical": canonical,
            "bytes": int(fn.bytes),
            "called": bool(fn.called),
            "family": traits.family,
            "item_name": item_name,
            "tier": tier,
            "size_modulation": float(traits.size_modulation),
        })
    return out

static func _file_key(canonical: String) -> String:
    var idx = canonical.rfind("::")
    return canonical.substr(0, idx) if idx >= 0 else canonical

static func _dir_key(canonical: String) -> String:
    var file_key = _file_key(canonical)
    var idx = file_key.rfind("/")
    return file_key.substr(0, idx) if idx >= 0 else ""

static func _scatter_group(m: Dictionary) -> Dictionary:
    return {
        "tier": "scatter",
        "kinship": "none",
        "anchor": m,
        "satellites": [],
    }

# Spec §5.3 — greedy best-anchor composite eligibility.
# For each potential anchor in the kin-group, count how many compatible
# satellite members exist. Pick the (anchor, satellites) combination that
# maximises consumed satellite count; tiebreak by anchor priority (bigger
# preferred). If no composite is possible, fall back to cluster.
static func _groups_from_partition(partition: Array, kinship: String) -> Array:
    var part = partition.duplicate()
    part.sort_custom(func(a, b): return a.bytes > b.bytes)

    # Find every potential anchor in the kin-group + the satellites it could host.
    # An anchor is any member whose item_name appears as a key in CAPACITY.
    # A satellite is compatible if (a) HOST_WHITELIST[satellite.item].has(anchor.item)
    # AND (b) CAPACITY[anchor.item][satellite.item] >= 1.
    var best_anchor: Dictionary
    var best_satellites: Array = []
    var best_score: int = 0
    var best_priority: int = -1

    for candidate_anchor in part:
        if not CAPACITY.has(candidate_anchor.item_name):
            continue
        var caps: Dictionary = CAPACITY[candidate_anchor.item_name]
        var per_type_count: Dictionary = {}  # satellite item_name → count
        var collected: Array = []
        for m in part:
            if m == candidate_anchor:
                continue
            if not HOST_WHITELIST.has(m.item_name):
                continue
            if not HOST_WHITELIST[m.item_name].has(candidate_anchor.item_name):
                continue
            if not caps.has(m.item_name):
                continue
            var taken: int = per_type_count.get(m.item_name, 0)
            if taken >= int(caps[m.item_name]):
                continue
            collected.append(m)
            per_type_count[m.item_name] = taken + 1
        if collected.is_empty():
            continue
        var score: int = collected.size()
        var priority: int = int(ANCHOR_PRIORITY.get(candidate_anchor.item_name, 0))
        if score > best_score or (score == best_score and priority > best_priority):
            best_anchor = candidate_anchor
            best_satellites = collected
            best_score = score
            best_priority = priority

    var out: Array = []
    if best_score > 0:
        out.append({
            "tier": "composite",
            "kinship": kinship,
            "anchor": best_anchor,
            "satellites": best_satellites,
        })
        # Anything not in the composite scatters as singletons.
        for m in part:
            if m == best_anchor:
                continue
            if best_satellites.has(m):
                continue
            out.append(_scatter_group(m))
    else:
        # No composite: cluster as before. Anchor = byte-largest.
        var top: Dictionary = part[0]
        var sats: Array = []
        for m in part:
            if m == top:
                continue
            sats.append(m)
        out.append({
            "tier": "cluster",
            "kinship": kinship,
            "anchor": top,
            "satellites": sats,
        })
    return out
