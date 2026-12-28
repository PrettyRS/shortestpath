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

Doors, gates, fences, stiles, and shortcuts that require skills, quests, quest points, achievements, or player variables are curated across four files:

1. **Define or reuse a requirement ID in `data/curated/requirements.lua`**

   Top-level clauses on a requirement table are ANDed together (`negate = true` inverts the result). Supported clauses:
   - `skill` + `level`: single skill minimum using uppercase `SkillType` names (e.g. `skill = "CRAFTING", level = 40`).
   - `skills`: table of multiple skill minimums (e.g. `skills = { AGILITY = 8, RANGED = 37, STRENGTH = 19 }`).
   - `skillSum`: combined minimum across skills (e.g. `skillSum = { skills = { "ATTACK", "STRENGTH" }, minimum = 130 }`).
   - `quest` (+ optional `questState = "completed"` or `"started"`) or `quests`: quest status checks.
   - `questPoints`: minimum completed non-deprecated quest points.
   - `achievement` or `achievements`: completed achievement names.
   - `namespace` (`"VarPlayer"` / `"VarBit"`) + `variable` (+ optional `mask`, `equals`, `minimum`, `maximum`): raw player variable checks.
   - `any`: list of sub-clauses where at least one must pass.

2. **Gate the passage in the appropriate data file(s)**

   - **Existing entry in `data/generated/map_transports.lua`:** Add `{ x1, z1, l1, x2, z2, l2, "requirementId" }` to `bidirectionalRequirements` (or an explicit directional row in `metadata`) in `data/curated/links.lua`. Gating a 1-tile door or gate there also excludes it from unconditional open doors in `src/collision/edges.lua`.
   - **Local collision passage (doors, gates, fences, stiles, short corridors):** Add `{ x1, z1, level, x2, z2, level, "Label", "requirementId" }` to `conditional` in `data/curated/collision.lua`. Corridors expand in both directions automatically.
   - **Cross-feature link missing from `data/generated/map_transports.lua`:** Add directional `{ x1, z1, l1, x2, z2, l2, "Action Label", requirement = "requirementId" }` rows to `data/curated/physical_links.lua`. Both endpoints must sit on tiles with a resolved map feature (`MapFeatures.At(x, z, level) ~= nil`) for the feature graph to index the link.
   - **Prevent unconditional auto-extraction (if needed):** If `tools/update_traversable_locs.py` would otherwise emit the passage unconditionally, add its location ID or tile coordinate to `EXCLUDED_DOOR_IDS`, `EXCLUDED_RAILING_IDS`, `EXCLUDED_STILE_IDS`, or `EXCLUDED_STILE_COORDS` and regenerate `data/generated/traversable_locs.lua`.

3. **Verify with tests**

   Add coverage in `tests/map_links/test_link_requirements.lua`, `tests/collision/test_collision_overrides.lua`, and `tests/routing/test_route_shortcuts.lua`, then run both checks under [Development](#development).

4. **Open a pull request**

   Keep each PR focused on one area, quest line, or related group of passages, with a short descriptive title (e.g. `Add Crafting Guild doors` or `Gate Shilo Village entrance`). Include the following in the PR description:
   - **Passages & coordinates:** Object name, area, exact `(x, z, level)` endpoints on both sides, and whether traversal is one-way or bidirectional.
   - **Requirements & source:** Exact skill levels, quest state (`started` or `completed`), quest points, achievement, or variable check, backed by a RuneScape Wiki link or in-game verification.
   - **Verification:** Confirm `bash tools/check_lua.sh` and `python3 -B -m unittest discover -s tests/tools -p 'test_*.py'` pass, plus any in-game check with requirements both unmet and met.
