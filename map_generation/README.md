# Map generation

Builds the game's 3D city from one PNG image, `maps/City.png`, at runtime. Everything for this part lives in this folder, and it does not use any script outside it.

| File | What it does |
|---|---|
| `map_generator.gd` (`MapGenerator`) | PNG to 3D map. Black becomes box buildings, every other colour becomes road. Adds raised sidewalks, setbacks, empty open-space plots, 45° cut corners at intersections and dashed centre lines. Builds the map once, when the node enters the scene. |
| `map_demo.tscn` / `map_demo.gd` | Demo scene that shows the city with a simple camera. Open it and click Run Current Scene (Cmd+R on Mac, F6 elsewhere). |
| `map_data.gd` (`MapData`) | Optional helper that reads the road grid from an exported map (or the live map) without rebuilding it. |
| `maps/City.png` | The city map (1254 x 1254 px). |
| `exported/` | Created when you press X in the demo: `city_map.scn`, the 3D map saved as a ready-made scene, and `city_map.backup.scn`, the previous export. |

## Map rules

- Black (or very dark, or transparent) = building. Anything else = road, whatever its colour.
- The top of the image is north, which is **-Z** in Godot. A blue "N" floats past the north edge (demo only, not exported).
- The image is turned into a grid of tiles (`tile_size`, 4 m by default). The script measures the most common road width in pixels and picks `pixels_per_tile` so that roads become about `road_width_tiles` (2) tiles wide. Set `pixels_per_tile` yourself to override it.
  - A tile is road when most of the pixels sampled inside it are road. Its colour is the average road colour, shown as a light tint on the road (`show_lane_colors`).
- Buildings: the map is split into plots of `max_building_tiles` x `max_building_tiles` tiles (4 x 4 by default). Each plot is one building with one height and one colour, picked from `map_seed` (see Building heights and colours); its building tiles are merged into as few box colliders as possible. Invisible walls stop cars from leaving the map.
- Diagonal roads (45°): in a PNG they are staircases of pixels, for example a 3-pixel-wide band that shifts one pixel per row. Building tiles along such a staircase are cut in half along the diagonal: the building half becomes a wedge with a straight 45° wall and its own collider, the other half becomes road. A tile is only cut when the next tile along the same diagonal is cut too, so normal square block corners at crossings stay square. The road colour of a diagonal does not matter; white is fine.
- Sidewalks and open spaces: see the next section. Turn `enable_sidewalks` off and set `building_density` to 1 to get exactly the city of earlier versions.
- Corners and road markings: see Corners and road markings. Turn `cut_intersection_corners` and `road_markings` off to get the v8 city.
- Roads, sidewalks, open spaces and buildings are drawn with `MultiMesh`, and the map is added to the scene in one go.

## Sidewalks, setbacks and open spaces

Settings are in the Inspector under **Sidewalks and open spaces**.

| Setting | Default | Meaning |
|---|---|---|
| `enable_sidewalks` | on | Build sidewalks and keep buildings back from the road. Off = buildings stand at the road edge, as before |
| `sidewalk_width` | 2.0 m | Width of the sidewalk (at most one tile) |
| `sidewalk_height` | 0.15 m | Height of the kerb |
| `building_setback_tiles` | 1 | Tiles between a road and the nearest building (1 to 4). The sidewalk is on the road side of the first one; the rest is plain ground |
| `building_density` | 0.85 | Share of plots that get a building. The others become grass open spaces. 1 = every plot is built on |

How it works:

- **Setback tiles** are the non-road tiles within `building_setback_tiles` of a road (diagonal neighbours count). Buildings and their colliders are only placed on the remaining tiles, so they never overlap roads, sidewalks or setbacks.
- **Sufficient space:** a block (a group of touching non-road tiles) only gets a setback and sidewalks if some of it is further from the road than the setback, so a building still fits. Smaller blocks, such as thin strips between lanes, are left exactly as before (building to the road edge, no sidewalk).
- **Sidewalks** lie on setback tiles only, never on road tiles, so the drivable road area is unchanged. Each straight run of road edge is one long box; outer block corners get a small square.
- **Diagonal roads** keep their 45° road edge. The sidewalk follows it as a 45° strip, and the buildings behind the setback get 45° wedge walls, detected the same way as the road diagonals.
- **Open spaces:** each plot (`max_building_tiles` x `max_building_tiles` tiles) is left empty with probability `1 - building_density`. Its building tiles become flat grass with no collider. The choice comes from `map_seed`, but from its own random numbers, so building heights are the same as in earlier versions for the same seed.
- Sidewalks have their own collider body, `Sidewalks`, so cars bump the kerb; see Collision configuration.
- The sidewalk is a distinct light concrete material; open spaces use a green grass material; the setback strip shows the grey ground.


## Corners and road markings

Settings are in the Inspector under **Corners and road markings**.

| Setting | Default | Meaning |
|---|---|---|
| `cut_intersection_corners` | on | Cut sharp block corners at intersections and bends at 45° |
| `corner_cut_tiles` | 2 | Size of a cut in tiles, measured along each road edge (1 to 4) |
| `road_markings` | on | Dashed white centre lines on straight roads |

How it works:

- **Sharp corners:** a block corner tile is a non-road tile with road on two neighbouring sides (for example east and south) and on the diagonal between them, and no road on the other two sides. That is a block corner at an intersection, T-junction or bend. Corners that are already part of a diagonal road are left as they are.
- **Turning space:** the tiles within `corner_cut_tiles` of the corner become extra road surface. The outer row is cut in half at 45°, using the same half-tile types and wedge geometry as diagonal roads; the tiles in front of it become whole turning tiles. A corner is only cut where the whole cut and the row behind it fit inside the block, so small blocks and thin strips between lanes stay as they were. On City.png about 770 corners are cut.
- **No obstacles in the turning space:** no building, building collider, sidewalk or kerb is placed on it. The sidewalk follows the cut as a 45° strip, and with a setback the buildings behind it get 45° walls, so the kerb and walls are pushed back from the corner.
- **Colliders match the meshes:** every building box and wedge has a collider with exactly the same shape and position as what is drawn, including the new 45° walls. This was checked piece by piece in Godot (5,325 pieces on City.png). The turning space itself is flat road on the ground collider.
- **Road network unchanged:** `road`, `map_road`, `map_diagonals`, `tile_image`, `is_road()` and `get_road_cells()` are exactly as before, so traffic code that follows the road grid sees the same roads and lanes. The turning space is stored separately, in `turn_areas` and the `map_turn_areas` metadata, and `MapData.is_drivable()` counts it as drivable.
- **Road markings:** where a straight road is 2 to 3 x `road_width_tiles` tiles wide and the tiles on both sides along the road have exactly the same width, a white dash is painted on its centre line every second tile. Intersections, the tile next to them, road ends, bends and diagonal roads stay unmarked. The dashes are flat paint (no collider, no shadow) on one MultiMesh. Lane colours from the PNG are still shown underneath.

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
├── TurnAreas         MultiMeshInstance3D   whole turning tiles at cut corners
├── TurnAreaEdges1..4 MultiMeshInstance3D   road halves of the 45° corner cuts
├── RoadMarkings      MultiMeshInstance3D   dashed centre lines
├── Sidewalks         StaticBody3D     raised sidewalks (only when enable_sidewalks is on)
│   ├── CollisionShape3D ...           box and 45° strip colliders
│   ├── SidewalkMeshes      MultiMeshInstance3D   straight runs and corner squares
│   └── DiagonalSidewalks1..4  MultiMeshInstance3D   45° strips along diagonal roads
├── Buildings         StaticBody3D     one box collider per building block
│   ├── CollisionShape3D ...           box and diagonal wedge colliders
│   ├── BuildingMeshes   MultiMeshInstance3D
│   └── DiagonalWedges1..4  MultiMeshInstance3D   45° building halves
├── OpenSpaces        MultiMeshInstance3D   grass on empty plots (no collider)
├── DiagonalRoad1..4  MultiMeshInstance3D   road halves of diagonal tiles
├── OpenSpaceWedges1..4  MultiMeshInstance3D   grass halves of diagonal tiles in empty plots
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
- The ground surface is at local y = 0; roads and turning space are drawn at y = 0.01, road markings at y = 0.02, open-space grass at y = 0.005, and sidewalks rise from 0 to `sidewalk_height` (0.15 m).
- In the demo the `MapGenerator` node is at the world origin, so local and world positions are the same. The exported scene always has its origin at the north-west corner; it does not keep the `MapGenerator` node's own position.

## Map metadata

Stored on the root node (`GeneratedMap`) of the live map and of every exported scene. Read it with `get_meta("<name>")`, or use `MapData`.

| Name | Type | Meaning |
|---|---|---|
| `map_format_version` | int | Version of this layout. Currently 1. |
| `map_width`, `map_height` | int | Map size in tiles |
| `map_tile_size` | float | Size of one tile in metres (4.0 by default) |
| `map_road` | `PackedByteArray` | One byte per tile, index `y * map_width + x`. 1 = the whole tile is road, 0 = building, sidewalk/setback, open space or diagonal half-tile |
| `map_diagonals` | `PackedByteArray` | One byte per tile, same index. 0 = none, 1-4 = diagonal half-tile (below) |
| `map_turn_areas` | `PackedByteArray` | One byte per tile, same index. Turning space at cut corners: 0 = none, 1-4 = the road half of the tile, as in `map_diagonals`, 5 = the whole tile. These tiles are 0 in `map_road`. Optional: older exports do not have it |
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
| `is_turn_area(cell)` | Whether the tile is turning space at a cut corner (whole or half). These tiles are never `is_road()` |
| `get_road_cells()` | Array of all full road tiles |
| `grid_to_world(cell, y = 0.0)` | Global position of a tile centre |
| `world_to_grid(position)` | Tile containing a global position. Can be outside the map: check it with `is_inside()` |
| `get_map_center()` | Global position of the map centre |
| `is_drivable(position)` | Whether a global position is on road, including the road half of diagonal tiles and the turning space of cut corners. `false` outside the map, on buildings and exactly on a diagonal wall. Height is ignored |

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

## Building heights and colours

Settings are in the Inspector under **Buildings**.

| Setting | Default | Meaning |
|---|---|---|
| `building_min_height` | 4 m | Lowest building height |
| `building_max_height` | 14 m | Highest building height. If it is set below the minimum, the two are swapped and a warning is printed |
| `max_building_tiles` | 4 | Plot size in tiles; each plot is one building |
| `building_palette` | 6 colours | Colours a building can get, below. Edit, add or remove colours in the Inspector. An empty list gives every building the old grey (`BUILDING_COLOR`) |

Default palette:

| Colour | Value (sRGB) |
|---|---|
| Cream | `Color(0.94, 0.9, 0.8)` |
| Grey | `Color(0.6, 0.6, 0.6)` |
| Beige | `Color(0.82, 0.74, 0.6)` |
| Brick red | `Color(0.56, 0.25, 0.19)` |
| Brown | `Color(0.45, 0.32, 0.22)` |
| Light yellow | `Color(0.96, 0.9, 0.6)` |

- Each plot gets a random height between the two limits and a random palette colour, both from `map_seed`. Every part of that building uses the same colour: all its boxes and its 45° diagonal wedge walls.
- The colour takes the random number that the old shade used, so with the default height limits a seed gives exactly the same heights as earlier versions; only the colours are new.
- Colours are per-instance colours on the existing MultiMeshes (one shared material), so there is no extra draw call or material per colour, and colliders are unchanged.
- Neighbouring plots can get the same colour by chance (about one in six).

## Collision configuration

`MapGenerator` has a **Collision** group in the Inspector, with a layer and a mask for each body. All default to layer 1 and mask 1, as before, so nothing changes unless you set them.

| Body | Settings | Contains |
|---|---|---|
| `GroundBody` | `ground_collision_layer`, `ground_collision_mask` | The ground; roads have no collider of their own and sit on it |
| `Buildings` | `building_collision_layer`, `building_collision_mask` | Building boxes and diagonal wedges |
| `EdgeWalls` | `wall_collision_layer`, `wall_collision_mask` | The four invisible walls |
| `Sidewalks` | `sidewalk_collision_layer`, `sidewalk_collision_mask` | Raised sidewalk boxes and 45° strips |

The values are saved into the exported scene, so set them before pressing X.

For vehicles and sensors (set in their own scenes, not here):

- A car's `collision_mask` must include every layer it should hit. With the defaults, mask 1 hits everything.
- A ground raycast or wheel ray can use a mask with only the ground layer, so it ignores buildings and walls.
- An obstacle sensor can use the building layer, and optionally the wall layer.
- Layer numbers are a team decision. They can be named in Project Settings > Layer Names > 3D Physics, which is in `project.godot` and was not changed here.

Static bodies do not need a mask to block cars; the defaults keep mask 1 for compatibility.

## Seed and determinism

- `map_seed` defaults to **1234**. The same `City.png`, seed and generator settings always give the same city: building heights, building colours and empty plots come from the seed, everything else from the image.
- `map_seed = 0` gives a different city every run. The seed actually used is still stored in `map_seed` metadata, so a good random city can be kept by copying that value into `map_seed`.
- Changing `tile_size`, `pixels_per_tile`, `road_width_tiles`, building heights, `max_building_tiles`, `building_palette`, `dark_threshold` or the sidewalk and density settings changes the city too. Changing only the palette colours (not how many there are) keeps the same layout and heights and swaps the colours.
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
| `setback_tiles` | `PackedByteArray`, 1 = setback tile between road and buildings (holds the sidewalk) |
| `building_tiles` | `PackedByteArray`, 1 = a building may stand on this tile (it may still be an empty plot) |
| `sidewalk_piece_count`, `open_plot_count` | Number of sidewalk pieces and of empty plots (shown in the demo) |
| `turn_areas` | `PackedByteArray`, turning space at cut corners: 0 = none, 1-4 = road half, `TURN_FULL` (5) = whole tile |
| `cut_corner_count`, `marking_dash_count` | Number of cut corners and of centre-line dashes (shown in the demo) |
| `used_seed` | Seed used for this map |
| `tile_image` | The map with one pixel per tile (black = building, otherwise the road colour). |
| `is_road(cell)`, `get_road_cells()` | Road lookups on the tile grid |
| `grid_to_world(cell)`, `world_to_grid(pos)` | Convert between tile `(x, y)` and 3D position |
| `get_map_center()` | Centre of the map in 3D |
| `export_png(path)` | Saves `tile_image` as a PNG |
| `export_scene(path)` | Saves the 3D map as a `.scn` / `.tscn` scene, with a backup of the previous file |

## Known limitations

- Sidewalks, setbacks and open spaces are not in the map metadata, so `MapData` cannot tell them apart from buildings (they are all 0 in `map_road`). `is_drivable()` counts only road and turning space.
- Corner cuts are straight 45° cuts on the tile grid, not curves. Traffic code that only uses the road grid does not use the turning space; racing cars can.
- Centre lines are only drawn on axis-aligned straight roads; there are no stop lines, arrows or markings on diagonal roads or in intersections.
- The setback works in whole tiles. With the demo's `tile_size` of 8 m, one setback tile is 8 m: a 2 m sidewalk plus 6 m of ground.
- Where a diagonal sidewalk meets a straight one, the pieces simply overlap; there is no rounded kerb.
- Sidewalks are not split for driveways or crossings; a car that leaves the road meets a 0.15 m kerb.
- Each sidewalk piece is its own collider (about 3,700 on City.png), and each 45° wedge too (about 5,300 building colliders in all). Building the map takes longer than before: about 1.7 s for City.png in a headless test, against about 1.1 s without corner cuts and markings.

- `is_drivable()` checks one point, not a whole vehicle.
- The exported scene is static. To change the map, edit `City.png` or the settings and export again.
- Every building box is its own collider node. This has not been profiled with many vehicles yet.
- The edge walls are 1 m thick and the ground collider 0.2 m. Very fast cars could pass through; this has not been tested yet.
- Each MultiMesh is culled as one object, so the whole city is always drawn.
- If both saving and restoring fail, `city_map.scn` may be damaged; the previous version is then still in `city_map.backup.scn`. A second export after that would overwrite the backup with the damaged file.
- Two PNG exports (M) within the same second overwrite each other.
