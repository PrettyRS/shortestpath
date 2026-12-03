"""Translate static cache location configurations into walking collision flags."""

BLOCK_TILE = 1
WEST = 2
NORTH = 4
EAST = 8
SOUTH = 16
NW = 32
NE = 64
SE = 128
SW = 256

# Rotation zero faces west; successive rotations turn clockwise.
_CARDINAL = ((-1, 0, WEST), (0, 1, NORTH), (1, 0, EAST), (0, -1, SOUTH))
_DIAGONAL = ((-1, 1, NW), (1, 1, NE), (1, -1, SE), (-1, -1, SW))


def add_location(location, config, mark) -> None:
    """OR a location's static collision into world tiles via mark(x, z, plane, flags)."""
    level = location["plane"]
    if level < 0:  # Underwater locations have no surface collision plane.
        return
    if level > 3:
        raise ValueError(f"invalid location plane: {level}")

    rotation = location["rotation"]
    if rotation not in range(4):
        raise ValueError(f"invalid location rotation: {rotation}")

    # Opcode 17 makes a location walkable; opcode 74 disables route finding.
    if config.get("unknown_17") is False or config.get("breakroutefinding") is True:
        return

    shape = location["type"]
    x = location["i"] * 64 + location["x"]
    z = location["j"] * 64 + location["y"]

    if 9 <= shape <= 21:
        width = config.get("dim_x", 1)
        length = config.get("dim_y", 1)
        if rotation & 1:
            width, length = length, width
        for dx in range(width):
            for dz in range(length):
                mark(x + dx, z + dz, level, BLOCK_TILE)
    elif shape == 22:
        # Floor decorations only impede movement when opcode 27 is set.
        if config.get("unknown_27") is False:
            mark(x, z, level, BLOCK_TILE)
    elif shape in (0, 2, 23):
        flags = 0
        for offset in range(1 if shape == 0 else 2):
            direction = (rotation + offset) & 3
            dx, dz, flag = _CARDINAL[direction]
            flags |= flag
            mark(x + dx, z + dz, level, _CARDINAL[(direction + 2) & 3][2])
        mark(x, z, level, flags)
    elif shape in (1, 3):
        dx, dz, flag = _DIAGONAL[rotation]
        mark(x, z, level, flag)
        mark(x + dx, z + dz, level, _DIAGONAL[(rotation + 2) & 3][2])
