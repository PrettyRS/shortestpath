#!/usr/bin/env python3
"""Pure-Python PNG map-tile preview renderer with dropped location pins.

Composites actual RuneScape 3 world map and icon tiles from mejrs/layers_rs3
(zoom 3: 256x256 PNG = 32x32 game tiles = 8 px/tile), falling back cleanly
per-tile to local collision data when offline or for unmapped areas.
"""

from __future__ import annotations

from pathlib import Path
import struct
import sys
import urllib.error
import urllib.request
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

RS3_LAYERS_BASE = "https://raw.githubusercontent.com/mejrs/layers_rs3/refs/heads/master"
RS3_ZOOM = 3
RS3_TILE_SPAN = 32  # 32x32 game tiles per zoom-3 tile
RS3_TILE_PX = 256  # 256x256 px = 8 px per game tile

# Palette (R, G, B)
COLOR_BG = (22, 30, 42)
COLOR_NOMOVE = (31, 46, 66)
COLOR_BLOCKED = (78, 86, 98)
COLOR_WALKABLE = (214, 208, 188)
COLOR_GRID = (196, 190, 170)
COLOR_CHUNK_GRID = (176, 170, 148)
COLOR_WALL = (24, 28, 36)
COLOR_HEADER_BG = (20, 24, 32)
COLOR_HEADER_BORDER = (64, 76, 96)
COLOR_HEADER_TEXT = (242, 246, 250)
COLOR_START = (34, 197, 94)
COLOR_END = (56, 189, 248)
COLOR_LINE = (250, 204, 21)
COLOR_LINE_OUTLINE = (20, 24, 32)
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


def _paeth(a: int, b: int, c: int) -> int:
    p = a + b - c
    pa = abs(p - a)
    pb = abs(p - b)
    pc = abs(p - c)
    if pa <= pb and pa <= pc:
        return a
    if pb <= pc:
        return b
    return c


def decode_png_rgba(data: bytes) -> tuple[int, int, bytes]:
    """Decode an 8-bit non-interlaced PNG (RGB, RGBA, or indexed) into (width, height, RGBA bytes)."""
    if len(data) < 33 or data[:8] != b"\x89PNG\r\n\x1a\n":
        raise ValueError("not a PNG image")

    pos = 8
    width = height = bit_depth = color_type = interlace = 0
    palette: bytes | None = None
    trns: bytes | None = None
    idat_chunks: list[bytes] = []

    while pos + 12 <= len(data):
        length = struct.unpack(">I", data[pos : pos + 4])[0]
        tag = data[pos + 4 : pos + 8]
        payload = data[pos + 8 : pos + 8 + length]
        pos += 12 + length
        if tag == b"IHDR":
            width, height, bit_depth, color_type, _comp, _filt, interlace = struct.unpack(">IIBBBBB", payload)
        elif tag == b"PLTE":
            palette = payload
        elif tag == b"tRNS":
            trns = payload
        elif tag == b"IDAT":
            idat_chunks.append(payload)
        elif tag == b"IEND":
            break

    if bit_depth != 8 or interlace != 0:
        raise ValueError(f"unsupported PNG format (bit_depth={bit_depth}, interlace={interlace})")
    if color_type not in (2, 3, 6):
        raise ValueError(f"unsupported PNG color type: {color_type}")

    bpp = {2: 3, 3: 1, 6: 4}[color_type]
    stride = width * bpp
    raw = zlib.decompress(b"".join(idat_chunks))
    if len(raw) < height * (stride + 1):
        raise ValueError("truncated PNG image data")

    prev = bytearray(stride)
    out = bytearray(width * height * 4)
    src = 0
    dst = 0

    for _y in range(height):
        filt = raw[src]
        src += 1
        row = bytearray(raw[src : src + stride])
        src += stride

        if filt == 1:  # Sub
            for i in range(bpp, stride):
                row[i] = (row[i] + row[i - bpp]) & 0xFF
        elif filt == 2:  # Up
            for i in range(stride):
                row[i] = (row[i] + prev[i]) & 0xFF
        elif filt == 3:  # Average
            for i in range(stride):
                a = row[i - bpp] if i >= bpp else 0
                row[i] = (row[i] + ((a + prev[i]) >> 1)) & 0xFF
        elif filt == 4:  # Paeth
            for i in range(stride):
                a = row[i - bpp] if i >= bpp else 0
                b = prev[i]
                c = prev[i - bpp] if i >= bpp else 0
                row[i] = (row[i] + _paeth(a, b, c)) & 0xFF
        elif filt != 0:
            raise ValueError(f"unsupported PNG filter type: {filt}")

        if color_type == 6:
            out[dst : dst + width * 4] = row
            dst += width * 4
        elif color_type == 2:
            for x in range(width):
                r_off = x * 3
                out[dst] = row[r_off]
                out[dst + 1] = row[r_off + 1]
                out[dst + 2] = row[r_off + 2]
                out[dst + 3] = 255
                dst += 4
        else:  # Indexed (color_type == 3)
            if palette is None:
                raise ValueError("indexed PNG missing PLTE chunk")
            for idx in row:
                p_off = idx * 3
                out[dst] = palette[p_off]
                out[dst + 1] = palette[p_off + 1]
                out[dst + 2] = palette[p_off + 2]
                out[dst + 3] = trns[idx] if (trns is not None and idx < len(trns)) else 255
                dst += 4

        prev = row

    return width, height, bytes(out)


class RS3TileSource:
    """Fetches and caches RS3 world map and icon tiles at zoom 3 (8 px per game tile)."""

    def __init__(
        self,
        *,
        base_url: str = RS3_LAYERS_BASE,
        local_dir: Path | None = None,
        timeout: float = 10.0,
        enabled: bool = True,
    ):
        self.base_url = base_url.rstrip("/")
        self.local_dir = local_dir
        self.timeout = timeout
        self.enabled = enabled
        self._cache: dict[tuple[str, int, int, int], bytes | None] = {}

    def _fetch_raw(self, layer: str, plane: int, tx: int, tz: int) -> bytes | None:
        if not self.enabled:
            return None
        key = (layer, plane, tx, tz)
        if key in self._cache:
            return self._cache[key]

        raw: bytes | None = None
        if self.local_dir is not None:
            local_path = self.local_dir / layer / "-1" / str(RS3_ZOOM) / f"{plane}_{tx}_{tz}.png"
            if local_path.exists():
                raw = local_path.read_bytes()
        elif self.base_url:
            url = f"{self.base_url}/{layer}/-1/{RS3_ZOOM}/{plane}_{tx}_{tz}.png"
            req = urllib.request.Request(url, headers={"User-Agent": "shortestpath-pr-preview/1.0"})
            try:
                with urllib.request.urlopen(req, timeout=self.timeout) as resp:
                    if resp.status == 200:
                        raw = resp.read()
            except (urllib.error.URLError, TimeoutError, OSError):
                raw = None

        rgba: bytes | None = None
        if raw is not None:
            try:
                w, h, decoded = decode_png_rgba(raw)
                if w == RS3_TILE_PX and h == RS3_TILE_PX:
                    rgba = decoded
            except (ValueError, zlib.error, struct.error):
                rgba = None

        self._cache[key] = rgba
        return rgba

    def map_tile(self, plane: int, tx: int, tz: int) -> bytes | None:
        return self._fetch_raw("map_squares", plane, tx, tz)

    def icon_tile(self, plane: int, tx: int, tz: int) -> bytes | None:
        return self._fetch_raw("icon_squares", plane, tx, tz)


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

    def blend_px(self, x: int, y: int, r: int, g: int, b: int, a: int) -> None:
        if a <= 0 or not (0 <= x < self.width and 0 <= y < self.height):
            return
        idx = (y * self.width + x) * 3
        if a >= 255:
            self.pixels[idx] = r
            self.pixels[idx + 1] = g
            self.pixels[idx + 2] = b
        else:
            inv = 255 - a
            self.pixels[idx] = (r * a + self.pixels[idx] * inv) // 255
            self.pixels[idx + 1] = (g * a + self.pixels[idx + 1] * inv) // 255
            self.pixels[idx + 2] = (b * a + self.pixels[idx + 2] * inv) // 255

    def blit_rgba_region(
        self,
        rgba: bytes,
        src_w: int,
        src_x: int,
        src_y: int,
        dst_x: int,
        dst_y: int,
        w: int,
        h: int,
    ) -> None:
        for dy in range(h):
            ty = dst_y + dy
            if not (0 <= ty < self.height):
                continue
            sy = src_y + dy
            src_row = (sy * src_w + src_x) * 4
            dst_row = (ty * self.width + dst_x) * 3
            for dx in range(w):
                tx = dst_x + dx
                if not (0 <= tx < self.width):
                    continue
                s = src_row + dx * 4
                a = rgba[s + 3]
                if a == 0:
                    continue
                d = dst_row + dx * 3
                if a == 255:
                    self.pixels[d] = rgba[s]
                    self.pixels[d + 1] = rgba[s + 1]
                    self.pixels[d + 2] = rgba[s + 2]
                else:
                    inv = 255 - a
                    self.pixels[d] = (rgba[s] * a + self.pixels[d] * inv) // 255
                    self.pixels[d + 1] = (rgba[s + 1] * a + self.pixels[d + 1] * inv) // 255
                    self.pixels[d + 2] = (rgba[s + 2] * a + self.pixels[d + 2] * inv) // 255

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
        for dy in range(-2, 3):
            for dx in range(-5, 6):
                if (dx * dx) / 25.0 + (dy * dy) / 4.0 <= 1.0:
                    self.blend_px(tip_x + dx, tip_y + dy + 1, *COLOR_PIN_SHADOW, 140)

        head_cy = tip_y - 16
        outer_r = 9
        inner_r = 7

        for y in range(head_cy, tip_y + 1):
            t = (y - head_cy) / max(tip_y - head_cy, 1)
            half_w = round((1.0 - t) * (outer_r - 1))
            for dx in range(-half_w, half_w + 1):
                self.set_px(tip_x + dx, y, COLOR_PIN_OUTLINE)
        self.draw_circle(tip_x, head_cy, outer_r, COLOR_PIN_OUTLINE)

        for y in range(head_cy, tip_y - 2):
            t = (y - head_cy) / max((tip_y - 2) - head_cy, 1)
            half_w = round((1.0 - t) * (inner_r - 1))
            for dx in range(-half_w, half_w + 1):
                self.set_px(tip_x + dx, y, COLOR_PIN_FILL)
        self.draw_circle(tip_x, head_cy, inner_r, COLOR_PIN_FILL)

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
            raw.append(0)
            start = y * stride
            raw.extend(self.pixels[start : start + stride])

        def chunk(tag: bytes, payload: bytes) -> bytes:
            crc = zlib.crc32(tag)
            crc = zlib.crc32(payload, crc) & 0xFFFFFFFF
            return struct.pack(">I", len(payload)) + tag + payload + struct.pack(">I", crc)

        ihdr = struct.pack(">IIBBBBB", self.width, self.height, 8, 2, 0, 0, 0)
        idat = zlib.compress(bytes(raw), level=6)
        return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", idat) + chunk(b"IEND", b"")


def _draw_collision_tile(canvas: Canvas, reader: CollisionReader, tx: int, tz: int, level: int, px: int, py: int, tile_px: int) -> None:
    flags = reader.tile_flags(tx, tz, level)
    if flags is None:
        canvas.fill_rect(px, py, tile_px, tile_px, COLOR_BG)
        return
    if flags & TILE_NOMOVE:
        canvas.fill_rect(px, py, tile_px, tile_px, COLOR_NOMOVE)
    elif flags & BLOCK_TILE:
        canvas.fill_rect(px, py, tile_px, tile_px, COLOR_BLOCKED)
    else:
        canvas.fill_rect(px, py, tile_px, tile_px, COLOR_WALKABLE)
        grid_col = COLOR_CHUNK_GRID if (tx % 8 == 0 or tz % 8 == 0) else COLOR_GRID
        canvas.fill_rect(px, py, tile_px, 1, grid_col)
        canvas.fill_rect(px, py, 1, tile_px, grid_col)

    if flags & BLOCK_NORTH:
        canvas.fill_rect(px, py, tile_px, 2, COLOR_WALL)
    if flags & BLOCK_SOUTH:
        canvas.fill_rect(px, py + tile_px - 2, tile_px, 2, COLOR_WALL)
    if flags & BLOCK_WEST:
        canvas.fill_rect(px, py, 2, tile_px, COLOR_WALL)
    if flags & BLOCK_EAST:
        canvas.fill_rect(px + tile_px - 2, py, 2, tile_px, COLOR_WALL)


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
    rs3_tiles: RS3TileSource | None = None,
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
    max_x = center_x + effective_radius
    min_z = center_z - effective_radius
    max_z = center_z + effective_radius

    def tile_origin(tx: int, tz: int) -> tuple[int, int]:
        return (tx - min_x) * tile_px, header_h + (max_z - tz) * tile_px

    # Render base map: prefer real RS3 zoom-3 map + icon tiles (8 px/tile), fallback to collision per tile
    use_rs3 = rs3_tiles is not None and rs3_tiles.enabled and tile_px == 8
    covered_by_rs3: set[tuple[int, int]] = set()

    if use_rs3:
        min_qx, max_qx = min_x // RS3_TILE_SPAN, max_x // RS3_TILE_SPAN
        min_qz, max_qz = min_z // RS3_TILE_SPAN, max_z // RS3_TILE_SPAN
        for qx in range(min_qx, max_qx + 1):
            for qz in range(min_qz, max_qz + 1):
                map_rgba = rs3_tiles.map_tile(l1, qx, qz)
                if map_rgba is None:
                    continue
                covered_by_rs3.add((qx, qz))
                qx_start = max(min_x, qx * RS3_TILE_SPAN)
                qx_end = min(max_x, (qx + 1) * RS3_TILE_SPAN - 1)
                qz_start = max(min_z, qz * RS3_TILE_SPAN)
                qz_end = min(max_z, (qz + 1) * RS3_TILE_SPAN - 1)

                src_x = (qx_start - qx * RS3_TILE_SPAN) * tile_px
                src_y = ((qz + 1) * RS3_TILE_SPAN - 1 - qz_end) * tile_px
                dst_x, dst_y = tile_origin(qx_start, qz_end)
                blit_w = (qx_end - qx_start + 1) * tile_px
                blit_h = (qz_end - qz_start + 1) * tile_px

                canvas.blit_rgba_region(map_rgba, RS3_TILE_PX, src_x, src_y, dst_x, dst_y, blit_w, blit_h)
                icon_rgba = rs3_tiles.icon_tile(l1, qx, qz)
                if icon_rgba is not None:
                    canvas.blit_rgba_region(icon_rgba, RS3_TILE_PX, src_x, src_y, dst_x, dst_y, blit_w, blit_h)

    # Fill any uncovered tiles (offline or unmapped areas like new expansions) with collision fallback
    for tz in range(min_z, max_z + 1):
        for tx in range(min_x, max_x + 1):
            if (tx // RS3_TILE_SPAN, tz // RS3_TILE_SPAN) in covered_by_rs3:
                continue
            px, py = tile_origin(tx, tz)
            _draw_collision_tile(canvas, reader, tx, tz, l1, px, py, tile_px)

    # Highlight passage endpoints and connecting segment with dark halo for contrast on real maps
    sx, sy = tile_origin(x1, z1)
    start_cx, start_cy = sx + tile_px // 2, sy + tile_px // 2
    if same_plane and abs(x2 - center_x) <= effective_radius and abs(z2 - center_z) <= effective_radius:
        ex, ey = tile_origin(x2, z2)
        end_cx, end_cy = ex + tile_px // 2, ey + tile_px // 2
        canvas.draw_line(start_cx, start_cy, end_cx, end_cy, COLOR_LINE_OUTLINE, thickness=5)
        canvas.draw_line(start_cx, start_cy, end_cx, end_cy, COLOR_LINE, thickness=3)
        canvas.draw_circle(start_cx, start_cy, 5, COLOR_LINE_OUTLINE)
        canvas.draw_circle(start_cx, start_cy, 3, COLOR_START)
        canvas.draw_circle(end_cx, end_cy, 5, COLOR_LINE_OUTLINE)
        canvas.draw_circle(end_cx, end_cy, 3, COLOR_END)
        pin_x = (start_cx + end_cx) // 2
        pin_y = (start_cy + end_cy) // 2
    else:
        canvas.draw_circle(start_cx, start_cy, 5, COLOR_LINE_OUTLINE)
        canvas.draw_circle(start_cx, start_cy, 3, COLOR_START)
        pin_x, pin_y = start_cx, start_cy

    # Drop the red map pin right on the mapping midpoint
    canvas.draw_pin(pin_x, pin_y)

    # Subtle compass "N" marker in top-right of map area
    canvas.fill_rect(map_size - 16, header_h + 4, 12, 13, COLOR_HEADER_BG)
    canvas.draw_text(map_size - 13, header_h + 7, "N", COLOR_HEADER_TEXT)

    output_path.parent.mkdir(parents=True, exist_ok=True)
    output_path.write_bytes(canvas.to_png_bytes())
    return output_path
