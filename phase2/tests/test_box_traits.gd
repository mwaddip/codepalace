extends GutTest

var T

func before_each():
    T = load("res://scripts/BoxTraits.gd").new()

# --- traits_hash ---

func test_hash_is_stable():
    assert_eq(T.traits_hash("foo"), T.traits_hash("foo"))

func test_hash_differs_for_different_inputs():
    assert_ne(T.traits_hash("foo"), T.traits_hash("bar"))

func test_hash_returns_16_hex_chars():
    var h = T.traits_hash("anything")
    assert_eq(h.length(), 16)
    assert_true(h.is_valid_hex_number(), "should be valid hex")

# Parity fixtures: values computed via
#   node -e "console.log(crypto.createHash('sha256').update(s,'utf8').digest('hex').slice(0,16))"
# These pin GDScript output to TS analyzer output exactly.

func test_hash_matches_ts_for_at_noble_curves():
    assert_eq(T.traits_hash("@noble/curves"), "8731790030dfc67e")

func test_hash_matches_ts_for_cmttk():
    assert_eq(T.traits_hash("cmttk"), "df9510a5c6243ca3")

func test_hash_matches_ts_for_blockfrost():
    assert_eq(T.traits_hash("@blockfrost/blockfrost-js"), "d02052afb3c99438")

func test_hash_matches_ts_for_foo():
    assert_eq(T.traits_hash("foo"), "2c26b46b68ffc68f")

# --- traits_slots ---

func test_slots_returns_8_integers():
    var slots = T.traits_slots("example")
    assert_eq(slots.size(), 8)
    for s in slots:
        assert_true(s is int)
        assert_gte(s, 0)
        assert_lte(s, 15)

func test_slots_match_ts_for_at_noble_curves():
    assert_eq(T.traits_slots("@noble/curves"), [8, 3, 7, 0, 3, 13, 12, 7])

func test_slots_match_ts_for_cmttk():
    assert_eq(T.traits_slots("cmttk"), [13, 9, 1, 10, 12, 2, 3, 10])

func test_slots_match_ts_for_blockfrost():
    assert_eq(T.traits_slots("@blockfrost/blockfrost-js"), [13, 2, 5, 10, 11, 12, 9, 3])

func test_slots_match_ts_for_foo():
    assert_eq(T.traits_slots("foo"), [2, 2, 11, 6, 6, 15, 12, 8])

func test_slots_match_ts_for_bar():
    assert_eq(T.traits_slots("bar"), [15, 13, 2, 2, 13, 10, 6, 15])
