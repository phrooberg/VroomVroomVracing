# Map generation

Builds the game's 3D city from one PNG image, `maps/City.png`, at runtime. Everything for this part lives in this folder, and it does not use any script outside it.

| File | What it does |
|---|---|
| `map_generator.gd` (`MapGenerator`) | PNG to 3D map. Black becomes box buildings, every other colour becomes road. Builds the map once, when the node enters the scene. |
| `map_demo.tscn` / `map_demo.gd` | Demo scene that shows the city with a simple camera. Open it and click Run Current Scene (Cmd+R on Mac, F6 elsewhere). |
| `maps/City.png` | The city map (1254 x 1254 px). |

## Map rules

- Black (or very dark, or transparent) = building. Anything else = road, whatever its colour.
- The top of the image is north, which is **-Z** in Godot. A blue "N" floats past the north edge.
- The image is turned into a grid of tiles (`tile_size`, 4 m by default). The script measures the most common road width in pixels and picks `pixels_per_tile` so that roads become about `road_width_tiles` (2) tiles wide. Set `pixels_per_tile` yourself to override it.
  - A tile is road when most of the pixels sampled inside it are road. Its colour is the average road colour, shown as a light tint on the road (`show_lane_colors`).
- Buildings: the map is split into plots of `max_building_tiles` x `max_building_tiles` tiles (4 x 4 by default). Each plot is one building with one random height; its building tiles are merged into as few box colliders as possible. Invisible walls stop cars from leaving the map.
- Diagonal roads (45°): in a PNG they are staircases of pixels, for example a 3-pixel-wide band that shifts one pixel per row. Building tiles along such a staircase are cut in half along the diagonal: the building half becomes a wedge with a straight 45° wall and its own collider, the other half becomes road. A tile is only cut when the next tile along the same diagonal is cut too, so normal square block corners at crossings stay square. The road colour of a diagonal does not matter; white is fine.
- Roads and buildings are drawn with `MultiMesh`, and the map is added to the scene in one go. City.png builds in about 0.3 s.

## Demo controls

| Key | Action |
|---|---|
| WASD or arrows | Move the camera |
| Q / E | Rotate |
| Mouse wheel | Zoom |

## Using it from code

Put a `MapGenerator` node in your scene. It loads `maps/City.png` on its own (or the PNG set in its Map Texture field) and builds the city in `_ready()`. A parent node's `_ready()` runs after its children's, so the map is already there when the parent's `_ready()` runs:

```gdscript
@onready var map: MapGenerator = $MapGenerator

func _ready() -> void:
	var start := map.grid_to_world(map.get_road_cells()[0])
```

What you can read once the map is built:

| Member | Meaning |
|---|---|
| `width`, `height` | Map size in tiles |
| `road` | `PackedByteArray`, 1 = road and 0 = building, index `y * width + x` |
| `tile_image` | The map with one pixel per tile (black = building, otherwise the road colour). |
| `is_road(cell)`, `get_road_cells()` | Road lookups on the tile grid |
| `grid_to_world(cell)`, `world_to_grid(pos)` | Convert between tile `(x, y)` and 3D position |
| `get_map_center()` | Centre of the map in 3D |
