# Phase 2.6 function grouping. Pure functions; no Godot nodes touched.
# Consumes per-room {canonical, bytes, called} + assignment map, emits
# Array[Group]. Composability rules driven by HOST_WHITELIST + CAPACITY tables.
extends RefCounted

const _FurnitureTraits = preload("res://scripts/FurnitureTraits.gd")
const _FurnitureLayout = preload("res://scripts/FurnitureLayout.gd")

# Spec §5.2 — per-satellite host whitelist. Lamp removed (now floor-standalone).
# Armchair + coffee-table added as couch satellites for U-set composites.
const HOST_WHITELIST := {
    "dining-chair":   ["desk", "regular-table", "dinner-table", "palace-long-table"],
    "plant-pot":      ["side-table", "coffee-table", "nightstand", "desk", "bookshelf",
                       "regular-table", "dinner-table", "palace-long-table"],
    "vase":           ["side-table", "coffee-table", "nightstand", "desk", "bookshelf",
                       "regular-table", "dinner-table", "palace-long-table"],
    "book-stack":     ["bookshelf", "side-table", "nightstand", "coffee-table"],
    "magazine-stack": ["side-table", "coffee-table", "couch"],
    "picture-frame":  ["side-table", "nightstand"],
    "side-table":     ["couch"],
    "nightstand":     ["single-bed", "twin-bed"],
    "armchair":       ["couch"],
    "coffee-table":   ["couch"],
}

# Spec §5.1 — per-anchor capacity. Lamp slots removed from desk/side-table/
# nightstand/single-bed/twin-bed. Couch gains armchair + coffee-table.
const CAPACITY := {
    "desk":              {"dining-chair": 1, "plant-pot": 1, "vase": 1},
    "side-table":        {"vase": 1, "plant-pot": 1, "picture-frame": 1, "book-stack": 1},
    "coffee-table":      {"vase": 1, "plant-pot": 1, "magazine-stack": 1, "book-stack": 1},
    "nightstand":        {"picture-frame": 1, "plant-pot": 1, "vase": 1, "book-stack": 1},
    "bookshelf":         {"book-stack": 4, "plant-pot": 1, "vase": 1},
    "regular-table":     {"dining-chair": 4, "vase": 1, "plant-pot": 1},
    "dinner-table":      {"dining-chair": 6, "vase": 1, "plant-pot": 1},
    "palace-long-table": {"dining-chair": 10, "vase": 2, "plant-pot": 2},
    "couch":             {"side-table": 1, "magazine-stack": 1, "armchair": 2, "coffee-table": 1},
    "single-bed":        {"nightstand": 1},
    "twin-bed":          {"nightstand": 2},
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

    # Pass 4 — room-level chair redistribution. Pulls dining-chairs from groups
    # without a chair-host anchor and feeds them to chair-host anchors (palace
    # > dinner > regular > desk). Cross-kin chairs retain their original kin_key.
    groups = _redistribute_chairs(groups)
    # Pass 5 — generalised tabletop / armchair / coffee-table redistribution.
    groups = _redistribute_tabletop_items(groups)
    return groups

# Items eligible for cross-kin pull into composite anchor slots beyond chairs.
# Must match a slot's satellite_type (either exact or "any" tabletop).
const CROSS_KIN_REDISTRIBUTION_ITEMS := [
    "plant-pot", "vase", "book-stack", "magazine-stack",
    "armchair", "coffee-table",
]

# Generalised cross-kin redistribution. Runs after _redistribute_chairs.
# Pulls standalone items (scatter / cluster non-anchor) of the listed types
# into composite anchors' available slots in the same room.
# Retains each item's original kin_key.
static func _redistribute_tabletop_items(groups: Array) -> Array:
    # Step 1 — extract free items from non-composite groups.
    var free_items_by_type: Dictionary = {}
    var working: Array = []
    for g in groups:
        if g.tier == "composite":
            working.append(g)
            continue
        # Non-composite group: pull standalone items of eligible types.
        if CROSS_KIN_REDISTRIBUTION_ITEMS.has(g.anchor.item_name) and g.satellites.is_empty():
            # Lone anchor that's a cross-kin candidate — pull it.
            var key: String = g.anchor.item_name
            if not free_items_by_type.has(key): free_items_by_type[key] = []
            free_items_by_type[key].append(g.anchor)
            continue
        # Otherwise: keep group as-is; extract eligible satellites.
        var kept_sats: Array = []
        for s in g.satellites:
            if CROSS_KIN_REDISTRIBUTION_ITEMS.has(s.item_name):
                var key2: String = s.item_name
                if not free_items_by_type.has(key2): free_items_by_type[key2] = []
                free_items_by_type[key2].append(s)
            else:
                kept_sats.append(s)
        if kept_sats.size() == g.satellites.size():
            working.append(g)
        elif kept_sats.is_empty():
            working.append(_scatter_group(g.anchor))
        else:
            working.append({
                "tier": g.tier,
                "kinship": g.kinship,
                "anchor": g.anchor,
                "satellites": kept_sats,
            })

    if free_items_by_type.is_empty():
        return working

    # Step 2 — for each group whose anchor is a valid composite anchor, fill
    # empty slots from free_items. Accepts scatter/cluster groups too so lone
    # anchors can be upgraded to composites when cross-kin satellites pull in.
    for gi in range(working.size()):
        var g = working[gi]
        if not _FurnitureLayout._COMPOSITE_SIDE_ALLOC.has(g.anchor.item_name):
            continue
        var alloc: Dictionary = _FurnitureLayout._COMPOSITE_SIDE_ALLOC.get(g.anchor.item_name, {})

        # Collect this composite's current per-type satellite counts.
        var current_by_type: Dictionary = {}
        for s in g.satellites:
            current_by_type[s.item_name] = current_by_type.get(s.item_name, 0) + 1

        # Walk floor + tabletop slots. For each, determine spare capacity by type.
        var updated_sats: Array = g.satellites.duplicate()
        var slots := []
        slots.append_array(alloc.get("floor_slots", []))
        # tabletop slots handled with pool_type = "any" too.
        for ts in alloc.get("tabletop_slots", []):
            slots.append({
                "side": "centre_tabletop",
                "satellite_type": ts.satellite_type,
                "max_count": int(ts.max_count),
            })

        # Aggregate spare per satellite_type (or per "any" tabletop).
        for slot in slots:
            var req_type: String = slot.satellite_type
            if req_type == "any":
                # "any" tabletop: fill up to max_n with any eligible cross-kin item.
                var max_n: int = int(slot.get("max_count", 1))
                var placed: int = 0
                while placed < max_n:
                    var picked: Dictionary = {}
                    for t in ["plant-pot", "vase", "book-stack", "magazine-stack"]:
                        if free_items_by_type.has(t) and not free_items_by_type[t].is_empty():
                            picked = free_items_by_type[t].pop_front()
                            break
                    if picked.is_empty(): break
                    updated_sats.append(picked)
                    placed += 1
            else:
                # Specific type slot. Check if already filled.
                var existing: int = int(current_by_type.get(req_type, 0))
                var slot_capacity: int = 1  # floor slots are singletons
                if existing >= slot_capacity: continue
                # Fill from free pool if available.
                if free_items_by_type.has(req_type) and not free_items_by_type[req_type].is_empty():
                    var pick: Dictionary = free_items_by_type[req_type].pop_front()
                    updated_sats.append(pick)
                    current_by_type[req_type] = existing + 1

        if updated_sats.size() != g.satellites.size():
            working[gi] = {
                "tier": "composite",
                "kinship": g.kinship,
                "anchor": g.anchor,
                "satellites": updated_sats,
            }

    # Step 3 — re-absorb any remaining free items back as scatter groups.
    for type_key in free_items_by_type:
        for m in free_items_by_type[type_key]:
            working.append(_scatter_group(m))

    return working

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
            # kin_key preserves the member's original file-level kin identity
            # across cross-kin composite migration. Used for future highlight
            # logic (chair migrated to a cross-file table still belongs to its
            # file-mates, not the table's kin).
            "kin_key": _file_key(canonical),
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

# Shared entry for re-grouping a leftover member list by file/dir/scatter.
# Used by _redistribute_chairs for the tail of chairs that didn't find tables.
static func _kin_group_members(members: Array) -> Array:
    var groups: Array = []
    if members.is_empty():
        return groups
    var by_file: Dictionary = {}
    for m in members:
        var key = _file_key(m.canonical)
        if not by_file.has(key): by_file[key] = []
        by_file[key].append(m)
    var singletons: Array = []
    for key in by_file:
        var part: Array = by_file[key]
        if part.size() >= 2:
            groups.append_array(_groups_from_partition(part, "file"))
        else:
            singletons.append_array(part)
    var by_dir: Dictionary = {}
    for m in singletons:
        var key = _dir_key(m.canonical)
        if not by_dir.has(key): by_dir[key] = []
        by_dir[key].append(m)
    var still: Array = []
    for key in by_dir:
        var part: Array = by_dir[key]
        if part.size() >= 2:
            groups.append_array(_groups_from_partition(part, "dir"))
        else:
            still.append_array(part)
    for m in still:
        groups.append(_scatter_group(m))
    return groups

# Room-level dining-chair redistribution. After kin-grouping, chairs scattered
# in non-chair-host groups migrate to chair-host anchors with spare capacity
# (palace > dinner > regular > desk). Chair-host anchors in scatter/cluster
# mode upgrade to composite when they absorb chairs; their non-chair leftover
# satellites fall into a residual cluster so nothing is lost.
static func _redistribute_chairs(groups: Array) -> Array:
    # Step 1 — extract free chairs; rebuild surviving groups without them.
    var free_chairs: Array = []
    var working: Array = []
    for g in groups:
        var anchor_is_chair_host: bool = (
            CAPACITY.has(g.anchor.item_name)
            and CAPACITY[g.anchor.item_name].has("dining-chair")
        )

        if g.tier == "composite":
            # Keep composites intact regardless of anchor type. Chairs already
            # seated stay seated; chair-host composites will accept more below.
            working.append(g)
            continue

        if g.anchor.item_name == "dining-chair":
            # Chair-anchored scatter/cluster: pull every chair out.
            free_chairs.append(g.anchor)
            var non_chair: Array = []
            for s in g.satellites:
                if s.item_name == "dining-chair":
                    free_chairs.append(s)
                else:
                    non_chair.append(s)
            if non_chair.is_empty():
                continue  # group fully dissolved
            elif non_chair.size() == 1:
                working.append(_scatter_group(non_chair[0]))
            else:
                var top: Dictionary = non_chair[0]
                for s in non_chair:
                    if s.bytes > top.bytes:
                        top = s
                var rest: Array = []
                for s in non_chair:
                    if s.canonical != top.canonical:
                        rest.append(s)
                working.append({
                    "tier": "cluster",
                    "kinship": g.kinship,
                    "anchor": top,
                    "satellites": rest,
                })
            continue

        if anchor_is_chair_host:
            # Chair-host anchor in scatter/cluster (no same-kin composite
            # formed because kin had no vase/plant-pot/chair). Keep anchor in
            # place; chairs will be added below. Extract any chair satellites
            # (shouldn't happen since greedy would have composited them, but
            # defensive).
            var non_chair_sats: Array = []
            for s in g.satellites:
                if s.item_name == "dining-chair":
                    free_chairs.append(s)
                else:
                    non_chair_sats.append(s)
            working.append({
                "tier": g.tier,
                "kinship": g.kinship,
                "anchor": g.anchor,
                "satellites": non_chair_sats,
            })
            continue

        # Non-chair anchor, non-chair-host: extract chair satellites.
        var keep_sats: Array = []
        for s in g.satellites:
            if s.item_name == "dining-chair":
                free_chairs.append(s)
            else:
                keep_sats.append(s)
        if keep_sats.size() == g.satellites.size():
            working.append(g)
        elif keep_sats.is_empty():
            working.append(_scatter_group(g.anchor))
        else:
            working.append({
                "tier": g.tier,
                "kinship": g.kinship,
                "anchor": g.anchor,
                "satellites": keep_sats,
            })

    if free_chairs.is_empty():
        return working

    # Step 2 — enumerate chair-host anchors with spare capacity.
    var host_indices: Array = []
    for i in range(working.size()):
        var g = working[i]
        if not CAPACITY.has(g.anchor.item_name): continue
        if not CAPACITY[g.anchor.item_name].has("dining-chair"): continue
        var total: int = int(CAPACITY[g.anchor.item_name]["dining-chair"])
        var existing: int = 0
        if g.tier == "composite":
            for s in g.satellites:
                if s.item_name == "dining-chair":
                    existing += 1
        var spare: int = total - existing
        if spare > 0:
            host_indices.append({"gi": i, "spare": spare})

    host_indices.sort_custom(func(a, b):
        var pa = int(ANCHOR_PRIORITY.get(working[a.gi].anchor.item_name, 0))
        var pb = int(ANCHOR_PRIORITY.get(working[b.gi].anchor.item_name, 0))
        if pa != pb: return pa > pb
        return a.spare > b.spare
    )

    # Step 3 — greedy distribute free chairs into hosts.
    var chair_queue: Array = free_chairs.duplicate()
    for h in host_indices:
        if chair_queue.is_empty(): break
        var g = working[h.gi]
        var take: int = min(h.spare, chair_queue.size())
        if take <= 0: continue
        var taken: Array = chair_queue.slice(0, take)
        chair_queue = chair_queue.slice(take)

        if g.tier == "composite":
            var new_sats: Array = []
            new_sats.append_array(g.satellites)
            new_sats.append_array(taken)
            working[h.gi] = {
                "tier": "composite",
                "kinship": g.kinship,
                "anchor": g.anchor,
                "satellites": new_sats,
            }
        else:
            # scatter/cluster → composite(anchor, chairs). Non-chair satellites
            # (if any) fall into a residual cluster appended at the end.
            var residual_sats: Array = g.satellites
            working[h.gi] = {
                "tier": "composite",
                "kinship": g.kinship,
                "anchor": g.anchor,
                "satellites": taken,
            }
            if not residual_sats.is_empty():
                if residual_sats.size() == 1:
                    working.append(_scatter_group(residual_sats[0]))
                else:
                    var top: Dictionary = residual_sats[0]
                    for s in residual_sats:
                        if s.bytes > top.bytes:
                            top = s
                    var rest: Array = []
                    for s in residual_sats:
                        if s.canonical != top.canonical:
                            rest.append(s)
                    working.append({
                        "tier": "cluster",
                        "kinship": g.kinship,
                        "anchor": top,
                        "satellites": rest,
                    })

    # Step 4 — kin-group leftover chairs (tables were full).
    if not chair_queue.is_empty():
        working.append_array(_kin_group_members(chair_queue))

    return working
