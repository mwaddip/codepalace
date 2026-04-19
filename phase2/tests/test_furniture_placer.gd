extends GutTest

const FurniturePlacer = preload("res://scripts/FurniturePlacer.gd")

func test_mirror_yaw_east_xflip():
    # East (sign_x > 0): X-flip → world_yaw = 360 - local_yaw (mod 360).
    assert_almost_eq(FurniturePlacer._mirror_yaw(0.0, 1), 0.0, 0.001)
    assert_almost_eq(FurniturePlacer._mirror_yaw(90.0, 1), 270.0, 0.001)
    assert_almost_eq(FurniturePlacer._mirror_yaw(180.0, 1), 180.0, 0.001)
    assert_almost_eq(FurniturePlacer._mirror_yaw(270.0, 1), 90.0, 0.001)

func test_mirror_yaw_west_zflip():
    # West (sign_x < 0): Z-flip → world_yaw = 180 - local_yaw (mod 360).
    assert_almost_eq(FurniturePlacer._mirror_yaw(0.0, -1), 180.0, 0.001)
    assert_almost_eq(FurniturePlacer._mirror_yaw(90.0, -1), 90.0, 0.001)
    assert_almost_eq(FurniturePlacer._mirror_yaw(180.0, -1), 0.0, 0.001)
    assert_almost_eq(FurniturePlacer._mirror_yaw(270.0, -1), 270.0, 0.001)
