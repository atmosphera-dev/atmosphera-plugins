# Niri Windows Map

Compact, Regular and Large set the map's footprint and maximum tile height.
The map shrinks to fit the whole desk without scrolling. The info strip shows the
focused window at rest and the hovered window while pointing at a tile.

Hold a tiled window and drag it within its workspace row to reorder it. A
vertical line inserts a column; a horizontal line inserts the window into a
stack. The moved window ends focused. Dropping in its original position does
nothing. Drag to another row, the trailing strip, or the insert-above strip to
move the window to another workspace.

## Shell compatibility

The plugin registry offers this version on Atmosphera 0.12.0 or newer.

Newer shells provide the panel's work area, including the frame and bar.
On older supported shells the map uses detached panel placement.

## Geometry regression

Inside the assigned VM, with `TMPDIR` set to its disk-backed workspace. The
output directory must not already exist:

```bash
python3 -B .github/scripts/test-niri-map-geometry.py --output "$TMPDIR/niri-map-geometry-run"
```
