"""Deterministic, unpruned collision snapshots; never loaded by the plugin."""

import base64
import io
import lzma
from pathlib import Path
import re
import tarfile


PLANE = re.compile(r'\[([0-3])\]=\{"([A-Za-z0-9+/=]*)","([A-Za-z0-9+/=]*)"\}')
SQUARE = re.compile(r'\[(\d+)\]=\{((?:\[[0-3]\]=\{"[A-Za-z0-9+/=]*","[A-Za-z0-9+/=]*"\},?){4})\}')


def reference_path(output):
    return output.with_name(output.name + "-reference.tar.xz")


def archive_bytes(files):
    buffer = io.BytesIO()
    with lzma.LZMAFile(buffer, "w", preset=1) as compressed:
        with tarfile.open(fileobj=compressed, mode="w|", format=tarfile.USTAR_FORMAT) as archive:
            for name, content in sorted(files.items()):
                info = tarfile.TarInfo(name)
                info.size = len(content)
                info.mode = 0o644
                archive.addfile(info, io.BytesIO(content))
    return buffer.getvalue()


def reference_files(path):
    files = {}
    with tarfile.open(path, "r:xz") as archive:
        for member in archive:
            if not member.isfile() or not re.fullmatch(r"(?:\d+|manifest)\.lua", member.name):
                raise ValueError(f"invalid collision reference member: {member.name}")
            if member.name in files:
                raise ValueError(f"duplicate collision reference member: {member.name}")
            files[member.name] = archive.extractfile(member).read()
    if "manifest.lua" not in files:
        raise ValueError("collision reference has no source manifest")
    return files


def indices(encoded):
    value = shift = 0
    for byte in base64.b64decode(encoded, validate=True):
        value |= (byte & 127) << shift
        if byte & 128:
            shift += 7
            if shift > 28:
                raise ValueError("oversized collision varint")
        else:
            yield value
            value = shift = 0
    if shift:
        raise ValueError("incomplete collision varint")


def decode_squares(files, plane_type):
    squares = {}
    for name, content in sorted(files.items()):
        if name == "manifest.lua":
            continue
        x = int(Path(name).stem)
        text = content.decode("ascii")
        if not text.startswith("return {") or not text.endswith("}\n"):
            raise ValueError(f"invalid reference shard: {name}")
        body = text[8:-2]
        rows = list(SQUARE.finditer(body))
        if ",".join(row[0] for row in rows) != body:
            raise ValueError(f"reference must contain complete unpruned planes: {name}")
        for row in rows:
            z = int(row[1])
            planes = [None] * 4
            if not (0 <= x < 200 and 0 <= z < 200) or (x, z) in squares:
                raise ValueError(f"invalid reference mapsquare: {x}, {z}")
            for match in PLANE.finditer(row[2]):
                level = int(match[1])
                if planes[level] is not None:
                    raise ValueError(f"duplicate reference plane: {name}, {z}, {level}")
                terrain, objects = set(), {}
                index = -1
                for delta in indices(match[2]):
                    index += delta
                    if not delta or index >= 4096:
                        raise ValueError("invalid reference terrain index")
                    terrain.add(index)
                index = -1
                values = iter(indices(match[3]))
                for delta in values:
                    index += delta
                    flags = next(values, None)
                    if not delta or index >= 4096 or flags is None or not 0 < flags < 512:
                        raise ValueError("invalid reference object flags")
                    objects[index] = flags
                planes[level] = plane_type(terrain, objects)
            if any(plane is None for plane in planes):
                raise ValueError(f"missing reference plane: {name}, {z}")
            squares[(x, z)] = planes
    if not squares:
        raise ValueError("no collision reference mapsquares")
    return squares
