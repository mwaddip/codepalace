# Phase 2.5+ function grouping. Pure functions; no Godot nodes touched.
# Consumes per-room {canonical, bytes, called} + bin_map, emits Array[Group].
extends RefCounted

const _FurnitureTraits = preload("res://scripts/FurnitureTraits.gd")

# Chair-shaped Seating items eligible as composite satellites.
const CHAIR_ITEMS := ["dining-chair", "folding-chair", "armchair"]

# Minimum anchor bin for composite eligibility. Bin 3 = desk, 4 = dinner-table, 5 = palace-long-table.
const COMPOSITE_ANCHOR_BIN_MIN: int = 3
const COMPOSITE_SATELLITE_MIN: int = 1

# Max chairs keyed by anchor item_name; unlisted items → 0 (never a composite anchor).
const COMPOSITE_CAPACITY := {
	"desk": 1,
	"dinner-table": 6,
	"palace-long-table": 10,
}

# -----------------------------------------------------------------------------
# Public entry point
# -----------------------------------------------------------------------------

# group_room(functions, bin_map) -> Array[Group]
# Contract:
#   Pre: every fn has {canonical, bytes, called}; bin_map covers all canonicals.
#   Post: union of anchor + satellites == input functions (lossless, no dups).
static func group_room(functions: Array, bin_map: Dictionary) -> Array:
	if functions.is_empty():
		return []
	var members = _enrich(functions, bin_map)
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

static func _enrich(functions: Array, bin_map: Dictionary) -> Array:
	var out: Array = []
	for fn in functions:
		var canonical: String = fn.canonical
		var bin: int = int(bin_map.get(canonical, 0))
		var traits: Dictionary = _FurnitureTraits.traits_for(canonical, bin, bool(fn.called))
		out.append({
			"canonical": canonical,
			"bytes": int(fn.bytes),
			"called": bool(fn.called),
			"family": traits.family,
			"bin": bin,
			"item_name": traits.item_name,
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

# Partition is a kin-group with size >= 2. Decides tier:
# composite if there's any eligible Surface item (bin ≥ MIN, in CAPACITY) AND
# enough chair-shaped Seating satellites — anchor is the LARGEST eligible
# Surface item, not necessarily the kin-group's overall-top item. This matters
# in mixed-family files where the byte-largest item is e.g. a Storage dresser
# but a smaller desk + chair could still form a meaningful composite.
# Falls back to plain cluster when no composite is possible.
static func _groups_from_partition(partition: Array, kinship: String) -> Array:
	var part = partition.duplicate()
	part.sort_custom(func(a, b):
		if a.bin != b.bin:
			return a.bin > b.bin
		return a.bytes > b.bytes
	)

	var chair_members: Array = []
	for m in part:
		if m.family == "Seating" and CHAIR_ITEMS.has(m.item_name):
			chair_members.append(m)

	var eligible_anchors: Array = []
	for m in part:
		if (m.family == "Surface"
			and m.bin >= COMPOSITE_ANCHOR_BIN_MIN
			and COMPOSITE_CAPACITY.has(m.item_name)):
			eligible_anchors.append(m)

	var out: Array = []
	if not eligible_anchors.is_empty() and chair_members.size() >= COMPOSITE_SATELLITE_MIN:
		# eligible_anchors is in part-order = sorted by (bin desc, bytes desc) → first is best.
		var anchor: Dictionary = eligible_anchors[0]
		var capacity: int = int(COMPOSITE_CAPACITY[anchor.item_name])
		var taken: Array = chair_members.slice(0, capacity)
		out.append({
			"tier": "composite",
			"kinship": kinship,
			"anchor": anchor,
			"satellites": taken,
		})
		# Overflow chairs become scatter singletons.
		for m in chair_members.slice(capacity):
			out.append(_scatter_group(m))
		# Non-chair non-anchor members also scatter.
		for m in part:
			if m == anchor:
				continue
			if chair_members.has(m):
				continue
			out.append(_scatter_group(m))
	else:
		var top: Dictionary = part[0]
		var satellites: Array = []
		for m in part:
			if m == top:
				continue
			satellites.append(m)
		out.append({
			"tier": "cluster",
			"kinship": kinship,
			"anchor": top,
			"satellites": satellites,
		})
	return out
