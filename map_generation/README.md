# Map generation

Builds the game's 3D city from one PNG image, `maps/City.png`, at runtime. Everything for this part lives in this folder, and it does not use any script outside it.

| File | What it does |
|---|---|
| `map_generator.gd` (`MapGenerator`) | PNG to 3D map. Black becomes box buildings, every other colour becomes road. Builds the map once, when the node enters the scene. |
| `map_demo.tscn` / `map_demo.gd` | Demo scene that shows the city with a simple camera. Open it and click Run Current Scene (Cmd+R on Mac, F6 elsewhere). |
| `map_data.gd` (`MapData`) | Optional helper that reads the road grid from an exported map (or the live map) without rebuilding it. |
| `maps/City.png` | The city map (1254 x 1254 px). |
| `exported/` | Created when you press X in the demo: `city_map.scn`, the 3D map saved as a ready-made scene, and `city_map.backup.scn`, the previous export. |

## Map rules

- Black (or very dark, or transparent) = building. Anything else = road, whatever its colour.
- The top of the image is north, which is **-Z** in Godot. A blue "N" floats past the north edge (demo only, not exported).
- The image is turned into a grid of tiles (`tile_size`, 4 m by default). The script measures the most common road width in pixels and picks `pixels_per_tile` so that roads become about `road_width_tiles` (2) tiles wide. Set `pixels_per_tile` yourself to override it.
  - A tile is road when most of the pixels sampled inside it are road. Its colour is the average road colour, shown as a light tint on the road (`show_lane_colors`).
- Buildings: the map is split into plots of `max_building_tiles` x `max_building_tiles` tiles (4 x 4 by default). Each plot is one building with one height, picked from `map_seed`; its building tiles are merged into as few box colliders as possible. Invisible walls stop cars from leaving the map.
- Diagonal roads (45°): in a PNG they are staircases of pixels, for example a 3-pixel-wide band that shifts one pixel per row. Building tiles along such a staircase are cut in half along the diagonal: the building half becomes a wedge with a straight 45° wall and its own collider, the other half becomes road. A tile is only cut when the next tile along the same diagonal is cut too, so normal square block corners at crossings stay square. The road colour of a diagonal does not matter; white is fine.
- Roads and buildings are drawn with `MultiMesh`, and the map is added to the scene in one go. City.png builds in about 0.3 s.


## Demo controls

| Key | Action |
|---|---|
| WASD or arrows | Move the camera |
| Q / E | Rotate |
| Mouse wheel | Zoom |
| M | Save the tile map as a PNG (one pixel per tile) to `user://` (path printed in the Output panel) |
| X | Export the 3D map as a scene to `res://map_generation/exported/city_map.scn` (path printed in the Output panel) |

## Exporting the 3D map as a scene

Press X in the demo, or call `map.export_scene("res://some/path/city_map.scn")` from code. A success message is printed only when the export has fully succeeded; otherwise an error with a readable reason appears in the Output panel.

- The format is `.scn` (binary). `.tscn` also works but is a much bigger text file. Other extensions are refused.
- `res://` can only be written when the game runs from the editor. In an exported game the demo saves to `user://city_map.scn`.
- The scene does not need `map_generator.gd`, `map_data.gd`, the demo scripts or `City.png`. Meshes, MultiMeshes, materials, collision shapes and the road metadata are all stored inside the file.

### Backups

- Before overwriting `city_map.scn`, the existing file is copied to `city_map.backup.scn`. Only one backup is kept; it is replaced on every export.
- If the backup copy fails, nothing is written and the old `city_map.scn` stays as it was.
- If saving the new scene fails, the previous version is copied back from the backup.
- Do not commit `city_map.backup.scn` to Git. It is not ignored automatically, because the shared `.gitignore` was not changed; ask the team before adding `*.backup.scn` to it.

### Structure of the exported scene

```
GeneratedMap (Node3D, root, holds the metadata below)
├── Ground            MeshInstance3D   grey ground slab
├── GroundBody        StaticBody3D     ground collider (the surface cars drive on)
├── Roads             MultiMeshInstance3D   one flat tile per road tile
├── Buildings         StaticBody3D     one box collider per building block
│   ├── CollisionShape3D ...           box and diagonal wedge colliders
│   ├── BuildingMeshes   MultiMeshInstance3D
│   └── DiagonalWedges1..4  MultiMeshInstance3D   45° building halves
├── DiagonalRoad1..4  MultiMeshInstance3D   road halves of diagonal tiles
└── EdgeWalls         StaticBody3D     four invisible walls around the map
```

The blue north marker is only shown in the demo. It is not part of the exported scene.

### Using the exported map in another scene

Drag `city_map.scn` from the FileSystem dock into your scene, or from code:

```gdscript
var city: Node3D = preload("res://map_generation/exported/city_map.scn").instantiate()
add_child(city)
```

You can move or rotate the map node; `MapData` takes its transform into account.

## Coordinate system and map origin

- Godot's Y axis is up. The top of `City.png` is north, which is **-Z**. East is **+X**.
- Tile `(x, y)`: `x` counts east from 0, `y` counts south from 0. Tile `(0, 0)` is the north-west corner.
- The map root's origin is the **north-west corner** of the map. Tile `(x, y)` covers local X from `x * tile_size` to `(x + 1) * tile_size` and local Z from `y * tile_size` to `(y + 1) * tile_size`. Its centre is `((x + 0.5) * tile_size, 0, (y + 0.5) * tile_size)`.
- The ground surface is at local y = 0; roads are drawn at y = 0.01.
- In the demo the `MapGenerator` node is at the world origin, so local and world positions are the same. The exported scene always has its origin at the north-west corner; it does not keep the `MapGenerator` node's own position.

## Map metadata

Stored on the root node (`GeneratedMap`) of the live map and of every exported scene. Read it with `get_meta("<name>")`, or use `MapData`.

| Name | Type | Meaning |
|---|---|---|
| `map_format_version` | int | Version of this layout. Currently 1. |
| `map_width`, `map_height` | int | Map size in tiles |
| `map_tile_size` | float | Size of one tile in metres (4.0 by default) |
| `map_road` | `PackedByteArray` | One byte per tile, index `y * map_width + x`. 1 = the whole tile is road, 0 = building or diagonal half-tile |
| `map_diagonals` | `PackedByteArray` | One byte per tile, same index. 0 = none, 1-4 = diagonal half-tile (below) |
| `map_seed` | int | Seed used for building heights. Setting `map_seed` to this value rebuilds the same city |

### Diagonal roads

A 45° road in the PNG is a staircase of pixels. Building tiles along such a staircase are cut in half along the tile's diagonal: one half is a building wedge with its own collider, the other half is road. These half-tiles are 0 in `map_road`, so they never count as full road, and their type is in `map_diagonals`:

| Value | Name | Road half | Inside the tile (u east, v south, 0-1) |
|---|---|---|---|
| 1 | NE | north-east half | road where u > v |
| 2 | SE | south-east half | road where u + v > 1 |
| 3 | SW | south-west half | road where v > u |
| 4 | NW | north-west half | road where u + v < 1 |

Use `MapData.is_drivable(position)` to tell the two halves apart. The tiles of a diagonal road band that are fully road are 1 in `map_road`, as before.

## MapData helper (`map_data.gd`)

An optional, lightweight script. Nothing in the exported scene uses it; load it only where you need the lookups. It reads the metadata once and never rebuilds the map.

| Function | What it does |
|---|---|
| `MapData.from_node(root)` | Reads the metadata from a map root. Returns `null` and prints an error if metadata is missing, of an unsupported version or inconsistent |
| `is_inside(cell)` | Whether tile `(x, y)` is on the map |
| `is_road(cell)` | Whether the whole tile is road. `false` outside the map and for diagonal half-tiles |
| `get_diagonal(cell)` | `CORNER_*` value of the tile (0 outside the map) |
| `get_road_cells()` | Array of all full road tiles |
| `grid_to_world(cell, y = 0.0)` | Global position of a tile centre |
| `world_to_grid(position)` | Tile containing a global position. Can be outside the map: check it with `is_inside()` |
| `get_map_center()` | Global position of the map centre |
| `is_drivable(position)` | Whether a global position is on road, including the road half of diagonal tiles. `false` outside the map, on buildings and exactly on a diagonal wall. Height is ignored |

`grid_to_world`, `world_to_grid`, `get_map_center` and `is_drivable` use the root node's global transform, so a moved or rotated map works. If the root is not in the scene tree, they work in the map's local coordinates.

**`is_drivable()` tests a single point.** It does not mean a whole vehicle fits there, for example on the narrow road half of a diagonal tile. Check the corners of a vehicle, or keep a margin, if that matters.

**`get_road_cells()` builds a new array of tens of thousands of tiles on every call.** Call it once, store the result, and never call it every frame or per vehicle. The same applies to `MapGenerator.get_road_cells()`.

### Example

```gdscript
extends Node3D

var data: MapData
var road_cells: Array[Vector2i]

func _ready() -> void:
    var city: Node3D = preload("res://map_generation/exported/city_map.scn").instantiate()
    add_child(city)
    data = MapData.from_node(city)
    if data == null:
        return
    road_cells = data.get_road_cells()          # once, not every frame
    var start := data.grid_to_world(road_cells[0], 0.5)
    print("Start at ", start, ", drivable: ", data.is_drivable(start))

func is_on_road(car: Node3D) -> bool:
    return data.is_drivable(car.global_position)
```

`MapData` also works on the live map: `MapData.from_node($MapGenerator/GeneratedMap)`.

## Collision configuration

`MapGenerator` has a **Collision** group in the Inspector, with a layer and a mask for each body. All default to layer 1 and mask 1, as before, so nothing changes unless you set them.

| Body | Settings | Contains |
|---|---|---|
| `GroundBody` | `ground_collision_layer`, `ground_collision_mask` | The ground; roads have no collider of their own and sit on it |
| `Buildings` | `building_collision_layer`, `building_collision_mask` | Building boxes and diagonal wedges |
| `EdgeWalls` | `wall_collision_layer`, `wall_collision_mask` | The four invisible walls |

The values are saved into the exported scene, so set them before pressing X.

For vehicles and sensors (set in their own scenes, not here):

- A car's `collision_mask` must include every layer it should hit. With the defaults, mask 1 hits everything.
- A ground raycast or wheel ray can use a mask with only the ground layer, so it ignores buildings and walls.
- An obstacle sensor can use the building layer, and optionally the wall layer.
- Layer numbers are a team decision. They can be named in Project Settings > Layer Names > 3D Physics, which is in `project.godot` and was not changed here.

Static bodies do not need a mask to block cars; the defaults keep mask 1 for compatibility.

## Seed and determinism

- `map_seed` defaults to **1234**. The same `City.png`, seed and generator settings always give the same city: building heights and shades come from the seed, everything else from the image.
- `map_seed = 0` gives a different city every run. The seed actually used is still stored in `map_seed` metadata, so a good random city can be kept by copying that value into `map_seed`.
- Changing `tile_size`, `pixels_per_tile`, `road_width_tiles`, building heights, `max_building_tiles` or `dark_threshold` changes the city too.
- Keep `City.png`'s import settings lossless (the default) and commit `City.png.import`; a lossy import can change which tiles are road.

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
| `diagonal_corners` | `PackedByteArray`, diagonal half-tile type per tile (see Diagonal roads) |
| `used_seed` | Seed used for this map |
| `tile_image` | The map with one pixel per tile (black = building, otherwise the road colour). |
| `is_road(cell)`, `get_road_cells()` | Road lookups on the tile grid |
| `grid_to_world(cell)`, `world_to_grid(pos)` | Convert between tile `(x, y)` and 3D position |
| `get_map_center()` | Centre of the map in 3D |
| `export_png(path)` | Saves `tile_image` as a PNG |
| `export_scene(path)` | Saves the 3D map as a `.scn` / `.tscn` scene, with a backup of the previous file |

## Known limitations

- `is_drivable()` checks one point, not a whole vehicle.
- The exported scene is static. To change the map, edit `City.png` or the settings and export again.
- Every building box is its own collider node. This has not been profiled with many vehicles yet.
- The edge walls are 1 m thick and the ground collider 0.2 m. Very fast cars could pass through; this has not been tested yet.
- Each MultiMesh is culled as one object, so the whole city is always drawn.
- If both saving and restoring fail, `city_map.scn` may be damaged; the previous version is then still in `city_map.backup.scn`. A second export after that would overwrite the backup with the damaged file.
- Two PNG exports (M) within the same second overwrite each other.
