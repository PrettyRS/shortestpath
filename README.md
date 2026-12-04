# Shortest Path

A plugin that draws an in-world breadcrumb route to a destination selected on RuneScape's world map. Other plugins can also use its routefinder API.

Player-anchored route suggestions show item icons for item teleports and spell icons from the spellbook for teleport spells and lodestones. Suggestions without an available icon remain text-only.

Surface-map targeting calibrates from the visible player pin. When Surface opens at 75% zoom without a visible pin, it instead assumes the full native map canvas centre is tile (3231,3229), including when the player is underground. The legend-clipped hover area does not define this default centre. These default-view picks and offscreen picks are labelled `[approximate]`. Pan and zoom estimates can disagree with native imagery until the pin returns; context changes invalidate the estimate rather than assuming the default centre again.

The **Prifddinas** dropdown map supports destination selection and route previews on the city layer, including its plane-zero western corner sections. Opening it at 100% without a visible player pin uses an approximate fixed centre; a visible city player pin provides calibration. Blank space outside the map cannot be selected. Upper floors are not selectable from this flattened map.

To measure a targeting error, open **Diagnostics → Measure map targeting**, then select a destination with **Set Shortest Path destination**. Close the map and walk to the tile you intended—not the plotted endpoint. Stand there and press **Ctrl+Shift+F8**. Copy the `target-compare` console lines: they include the saved selection, actual player tile, source/Surface coordinates, and signed east/north difference (intended minus selected). The sample survives route clearing. This reports an error; it does not apply calibration automatically. Starting another diagnostic cancels the measurement.

Find out more about the api at https://j3.gg