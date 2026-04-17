extends GutTest

var S

func before_each():
    S = load("res://scripts/FurnitureShapes.gd").new()

func test_small_function_is_stool():
    assert_eq(S.shape_for_bytes(100), "stool")
    assert_eq(S.shape_for_bytes(299), "stool")

func test_medium_is_chair():
    assert_eq(S.shape_for_bytes(300), "chair")
    assert_eq(S.shape_for_bytes(999), "chair")

func test_larger_is_desk():
    assert_eq(S.shape_for_bytes(1000), "desk")
    assert_eq(S.shape_for_bytes(4999), "desk")

func test_bigger_is_bookshelf():
    assert_eq(S.shape_for_bytes(5000), "bookshelf")
    assert_eq(S.shape_for_bytes(19999), "bookshelf")

func test_biggest_is_folding_chair():
    assert_eq(S.shape_for_bytes(20000), "folding_chair")
    assert_eq(S.shape_for_bytes(1_000_000), "folding_chair")

func test_zero_bytes_is_still_stool():
    assert_eq(S.shape_for_bytes(0), "stool")
