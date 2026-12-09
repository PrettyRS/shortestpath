# Shortest Path

A plugin that draws an in-world breadcrumb route to a destination selected on RuneScape's world map. Other plugins can also use its routefinder API.

Player-anchored route suggestions show item icons for item teleports and spell icons from the spellbook for teleport spells and lodestones. Suggestions without an available icon remain text-only.

Surface-map targeting calibrates from the visible player pin. When Surface opens at 75% zoom without a visible pin, it instead assumes the full native map canvas centre is tile (3231,3229), including when the player is underground. The legend-clipped hover area does not define this default centre. These default-view picks and offscreen picks are labelled `[approximate]`. Pan and zoom estimates can disagree with native imagery until the pin returns; context changes invalidate the estimate rather than assuming the default centre again.

The **Prifddinas** dropdown map supports destination selection and route previews on the city layer, including its plane-zero western corner sections. Opening it at 100% without a visible player pin uses an approximate fixed centre; a visible city player pin provides calibration. Blank space outside the map cannot be selected. Upper floors are not selectable from this flattened map.

To measure a targeting error, open **Diagnostics → Measure map targeting**, then select a destination with **Set Shortest Path destination**. Close the map and walk to the tile you intended—not the plotted endpoint. Stand there and press **Ctrl+Shift+F8**. Copy the `target-compare` console lines: they include the saved selection, actual player tile, source/Surface coordinates, and signed east/north difference (intended minus selected). The sample survives route clearing. This reports an error; it does not apply calibration automatically. Starting another diagnostic cancels the measurement.

## Independent navigation API

Dependent plugins can use `ShortestPath.Collision` and `ShortestPath.Search` without replacing the displayed route or emitting its lifecycle events. All functions use dot calls. Coordinates are `{x, z, level}` tables or native `CoordGrid` objects in static **source-space tiles**; X is `0..8191`, Z `0..16383`, level `0..3`. No instance-space conversion is performed.

- `Collision.GetTile(coord)` returns detached `{nomove, flags}` data. `Collision.Flags` describes tile/wall/corner bits, not physical floor existence.
- `Collision.CanStep(from, to)` checks one static walking step. `Collision.GetNeighborMask(coord)` returns outgoing W, E, S, N, SW, SE, NW, NE bits (`Collision.Directions`).
- `Collision.CanWalkStraight(from, to)` collision-checks a nearest-rounded raster line, up to 256 same-level steps. These queries conservatively exclude doors and curated traversal overrides.
- `Search.Start(from, to, {mode="walk", maxVisitedTiles=16384, searchPadding=64})` creates an independent exact-destination job. `"walk"` uses static same-level connectivity; `"player"` snapshots transport settings and samples the current character's capabilities when planning. Limits are `1..65536` visited tiles and `0..256` padding per walking leg.
- `Search.Reachable(start, {maxSteps=16, maxTiles=4096})` explores static connectivity in minimum walking-step distance. Limits are `0..128` steps and `1..65536` output tiles, including the seed. It returns `{tiles={{x,z,level,distance}, ...}, truncated=boolean}`; reaching the tile cap alone does not imply truncation.

Player jobs optionally accept `transports={useLodestones=false, useSpellbookTeleports=false, useItemTeleports=false, useBoatTransports=true}` to override selected UI transport toggles for that job only. Allowed boolean keys are `useLodestones`, `useSpellbookTeleports`, `useItemTeleports`, `useBoatTransports`, `useCharterShips`, `useSpiritTrees`, `useFairyRings`, `useOrthenDevices`, and `useMagicCarpets`; omitted keys retain the UI setting. Gnome gliders use `useBoatTransports`. Transport overrides are invalid in walk mode, and player capabilities and quest requirements still apply.

Queries and job creation return `nil,error` for invalid input or unavailable required data. Unknown collision never counts as clear. Jobs are not frame-scheduled: call `handle.Step(budget)` yourself (`64` by default, integer `1..4096`) to receive `result,error,done`. Pending calls return `nil,nil,false`; terminal outcomes repeat unchanged. `handle.Cancel()` cancels pending work. Plugin shutdown rejects new work and ends active jobs on their next step, while completed results remain readable.

Route results contain `mode`, `nodes`, `destination`, `resolvedDestination` and `visited`. Nodes include both endpoints; player routes attach a detached `transition` to the arrival node for the action **before** arrival. Follow `transition.instruction` instead of interpolating across that node. Instructions are guidance, not executable client actions; the API does not move, interact, teleport or render. Static collision models a one-tile anchor, not swept shapes, occupancy, projectile collision or line of sight.

For a moving shape, start a walking job from its current tile to a sampled player source tile, step it over ticks, then animate adjacent returned nodes. When the target tile changes, cancel the old job and restart from the shape's updated tile; ignore obsolete results. Consumers own target sampling, speed, interpolation and repathing. Expansion budgets bound walking work (or warmup rows), not wall-clock time: transport selection, lazy decoding and result reconstruction are synchronous.

Find out more about the api at https://j3.gg