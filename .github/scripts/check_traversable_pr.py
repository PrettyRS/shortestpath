#!/usr/bin/env python3
"""Inspect pull-request changes to curated traversable-object mappings and build a review comment."""

from __future__ import annotations

import argparse
import ast
import json
from pathlib import Path
import subprocess
import sys
import tempfile

SCRIPT_DIR = Path(__file__).resolve().parent
if str(SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPT_DIR))

from render_map_preview import CollisionReader, RS3TileSource, render_passage_preview  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
COMMENT_MARKER = "<!-- traversable-objects-review -->"

CURATED_FILES = (
    "data/curated/requirements.lua",
    "data/curated/collision.lua",
    "data/curated/links.lua",
    "data/curated/physical_links.lua",
    "tools/update_traversable_locs.py",
)

TEST_FILES = (
    "tests/map_links/test_link_requirements.lua",
    "tests/collision/test_collision_overrides.lua",
    "tests/routing/test_route_shortcuts.lua",
    "tests/tools/test_update_traversable_locs.py",
)

EXCLUSION_CONSTANTS = (
    "EXCLUDED_STILE_IDS",
    "EXCLUDED_STILE_COORDS",
    "EXCLUDED_RAILING_IDS",
    "EXCLUDED_DOOR_IDS",
)

LUA_EXTRACTOR = r"""
local root = arg[1]

local function loadTable(relPath)
    local chunk, err = loadfile(root .. "/" .. relPath)
    if not chunk then
        return nil, err
    end
    local ok, value = pcall(chunk)
    if not ok then
        return nil, value
    end
    return value
end

local function jsonEscape(str)
    return (tostring(str)
        :gsub("\\", "\\\\")
        :gsub('"', '\\"')
        :gsub("\n", "\\n")
        :gsub("\r", "\\r")
        :gsub("\t", "\\t"))
end

local function toJson(value)
    local t = type(value)
    if t == "nil" then
        return "null"
    elseif t == "boolean" then
        return value and "true" or "false"
    elseif t == "number" then
        return tostring(value)
    elseif t == "string" then
        return '"' .. jsonEscape(value) .. '"'
    elseif t == "table" then
        local isArray = true
        local maxIndex = 0
        for k in pairs(value) do
            if type(k) ~= "number" or k < 1 or k % 1 ~= 0 then
                isArray = false
                break
            end
            if k > maxIndex then
                maxIndex = k
            end
        end
        if isArray then
            local parts = {}
            for i = 1, maxIndex do
                parts[#parts + 1] = toJson(value[i])
            end
            return "[" .. table.concat(parts, ",") .. "]"
        else
            local keys = {}
            for k in pairs(value) do
                keys[#keys + 1] = tostring(k)
            end
            table.sort(keys)
            local parts = {}
            for _, k in ipairs(keys) do
                parts[#parts + 1] = '"' .. jsonEscape(k) .. '":' .. toJson(value[k])
            end
            return "{" .. table.concat(parts, ",") .. "}"
        end
    end
    return "null"
end

local function describeClause(c)
    local parts = {}
    if type(c.skill) == "string" and type(c.level) == "number" then
        parts[#parts + 1] = c.skill .. " >= " .. tostring(c.level)
    end
    if type(c.skills) == "table" then
        local names = {}
        for k in pairs(c.skills) do names[#names + 1] = k end
        table.sort(names)
        for _, k in ipairs(names) do
            parts[#parts + 1] = k .. " >= " .. tostring(c.skills[k])
        end
    end
    if type(c.skillSum) == "table" and type(c.skillSum.skills) == "table" then
        parts[#parts + 1] = table.concat(c.skillSum.skills, " + ") .. " >= " .. tostring(c.skillSum.minimum)
    end
    if type(c.questPoints) == "number" then
        parts[#parts + 1] = "QP >= " .. tostring(c.questPoints)
    end
    if type(c.quest) == "string" then
        parts[#parts + 1] = 'Quest "' .. c.quest .. '" (' .. (c.questState or "completed") .. ")"
    end
    if type(c.quests) == "table" then
        for _, entry in ipairs(c.quests) do
            if type(entry) == "string" then
                parts[#parts + 1] = 'Quest "' .. entry .. '" (completed)'
            elseif type(entry) == "table" and type(entry.name) == "string" then
                parts[#parts + 1] = 'Quest "' .. entry.name .. '" (' .. (entry.state or entry.questState or "completed") .. ")"
            end
        end
    end
    if type(c.achievement) == "string" then
        parts[#parts + 1] = 'Achievement "' .. c.achievement .. '"'
    end
    if type(c.achievements) == "table" then
        for _, name in ipairs(c.achievements) do
            parts[#parts + 1] = 'Achievement "' .. tostring(name) .. '"'
        end
    end
    if type(c.namespace) == "string" and type(c.variable) == "string" then
        local desc = c.namespace .. "." .. c.variable
        if c.mask then desc = desc .. " & " .. string.format("0x%x", c.mask) end
        if c.equals ~= nil then desc = desc .. " == " .. tostring(c.equals) end
        if c.minimum ~= nil then desc = desc .. " >= " .. tostring(c.minimum) end
        if c.maximum ~= nil then desc = desc .. " <= " .. tostring(c.maximum) end
        parts[#parts + 1] = desc
    end
    if type(c.any) == "table" and #c.any > 0 then
        local subs = {}
        for _, sub in ipairs(c.any) do
            subs[#subs + 1] = describeClause(sub)
        end
        parts[#parts + 1] = "any(" .. table.concat(subs, " | ") .. ")"
    end
    local text = table.concat(parts, ", ")
    if c.negate == true then
        text = "NOT (" .. text .. ")"
    end
    return text
end

local out = {
    requirements = {},
    collisionAlways = {},
    collisionConditional = {},
    linkMetadata = {},
    linkAdditions = {},
    linkSuppressions = {},
    physicalLinks = {},
}

local reqs = loadTable("data/curated/requirements.lua")
if type(reqs) == "table" then
    for _, def in ipairs(reqs) do
        out.requirements[#out.requirements + 1] = {
            id = def.id,
            summary = describeClause(def),
        }
    end
end

local col = loadTable("data/curated/collision.lua")
if type(col) == "table" then
    for _, row in ipairs(col.always or {}) do
        out.collisionAlways[#out.collisionAlways + 1] = {
            x1 = row[1], z1 = row[2], l1 = row[3],
            x2 = row[4], z2 = row[5], l2 = row[6],
            label = row[7] or "",
        }
    end
    for _, row in ipairs(col.conditional or {}) do
        out.collisionConditional[#out.collisionConditional + 1] = {
            x1 = row[1], z1 = row[2], l1 = row[3],
            x2 = row[4], z2 = row[5], l2 = row[6],
            label = row[7] or "",
            requirement = row.requirement or row[8] or "",
        }
    end
end

local links = loadTable("data/curated/links.lua")
if type(links) == "table" then
    for _, row in ipairs(links.metadata or {}) do
        out.linkMetadata[#out.linkMetadata + 1] = {
            x1 = row.originX, z1 = row.originZ, l1 = row.originLevel,
            x2 = row.destinationX, z2 = row.destinationZ, l2 = row.destinationLevel,
            requirement = row.requirement or "",
            instruction = row.instruction or "",
        }
    end
    for _, row in ipairs(links.additions or {}) do
        out.linkAdditions[#out.linkAdditions + 1] = {
            x1 = row[2], z1 = row[3], l1 = row[4],
            x2 = row[6], z2 = row[7], l2 = row[8],
            label = row[9] or "",
        }
    end
    for _, row in ipairs(links.suppressions or {}) do
        out.linkSuppressions[#out.linkSuppressions + 1] = {
            x1 = row[1], z1 = row[2], l1 = row[3],
            x2 = row[4], z2 = row[5], l2 = row[6],
        }
    end
end

local phys = loadTable("data/curated/physical_links.lua")
if type(phys) == "table" then
    for _, row in ipairs(phys) do
        out.physicalLinks[#out.physicalLinks + 1] = {
            x1 = row[1], z1 = row[2], l1 = row[3],
            x2 = row[4], z2 = row[5], l2 = row[6],
            label = row[7] or "",
            requirement = row.requirement or "",
        }
    end
end

io.write(toJson(out))
"""


def parse_exclusions_from_source(source: str) -> dict[str, set[str]]:
    result: dict[str, set[str]] = {name: set() for name in EXCLUSION_CONSTANTS}
    if not source:
        return result
    tree = ast.parse(source)
    for node in tree.body:
        if not isinstance(node, ast.Assign):
            continue
        for target in node.targets:
            if not isinstance(target, ast.Name) or target.id not in result:
                continue
            value = node.value
            if isinstance(value, ast.Call) and isinstance(value.func, ast.Name) and value.func.id == "frozenset":
                if value.args:
                    value = value.args[0]
            try:
                parsed = ast.literal_eval(value)
            except (ValueError, SyntaxError):
                continue
            if isinstance(parsed, (set, frozenset, list, tuple)):
                result[target.id] = {str(item) for item in parsed}
    return result


def extract_snapshot(root: Path) -> dict:
    proc = subprocess.run(
        ["lua5.4", "-", str(root)],
        input=LUA_EXTRACTOR,
        capture_output=True,
        text=True,
        check=True,
    )
    data = json.loads(proc.stdout)
    scanner_path = root / "tools" / "update_traversable_locs.py"
    scanner_src = scanner_path.read_text(encoding="utf-8") if scanner_path.exists() else ""
    data["exclusions"] = parse_exclusions_from_source(scanner_src)
    return data


def read_git_file(repo: Path, ref: str, rel_path: str) -> str | None:
    proc = subprocess.run(
        ["git", "-C", str(repo), "show", f"{ref}:{rel_path}"],
        capture_output=True,
        text=True,
    )
    return proc.stdout if proc.returncode == 0 else None


def extract_git_snapshot(repo: Path, ref: str) -> dict:
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        for rel_path in CURATED_FILES:
            content = read_git_file(repo, ref, rel_path)
            if content is not None:
                dest = root / rel_path
                dest.parent.mkdir(parents=True, exist_ok=True)
                dest.write_text(content, encoding="utf-8")
        return extract_snapshot(root)


def collapse_directional(rows: list[dict], extra_fields: tuple[str, ...]) -> dict[tuple, dict]:
    """Collapse symmetric forward+reverse rows into single bidirectional records."""
    by_dir: dict[tuple, dict] = {}
    for row in rows:
        a = (row["x1"], row["z1"], row["l1"])
        b = (row["x2"], row["z2"], row["l2"])
        extra = tuple(row.get(f, "") for f in extra_fields)
        by_dir[(a, b, extra)] = row

    collapsed: dict[tuple, dict] = {}
    visited: set[tuple] = set()
    for key, row in by_dir.items():
        if key in visited:
            continue
        a, b, extra = key
        rev_key = (b, a, extra)
        if a != b and rev_key in by_dir:
            visited.add(key)
            visited.add(rev_key)
            lo, hi = (a, b) if a <= b else (b, a)
            rec = {"a": lo, "b": hi, "bidirectional": True}
            for f, v in zip(extra_fields, extra):
                rec[f] = v
            collapsed[(lo, hi, True, extra)] = rec
        else:
            visited.add(key)
            rec = {"a": a, "b": b, "bidirectional": False}
            for f, v in zip(extra_fields, extra):
                rec[f] = v
            collapsed[(a, b, False, extra)] = rec
    return collapsed


def fmt_coord(coord: tuple[int, int, int]) -> str:
    return f"({coord[0]}, {coord[1]}, {coord[2]})"


def rs3_map_url(a: tuple[int, int, int], b: tuple[int, int, int]) -> str:
    if a[2] == b[2] and max(abs(b[0] - a[0]), abs(b[1] - a[1])) <= 24:
        cx = (a[0] + b[0]) // 2
        cz = (a[1] + b[1]) // 2
    else:
        cx, cz = a[0], a[1]
    return f"https://mejrs.github.io/rs3?m=-1&z=4&p={a[2]}&x={cx}&y={cz}"


def fmt_span(rec: dict, *, with_map_link: bool = False) -> str:
    arrow = "↔" if rec["bidirectional"] else "→"
    span = f"`{fmt_coord(rec['a'])} {arrow} {fmt_coord(rec['b'])}`"
    if with_map_link:
        span += f" ([RS3 Map]({rs3_map_url(rec['a'], rec['b'])}))"
    return span


def validate_requirement_references(snapshot: dict) -> list[str]:
    defined = {entry["id"] for entry in snapshot["requirements"] if entry.get("id")}
    errors: list[str] = []

    for row in snapshot["collisionConditional"]:
        req = row.get("requirement") or ""
        if req and req not in defined:
            errors.append(
                f"data/curated/collision.lua references undefined requirement '{req}' "
                f"at ({row['x1']}, {row['z1']}, {row['l1']}) <-> ({row['x2']}, {row['z2']}, {row['l2']})"
            )

    for row in snapshot["linkMetadata"]:
        req = row.get("requirement") or ""
        if req and req not in defined:
            errors.append(
                f"data/curated/links.lua references undefined requirement '{req}' "
                f"at ({row['x1']}, {row['z1']}, {row['l1']}) -> ({row['x2']}, {row['z2']}, {row['l2']})"
            )

    for row in snapshot["physicalLinks"]:
        req = row.get("requirement") or ""
        if req and req not in defined:
            errors.append(
                f"data/curated/physical_links.lua references undefined requirement '{req}' "
                f"at ({row['x1']}, {row['z1']}, {row['l1']}) -> ({row['x2']}, {row['z2']}, {row['l2']})"
            )

    return errors


def diff_snapshots(base: dict, head: dict) -> dict:
    base_reqs = {r["id"]: r["summary"] for r in base["requirements"]}
    head_reqs = {r["id"]: r["summary"] for r in head["requirements"]}

    reqs_added = [(k, head_reqs[k]) for k in sorted(head_reqs.keys() - base_reqs.keys())]
    reqs_removed = [(k, base_reqs[k]) for k in sorted(base_reqs.keys() - head_reqs.keys())]
    reqs_changed = [
        (k, base_reqs[k], head_reqs[k])
        for k in sorted(head_reqs.keys() & base_reqs.keys())
        if base_reqs[k] != head_reqs[k]
    ]

    def diff_corridors(
        key: str, fields: tuple[str, ...], *, force_bidirectional: bool = False
    ) -> tuple[list[dict], list[dict]]:
        b_map = collapse_directional(base[key], fields)
        h_map = collapse_directional(head[key], fields)
        added = [h_map[k] for k in sorted(h_map.keys() - b_map.keys())]
        removed = [b_map[k] for k in sorted(b_map.keys() - h_map.keys())]
        if force_bidirectional:
            for rec in added + removed:
                rec["bidirectional"] = True
        return added, removed

    col_cond_added, col_cond_removed = diff_corridors(
        "collisionConditional", ("label", "requirement"), force_bidirectional=True
    )
    col_always_added, col_always_removed = diff_corridors("collisionAlways", ("label",), force_bidirectional=True)
    link_meta_added, link_meta_removed = diff_corridors("linkMetadata", ("requirement", "instruction"))
    link_add_added, link_add_removed = diff_corridors("linkAdditions", ("label",))
    link_sup_added, link_sup_removed = diff_corridors("linkSuppressions", ())
    phys_added, phys_removed = diff_corridors("physicalLinks", ("label", "requirement"))

    excl_added: list[tuple[str, str]] = []
    excl_removed: list[tuple[str, str]] = []
    for const in EXCLUSION_CONSTANTS:
        b_set = base.get("exclusions", {}).get(const, set())
        h_set = head.get("exclusions", {}).get(const, set())
        for item in sorted(h_set - b_set):
            excl_added.append((const, item))
        for item in sorted(b_set - h_set):
            excl_removed.append((const, item))

    return {
        "requirements": {"added": reqs_added, "removed": reqs_removed, "changed": reqs_changed},
        "collisionConditional": {"added": col_cond_added, "removed": col_cond_removed},
        "collisionAlways": {"added": col_always_added, "removed": col_always_removed},
        "linkMetadata": {"added": link_meta_added, "removed": link_meta_removed},
        "linkAdditions": {"added": link_add_added, "removed": link_add_removed},
        "linkSuppressions": {"added": link_sup_added, "removed": link_sup_removed},
        "physicalLinks": {"added": phys_added, "removed": phys_removed},
        "exclusions": {"added": excl_added, "removed": excl_removed},
    }


def collect_preview_targets(diff: dict) -> list[dict]:
    """Collect unique introduced spatial passages for pinned map-tile preview rendering."""
    targets: list[dict] = []
    seen: set[tuple] = set()

    sources = (
        (diff["collisionConditional"]["added"], True),
        (diff["collisionAlways"]["added"], True),
        (diff["physicalLinks"]["added"], False),
        (diff["linkMetadata"]["added"], False),
        (diff["linkAdditions"]["added"], False),
    )
    for rows, force_bidirectional in sources:
        for row in rows:
            a, b = row["a"], row["b"]
            lo, hi = (a, b) if a <= b else (b, a)
            key = (lo, hi)
            if key in seen:
                continue
            seen.add(key)
            bidir = force_bidirectional or row["bidirectional"]
            filename = f"pin_{a[0]}_{a[1]}_{a[2]}_{b[0]}_{b[1]}_{b[2]}.png"
            targets.append(
                {
                    "a": a,
                    "b": b,
                    "bidirectional": bidir,
                    "label": row.get("label") or "",
                    "requirement": row.get("requirement") or "",
                    "filename": filename,
                }
            )
    return targets


def generate_previews(
    diff: dict,
    collision_dir: Path,
    previews_dir: Path,
    *,
    max_previews: int = 24,
    rs3_tiles: RS3TileSource | None = None,
) -> tuple[list[dict], int]:
    targets = collect_preview_targets(diff)
    selected = targets[:max_previews]
    omitted = max(0, len(targets) - len(selected))
    if not selected:
        return [], 0

    reader = CollisionReader(collision_dir)
    tile_source = rs3_tiles if rs3_tiles is not None else RS3TileSource(enabled=True)
    previews_dir.mkdir(parents=True, exist_ok=True)
    rendered: list[dict] = []
    for target in selected:
        a, b = target["a"], target["b"]
        out_path = previews_dir / target["filename"]
        render_passage_preview(
            reader,
            a[0],
            a[1],
            a[2],
            b[0],
            b[1],
            b[2],
            out_path,
            bidirectional=target["bidirectional"],
            requirement=target["requirement"],
            rs3_tiles=tile_source,
        )
        rendered.append(target)
    return rendered, omitted


def _bullet_list(lines: list[str], title: str, items: list[str], limit: int = 40) -> None:
    if not items:
        return
    lines.append(f"### {title} ({len(items)})")
    lines.append("")
    if len(items) > limit:
        lines.append(f"<details><summary>Show all {len(items)} entries</summary>")
        lines.append("")
        lines.extend(items)
        lines.append("")
        lines.append("</details>")
    else:
        lines.extend(items)
    lines.append("")


def build_pr_comment(
    diff: dict,
    changed_files: list[str],
    validation_errors: list[str],
    *,
    previews: list[dict] | None = None,
    omitted_previews: int = 0,
    preview_base_url: str | None = None,
    artifact_run_url: str | None = None,
    repo: str | None = None,
) -> str:
    curated_touched = [f for f in changed_files if f in CURATED_FILES]
    tests_touched = [f for f in changed_files if f in TEST_FILES]
    readme_url = (
        f"https://github.com/{repo}/blob/main/README.md#contributing-missing-traversable-objects"
        if repo
        else "README.md#contributing-missing-traversable-objects"
    )

    lines = [
        COMMENT_MARKER,
        "## Traversable Object Mappings Review",
        "",
        "This pull request modifies curated traversable-object mappings. "
        "Please review each introduced or modified mapping against the "
        f"[Contributing Missing Traversable Objects]({readme_url}) guidelines.",
        "",
    ]

    if curated_touched:
        lines.append("**Modified mapping files:** " + ", ".join(f"`{f}`" for f in curated_touched))
        lines.append("")

    if validation_errors:
        lines.append("> [!CAUTION]")
        lines.append("> **Undefined requirement references detected:**")
        for err in validation_errors:
            lines.append(f"> - {err}")
        lines.append("")

    if curated_touched and not tests_touched:
        lines.append("> [!WARNING]")
        lines.append(
            "> No requirement, collision, or routing test files were updated in this PR. "
            "Consider adding coverage in `tests/map_links/test_link_requirements.lua`, "
            "`tests/collision/test_collision_overrides.lua`, or `tests/routing/test_route_shortcuts.lua`."
        )
        lines.append("")

    # Summary counts table
    sections = [
        ("Requirements (`data/curated/requirements.lua`)", len(diff["requirements"]["added"]), len(diff["requirements"]["removed"]), len(diff["requirements"]["changed"])),
        ("Conditional collision (`data/curated/collision.lua`)", len(diff["collisionConditional"]["added"]), len(diff["collisionConditional"]["removed"]), 0),
        ("Unconditional collision (`data/curated/collision.lua`)", len(diff["collisionAlways"]["added"]), len(diff["collisionAlways"]["removed"]), 0),
        ("Link metadata (`data/curated/links.lua`)", len(diff["linkMetadata"]["added"]), len(diff["linkMetadata"]["removed"]), 0),
        ("Link additions / suppressions (`data/curated/links.lua`)", len(diff["linkAdditions"]["added"]) + len(diff["linkSuppressions"]["added"]), len(diff["linkAdditions"]["removed"]) + len(diff["linkSuppressions"]["removed"]), 0),
        ("Physical links (`data/curated/physical_links.lua`)", len(diff["physicalLinks"]["added"]), len(diff["physicalLinks"]["removed"]), 0),
        ("Scanner exclusions (`tools/update_traversable_locs.py`)", len(diff["exclusions"]["added"]), len(diff["exclusions"]["removed"]), 0),
    ]
    active_rows = [row for row in sections if row[1] or row[2] or row[3]]
    if active_rows:
        lines.append("| Mapping category | Added | Removed | Modified |")
        lines.append("| --- | ---: | ---: | ---: |")
        for name, added, removed, modified in active_rows:
            lines.append(f"| {name} | +{added} | -{removed} | {modified} |")
        lines.append("")
    else:
        lines.append("No semantic mapping additions or removals detected (formatting or comment-only change).")
        lines.append("")

    # Pinned map-tile previews for introduced passages
    if previews:
        lines.append(f"### Pinned Map Previews ({len(previews)})")
        lines.append("")
        if preview_base_url:
            base_url = preview_base_url.rstrip("/")
            wrap_details = len(previews) > 4
            if wrap_details:
                lines.append(f"<details><summary>Show {len(previews)} pinned collision-map previews</summary>")
                lines.append("")
            for item in previews:
                title = item["label"] or item["requirement"] or "Introduced passage"
                req_suffix = f" (`{item['requirement']}`)" if item["requirement"] else ""
                img_url = f"{base_url}/{item['filename']}"
                lines.append(f"**{title}**{req_suffix} — {fmt_span(item, with_map_link=True)}")
                lines.append("")
                lines.append(f"![{title} map preview]({img_url})")
                lines.append("")
            if wrap_details:
                lines.append("</details>")
                lines.append("")
        elif artifact_run_url:
            lines.append(
                f"Download the `traversable-objects-review` artifact from the [workflow run]({artifact_run_url}) "
                f"to view all {len(previews)} pinned map-tile PNGs, or use the **RS3 Map** links below."
            )
            lines.append("")
        if omitted_previews:
            lines.append(
                f"*Rendered the first {len(previews)} unique passages; {omitted_previews} additional "
                "passages are listed below with interactive RS3 Map links.*"
            )
            lines.append("")

    # Detailed lists of introduced mappings
    _bullet_list(
        lines,
        "Introduced Requirements",
        [f"- `{req_id}` — {summary}" for req_id, summary in diff["requirements"]["added"]],
    )
    _bullet_list(
        lines,
        "Modified Requirements",
        [f"- `{req_id}`: {before} → {after}" for req_id, before, after in diff["requirements"]["changed"]],
    )
    _bullet_list(
        lines,
        "Introduced Conditional Collision Passages",
        [
            f"- {fmt_span(r, with_map_link=True)} — **{r['label'] or 'Passage'}** (`{r['requirement']}`)"
            for r in diff["collisionConditional"]["added"]
        ],
    )
    _bullet_list(
        lines,
        "Introduced Unconditional Collision Passages",
        [
            f"- {fmt_span(r, with_map_link=True)} — **{r['label'] or 'Passage'}**"
            for r in diff["collisionAlways"]["added"]
        ],
    )
    _bullet_list(
        lines,
        "Introduced Gated Link Metadata",
        [
            f"- {fmt_span(r, with_map_link=True)} — "
            + (f"`{r['requirement']}`" if r["requirement"] else "metadata")
            + (f" ({r['instruction']})" if r["instruction"] else "")
            for r in diff["linkMetadata"]["added"]
        ],
    )
    _bullet_list(
        lines,
        "Introduced Curated Physical Links",
        [
            f"- {fmt_span(r, with_map_link=True)} — **{r['label'] or 'Link'}**"
            + (f" (`{r['requirement']}`)" if r["requirement"] else " (unconditional)")
            for r in diff["physicalLinks"]["added"]
        ],
    )
    _bullet_list(
        lines,
        "Introduced Link Additions",
        [f"- {fmt_span(r, with_map_link=True)} — **{r['label'] or 'Link'}**" for r in diff["linkAdditions"]["added"]],
    )
    _bullet_list(
        lines,
        "Introduced Link Suppressions",
        [f"- {fmt_span(r, with_map_link=True)}" for r in diff["linkSuppressions"]["added"]],
    )
    _bullet_list(
        lines,
        "Introduced Scanner Exclusions",
        [f"- `{const}`: `{item}`" for const, item in diff["exclusions"]["added"]],
    )

    # Removals summary if any
    removals: list[str] = []
    removals.extend(f"- Requirement `{req_id}` ({summary})" for req_id, summary in diff["requirements"]["removed"])
    removals.extend(
        f"- Conditional collision {fmt_span(r)} — {r['label']} (`{r['requirement']}`)"
        for r in diff["collisionConditional"]["removed"]
    )
    removals.extend(
        f"- Unconditional collision {fmt_span(r)} — {r['label']}" for r in diff["collisionAlways"]["removed"]
    )
    removals.extend(
        f"- Link metadata {fmt_span(r)} (`{r['requirement']}`)" for r in diff["linkMetadata"]["removed"]
    )
    removals.extend(
        f"- Physical link {fmt_span(r)} — {r['label']}"
        + (f" (`{r['requirement']}`)" if r["requirement"] else "")
        for r in diff["physicalLinks"]["removed"]
    )
    removals.extend(f"- Link addition {fmt_span(r)} — {r['label']}" for r in diff["linkAdditions"]["removed"])
    removals.extend(f"- Link suppression {fmt_span(r)}" for r in diff["linkSuppressions"]["removed"])
    removals.extend(f"- Exclusion `{const}`: `{item}`" for const, item in diff["exclusions"]["removed"])
    _bullet_list(lines, "Removed Mappings", removals)

    lines.extend(
        [
            "### Reviewer Checklist",
            "- [ ] Endpoint coordinates `(x, z, level)` and directionality verified in-game or against cache.",
            "- [ ] Requirement levels, quest states (`started` vs `completed`), or achievements match live RS3.",
            "- [ ] Tests cover both blocked (unmet) and traversable (met) states where applicable.",
        ]
    )
    return "\n".join(lines).rstrip() + "\n"


def changed_files_between(repo: Path, base: str, head: str | None) -> list[str]:
    cmd = ["git", "-C", str(repo), "diff", "--name-only", base]
    if head:
        cmd.append(head)
    proc = subprocess.run(cmd, capture_output=True, text=True, check=True)
    return [line.strip() for line in proc.stdout.splitlines() if line.strip()]


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--base", required=True, help="Git ref or commit SHA of the PR base")
    parser.add_argument("--head", default=None, help="Git ref of the PR head (default: working tree)")
    parser.add_argument("--output", type=Path, default=None, help="Write Markdown review comment to this file")
    parser.add_argument(
        "--fallback-output",
        type=Path,
        default=None,
        help="Write a fallback Markdown comment without inline image URLs (uses artifact run link instead)",
    )
    parser.add_argument("--previews-dir", type=Path, default=None, help="Directory to write pinned map-tile PNGs")
    parser.add_argument("--preview-base-url", default=None, help="Base raw URL where preview PNGs will be served")
    parser.add_argument("--artifact-run-url", default=None, help="Workflow run URL for downloadable artifact fallback")
    parser.add_argument("--repo", default=None, help="GitHub owner/repo slug for full README links")
    parser.add_argument("--max-previews", type=int, default=24, help="Maximum pinned preview PNGs to generate")
    parser.add_argument("--offline-previews", action="store_true", help="Render collision-only previews without fetching RS3 map tiles")
    args = parser.parse_args()

    base_snapshot = extract_git_snapshot(ROOT, args.base)
    head_snapshot = extract_git_snapshot(ROOT, args.head) if args.head else extract_snapshot(ROOT)
    changed_files = changed_files_between(ROOT, args.base, args.head)
    validation_errors = validate_requirement_references(head_snapshot)
    diff = diff_snapshots(base_snapshot, head_snapshot)

    previews: list[dict] = []
    omitted_previews = 0
    if args.previews_dir is not None:
        tile_source = RS3TileSource(enabled=not args.offline_previews)
        previews, omitted_previews = generate_previews(
            diff,
            ROOT / "data" / "generated" / "collision",
            args.previews_dir,
            max_previews=args.max_previews,
            rs3_tiles=tile_source,
        )

    comment = build_pr_comment(
        diff,
        changed_files,
        validation_errors,
        previews=previews,
        omitted_previews=omitted_previews,
        preview_base_url=args.preview_base_url,
        artifact_run_url=args.artifact_run_url,
        repo=args.repo,
    )

    if args.output:
        args.output.parent.mkdir(parents=True, exist_ok=True)
        args.output.write_text(comment, encoding="utf-8")
    else:
        print(comment)

    if args.fallback_output:
        fallback_comment = build_pr_comment(
            diff,
            changed_files,
            validation_errors,
            previews=previews,
            omitted_previews=omitted_previews,
            preview_base_url=None,
            artifact_run_url=args.artifact_run_url,
            repo=args.repo,
        )
        args.fallback_output.parent.mkdir(parents=True, exist_ok=True)
        args.fallback_output.write_text(fallback_comment, encoding="utf-8")

    if validation_errors:
        for err in validation_errors:
            print(f"::error::{err}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
