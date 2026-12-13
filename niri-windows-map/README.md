# Niri Windows Map

Compact, Regular and Large set the map's footprint and maximum tile height.
The map shrinks to fit the whole desk without scrolling. The info strip shows the
focused window at rest and the hovered window while pointing at a tile.

Atmosphera positions the map in the chosen corner. With panel attachment on
and a visible frame, the map joins that frame; otherwise it floats. The map
fits the space the shell provides in either mode.

Hold a tiled window and drag it to a position in any populated workspace row.
A vertical line marks a new column; a horizontal line marks a position in a
stack. The moved window ends focused. Dropping in its original position does
nothing. Drop on an empty row or the trailing strip to move the window there,
or use the insert-above strip to put it in a new first workspace.

## Shell compatibility

The plugin registry offers this version on Atmosphera 0.15.1 or newer. On a
shell without cross-workspace positioning, dropping on another row moves the
window there without choosing a column or stack position.

## Geometry regression

Inside the assigned VM, with `TMPDIR` set to its disk-backed workspace. The
output directory must not already exist:

```bash
python3 -B .github/scripts/test-niri-map-geometry.py --output "$TMPDIR/niri-map-geometry-run"
```
