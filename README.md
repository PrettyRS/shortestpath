# Shortest Path

A RuneScape plugin that draws a collision- and transport-aware breadcrumb route to a destination selected on the world map. Other plugins can also use its routefinder and collision APIs.

API documentation is available at [j3.gg](https://j3.gg).

## Development

```sh
bash tools/check_lua.sh
python3 -B -m unittest discover -s tests/tools -p 'test_*.py'
```

## Contributing Missing Traversable Objects

Our cache scans and base data will not catch every gated door, fence, or shortcut in the game, so PRs that add missing passages or fix wrong requirements are always welcome.

1. If the passage needs a skill, quest, achievement, or player variable, reuse an existing ID or add a new one in `data/curated/requirements.lua`.
2. Add or gate the passage in the right file:
   - `data/curated/links.lua` for entries that already exist in `data/generated/map_transports.lua`.
   - `data/curated/collision.lua` for local collision passages like doors, gates, fences, stiles, or short corridors.
   - `data/curated/physical_links.lua` for cross-feature links missing from `data/generated/map_transports.lua`.
   - `tools/update_traversable_locs.py` if the scanner would otherwise pick the object up as unconditionally open (add an exclusion and regenerate `data/generated/traversable_locs.lua`).
3. Add tests in `tests/map_links/test_link_requirements.lua`, `tests/collision/test_collision_overrides.lua`, or `tests/routing/test_route_shortcuts.lua`, and run the checks under [Development](#development).
4. Open a pull request focused on a single area, quest line, or related group of passages, with a short title like `Add Crafting Guild doors` or `Gate Shilo Village entrance`. In the PR description, include:
   - The object name, area, `(x, z, level)` coordinates on both sides, and whether it works one-way or both ways.
   - The exact requirements (skill levels, quest started or completed, quest points, achievements, or variables), plus a Wiki link or note from testing in-game.
   - Confirmation that the checks under [Development](#development) pass, and any in-game test results with requirements met and unmet.

## LLM usage policy

When contributing to Shortest Path we permit the use of AI tools to assist in writing code. However, all contributions must be reviewed and approved by a human maintainer to ensure quality and adherence to project standards.

**DO NOT**
- Let LLMs generate your documentation for you
- Submit Pull Requests generated solely by LLMs without human review
- Have an LLM generate your Pull Request body.
