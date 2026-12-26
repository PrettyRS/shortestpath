import unittest

from tools.collision_objects import add_location


class ObjectCollisionTests(unittest.TestCase):
    def setUp(self):
        self.flags = {}

    def mark(self, x, z, level, flags):
        key = (x, z, level)
        self.flags[key] = self.flags.get(key, 0) | flags

    def location(self, **changes):
        location = {"plane": 0, "i": 50, "j": 80, "x": 0, "y": 0,
                    "id": 1234, "type": 10, "rotation": 0}
        location.update(changes)
        return location

    def test_rotated_multitile_objects_cover_their_footprint_across_squares(self):
        expected = {
            (3263, 5183, 2): 1, (3263, 5184, 2): 1,
            (3264, 5183, 2): 1, (3264, 5184, 2): 1,
            (3265, 5183, 2): 1, (3265, 5184, 2): 1,
        }
        for shape in range(9, 22):
            with self.subTest(shape=shape):
                self.flags.clear()
                add_location(self.location(type=shape, plane=2, x=63, y=63, rotation=1),
                             {"dim_x": 2, "dim_y": 3}, self.mark)
                self.assertEqual(self.flags, expected)

        self.flags.clear()
        add_location(self.location(type=10, x=63, y=63), {}, self.mark)
        self.assertEqual(self.flags, {(3263, 5183, 0): 1})

    def test_straight_walls_block_both_directions_even_across_squares(self):
        cases = (
            (0, 0, 12, (3199, 5132, 0), 2, 8),
            (1, 12, 63, (3212, 5184, 0), 4, 16),
            (2, 63, 12, (3264, 5132, 0), 8, 2),
            (3, 12, 0, (3212, 5119, 0), 16, 4),
        )
        for rotation, local_x, local_y, neighbor, facing, opposite in cases:
            with self.subTest(rotation=rotation):
                self.flags.clear()
                add_location(self.location(type=0, x=local_x, y=local_y,
                                           rotation=rotation), {}, self.mark)
                self.assertEqual(self.flags, {
                    (3200 + local_x, 5120 + local_y, 0): facing,
                    neighbor: opposite,
                })

    def test_corner_walls_block_both_edges_and_reciprocal_neighbors(self):
        cases = (
            (0, {(3200, 5183, 0): 6, (3199, 5183, 0): 8,
                 (3200, 5184, 0): 16}),
            (1, {(3200, 5183, 0): 12, (3200, 5184, 0): 16,
                 (3201, 5183, 0): 2}),
            (2, {(3200, 5183, 0): 24, (3201, 5183, 0): 2,
                 (3200, 5182, 0): 4}),
            (3, {(3200, 5183, 0): 18, (3200, 5182, 0): 4,
                 (3199, 5183, 0): 8}),
        )
        for shape in (2, 23):
            for rotation, expected in cases:
                with self.subTest(shape=shape, rotation=rotation):
                    self.flags.clear()
                    add_location(self.location(type=shape, rotation=rotation, y=63),
                                 {}, self.mark)
                    self.assertEqual(self.flags, expected)

    def test_diagonal_walls_block_both_diagonal_directions(self):
        cases = (
            (0, 32, (3199, 5184, 0), 128),
            (1, 64, (3201, 5184, 0), 256),
            (2, 128, (3201, 5182, 0), 32),
            (3, 256, (3199, 5182, 0), 64),
        )
        for shape in (1, 3):
            for rotation, facing, neighbor, opposite in cases:
                with self.subTest(shape=shape, rotation=rotation):
                    self.flags.clear()
                    add_location(self.location(type=shape, rotation=rotation, y=63),
                                 {}, self.mark)
                    self.assertEqual(self.flags, {
                        (3200, 5183, 0): facing,
                        neighbor: opposite,
                    })

    def test_floor_decorations_only_block_with_opcode_27_and_when_not_walkable(self):
        decoration = self.location(type=22)
        add_location(decoration, {}, self.mark)
        self.assertEqual(self.flags, {})
        add_location(decoration, {"unknown_27": False}, self.mark)
        self.assertEqual(self.flags, {(3200, 5120, 0): 1})

        self.flags.clear()
        add_location(decoration, {"unknown_27": False, "unknown_17": False},
                     self.mark)
        self.assertEqual(self.flags, {})
        add_location(self.location(), {"unknown_17": False}, self.mark)
        self.assertEqual(self.flags, {})

    def test_wall_decorations_never_block(self):
        for shape in range(4, 9):
            with self.subTest(shape=shape):
                add_location(self.location(type=shape),
                             {"unknown_27": False}, self.mark)
        self.assertEqual(self.flags, {})

    def test_underwater_is_skipped_and_invalid_planes_and_rotations_fail(self):
        add_location(self.location(plane=-1), {}, self.mark)
        self.assertEqual(self.flags, {})
        for changes in ({"plane": 4}, {"rotation": -1}, {"rotation": 4}):
            with self.subTest(changes=changes):
                with self.assertRaises(ValueError):
                    add_location(self.location(**changes), {}, self.mark)
        self.assertEqual(self.flags, {})

    def test_breakroutefinding_disables_static_collision(self):
        for shape in (0, 1, 2, 10, 22):
            with self.subTest(shape=shape):
                add_location(self.location(type=shape),
                             {"breakroutefinding": True, "unknown_27": False},
                             self.mark)
        self.assertEqual(self.flags, {})


if __name__ == "__main__":
    unittest.main()
