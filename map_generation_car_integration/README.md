# Map generation

Builds a 3D city from a PNG image at runtime. Everything for this part lives in this folder, and it does not use any script outside it.

| File | What it does |
|---|---|
| `map_generator.gd` (`MapGenerator`) | PNG to 3D map. Black becomes box buildings, every other colour becomes road. Can also make random city images. |
| `map_demo.tscn` / `map_demo.gd` | Demo scene with a simple camera. Open it and click Run Current Scene (Cmd+R on Mac, F6 elsewhere). |
| `maps/` | Example input maps: `city_1-3.png` (1254 x 1254 px drawings) and `diagonal_01-06.png` (64 x 64 px grids with 45° diagonal roads). |

## Map rules

- Black (or very dark, or transparent) = building. Anything else = road, whatever its colour.
- The top of the image is north, which is **-Z** in Godot. A blue "N" floats past the north edge.
- The image is turned into a grid of tiles (`tile_size`, 4 m by default).
  - Small grid images (roads 2 px wide) use one pixel per tile.
  - Large drawings are scaled down automatically. The script measures the most common road width in pixels and picks `pixels_per_tile` so that roads become about `road_width_tiles` (2) tiles wide. For the example maps that is 6 to 7 px per tile, giving 180 x 180 to 209 x 209 tiles. Set `pixels_per_tile` yourself to override it.
  - A tile is road when most of the pixels sampled inside it are road. Its colour is the average road colour, shown as a light tint on the road (`show_lane_colors`).
- Buildings: the map is split into plots of `max_building_tiles` x `max_building_tiles` tiles (4 x 4 by default). Each plot is one building with one random height; its building tiles are merged into as few box colliders as possible. Invisible walls stop cars from leaving the map.
- Diagonal roads (45°): in a PNG they are staircases of pixels, for example a 3-pixel-wide band that shifts one pixel per row. Building tiles along such a staircase are cut in half along the diagonal: the building half becomes a wedge with a straight 45° wall and its own collider, the other half becomes road. A tile is only cut when the next tile along the same diagonal is cut too, so normal square block corners at crossings stay square. The road colour of a diagonal does not matter; white is fine.
- Roads and buildings are drawn with `MultiMesh`, and the map is added to the scene in one go. A 1254 x 1254 px map builds in about 0.3 s.

## Demo controls

| Key | Action |
|---|---|
| 1 / 2 / 3 | Load `maps/city_1.png` / `city_2.png` / `city_3.png` |
| 4 ... 9 | Load `maps/diagonal_01.png` ... `diagonal_06.png` |
| G | Generate a new random city |
| M | Save the current map as a one-pixel-per-tile PNG to `user://` (path is printed in the Output panel) |
| WASD or arrows, Q / E, mouse wheel | Move, rotate, zoom the camera |
| Drag a PNG onto the game window | Build a map from it |

## Using it from code

```gdscript
var map := MapGenerator.new()
add_child(map)
map.generate_from_file("res://map_generation/maps/city_1.png")   # or generate_from_texture / generate_from_image
# map.generate_from_image(MapGenerator.make_random_city_image(48, 48))
map.map_generated.connect(func(): print("new map ready"))
```

What you can read after a map is generated:

| Member | Meaning |
|---|---|
| `width`, `height` | Map size in tiles |
| `road` | `PackedByteArray`, 1 = road and 0 = building, index `y * width + x` |
| `tile_image` | The map with one pixel per tile (black = building, otherwise the road colour). Can be saved as a PNG. |
| `is_road(cell)`, `get_road_cells()` | Road lookups on the tile grid |
| `grid_to_world(cell)`, `world_to_grid(pos)` | Convert between tile `(x, y)` and 3D position |
| `get_map_center()` | Centre of the map in 3D |
