"""Prune collision planes to tiles reachable from known world entry points."""

import base64
from collections import deque
from typing import NamedTuple


FULL = (1 << 4096) - 1
X0 = (1 << 64) - 1
X63 = X0 << (63 * 64)
Z0 = sum(1 << (x * 64) for x in range(64))
Z63 = Z0 << 63


class _Masks(NamedTuple):
    walkable: int
    west: int
    north: int
    east: int
    south: int
    local_west: int
    local_north: int
    local_east: int
    local_south: int


_EMPTY_MASKS = _Masks(FULL, FULL, FULL, FULL, FULL, FULL ^ X0, FULL ^ Z63,
                      FULL ^ X63, FULL ^ Z0)


def _masks(plane):
    if not plane.nomove and not plane.objects:
        return _EMPTY_MASKS

    blocked = 0
    west_blocked = north_blocked = east_blocked = south_blocked = 0
    for index in plane.nomove:
        blocked |= 1 << index
    for index, flags in plane.objects.items():
        bit = 1 << index
        if flags & 1:
            blocked |= bit
        if flags & 2:
            west_blocked |= bit
        if flags & 4:
            north_blocked |= bit
        if flags & 8:
            east_blocked |= bit
        if flags & 16:
            south_blocked |= bit

    walkable = FULL ^ blocked
    west = FULL ^ west_blocked
    north = FULL ^ north_blocked
    east = FULL ^ east_blocked
    south = FULL ^ south_blocked
    return _Masks(
        walkable, west, north, east, south,
        west & ((east & walkable) << 64) & FULL,
        north & ((south & walkable) >> 1) & (FULL ^ Z63),
        east & ((west & walkable) >> 64),
        south & ((north & walkable) << 1) & (FULL ^ Z0),
    )


def prune_squares(squares, seeds, edges):
    """Return reachable planes; edges are directed (source, destination) tile triples.

    Source terrain blocking does not prevent stepping out, but every ordinary
    destination must be walkable. Explicit edges can land on blocked terrain.
    Seeds retain their own tile and walkable tiles in their immediate 3x3 halo.
    """
    masks = {}
    visited = {}
    pending = {}
    queue = deque()
    edge_sources = {}
    edge_destinations = {}

    def geometry(key):
        found = masks.get(key)
        if found is None:
            found = _masks(squares[key[:2]][key[2]])
            masks[key] = found
        return found

    def enqueue(key, bits):
        if key[:2] not in squares:
            return
        bits &= ~visited.get(key, 0)
        if not bits:
            return
        if key not in pending:
            queue.append(key)
            pending[key] = bits
        else:
            pending[key] |= bits

    for source, target in edges:
        source_key = (source[0] // 64, source[1] // 64, source[2])
        target_key = (target[0] // 64, target[1] // 64, target[2])
        if source_key[:2] not in squares or target_key[:2] not in squares:
            continue
        source_index = (source[0] % 64) * 64 + source[1] % 64
        target_index = (target[0] % 64) * 64 + target[1] % 64
        edge_sources[source_key] = edge_sources.get(source_key, 0) | (1 << source_index)
        edge_destinations.setdefault(source_key, {}).setdefault(source_index, []).append(
            (target_key, 1 << target_index))

    for x, z, level in seeds:
        centre = (x // 64, z // 64, level)
        if centre[:2] not in squares:
            continue
        enqueue(centre, 1 << ((x % 64) * 64 + z % 64))
        for near_x in range(x - 1, x + 2):
            for near_z in range(z - 1, z + 2):
                key = (near_x // 64, near_z // 64, level)
                if key[:2] not in squares:
                    continue
                bit = 1 << ((near_x % 64) * 64 + near_z % 64)
                if geometry(key).walkable & bit:
                    enqueue(key, bit)

    while queue:
        key = queue.popleft()
        frontier = pending.pop(key) & ~visited.get(key, 0)
        if not frontier:
            continue
        flags = geometry(key)
        previous = visited.get(key, 0)
        reached = previous
        while frontier:
            reached |= frontier
            frontier = (
                ((frontier & flags.local_west) >> 64)
                | ((frontier & flags.local_east) << 64)
                | ((frontier & flags.local_north) << 1)
                | ((frontier & flags.local_south) >> 1)
            ) & ~reached
        visited[key] = reached
        new = reached ^ previous

        source_bits = new & edge_sources.get(key, 0)
        destinations = edge_destinations.get(key, {})
        while source_bits:
            bit = source_bits & -source_bits
            for target_key, target_bit in destinations[bit.bit_length() - 1]:
                enqueue(target_key, target_bit)
            source_bits ^= bit

        square_x, square_z, level = key
        east = new & X63 & flags.east
        if east:
            east_key = (square_x + 1, square_z, level)
            if east_key[:2] in squares:
                destination = geometry(east_key)
                enqueue(east_key, (east >> 4032) & destination.walkable & destination.west)
        west = new & X0 & flags.west
        if west:
            west_key = (square_x - 1, square_z, level)
            if west_key[:2] in squares:
                destination = geometry(west_key)
                enqueue(west_key, (west << 4032) & destination.walkable & destination.east)
        north = new & Z63 & flags.north
        if north:
            north_key = (square_x, square_z + 1, level)
            if north_key[:2] in squares:
                destination = geometry(north_key)
                enqueue(north_key, (north >> 63) & destination.walkable & destination.south)
        south = new & Z0 & flags.south
        if south:
            south_key = (square_x, square_z - 1, level)
            if south_key[:2] in squares:
                destination = geometry(south_key)
                enqueue(south_key, (south << 63) & destination.walkable & destination.north)

    result = {}
    for (square_x, square_z, level), bits in visited.items():
        square_key = (square_x, square_z)
        if square_key not in result:
            result[square_key] = [type(plane)(set(), {}, 0) for plane in squares[square_key]]
        original = squares[square_key][level]
        result[square_key][level] = type(original)(
            {index for index in original.nomove if bits & (1 << index)},
            {index: flags for index, flags in original.objects.items() if bits & (1 << index)},
            bits,
        )
    return result


def encode_retained(bits):
    """Base64-encode retained index runs as (start - previousEnd, length) varints."""
    data = bytearray()
    previous_end = 0

    def append_varint(value):
        while value >= 128:
            data.append((value & 127) | 128)
            value >>= 7
        data.append(value)

    while bits:
        start = (bits & -bits).bit_length() - 1
        shifted = bits >> start
        length = (shifted ^ (shifted + 1)).bit_length() - 1
        append_varint(start - previous_end)
        append_varint(length)
        previous_end = start + length
        bits &= ~(((1 << length) - 1) << start)

    return base64.b64encode(data).decode("ascii")
