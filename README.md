# Shortest Path

A RuneScape plugin that draws a collision- and transport-aware breadcrumb route to a destination selected on the world map. Other plugins can also use its routefinder and collision APIs.

API documentation is available at [j3.gg](https://j3.gg).

## Development

```sh
bash tools/check_lua.sh
python3 -B -m unittest discover -s tests/tools -p 'test_*.py'
```

## Contributing Missing Traversable Objects

Because our automated cache scans and base datasets cannot capture every requirement-gated or state-dependent object in RuneScape, coverage is inevitably incomplete. Community pull requests adding missing passages or fixing inaccurate requirements are welcome.

1. **Define or reuse a requirement ID** in `data/curated/requirements.lua` (if the passage is gated by skills, quests, achievements, or player variables).
2. **Add or gate the passage** in the appropriate file:
   - `data/curated/links.lua` — requirements for entries already in `data/generated/map_transports.lua`.
   - `data/curated/collision.lua` — local collision passages (doors, gates, fences, stiles, short corridors).
   - `data/curated/physical_links.lua` — cross-feature links missing from `data/generated/map_transports.lua`.
   - `tools/update_traversable_locs.py` — exclude the object and regenerate `data/generated/traversable_locs.lua` if it would otherwise be auto-extracted as unconditionally open.
3. **Verify with tests** — add coverage in `tests/map_links/test_link_requirements.lua`, `tests/collision/test_collision_overrides.lua`, or `tests/routing/test_route_shortcuts.lua`, then run both checks under [Development](#development).
4. **Open a pull request** — keep each PR focused on one area, quest line, or related group of passages, with a short descriptive title (e.g. `Add Crafting Guild doors` or `Gate Shilo Village entrance`), and include:
   - **Passages & coordinates:** Object name, area, exact `(x, z, level)` endpoints on both sides, and whether traversal is one-way or bidirectional.
   - **Requirements & source:** Exact skill levels, quest state (`started` or `completed`), quest points, achievement, or variable check, backed by a RuneScape Wiki link or in-game verification.
   - **Verification:** Confirm `bash tools/check_lua.sh` and `python3 -B -m unittest discover -s tests/tools -p 'test_*.py'` pass, plus any in-game check with requirements both unmet and met.

## LLM usage policy

When contributing to Shortest Path we permit the use of AI tools to assist in writing code. However, all contributions must be reviewed and approved by a human maintainer to ensure quality and adherence to project standards.

**DO NOT**
- Let LLMs generate your documentation for you
- Submit Pull Requests generated solely by LLMs without human review
- Have an LLM generate your Pull Request body.
