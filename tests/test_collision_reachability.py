import base64
from dataclasses import dataclass, field
from pathlib import Path
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
from collision_reachability import encode_retained, prune_squares


@dataclass
class Plane:
    nomove: set = field(default_factory=set)
    objects: dict = field(default_factory=dict)
    retained: int | None = None


def index(x, z):
    return (x % 64) * 64 + z % 64


def has_tile(squares, x, z, level=0):
    plane = squares.get((x // 64, z // 64))
    return bool(plane and plane[level].retained & (1 << index(x, z)))


def decode_retained(encoded):
    raw = base64.b64decode(encoded)
    position = previous_end = bits = 0

    def varint():
        nonlocal position
        value = shift = 0
        while True:
            byte = raw[position]
            position += 1
            value |= (byte & 127) << shift
            if byte < 128:
                return value
            shift += 7

    while position < len(raw):
        start = previous_end + varint()
        length = varint()
        bits |= ((1 << length) - 1) << start
        previous_end = start + length
    return bits


class ReachabilityTests(unittest.TestCase):
    def test_sealed_exterior_preserves_reachable_flags_and_empty_levels(self):
        walls = {index(19, z): 8 for z in range(64)}
        walls.update({index(20, z): 2 for z in range(64)})
        walls[index(5, 5)] = 32 | 64
        source = Plane(set(), walls)
        squares = {(0, 0): [source, Plane(), Plane(), Plane()]}

        result = prune_squares(squares, [(5, 5, 0)], [])

        self.assertTrue(has_tile(result, 19, 5))
        self.assertFalse(has_tile(result, 20, 5))
        self.assertFalse(has_tile(result, 40, 5))
        self.assertEqual(result[(0, 0)][0].objects[index(5, 5)], 32 | 64)
        self.assertEqual(result[(0, 0)][0].objects[index(19, 5)], 8)
        self.assertNotIn(index(20, 5), result[(0, 0)][0].objects)
        for plane in result[(0, 0)][1:]:
            self.assertEqual((plane.nomove, plane.objects, plane.retained), (set(), {}, 0))
        self.assertEqual(source.nomove, set())
        self.assertEqual(source.objects, walls)
        self.assertIsNone(source.retained)

    def test_directed_floor_transport_does_not_invent_reverse_or_floor_adjacency(self):
        source = index(5, 5)
        target = index(40, 40)
        next_tile = index(41, 40)
        blocked = set(range(4096))
        squares = {(0, 0): [
            Plane(blocked - {source}),
            Plane(blocked - {target, next_tile}),
            Plane(), Plane(),
        ]}
        edge = ((5, 5, 0), (40, 40, 1))

        result = prune_squares(squares, [(5, 5, 0)], [edge])
        self.assertTrue(has_tile(result, 5, 5, 0))
        self.assertTrue(has_tile(result, 40, 40, 1))
        self.assertTrue(has_tile(result, 41, 40, 1))
        self.assertFalse(has_tile(result, 40, 40, 0))
        self.assertEqual(result[(0, 0)][2].retained, 0)
        self.assertEqual(result[(0, 0)][3].retained, 0)

        reverse = prune_squares(squares, [(40, 40, 1)], [edge])
        self.assertEqual(reverse[(0, 0)][0].retained, 0)
        self.assertFalse(has_tile(reverse, 5, 5, 0))

    def test_disconnected_teleport_destination_seed_reaches_second_island(self):
        barrier = {index(31, z) for z in range(64)}
        squares = {(0, 0): [Plane(barrier), Plane(), Plane(), Plane()]}
        first = prune_squares(squares, [(5, 5, 0)], [])
        both = prune_squares(squares, [(5, 5, 0), (50, 50, 0)], [])

        self.assertFalse(has_tile(first, 50, 50))
        self.assertTrue(has_tile(both, 5, 5))
        self.assertTrue(has_tile(both, 50, 50))
        self.assertFalse(has_tile(both, 31, 50))

    def test_blocked_scenery_seed_retains_itself_and_walkable_halo_only(self):
        centre = index(10, 10)
        neighbor = index(11, 10)
        isolated = index(13, 10)
        original = Plane(set(range(4096)) - {neighbor, isolated}, {centre: 1 | 8 | 64})
        squares = {(0, 0): [original, Plane(), Plane(), Plane()]}

        result = prune_squares(squares, [(10, 10, 0)], [])

        self.assertTrue(has_tile(result, 10, 10))
        self.assertTrue(has_tile(result, 11, 10))
        self.assertFalse(has_tile(result, 9, 10))
        self.assertFalse(has_tile(result, 13, 10))
        self.assertEqual(result[(0, 0)][0].retained.bit_count(), 2)
        self.assertEqual(result[(0, 0)][0].nomove, {centre})
        self.assertEqual(result[(0, 0)][0].objects, {centre: 1 | 8 | 64})
        self.assertEqual(original.nomove, set(range(4096)) - {neighbor, isolated})

    def test_cross_square_walls_on_either_side_and_missing_squares(self):
        start = index(63, 5)
        approach = index(62, 5)
        arrival = index(64, 5)
        beyond = index(65, 5)
        blocked = set(range(4096))
        for source_flags, destination_flags, reachable in ((8, 0, False), (0, 2, False), (0, 0, True)):
            with self.subTest(source=source_flags, target=destination_flags):
                squares = {
                    (0, 0): [Plane(blocked - {approach, start},
                                   {start: source_flags} if source_flags else {}),
                             Plane(), Plane(), Plane()],
                    (1, 0): [Plane(blocked - {arrival, beyond},
                                   {arrival: destination_flags} if destination_flags else {}),
                             Plane(), Plane(), Plane()],
                }
                result = prune_squares(squares, [(62, 5, 0)], [])
                self.assertEqual(has_tile(result, 64, 5), reachable)
                self.assertEqual(has_tile(result, 65, 5), reachable)
                self.assertEqual((1, 0) in result, reachable)

        disconnected = {
            (0, 0): [Plane(blocked - {approach, start}), Plane(), Plane(), Plane()],
            (2, 0): [Plane(), Plane(), Plane(), Plane()],
        }
        result = prune_squares(disconnected, [(62, 5, 0)], [])
        self.assertNotIn((2, 0), result)

    def test_north_south_square_boundary_obeys_opposite_walls(self):
        start = index(7, 63)
        approach = index(7, 62)
        arrival = index(7, 64)
        blocked = set(range(4096))
        squares = {
            (0, 0): [Plane(blocked - {approach, start}), Plane(), Plane(), Plane()],
            (0, 1): [Plane(blocked - {arrival}, {arrival: 16}), Plane(), Plane(), Plane()],
        }
        self.assertFalse(has_tile(prune_squares(squares, [(7, 62, 0)], []), 7, 64))
        squares[(0, 1)][0].objects.clear()
        self.assertTrue(has_tile(prune_squares(squares, [(7, 62, 0)], []), 7, 64))

    def test_supplied_override_bypasses_blocked_target_and_expands_from_it(self):
        source = index(10, 10)
        blocked_target = index(20, 20)
        neighbor = index(21, 20)
        blocked = set(range(4096))
        squares = {(0, 0): [
            Plane(blocked - {source, neighbor}, {blocked_target: 1 | 32}),
            Plane(), Plane(), Plane(),
        ]}
        edge = ((10, 10, 0), (20, 20, 0))

        without = prune_squares(squares, [(10, 10, 0)], [])
        with_override = prune_squares(squares, [(10, 10, 0)], [edge])

        self.assertFalse(has_tile(without, 20, 20))
        self.assertTrue(has_tile(with_override, 20, 20))
        self.assertTrue(has_tile(with_override, 21, 20))
        self.assertEqual(with_override[(0, 0)][0].nomove, {blocked_target})
        self.assertEqual(with_override[(0, 0)][0].objects, {blocked_target: 1 | 32})

    def test_zero_full_and_gap_runs_round_trip(self):
        self.assertEqual(encode_retained(0), "")
        full = (1 << 4096) - 1
        self.assertEqual(base64.b64decode(encode_retained(full)), bytes((0, 128, 32)))
        self.assertEqual(decode_retained(encode_retained(full)), full)

        indices = (0, 1, 3, 7, 8, 9, 4095)
        sparse = sum(1 << value for value in indices)
        self.assertEqual(decode_retained(encode_retained(sparse)), sparse)
        self.assertEqual(base64.b64decode(encode_retained(sparse)),
                         bytes((0, 2, 1, 1, 3, 3, 245, 31, 1)))


if __name__ == "__main__":
    unittest.main()
