# Phase 2.5 furniture layout logic. Pure functions; no Godot nodes touched.
extends RefCounted

# Bin count (spec §6: 6 size bins — Tiny/Small/Smallish/Medium/Large/Grand).
const NUM_BINS: int = 6

# -----------------------------------------------------------------------------
# Unit A — Size-bin calibration (spec §6.2)
# -----------------------------------------------------------------------------

# Given a list of unique functions (each {canonical, bytes}) and alpha in (0, 10],
# return a dictionary canonical -> bin in [0, 5].
static func compute_bin_map(unique_functions: Array, alpha: float) -> Dictionary:
    var result: Dictionary = {}
    if unique_functions.is_empty():
        return result
    var sorted_funcs = unique_functions.duplicate()
    sorted_funcs.sort_custom(func(a, b): return a["bytes"] < b["bytes"])
    var n = sorted_funcs.size()
    # Rank ties: share the first occurrence's percentile so identical-bytes
    # funcs land in the same bin.
    var first_index_of: Dictionary = {}
    for i in range(n):
        var b = sorted_funcs[i]["bytes"]
        if not first_index_of.has(b):
            first_index_of[b] = i
    for i in range(n):
        var f = sorted_funcs[i]
        var rank = first_index_of[f["bytes"]]
        var percentile: float
        if n > 1:
            percentile = float(rank) / float(n)
        else:
            percentile = 0.0
        var scaled: float = pow(percentile, alpha)
        var bin_idx: int = int(floor(scaled * NUM_BINS))
        bin_idx = clamp(bin_idx, 0, NUM_BINS - 1)
        result[f["canonical"]] = bin_idx
    return result
