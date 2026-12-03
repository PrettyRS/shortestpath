# Shortest Path

A plugin that draws an in-world breadcrumb route to a destination selected on RuneScape's world map. Other plugins can also use its routefinder API.

Open RuneScape's native **RuneScape Surface** world map, let opening/zoom animations settle, then right-click a tile and choose **Set Shortest Path destination**. Close the map to see the in-world breadcrumbs. Initially show the player pin to calibrate, then keep the map open while panning beyond it. Pan tracking follows whole-tile raster movement without using the offscreen direction arrow as a coordinate. The real pin always provides targeting geometry when visible and recalibrates tracking when it returns. Normal left-click actions and native waypoints are unchanged.

The selected destination also gets a native yellow hint arrow at its tile centre. If routing adjusts the destination to a walkable tile, the arrow moves with it. Clients without the `HintList` arrow API keep breadcrumbs and report the unavailable arrow in the Lua console.

The menu is withheld on other map layouts or when map geometry, pointer calibration, or a trustworthy map origin is unavailable. Zoom while the player pin is visible, then pan to the destination: zooming while it is offscreen invalidates tracking because the native map center animates independently of the zoom percentage. Recenter on the player after offscreen zoom, reopening the map, losing window focus, resizing, or changing the native map focus while the pin is offscreen. **Clear route**, arrival, and logout clear the plugin's destination; select it again to start another route.

Open the native **Plugins** window and select **Shortest Path**. In the **Route** tab, click **Inspect world map**, then open the native world map and let it settle. Hover the player pin and press **Ctrl+Shift+F8** to capture. Pan at the same zoom and capture again, then change zoom and capture once more without closing the map. Closing the map ends inspection. Copy the Lua console blocks between `[ShortestPath map inspect] BEGIN` and `END`.

Each numbered snapshot includes player-pin/waypoint layer geometry, map bounds, zoom/map-name controls, player coordinates, map-related variables, and loaded map interface IDs. Opening a native context menu also captures its payload while inspection is active. The shortcut works without a menu event; inspection never changes menu actions or consumes the shortcut's normal client behavior.

To diagnose inaccurate offscreen coordinates, keep the same map session open and make separate **pan-only** and **zoom-only** captures. First make a short drag while the real pin remains visible, release, wait briefly, and capture. Then capture a drag that crosses into the direction arrow. Finally recenter the real pin, make one wheel-zoom step without dragging, wait for the zoom to settle, and capture. Include the `selector trace` lines: they retain a bounded input/frame history with native pin positions, pointer coordinates, zoom, estimated origin, and prediction error in UI units before recalibration. Do not reload or close the map between these captures.

### Standalone breadcrumbs

Copy `src/breadcrumb.lua` into your own RuneScape plugin. It needs only the client API, not Shortest Path. With the file beside `main.lua`:

```lua
local Breadcrumb = require("breadcrumb")
local remove = Breadcrumb.Place(CoordGrid.new(0, 49, 52, 17, 8))
-- Later: remove() stops drawing just this marker.
```

Call `Place` once per marker, not once per frame. `Breadcrumb.Reset()` removes them all.

### Updating collision data

The **Update collision data** GitHub Actions workflow runs on **Mondays at 18:17 UTC**. It downloads only the terrain/location and object-config archives from the latest complete English live RuneScape cache on [OpenRS2](https://archive.openrs2.org/api), builds the pinned compatible exporter, and runs collision checks. Changed data opens or updates one pull request; unchanged data produces no commit. Curated traversal overrides are not modified.

To enable it:

1. Push the workflow and tools to the repository's default branch.
2. In **Settings → Actions → General → Workflow permissions**, enable **Allow GitHub Actions to create and approve pull requests**. No additional secrets are needed.
3. Use **Actions → Update collision data → Run workflow** for a manual update. Leave the cache ID empty for the latest complete cache, or supply an OpenRS2 cache ID.

GitHub can delay scheduled jobs or disable schedules on inactive public repositories. OpenRS2 must have archived the game update before it can be imported.

For the same update locally, install Python 3.12+, Lua 5.4, Rust/rustup, a C compiler, and `patch`, then run:

```sh
python3 tools/refresh_collision.py
```

Or use an existing client cache instead of downloading:

```sh
python3 tools/refresh_collision.py --cache /path/to/RuneScape
```

Downloads and the exporter are cached under `.cache/collision`; temporary builds and exports are removed automatically. Unsupported cache formats and failed exports stop without publishing partial collision data. Source coverage removals are rejected unless explicitly allowed with `--allow-removed-mapsquares` locally or the manual workflow checkbox. Review the resulting changes before merging, then reload the plugin.

Runtime collision is flood-filled from known teleport destinations, floor changes, transport endpoints, and curated entry points. Locked transports and conditional collision corridors are retained regardless of the current player's unlocks; routing still enforces their requirements. Omitted tiles are unavailable, never implicitly walkable. Object entry points also retain their immediately adjacent walkable tiles.

The complete unpruned collision shards and source manifest are preserved in `data/generated/collision-reference.tar.xz`, outside the runtime loader. To restore an omitted area, add its source-world `{ x, z, level }` entry to `data/curated/reachability.lua` or correct the relevant transport/override table, then regenerate without downloading or exporting the cache again:

```sh
python3 tools/update_collision.py --reference
```

Regeneration leaves the reference archive unchanged. Cache refreshes replace it with a complete unpruned snapshot of the new source.