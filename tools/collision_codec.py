"""Lossless six-bit run encoding and non-executing grouped Lua collision reader."""

from pathlib import Path
import re


ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"
_VALUES = {character: value for value, character in enumerate(ALPHABET)}
_ZERO_PLANE = bytes(4096)
_GROUP_NAME = re.compile(r"(0|[1-9][0-9]*)_(0|[1-9][0-9]*)\.lua\Z")
_TOKEN = re.compile(r'''\s*(return|[{}\[\]=,;]|(?:0|[1-9][0-9]*)|"[A-Za-z0-9_-]*"|'[A-Za-z0-9_-]*')''')


def encode_runs(values) -> str:
    """Encode exactly one x-major, z-fastest 64-by-64 channel."""
    if len(values) != 4096:
        raise ValueError("a collision channel must contain 4096 tiles")
    chunks = []
    previous = None
    length = 0

    def emit(value, count):
        chunks.append(ALPHABET[value])
        while count >= 32:
            chunks.append(ALPHABET[(count & 31) | 32])
            count >>= 5
        chunks.append(ALPHABET[count])

    for value in values:
        if not isinstance(value, int) or not 0 <= value < 64:
            raise ValueError("collision channel values must fit six bits")
        if value == previous:
            length += 1
        else:
            if length:
                emit(previous, length)
            previous = value
            length = 1
    if previous == 0:
        # All-zero channels have an empty representation; mixed channels do not.
        if length == 4096:
            return ""
    emit(previous, length)
    return "".join(chunks)


def decode_runs(text: str, max_value: int = 63) -> bytes:
    """Reject noncanonical run lengths and streams not covering exactly 4096 tiles."""
    if not isinstance(text, str) or not isinstance(max_value, int) or not 0 <= max_value <= 63:
        raise ValueError("invalid collision channel or value limit")
    if not text:
        return _ZERO_PLANE
    if len(text) > 8192:  # At most 4,096 one-tile runs, each two characters.
        raise ValueError("collision channel exceeds maximum encoded length")
    output = bytearray()
    position = 0
    while position < len(text):
        value = _VALUES.get(text[position])
        if value is None or value > max_value:
            raise ValueError("invalid collision run value")
        position += 1
        length = 0
        for digit in range(3):
            if position == len(text):
                raise ValueError("truncated collision run length")
            chunk = _VALUES.get(text[position])
            if chunk is None:
                raise ValueError("invalid collision run length")
            position += 1
            length |= (chunk & 31) << (digit * 5)
            if not chunk & 32:
                if digit and chunk == 0:
                    raise ValueError("overlong collision run length")
                break
        else:
            raise ValueError("overlong collision run length")
        if not 0 < length <= 4096 or len(output) + length > 4096:
            raise ValueError("invalid collision run total")
        output.extend(bytes((value,)) * length)
    if len(output) != 4096:
        raise ValueError("collision channel does not cover 4096 tiles")
    return bytes(output)


def encode_plane(plane) -> tuple[str, str]:
    """Encode packed base/optional corner channels without discarding terrain bits."""
    base = plane.base
    if len(base) != 4096:
        raise ValueError("a collision plane must contain 4096 base tiles")
    corners = plane.corners
    if corners is not None:
        if len(corners) != 4096 or any(value > 15 for value in corners):
            raise ValueError("a corner channel must contain 4096 four-bit tiles")
    return encode_runs(base), encode_runs(corners) if corners is not None else ""


def _tokens(text):
    position = 0
    while position < len(text):
        match = _TOKEN.match(text, position)
        if match is None:
            if not text[position:].strip():
                return
            raise ValueError("invalid grouped Lua collision syntax")
        yield match.group(1)
        position = match.end()


def _group_entries(text):
    tokens = list(_tokens(text))
    position = 0

    def take():
        nonlocal position
        if position == len(tokens):
            raise ValueError("truncated grouped Lua collision table")
        token = tokens[position]
        position += 1
        return token

    def expect(value):
        if take() != value:
            raise ValueError("invalid grouped Lua collision table")

    def consume(value):
        nonlocal position
        if position < len(tokens) and tokens[position] == value:
            position += 1
            return True
        return False

    expect("return")
    expect("{")
    entries = {}
    while not consume("}"):
        expect("[")
        key = take()
        if not key.isascii() or not key.isdecimal() or str(int(key)) != key or int(key) >= 16:
            raise ValueError("invalid grouped collision entry key")
        expect("]")
        expect("=")
        expect("{")
        values = []
        while not consume("}"):
            quoted = take()
            if len(quoted) < 2 or quoted[0] not in "\"'" or quoted[-1] != quoted[0]:
                raise ValueError("invalid grouped collision channel")
            values.append(quoted[1:-1])
            if consume("}"):
                break
            if not (consume(",") or consume(";")):
                raise ValueError("invalid grouped collision channels")
        if len(values) not in (4, 8):
            raise ValueError("a grouped collision square needs four or eight channels")
        for channel, encoded in enumerate(values):
            decode_runs(encoded, 63 if channel < 4 else 15)
        number = int(key)
        if number in entries:
            raise ValueError("duplicate grouped collision square")
        entries[number] = tuple(values)
        if consume("}"):
            break
        if not (consume(",") or consume(";")):
            raise ValueError("invalid grouped collision entries")
    if position != len(tokens):
        raise ValueError("trailing grouped Lua collision content")
    return entries


def read_groups(output: Path) -> dict[tuple[int, int], tuple[str, ...]]:
    """Read available grouped squares; never evaluate Lua or infer absent coverage."""
    squares = {}
    for path in sorted(output.glob("*.lua")):
        if path.name == "manifest.lua":
            continue
        match = _GROUP_NAME.fullmatch(path.name)
        if match is None:
            if path.stem[0:1].isdigit():
                raise ValueError(f"invalid collision group filename: {path.name}")
            continue  # Unrelated curated files are not generated collision groups.
        group_x, group_z = map(int, match.groups())
        if not (0 <= group_x < 32 and 0 <= group_z < 64):
            raise ValueError(f"collision group outside mapsquare bounds: {path.name}")
        try:
            text = path.read_text(encoding="ascii")
        except UnicodeError as error:
            raise ValueError(f"non-ASCII collision group: {path.name}") from error
        for key, channels in _group_entries(text).items():
            squares[(group_x * 4 + key // 4, group_z * 4 + key % 4)] = channels
    return squares
