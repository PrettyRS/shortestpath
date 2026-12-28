#!/usr/bin/env python3
"""Pure-Python PNG map-tile preview renderer with dropped location pins from collision data."""

from __future__ import annotations

import math
from pathlib import Path
import struct
import sys
import zlib

ROOT = Path(__file__).resolve().parents[2]
TOOLS_DIR = ROOT / "tools"
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

from collision_codec import _group_entries, decode_runs  # noqa: E402

BLOCK_TILE = 1 << 0
BLOCK_WEST = 1 << 1
BLOCK_NORTH = 1 << 2
BLOCK_EAST = 1 << 3
BLOCK_SOUTH = 1 << 4
TILE_NOMOVE = 1 << 5

# Palette (R, G, B)
COLOR_BG = (22, 30, 42)
COLOR_NOMOVE = (31, 46, 66)
COLOR_BLOCKED = (78, 86, 98)
COLOR_WALKABLE = (214, 208, 188)
COLOR_GRID = (196, 190, 170)
COLOR_CHUNK_GRID = (176, 170, 148)
COLOR_WALL = (24, 28, 36)
COLOR_HEADER_BG = (24, 30, 40)
COLOR_HEADER_BORDER = (58, 70, 88)
COLOR_HEADER_TEXT = (240, 244, 248)
COLOR_START = (34, 197, 94)
COLOR_END = (56, 189, 248)
COLOR_LINE = (245, 158, 11)
COLOR_PIN_OUTLINE = (255, 255, 255)
COLOR_PIN_FILL = (220, 38, 38)
COLOR_PIN_DOT = (127, 29, 29)
COLOR_PIN_SHADOW = (15, 23, 42)

# Minimal 5x7 uppercase/symbol bitmap font (each row is a 5-bit mask, MSB on left).
_FONT_5X7: dict[str, tuple[int, ...]] = {
    " ": (0, 0, 0, 0, 0, 0, 0),
    "0": (0x0E, 0x11, 0x13, 0x15, 0x19, 0x11, 0x0E),
    "1": (0x04, 0x0C, 0x04, 0x04, 0x04, 0x04, 0x0E),
    "2": (0x0E, 0x11, 0x01, 0x02, 0x04, 0x08, 0x1F),
    "3": (0x1E, 0x01, 0x01, 0x0E, 0x01, 0x01, 0x1E),
    "4": (0x02, 0x06, 0x0A, 0x12, 0x1F, 0x02, 0x02),
    "5": (0x1F, 0x10, 0x1E, 0x01, 0x01, 0x11, 0x0E),
    "6": (0x0E, 0x10, 0x1E, 0x11, 0x11, 0x11, 0x0E),
    "7": (0x1F, 0x01, 0x02, 0x04, 0x08, 0x08, 0x08),
    "8": (0x0E, 0x11, 0x11, 0x0E, 0x11, 0x11, 0x0E),
    "9": (0x0E, 0x11, 0x11, 0x0F, 0x01, 0x02, 0x0C),
    "A": (0x0E, 0x11, 0x11, 0x1F, 0x11, 0x11, 0x11),
    "B": (0x1E, 0x11, 0x11, 0x1E, 0x11, 0x11, 0x1E),
    "C": (0x0E, 0x11, 0x10, 0x10, 0x10, 0x11, 0x0E),
    "D": (0x1C, 0x12, 0x11, 0x11, 0x11, 0x12, 0x1C),
    "E": (0x1F, 0x10, 0x10, 0x1E, 0x10, 0x10, 0x1F),
    "F": (0x1F, 0x10, 0x10, 0x1E, 0x10, 0x10, 0x10),
    "G": (0x0E, 0x11, 0x10, 0x17, 0x11, 0x11, 0x0F),
    "H": (0x11, 0x11, 0x11, 0x1F, 0x11, 0x11, 0x11),
    "I": (0x0E, 0x04, 0x04, 0x04, 0x04, 0x04, 0x0E),
    "J": (0x07, 0x02, 0x02, 0x02, 0x12, 0x12, 0x0C),
    "K": (0x11, 0x12, 0x14, 0x18, 0x14, 0x12, 0x11),
    "L": (0x10, 0x10, 0x10, 0x10, 0x10, 0x10, 0x1F),
    "M": (0x11, 0x1B, 0x15, 0x15, 0x11, 0x11, 0x11),
    "N": (0x11, 0x19, 0x15, 0x13, 0x11, 0x11, 0x11),
    "O": (0x0E, 0x11, 0x11, 0x11, 0x11, 0x11, 0x0E),
    "P": (0x1E, 0x11, 0x11, 0x1E, 0x10, 0x10, 0x10),
    "Q": (0x0E, 0x11, 0x11, 0x11, 0x15, 0x12, 0x0D),
    "R": (0x1E, 0x11, 0x11, 0x1E, 0x14, 0x12, 0x11),
    "S": (0x0F, 0x10, 0x10, 0x0E, 0x01, 0x01, 0x1E),
    "T": (0x1F, 0x04, 0x04, 0x04, 0x04, 0x04, 0x04),
    "U": (0x11, 0x11, 0x11, 0x11, 0x11, 0x11, 0x0E),
    "V": (0x11, 0x11, 0x11, 0x11, 0x11, 0x0A, 0x04),
    "W": (0x11, 0x11, 0x11, 0x15, 0x15, 0x1B, 0x11),
    "X": (0x11, 0x11, 0x0A, 0x04, 0x0A, 0x11, 0x11),
    "Y": (0x11, 0x11, 0x0A, 0x04, 0x04, 0x04, 0x04),
    "Z": (0x1F, 0x01, 0x02, 0x04, 0x08, 0x10, 0x1F),
    "(": (0x02, 0x04, 0x08, 0x08, 0x08, 0x04, 0x02),
    ")": (0x08, 0x04, 0x02, 0x02, 0x02, 0x04, 0x08),
    ",": (0x00, 0x00, 0x00, 0x00, 0x04, 0x04, 0x08),
    "-": (0x00, 0x00, 0x00, 0x1F, 0x00, 0x00, 0x00),
    ">": (0x10, 0x08, 0x04, 0x02, 0x04, 0x08, 0x10),
    "<": (0x02, 0x04, 0x08, 0x10, 0x08, 0x04, 0x02),
    ":": (0x00, 0x04, 0x04, 0x00, 0x04, 0x04, 0x00),
    "/": (0x01, 0x02, 0x02, 0x04, 0x08, 0x08, 0x10),
    "'": (0x04, 0x04, 0x00, 0x00, 0x00, 0x00, 0x00),
    ".": (0x00, 0x00, 0x00, 0x00, 0x00, 0x0C, 0x0C),
    "[": (0x0E, 0x08, 0x08, 0x08, 0x08, 0x08, 0x0E),
    "]": (0x0E, 0x02, 0x02, 0x02, 0x02, 0x02, 0x0E),
    "_": (0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x1F),
}


class CollisionReader:
    """Lazy reader for grouped collision shards under data/generated/collision."""

    def __init__(self, collision_dir: Path):
        self.collision_dir = collision_dir
        self._group_cache: dict[tuple[int, int], dict[int, tuple[str, ...]]] = {}
        self._plane_cache: dict[tuple[int, int, int], bytes | None] = {}

    def tile_flags(self, x: int, z: int, level: int) -> int | None:
        if x < 0 or z < 0 or not (0 <= level <= 3):
            return None
        mx, mz = x // 64, z // 64
        key = (mx, mz, level)
        plane = self._plane_cache.get(key)
        if key not in self._plane_cache:
            gx, gz = mx // 4, mz // 4
            gkey = (gx, gz)
            entries = self._group_cache.get(gkey)
            if gkey not in self._group_cache:
                path = self.collision_dir / f"{gx}_{gz}.lua"
                if path.exists():
                    entries = _group_entries(path.read_text(encoding="ascii"))
                else:
                    entries = {}
                self._group_cache[gkey] = entries
            slot = (mx % 4) * 4 + (mz % 4)
            channels = entries.get(slot)
            plane = decode_runs(channels[level], 63) if channels is not None else None
            self._plane_cache[key] = plane
        if plane is None:
            return None
        return plane[(x % 64) * 64 + (z % 64)]


class Canvas:
    def __init__(self, width: int, height: int, bg: tuple[int, int, int] = COLOR_BG):
        self.width = width
        self.height = height
        row = bytes(bg) * width
        self.pixels = bytearray(row * height)

    def set_px(self, x: int, y: int, color: tuple[int, int, int]) -> None:
        if 0 <= x < self.width and 0 <= y < self.height:
            idx = (y * self.width + x) * 3
            self.pixels[idx] = color[0]
            self.pixels[idx + 1] = color[1]
            self.pixels[idx + 2] = color[2]

    def fill_rect(self, x0: int, y0: int, w: int, h: int, color: tuple[int, int, int]) -> None:
        x_start = max(0, x0)
        x_end = min(self.width, x0 + w)
        y_start = max(0, y0)
        y_end = min(self.height, y0 + h)
        if x_start >= x_end or y_start >= y_end:
            return
        span = bytes(color) * (x_end - x_start)
        row_bytes = self.width * 3
        for y in range(y_start, y_end):
            off = y * row_bytes + x_start * 3
            self.pixels[off : off + len(span)] = span

    def draw_circle(self, cx: int, cy: int, radius: int, color: tuple[int, int, int]) -> None:
        r2 = radius * radius
        for dy in range(-radius, radius + 1):
            for dx in range(-radius, radius + 1):
                if dx * dx + dy * dy <= r2:
                    self.set_px(cx + dx, cy + dy, color)

    def draw_line(self, x0: int, y0: int, x1: int, y1: int, color: tuple[int, int, int], thickness: int = 2) -> None:
        steps = max(abs(x1 - x0), abs(y1 - y0), 1)
        half = thickness // 2
        for i in range(steps + 1):
            x = round(x0 + (x1 - x0) * i / steps)
            y = round(y0 + (y1 - y0) * i / steps)
            self.fill_rect(x - half, y - half, thickness, thickness, color)

    def draw_pin(self, tip_x: int, tip_y: int) -> None:
        """Draw a crisp teardrop map pin whose tip lands on (tip_x, tip_y)."""
        # Ground shadow ellipse under tip
        for dy in range(-2, 3):
            for dx in range(-5, 6):
                if (dx * dx) / 25.0 + (dy * dy) / 4.0 <= 1.0:
                    self.set_px(tip_x + dx, tip_y + dy + 1, COLOR_PIN_SHADOW)

        head_cy = tip_y - 14
        outer_r = 8
        inner_r = 6

        # White outline: triangular tail + head circle
        for y in range(head_cy, tip_y + 1):
            t = (y - head_cy) / max(tip_y - head_cy, 1)
            half_w = round((1.0 - t) * (outer_r - 1))
            for dx in range(-half_w, half_w + 1):
                self.set_px(tip_x + dx, y, COLOR_PIN_OUTLINE)
        self.draw_circle(tip_x, head_cy, outer_r, COLOR_PIN_OUTLINE)

        # Red fill: inner tail + head circle
        for y in range(head_cy, tip_y - 2):
            t = (y - head_cy) / max((tip_y - 2) - head_cy, 1)
            half_w = round((1.0 - t) * (inner_r - 1))
            for dx in range(-half_w, half_w + 1):
                self.set_px(tip_x + dx, y, COLOR_PIN_FILL)
        self.draw_circle(tip_x, head_cy, inner_r, COLOR_PIN_FILL)

        # Center dot inside pin head
        self.draw_circle(tip_x, head_cy, 2, COLOR_PIN_DOT)

    def draw_text(self, x: int, y: int, text: str, color: tuple[int, int, int] = COLOR_HEADER_TEXT) -> None:
        cursor = x
        for ch in text.upper():
            glyph = _FONT_5X7.get(ch, _FONT_5X7[" "])
            for row_i, bits in enumerate(glyph):
                for col_i in range(5):
                    if bits & (1 << (4 - col_i)):
                        self.set_px(cursor + col_i, y + row_i, color)
            cursor += 6

    def to_png_bytes(self) -> bytes:
        raw = bytearray()
        stride = self.width * 3
        for y in range(self.height):
            raw.append(0)  # filter type 0 (None)
            start = y * stride
            raw.extend(self.pixels[start : start + stride])

        def chunk(tag: bytes, payload: bytes) -> bytes:
            crc = zlib.crc32(tag)
            crc = zlib.crc32(payload, crc) & 0xFFFFFFFF
            return struct.pack(">I", len(payload)) + tag + payload + struct.pack(">I", crc)

        ihdr = struct.pack(">IIBBBBB", self.width, self.height, 8, 2, 0, 0, 0)
        idat = zlib.compress(bytes(raw), level=6)
        return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", idat) + chunk(b"IEND", b"")


def render_passage_preview(
    reader: CollisionReader,
    x1: int,
    z1: int,
    l1: int,
    x2: int,
    z2: int,
    l2: int,
    output_path: Path,
    *,
    bidirectional: bool = True,
    requirement: str = "",
    radius: int = 20,
    tile_px: int = 8,
) -> Path:
    """Render a map-tile PNG centered on the passage with a pin dropped on its location."""
    same_plane = l1 == l2
    span = max(abs(x2 - x1), abs(z2 - z1)) if same_plane else 0
    if same_plane and span <= 24:
        center_x = (x1 + x2) // 2
        center_z = (z1 + z2) // 2
        effective_radius = max(radius, (span // 2) + 8)
    else:
        center_x, center_z = x1, z1
        effective_radius = radius

    grid_tiles = effective_radius * 2 + 1
    map_size = grid_tiles * tile_px
    header_h = 28
    canvas = Canvas(map_size, map_size + header_h, COLOR_BG)

    # Header bar
    canvas.fill_rect(0, 0, map_size, header_h, COLOR_HEADER_BG)
    canvas.fill_rect(0, header_h - 1, map_size, 1, COLOR_HEADER_BORDER)
    arrow = "<->" if bidirectional else "->"
    coord_text = f"({x1},{z1},{l1}) {arrow} ({x2},{z2},{l2})"
    canvas.draw_text(8, 5, coord_text[:52], COLOR_HEADER_TEXT)
    if requirement:
        canvas.draw_text(8, 16, f"REQ: {requirement}"[:52], COLOR_LINE)

    min_x = center_x - effective_radius
    max_z = center_z + effective_radius

    def tile_origin(tx: int, tz: int) -> tuple[int, int]:
        return (tx - min_x) * tile_px, header_h + (max_z - tz) * tile_px

    # Draw collision terrain & walls
    for tz in range(center_z - effective_radius, max_z + 1):
        for tx in range(min_x, center_x + effective_radius + 1):
            flags = reader.tile_flags(tx, tz, l1)
            px, py = tile_origin(tx, tz)
            if flags is None:
                canvas.fill_rect(px, py, tile_px, tile_px, COLOR_BG)
                continue
            if flags & TILE_NOMOVE:
                canvas.fill_rect(px, py, tile_px, tile_px, COLOR_NOMOVE)
            elif flags & BLOCK_TILE:
                canvas.fill_rect(px, py, tile_px, tile_px, COLOR_BLOCKED)
            else:
                canvas.fill_rect(px, py, tile_px, tile_px, COLOR_WALKABLE)
                grid_col = COLOR_CHUNK_GRID if (tx % 8 == 0 or tz % 8 == 0) else COLOR_GRID
                canvas.fill_rect(px, py, tile_px, 1, grid_col)
                canvas.fill_rect(px, py, 1, tile_px, grid_col)

            # Cardinal wall lines (2px thick)
            if flags & BLOCK_NORTH:
                canvas.fill_rect(px, py, tile_px, 2, COLOR_WALL)
            if flags & BLOCK_SOUTH:
                canvas.fill_rect(px, py + tile_px - 2, tile_px, 2, COLOR_WALL)
            if flags & BLOCK_WEST:
                canvas.fill_rect(px, py, 2, tile_px, COLOR_WALL)
            if flags & BLOCK_EAST:
                canvas.fill_rect(px + tile_px - 2, py, 2, tile_px, COLOR_WALL)

    # Highlight passage endpoints and connecting segment
    sx, sy = tile_origin(x1, z1)
    start_cx, start_cy = sx + tile_px // 2, sy + tile_px // 2
    if same_plane and abs(x2 - center_x) <= effective_radius and abs(z2 - center_z) <= effective_radius:
        ex, ey = tile_origin(x2, z2)
        end_cx, end_cy = ex + tile_px // 2, ey + tile_px // 2
        canvas.draw_line(start_cx, start_cy, end_cx, end_cy, COLOR_LINE, thickness=3)
        canvas.draw_circle(start_cx, start_cy, 4, COLOR_START)
        canvas.draw_circle(end_cx, end_cy, 4, COLOR_END)
        pin_x = (start_cx + end_cx) // 2
        pin_y = (start_cy + end_cy) // 2
    else:
        canvas.draw_circle(start_cx, start_cy, 4, COLOR_START)
        pin_x, pin_y = start_cx, start_cy

    # Drop the red map pin right on the mapping midpoint
    canvas.draw_pin(pin_x, pin_y)

    # Subtle compass "N" marker in top-right of map area
    canvas.fill_rect(map_size - 16, header_h + 4, 12, 13, COLOR_HEADER_BG)
    canvas.draw_text(map_size - 13, header_h + 7, "N", COLOR_HEADER_TEXT)

    output_path.parent.mkdir(parents=True, exist_ok=True)
    output_path.write_bytes(canvas.to_png_bytes())
    return output_path
