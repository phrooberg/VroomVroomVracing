class_name MapGenerator
extends Node3D
## Builds a simple 3D city from a PNG image at runtime.
##
## Rules:
##   - black (or very dark / transparent) = building
##   - anything else = road (white or any colour, e.g. traffic lane colours)
## Roads get raised sidewalks and a setback before the buildings, and some
## plots are left empty as grass open spaces (see "Sidewalks and open spaces").
## The top of the image is north, which is -Z in Godot.
##
## The game uses one city map (maps/City.png, 1254 x 1254 px). It is scaled
## down automatically so that a road becomes about road_width_tiles tiles wide.
##
## Usage: put this node in a scene with City.png in "Map Texture" and run.
## The map is built once, in _ready(). Other code reads it through the grid
## helpers below (is_road, grid_to_world, world_to_grid, ...).
## This script does not depend on any other script in the project.
##
## The map can be exported as a standalone scene with export_scene(). The road
## grid is stored as metadata on the scene root; map_data.gd (MapData) reads it.

signal map_generated

## The city map PNG. When left empty, CITY_MAP_PATH is used.
@export var map_texture: Texture2D
## Size of one tile in metres.
@export var tile_size := 4.0
## How many image pixels make one tile. 0 = automatic: roads become about
## road_width_tiles wide (about 7 for City.png).
@export var pixels_per_tile := 0
## Road width (in tiles) to aim for when pixels_per_tile is automatic.
@export var road_width_tiles := 2
## Tint road tiles with their colour from the PNG (for example traffic lane colours).
@export var show_lane_colors := true
## Pixels whose brightest channel is at or below this count as black (building).
@export_range(0.0, 1.0) var dark_threshold := 0.1
## Seed for building heights and colours. The same image, seed and settings
## always give the same city. 0 = a different city every run.
@export var map_seed := 1234

@export_group("Buildings")
## Lowest building height in metres. Each building plot gets a random height
## between building_min_height and building_max_height (from map_seed).
@export_range(0.5, 200.0, 0.5, "or_greater", "suffix:m") var building_min_height := 4.0
## Highest building height in metres. If it is below building_min_height, the
## two values are swapped.
@export_range(0.5, 200.0, 0.5, "or_greater", "suffix:m") var building_max_height := 14.0
## The map is split into plots of this many tiles per side; each plot is one building.
@export var max_building_tiles := 4
## Building colours. Each building plot gets one of them at random (from
## map_seed), used on all of its boxes and diagonal walls. Edit, add or remove
## colours freely; an empty list gives every building the old grey colour.
@export var building_palette := PackedColorArray(DEFAULT_BUILDING_PALETTE)

@export_group("Collision")
## Physics layers of the ground collider (the surface cars drive on, roads included).
@export_flags_3d_physics var ground_collision_layer := 1
@export_flags_3d_physics var ground_collision_mask := 1
## Physics layers of the building and diagonal wedge colliders.
@export_flags_3d_physics var building_collision_layer := 1
@export_flags_3d_physics var building_collision_mask := 1
## Physics layers of the invisible walls around the map.
@export_flags_3d_physics var wall_collision_layer := 1
@export_flags_3d_physics var wall_collision_mask := 1
## Physics layers of the raised sidewalks (kerbs).
@export_flags_3d_physics var sidewalk_collision_layer := 1
@export_flags_3d_physics var sidewalk_collision_mask := 1

@export_group("Sidewalks and open spaces")
## Build sidewalks and leave a setback between roads and buildings. Off = the
## buildings stand right at the road edge, as in earlier versions.
@export var enable_sidewalks := true
## Width of a sidewalk in metres (at most one tile). The rest of the first
## tile next to the road is left as open ground (the setback).
@export var sidewalk_width := 2.0
## Height of the sidewalk kerb in metres.
@export var sidewalk_height := 0.15
## How many tiles lie between a road and the nearest building. The sidewalk is
## on the road side of the first of these tiles. Blocks too small to keep a
## building behind this setback get no sidewalk and are left as they were.
@export_range(1, 4) var building_setback_tiles := 1
## Share of building plots that get a building (0 to 1). The other plots are
## left empty as grass open spaces. 1 = every plot is built on.
@export_range(0.0, 1.0) var building_density := 0.85

@export_group("Corners and road markings")
## Cut the sharp block corners where roads meet (intersections and bends) at
## 45°, giving cars more room to turn. The cut-off area is extra road surface;
## the road grid itself (road, map_road) is not changed.
@export var cut_intersection_corners := true
## Size of a corner cut in tiles, measured along each road edge (1 to 4).
## A corner is only cut when the block is big enough around it.
@export_range(1, 4) var corner_cut_tiles := 2
## Paint dashed white centre lines on straight roads (not on intersections or
## diagonal roads).
@export var road_markings := true

const CITY_MAP_PATH := "res://map_generation/maps/City.png"
## Version of the metadata stored on the GeneratedMap node (see README).
const MAP_DATA_VERSION := 1
const ROAD_COLOR := Color(0.22, 0.22, 0.24)
const GROUND_COLOR := Color(0.45, 0.45, 0.42)
## Used for every building when building_palette is empty.
const BUILDING_COLOR := Color(0.62, 0.6, 0.57)
## Default building_palette: cream, grey, beige, brick red, brown, light yellow.
const DEFAULT_BUILDING_PALETTE := [
	Color(0.94, 0.9, 0.8),    # cream
	Color(0.6, 0.6, 0.6),     # grey
	Color(0.82, 0.74, 0.6),   # beige
	Color(0.56, 0.25, 0.19),  # brick red
	Color(0.45, 0.32, 0.22),  # brown
	Color(0.96, 0.9, 0.6),    # light yellow
]
const SIDEWALK_COLOR := Color(0.74, 0.72, 0.68)
const GRASS_COLOR := Color(0.36, 0.5, 0.3)
const CORNER_NONE := 0
const CORNER_NE := 1  # building tile with road to the north and east
const CORNER_SE := 2
const CORNER_SW := 3
const CORNER_NW := 4
## turn_areas value for a tile that is fully turning space (1-4 = CORNER_* half).
const TURN_FULL := 5
const MARKING_COLOR := Color(0.92, 0.92, 0.88)

## Size of the map in tiles.
var width := 0
var height := 0
## 1 = road, 0 = building. Index with y * width + x.
var road := PackedByteArray()
## The image the map was built from (full size).
var source_image: Image
## The map with one pixel per tile: black = building, otherwise the road colour.
## Save it with tile_image.save_png(path) to use the same grid somewhere else.
var tile_image: Image
## Pixels per tile used for the map.
var used_pixels_per_tile := 1
## CORNER_* per tile: building tiles cut in half by a diagonal road. Index y * width + x.
var diagonal_corners := PackedByteArray()
## The seed actually used for the current map (useful when map_seed is 0).
var used_seed := 0
## 1 = setback tile between a road and the buildings (holds the sidewalk),
## 0 = anything else. Index y * width + x. All 0 when sidewalks are off.
var setback_tiles := PackedByteArray()
## 1 = a building may stand on this tile (not road, not setback). Index y * width + x.
var building_tiles := PackedByteArray()
## Number of sidewalk pieces (straight runs, corners and diagonal strips).
var sidewalk_piece_count := 0
## Number of plots left empty as open space.
var open_plot_count := 0
## Extra road surface at cut block corners, per tile (index y * width + x):
## 0 = none, 1-4 = CORNER_* half-tile (the road half is turning space),
## TURN_FULL = the whole tile. These tiles are not road in `road`.
var turn_areas := PackedByteArray()
## Number of block corners that were cut.
var cut_corner_count := 0
## Number of dashes in the centre-line markings.
var marking_dash_count := 0

# Road plus full turning tiles: the surface that sidewalks and setbacks follow.
var _drive := PackedByteArray()
# diagonal_corners plus the half-tiles of corner cuts.
var _edges := PackedByteArray()

var _built: Node3D


func _ready() -> void:
	if map_texture == null:
		map_texture = load(CITY_MAP_PATH) as Texture2D
	if map_texture == null:
		push_error("MapGenerator: could not load the city map '%s'" % CITY_MAP_PATH)
		return
	_build(map_texture.get_image())


# --- Public API -------------------------------------------------------------

func is_inside(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < width and cell.y < height


func is_road(cell: Vector2i) -> bool:
	return is_inside(cell) and road[cell.y * width + cell.x] == 1


func get_road_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for y in height:
		for x in width:
			if road[y * width + x] == 1:
				cells.append(Vector2i(x, y))
	return cells


## Centre of a tile in global coordinates.
func grid_to_world(cell: Vector2i, y := 0.0) -> Vector3:
	var local := Vector3((cell.x + 0.5) * tile_size, y, (cell.y + 0.5) * tile_size)
	return global_transform * local if is_inside_tree() else local


## Tile that contains a global position.
func world_to_grid(pos: Vector3) -> Vector2i:
	var local := global_transform.affine_inverse() * pos if is_inside_tree() else pos
	return Vector2i(floori(local.x / tile_size), floori(local.z / tile_size))


func get_map_center() -> Vector3:
	var local := Vector3(width * tile_size * 0.5, 0.0, height * tile_size * 0.5)
	return global_transform * local if is_inside_tree() else local


## Saves the tile map (one pixel per tile) as a PNG. Returns the error code.
func export_png(path: String) -> Error:
	if tile_image == null:
		push_error("MapGenerator: no map to export")
		return ERR_UNCONFIGURED
	return tile_image.save_png(path)


## Path of the single backup kept next to an exported scene,
## for example city_map.scn -> city_map.backup.scn.
static func get_backup_path(path: String) -> String:
	return "%s.backup.%s" % [path.get_basename(), path.get_extension()]


## Saves the built 3D map (ground, roads, buildings, diagonal wedges, all
## colliders and edge walls) as a Godot scene, .scn (binary) or .tscn (text).
## Meshes, MultiMeshes, materials, collision shapes and the road grid metadata
## are stored inside the file, so the scene works on its own, without this
## script, map_data.gd or the PNG. The north marker is not exported.
##
## An existing file at `path` is first copied to get_backup_path(path)
## (one backup, replaced each time). If saving fails, the previous file is
## restored from that backup. Returns OK or the first error.
func export_scene(path: String) -> Error:
	if _built == null:
		push_error("MapGenerator: no map to export")
		return ERR_UNCONFIGURED
	var ext := path.get_extension().to_lower()
	if ext != "scn" and ext != "tscn":
		push_error("MapGenerator: export path must end in .scn or .tscn: '%s'" % path)
		return ERR_INVALID_PARAMETER

	var dir := path.get_base_dir()
	var err := DirAccess.make_dir_recursive_absolute(dir)
	if err != OK and not DirAccess.dir_exists_absolute(dir):
		return _export_error("could not create folder '%s'" % dir, err)

	# Only nodes owned by the root are saved by PackedScene.
	for node in _built.find_children("*", "", true, false):
		node.owner = _built
	var scene := PackedScene.new()
	err = scene.pack(_built)
	if err != OK:
		return _export_error("could not pack the map into a scene", err)

	var backup := get_backup_path(path)
	var had_previous := FileAccess.file_exists(path)
	if had_previous:
		err = DirAccess.copy_absolute(path, backup)
		if err != OK:
			return _export_error("could not back up '%s' to '%s'; the old file was left unchanged" % [path, backup], err)

	err = ResourceSaver.save(scene, path)
	if err != OK:
		var message := "could not save '%s'" % path
		if had_previous:
			var restore_err := DirAccess.copy_absolute(backup, path)
			if restore_err == OK:
				message += "; the previous version was restored from the backup"
			else:
				message += "; copying the backup back also failed (%s). If '%s' is damaged, the previous version is in '%s'" % [error_string(restore_err), path.get_file(), backup]
		return _export_error(message, err)
	return OK


func _export_error(message: String, err: Error) -> Error:
	push_error("MapGenerator: export failed: %s (%s)" % [message, error_string(err)])
	return err


# --- Building the scene -----------------------------------------------------

func _build(img: Image) -> void:
	img = img.duplicate()
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	source_image = img
	used_pixels_per_tile = pixels_per_tile if pixels_per_tile > 0 else estimate_pixels_per_tile(img)
	tile_image = _make_tile_image(img, used_pixels_per_tile)
	width = tile_image.get_width()
	height = tile_image.get_height()

	road.resize(width * height)
	for y in height:
		for x in width:
			road[y * width + x] = 0 if tile_image.get_pixel(x, y) == Color.BLACK else 1

	_built = Node3D.new()
	_built.name = "GeneratedMap"

	var rng := RandomNumberGenerator.new()
	if map_seed != 0:
		rng.seed = map_seed
	else:
		rng.randomize()
	used_seed = rng.seed

	diagonal_corners = _find_diagonal_corners(road)
	turn_areas = _find_turn_areas()
	_drive.resize(width * height)
	_edges = diagonal_corners.duplicate()
	for i in width * height:
		_drive[i] = 1 if road[i] == 1 or turn_areas[i] == TURN_FULL else 0
		if turn_areas[i] != CORNER_NONE and turn_areas[i] != TURN_FULL:
			_edges[i] = turn_areas[i]
	setback_tiles = _find_setback_tiles()
	building_tiles.resize(width * height)
	for i in width * height:
		building_tiles[i] = 1 if _drive[i] == 0 and setback_tiles[i] == 0 else 0

	_build_ground()
	_build_roads()
	_build_turn_areas()
	_build_road_markings()
	_build_sidewalks()
	_build_buildings(rng)
	_build_walls()
	_store_metadata()
	# Added to the scene last: adding thousands of colliders to a body that is
	# already in the scene is much slower than adding the finished map at once.
	add_child(_built)
	# The north marker is a child of this node, not of GeneratedMap, so it shows
	# in the demo but is not part of an exported scene.
	_build_north_marker()
	map_generated.emit()


## Stores the road grid on the GeneratedMap node, so it is saved with an
## exported scene. map_data.gd reads these values; the README lists them.
func _store_metadata() -> void:
	_built.set_meta("map_format_version", MAP_DATA_VERSION)
	_built.set_meta("map_width", width)
	_built.set_meta("map_height", height)
	_built.set_meta("map_tile_size", tile_size)
	_built.set_meta("map_road", road.duplicate())
	_built.set_meta("map_diagonals", diagonal_corners.duplicate())
	_built.set_meta("map_turn_areas", turn_areas.duplicate())
	_built.set_meta("map_seed", used_seed)


func _is_building_color(c: Color) -> bool:
	return c.a < 0.5 or maxf(c.r, maxf(c.g, c.b)) <= dark_threshold


## Finds the most common road width in pixels and returns how many pixels
## should make one tile so roads end up road_width_tiles wide.
func estimate_pixels_per_tile(img: Image) -> int:
	var w := img.get_width()
	var h := img.get_height()
	var data := img.get_data()
	var limit := int(dark_threshold * 255.0)
	var counts := {}
	# Look at about 200 rows and 200 columns; that is plenty to find the width.
	for pass_i in 2:
		var lines := h if pass_i == 0 else w
		var length := w if pass_i == 0 else h
		var step := maxi(1, floori(lines / 200.0))
		for line in range(0, lines, step):
			var run := 0
			for i in length + 1:
				var on_road := false
				if i < length:
					var idx := ((line * w + i) if pass_i == 0 else (i * w + line)) * 4
					on_road = data[idx + 3] >= 128 and maxi(data[idx], maxi(data[idx + 1], data[idx + 2])) > limit
				if on_road:
					run += 1
				elif run > 0:
					counts[run] = counts.get(run, 0) + 1
					run = 0
	var best_run := 1
	var best_count := 0
	for run in counts:
		if counts[run] > best_count:
			best_count = counts[run]
			best_run = run
	# Round down: a road slightly wider than planned is better than one that gets too narrow.
	return maxi(1, floori(float(best_run) / maxi(1, road_width_tiles)))


## Shrinks the image so one pixel = one tile. A tile is road when most of the
## pixels sampled inside it are road; its colour is the average road colour.
func _make_tile_image(img: Image, ppt: int) -> Image:
	if ppt <= 1:
		var copy := img.duplicate() as Image
		for y in copy.get_height():
			for x in copy.get_width():
				var c := copy.get_pixel(x, y)
				copy.set_pixel(x, y, Color.BLACK if _is_building_color(c) else Color(c.r, c.g, c.b))
		return copy

	var tw := ceili(float(img.get_width()) / ppt)
	var th := ceili(float(img.get_height()) / ppt)
	var out := Image.create(tw, th, false, Image.FORMAT_RGBA8)
	var samples := mini(ppt, 3)  # 3 x 3 samples per tile is enough and fast.
	for ty in th:
		for tx in tw:
			var road_count := 0
			var sum := Color(0, 0, 0, 0)
			for sy in samples:
				for sx in samples:
					var px := mini(tx * ppt + int((sx + 0.5) * ppt / samples), img.get_width() - 1)
					var py := mini(ty * ppt + int((sy + 0.5) * ppt / samples), img.get_height() - 1)
					var c := img.get_pixel(px, py)
					if not _is_building_color(c):
						road_count += 1
						sum += c
			if road_count * 2 > samples * samples:
				out.set_pixel(tx, ty, Color(sum.r / road_count, sum.g / road_count, sum.b / road_count))
			else:
				out.set_pixel(tx, ty, Color.BLACK)
	return out


func _make_material(color: Color, use_vertex_color := false) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.vertex_color_use_as_albedo = use_vertex_color
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.9
	return mat


func _add_box_collider(body: StaticBody3D, center: Vector3, size: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position = center
	body.add_child(col)


func _build_ground() -> void:
	var size := Vector3(width * tile_size, 0.2, height * tile_size)
	var center := Vector3(size.x * 0.5, -0.1, size.z * 0.5)

	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = _make_material(GROUND_COLOR)
	var mi := MeshInstance3D.new()
	mi.name = "Ground"
	mi.mesh = mesh
	mi.position = center
	_built.add_child(mi)

	var body := StaticBody3D.new()
	body.name = "GroundBody"
	body.collision_layer = ground_collision_layer
	body.collision_mask = ground_collision_mask
	_built.add_child(body)
	_add_box_collider(body, center, size)


func _build_roads() -> void:
	var count := 0
	for v in road:
		count += v

	var plane := PlaneMesh.new()
	plane.size = Vector2(tile_size, tile_size)
	plane.material = _make_material(Color.WHITE, true)

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = plane
	mm.instance_count = count

	var i := 0
	for y in height:
		for x in width:
			if road[y * width + x] == 0:
				continue
			var pos := Vector3((x + 0.5) * tile_size, 0.01, (y + 0.5) * tile_size)
			mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, pos))
			mm.set_instance_color(i, _road_tile_color(x, y))
			i += 1

	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Roads"
	mmi.multimesh = mm
	_built.add_child(mmi)


## Raised sidewalks on the setback tiles, along every road edge: one long box
## per straight run of tiles, a small square at outer block corners, and a 45°
## strip on the building half of each diagonal road tile. All pieces of one
## shape share one MultiMesh, and they collide on the Sidewalks body, so cars
## bump into the kerb. Nothing is built outside the setback tiles, so the
## sidewalks never cover road.
func _build_sidewalks() -> void:
	sidewalk_piece_count = 0
	if not enable_sidewalks:
		return
	var w := clampf(sidewalk_width, 0.1, tile_size)
	var h := maxf(0.01, sidewalk_height)

	# Straight pieces as rectangles in metres (x east, y = z south).
	var rects: Array[Rect2] = []
	var t := tile_size
	# North and south road edges: runs along x.
	for side in [Vector2i(0, -1), Vector2i(0, 1)]:
		for y in height:
			var x := 0
			while x < width:
				if not _needs_strip(x, y, side):
					x += 1
					continue
				var run := 1
				while x + run < width and _needs_strip(x + run, y, side):
					run += 1
				var z0 := y * t if side.y < 0 else (y + 1) * t - w
				rects.append(Rect2(x * t, z0, run * t, w))
				x += run
	# West and east road edges: runs along y.
	for side in [Vector2i(-1, 0), Vector2i(1, 0)]:
		for x in width:
			var y := 0
			while y < height:
				if not _needs_strip(x, y, side):
					y += 1
					continue
				var run := 1
				while y + run < height and _needs_strip(x, y + run, side):
					run += 1
				var x0 := x * t if side.x < 0 else (x + 1) * t - w
				rects.append(Rect2(x0, y * t, w, run * t))
				y += run
	# Outer block corners: the road only touches the tile's corner. Skipped next
	# to a diagonal road tile, whose 45° strip already reaches that corner.
	for y in height:
		for x in width:
			var idx := y * width + x
			if setback_tiles[idx] == 0 or _edges[idx] != CORNER_NONE:
				continue
			for dy in [-1, 1]:
				for dx in [-1, 1]:
					var a := Vector2i(x + dx, y)
					var b := Vector2i(x, y + dy)
					if not _is_drive(Vector2i(x + dx, y + dy)) or _is_drive(a) or _is_drive(b):
						continue
					if _diagonal_at(a) != CORNER_NONE or _diagonal_at(b) != CORNER_NONE:
						continue
					var x0 := x * t if dx < 0 else (x + 1) * t - w
					var z0 := y * t if dy < 0 else (y + 1) * t - w
					rects.append(Rect2(x0, z0, w, w))

	var body := StaticBody3D.new()
	body.name = "Sidewalks"
	body.collision_layer = sidewalk_collision_layer
	body.collision_mask = sidewalk_collision_mask
	_built.add_child(body)
	var mat := _make_material(SIDEWALK_COLOR)
	mat.roughness = 0.8

	var box := BoxMesh.new()
	box.size = Vector3.ONE
	box.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = box
	mm.instance_count = rects.size()
	for i in rects.size():
		var r := rects[i]
		var size := Vector3(r.size.x, h, r.size.y)
		var center := Vector3(r.position.x + r.size.x * 0.5, h * 0.5, r.position.y + r.size.y * 0.5)
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(size), center))
		_add_box_collider(body, center, size)
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "SidewalkMeshes"
	mmi.multimesh = mm
	body.add_child(mmi)
	sidewalk_piece_count = rects.size()

	# 45° strips on diagonal road tiles: a band of width w along the cut, on
	# the half that is not road. Each band is a parallelogram that reaches a
	# little into the next setback tiles, so the bands of one diagonal join up
	# into a straight strip without notches.
	# Right-angle corner of the non-road half for each type.
	var inner := {CORNER_NE: Vector2(0, 1), CORNER_SE: Vector2(0, 0),
			CORNER_SW: Vector2(1, 0), CORNER_NW: Vector2(1, 1)}
	var cells := _cells_by_corner(_edges)
	for type in [CORNER_NE, CORNER_SE, CORNER_SW, CORNER_NW]:
		var list: Array[Vector2i] = []
		for c in cells[type]:
			if setback_tiles[c.y * width + c.x] == 1:
				list.append(c)
		if list.is_empty():
			continue
		var c_in: Vector2 = inner[type]
		# The cut runs between the two other tile corners of the half.
		var ends: Array[Vector2] = []
		for v in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
			if v != c_in and v != Vector2.ONE - c_in:
				ends.append(v)
		# Offset across the cut, in tile units, at most up to the far corner.
		var across := c_in - (ends[0] + ends[1]) * 0.5
		var offset := across.normalized() * minf(w / t, across.length())
		var poly := PackedVector2Array([ends[0], ends[1], ends[1] + offset, ends[0] + offset])
		var strip_mm := MultiMesh.new()
		strip_mm.transform_format = MultiMesh.TRANSFORM_3D
		strip_mm.mesh = _make_wedge_mesh(poly, mat)
		strip_mm.instance_count = list.size()
		for i in list.size():
			var corner := Vector3(list[i].x * t, 0.0, list[i].y * t)
			strip_mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(t, h, t)), corner))
			_add_prism_collider(body, corner, poly, h)
		var strip_mi := MultiMeshInstance3D.new()
		strip_mi.name = "DiagonalSidewalks%d" % type
		strip_mi.multimesh = strip_mm
		body.add_child(strip_mi)
		sidewalk_piece_count += list.size()


## True when setback tile (x, y) needs a straight sidewalk on its side facing
## `side` (a road tile next to it). Diagonal road tiles get a 45° strip instead.
func _needs_strip(x: int, y: int, side: Vector2i) -> bool:
	var idx := y * width + x
	return setback_tiles[idx] == 1 and _edges[idx] == CORNER_NONE \
			and _is_drive(Vector2i(x, y) + side)


## Diagonal half-tile type (road diagonal or corner cut) of a tile.
func _diagonal_at(cell: Vector2i) -> int:
	return _edges[cell.y * width + cell.x] if is_inside(cell) else CORNER_NONE


## Road or full turning tile. Outside the map is not.
func _is_drive(cell: Vector2i) -> bool:
	return is_inside(cell) and _drive[cell.y * width + cell.x] == 1


## Finds sharp block corners where roads meet and marks the tiles to cut away.
## A corner tile is a non-road tile with road on two neighbouring sides (for
## example east and south) and on the diagonal between them, and no road on the
## other two sides: the corner of a block at an intersection or a bend.
## The tiles within corner_cut_tiles of it, counted along both road edges,
## become turning space: the outer row is cut in half at 45° like a diagonal
## road (the same CORNER_* half-tiles and wedges), the tiles in front of it
## become whole turning tiles. A corner is only cut when all of those tiles and
## the row behind them belong to the block, so small blocks, thin strips and the
## existing diagonal roads are left alone. Returns 0, CORNER_* or TURN_FULL per tile.
func _find_turn_areas() -> PackedByteArray:
	var turn := PackedByteArray()
	turn.resize(width * height)
	cut_corner_count = 0
	if not cut_intersection_corners:
		return turn
	var k := clampi(corner_cut_tiles, 1, 4)
	# Direction of the two roads (x and y part) -> type of the cut half-tiles.
	var types := {Vector2i(1, -1): CORNER_NE, Vector2i(1, 1): CORNER_SE,
			Vector2i(-1, 1): CORNER_SW, Vector2i(-1, -1): CORNER_NW}
	for y in height:
		for x in width:
			var idx := y * width + x
			if road[idx] == 1 or diagonal_corners[idx] != CORNER_NONE:
				continue
			var c := Vector2i(x, y)
			for dir: Vector2i in types:
				var dx := Vector2i(dir.x, 0)
				var dy := Vector2i(0, dir.y)
				if not (is_road(c + dx) and is_road(c + dy) and is_road(c + dir)) \
						or is_road(c - dx) or is_road(c - dy):
					continue
				if not _corner_fits(c, dir, k):
					continue
				cut_corner_count += 1
				var half: int = types[dir]
				for i in k:
					for j in k - i:
						var ti := (c.y - j * dir.y) * width + (c.x - i * dir.x)
						if i + j < k - 1 or turn[ti] == TURN_FULL:
							turn[ti] = TURN_FULL
						elif turn[ti] == CORNER_NONE or turn[ti] == half:
							turn[ti] = half
						else:
							turn[ti] = TURN_FULL  # two cuts meet on this tile
	return turn


## True when every tile of a cut of size k at corner c (and the row behind it)
## is on the map, not road and not part of a diagonal road.
func _corner_fits(c: Vector2i, dir: Vector2i, k: int) -> bool:
	for i in k + 1:
		for j in k + 1 - i:
			var t := c - Vector2i(i * dir.x, j * dir.y)
			if not is_inside(t):
				return false
			var ti := t.y * width + t.x
			if road[ti] == 1 or diagonal_corners[ti] != CORNER_NONE:
				return false
	return true


## Road surface on the turning space of cut corners: a flat tile on each whole
## turning tile and a triangle on the road half of each cut tile, in plain road
## colour. Like the roads, it has no collider of its own: it lies on the ground.
func _build_turn_areas() -> void:
	if cut_corner_count == 0:
		return
	var mat := _make_material(ROAD_COLOR)
	var full: Array[Vector2i] = []
	for y in height:
		for x in width:
			if turn_areas[y * width + x] == TURN_FULL:
				full.append(Vector2i(x, y))
	var plane := PlaneMesh.new()
	plane.size = Vector2(tile_size, tile_size)
	plane.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = plane
	mm.instance_count = full.size()
	for i in full.size():
		var pos := Vector3((full[i].x + 0.5) * tile_size, 0.01, (full[i].y + 0.5) * tile_size)
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, pos))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "TurnAreas"
	mmi.multimesh = mm
	_built.add_child(mmi)

	var cells := _cells_by_corner(turn_areas)
	for type in [CORNER_NE, CORNER_SE, CORNER_SW, CORNER_NW]:
		var list: Array[Vector2i] = cells[type]
		if list.is_empty():
			continue
		var tri_mm := MultiMesh.new()
		tri_mm.transform_format = MultiMesh.TRANSFORM_3D
		tri_mm.mesh = _make_triangle_mesh(_road_half(type), mat)
		tri_mm.instance_count = list.size()
		for i in list.size():
			var corner := Vector3(list[i].x * tile_size, 0.01, list[i].y * tile_size)
			tri_mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(tile_size, 1.0, tile_size)), corner))
		var tri_mi := MultiMeshInstance3D.new()
		tri_mi.name = "TurnAreaEdges%d" % type
		tri_mi.multimesh = tri_mm
		_built.add_child(tri_mi)


## Road half of a CORNER_* tile, in tile units (0..1, x east, y south).
func _road_half(type: int) -> PackedVector2Array:
	match type:
		CORNER_NE:
			return PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1)])
		CORNER_SE:
			return PackedVector2Array([Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
		CORNER_SW:
			return PackedVector2Array([Vector2(0, 0), Vector2(0, 1), Vector2(1, 1)])
	return PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(0, 1)])


## Dashed white centre lines on straight roads. Looking across an east-west
## road, its road tiles in one column form a span; the column is marked when the
## span is 2 to 3 x road_width_tiles wide and the columns on both sides have
## exactly the same span. That leaves out intersections, road ends, bends and
## diagonal roads. North-south roads work the same way with rows. One dash
## every second tile; flat paint, no collider.
func _build_road_markings() -> void:
	marking_dash_count = 0
	if not road_markings:
		return
	var max_w := maxi(2, road_width_tiles) * 3
	var t := tile_size
	var dash_len := t * 0.6
	var line_w := clampf(t * 0.04, 0.1, 0.3)
	var dashes: Array[Transform3D] = []
	for axis in 2:
		# axis 0: east-west roads, spans run south (+y); axis 1: north-south roads, spans run east.
		var along := Vector2i(1, 0) if axis == 0 else Vector2i(0, 1)
		var across := Vector2i(0, 1) if axis == 0 else Vector2i(1, 0)
		var lines := width if axis == 0 else height
		var length := height if axis == 0 else width
		for line in range(2, lines - 1, 2):
			var pos := 0
			while pos < length:
				var start := along * line + across * pos
				if not is_road(start):
					pos += 1
					continue
				var n := _road_span(start, across)
				if n >= 2 and n <= max_w and _same_span(start - along, n, across) \
						and _same_span(start + along, n, across):
					var mid := Vector2(start) + Vector2(along) * 0.5 + Vector2(across) * (n * 0.5)
					var size := Vector3(dash_len, 1.0, line_w) if axis == 0 else Vector3(line_w, 1.0, dash_len)
					dashes.append(Transform3D(Basis.from_scale(size), Vector3(mid.x * t, 0.02, mid.y * t)))
				pos += n

	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE
	plane.material = _make_material(MARKING_COLOR)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = plane
	mm.instance_count = dashes.size()
	for i in dashes.size():
		mm.set_instance_transform(i, dashes[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "RoadMarkings"
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_built.add_child(mmi)
	marking_dash_count = dashes.size()


## Number of road tiles in a row from `start` in direction `step`.
func _road_span(start: Vector2i, step: Vector2i) -> int:
	var n := 0
	while is_road(start + step * n):
		n += 1
	return n


## True when the road span at `start` is exactly n tiles long, with no road just
## before it or just after it.
func _same_span(start: Vector2i, n: int, step: Vector2i) -> bool:
	return not is_road(start - step) and _road_span(start, step) == n


## Road tint for a road tile (grey, or a light tint of its colour in the PNG).
func _road_tile_color(x: int, y: int) -> Color:
	var px := tile_image.get_pixel(x, y)
	if show_lane_colors and not px.is_equal_approx(Color.WHITE):
		return ROAD_COLOR.lerp(px, 0.25)
	return ROAD_COLOR


## Finds building tiles on the edge of a 45° diagonal road. Diagonal roads in a
## PNG are staircases of pixels; these edge tiles are cut in half along the
## diagonal so the buildings get a straight 45° wall and the road gets a smooth
## edge. Returns CORNER_* per tile (0 = not cut).
## A tile is only cut when the next tile along the same diagonal is cut too, so
## ordinary block corners at crossings stay square.
## `open` is 1 for tiles that are not solid: the road grid gives the diagonal
## road edges, the "not a building tile" grid gives the matching building walls
## behind a sidewalk setback.
func _find_diagonal_corners(open: PackedByteArray) -> PackedByteArray:
	var raw := PackedByteArray()
	raw.resize(width * height)
	for y in height:
		for x in width:
			if open[y * width + x] == 1:
				continue
			var n := _is_open(open, x, y - 1)
			var s := _is_open(open, x, y + 1)
			var e := _is_open(open, x + 1, y)
			var w := _is_open(open, x - 1, y)
			var type := CORNER_NONE
			if n and e and not s and not w:
				type = CORNER_NE
			elif s and e and not n and not w:
				type = CORNER_SE
			elif s and w and not n and not e:
				type = CORNER_SW
			elif n and w and not s and not e:
				type = CORNER_NW
			raw[y * width + x] = type

	var corners := raw.duplicate()
	for y in height:
		for x in width:
			var type := raw[y * width + x]
			if type == CORNER_NONE:
				continue
			# NE and SW cuts run from the tile's top-left to bottom-right corner, SE and NW the other way.
			var step := Vector2i(1, 1) if type == CORNER_NE or type == CORNER_SW else Vector2i(1, -1)
			var a := Vector2i(x, y) + step
			var b := Vector2i(x, y) - step
			if not ((is_inside(a) and raw[a.y * width + a.x] == type)
					or (is_inside(b) and raw[b.y * width + b.x] == type)):
				corners[y * width + x] = CORNER_NONE
	return corners


## Outside the map counts as not open, like is_road().
func _is_open(open: PackedByteArray, x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < width and y < height and open[y * width + x] == 1


## Marks the setback tiles: non-road tiles within building_setback_tiles tiles
## of a road (diagonal neighbours count). A block (a group of touching non-road
## tiles) only gets a setback when some of it is further from the road than
## that, so there is still room for a building; smaller blocks, such as thin
## strips between lanes, are left unchanged.
func _find_setback_tiles() -> PackedByteArray:
	var zone := PackedByteArray()
	zone.resize(width * height)
	if not enable_sidewalks:
		return zone
	var depth := maxi(1, building_setback_tiles)

	# Distance to the nearest road tile, counted in steps to any of the 8
	# neighbours, up to depth + 1 ("far").
	var dist := PackedInt32Array()
	dist.resize(width * height)
	dist.fill(depth + 1)
	var frontier: Array[Vector2i] = []
	for y in height:
		for x in width:
			if _drive[y * width + x] == 1:
				dist[y * width + x] = 0
				frontier.append(Vector2i(x, y))
	for d in range(1, depth + 1):
		var next: Array[Vector2i] = []
		for c in frontier:
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					var n := c + Vector2i(dx, dy)
					if is_inside(n) and dist[n.y * width + n.x] > d:
						dist[n.y * width + n.x] = d
						next.append(n)
		frontier = next

	# Flood fill each block; keep its setback only if it has a "far" tile.
	var seen := PackedByteArray()
	seen.resize(width * height)
	for start in width * height:
		if _drive[start] == 1 or seen[start] == 1:
			continue
		var block: Array[Vector2i] = []
		var stack: Array[Vector2i] = [Vector2i(start % width, floori(float(start) / width))]
		seen[start] = 1
		var has_room := false
		while not stack.is_empty():
			var c: Vector2i = stack.pop_back()
			block.append(c)
			if dist[c.y * width + c.x] > depth:
				has_room = true
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					var n := c + Vector2i(dx, dy)
					if is_inside(n) and _drive[n.y * width + n.x] == 0 and seen[n.y * width + n.x] == 0:
						seen[n.y * width + n.x] = 1
						stack.append(n)
		if has_room:
			for c in block:
				if dist[c.y * width + c.x] <= depth:
					zone[c.y * width + c.x] = 1
	return zone


## Buildings. The map is divided into plots of max_building_tiles x
## max_building_tiles tiles. Each plot is one building with one height: its
## building tiles are merged into as few boxes as possible, and tiles on a
## diagonal edge become half-tile wedges. Only building_tiles are used, so
## buildings never stand on roads, sidewalks or setbacks. Plots left empty by
## building_density become grass instead (no building, no collider).
func _build_buildings(rng: RandomNumberGenerator) -> void:
	var plot := maxi(1, max_building_tiles)
	var plots_x := ceili(float(width) / plot)
	var plots_y := ceili(float(height) / plot)
	var h_min := maxf(0.5, minf(building_min_height, building_max_height))
	var h_max := maxf(h_min, maxf(building_min_height, building_max_height))
	if building_min_height > building_max_height:
		push_warning("MapGenerator: building_min_height is above building_max_height; using %.1f to %.1f m" % [h_min, h_max])
	# One height and one colour per plot. Each takes one random number, in the
	# same order as before, so a seed gives the same heights as earlier versions.
	var plot_height := PackedFloat32Array()
	var plot_color := PackedColorArray()
	for i in plots_x * plots_y:
		plot_height.append(rng.randf_range(h_min, h_max))
		plot_color.append(_pick_building_color(rng.randf()))

	# Empty plots use their own random numbers, so heights and colours stay the
	# same as before for a given seed.
	var open_rng := RandomNumberGenerator.new()
	open_rng.seed = used_seed + 7919
	var plot_open := PackedByteArray()
	for i in plots_x * plots_y:
		plot_open.append(1 if open_rng.randf() > building_density else 0)

	var not_building := PackedByteArray()
	not_building.resize(width * height)
	for i in width * height:
		not_building[i] = 1 - building_tiles[i]
	# Same as diagonal_corners when sidewalks are off; with a setback these are
	# the 45° building walls behind the diagonal sidewalks.
	var corners := _find_diagonal_corners(not_building)
	# Corner cuts on blocks without a setback: the building half of each cut
	# tile is a wedge, as on diagonal roads (a 1-tile cut has no diagonal
	# neighbour, so the search above would leave it square).
	for i in width * height:
		if building_tiles[i] == 1 and turn_areas[i] != CORNER_NONE and turn_areas[i] != TURN_FULL:
			corners[i] = turn_areas[i]
	var used := PackedByteArray()
	used.resize(width * height)
	var rects: Array[Rect2i] = []
	var open_rects: Array[Rect2i] = []
	var open_plots_seen := {}
	for y in height:
		for x in width:
			var idx := y * width + x
			if building_tiles[idx] == 0 or used[idx] == 1 or corners[idx] != CORNER_NONE:
				continue
			# Stay inside this tile's plot.
			var end_x := mini(width, (floori(float(x) / plot) + 1) * plot)
			var end_y := mini(height, (floori(float(y) / plot) + 1) * plot)
			var w := 1
			while x + w < end_x and _free_building_tile(idx + w, used, corners):
				w += 1
			var h := 1
			while y + h < end_y:
				var row_ok := true
				for dx in w:
					if not _free_building_tile((y + h) * width + x + dx, used, corners):
						row_ok = false
						break
				if not row_ok:
					break
				h += 1
			for dy in h:
				for dx in w:
					used[(y + dy) * width + x + dx] = 1
			var p := floori(float(y) / plot) * plots_x + floori(float(x) / plot)
			if plot_open[p] == 1:
				open_rects.append(Rect2i(x, y, w, h))
				open_plots_seen[p] = true
			else:
				rects.append(Rect2i(x, y, w, h))

	var body := StaticBody3D.new()
	body.name = "Buildings"
	body.collision_layer = building_collision_layer
	body.collision_mask = building_collision_mask
	_built.add_child(body)

	# Boxes. A small gap is left only on sides that are plot edges, so the
	# boxes of one building join up and neighbouring buildings stay separate.
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	box.material = _make_material(Color.WHITE, true)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = box
	mm.instance_count = rects.size()
	var gap := tile_size * 0.05
	for i in rects.size():
		var r := rects[i]
		var p := floori(float(r.position.y) / plot) * plots_x + floori(float(r.position.x) / plot)
		var h := plot_height[p]
		var x0 := r.position.x * tile_size + (gap if r.position.x % plot == 0 else 0.0)
		var x1 := r.end.x * tile_size - (gap if r.end.x % plot == 0 else 0.0)
		var z0 := r.position.y * tile_size + (gap if r.position.y % plot == 0 else 0.0)
		var z1 := r.end.y * tile_size - (gap if r.end.y % plot == 0 else 0.0)
		var size := Vector3(x1 - x0, h, z1 - z0)
		var center := Vector3((x0 + x1) * 0.5, h * 0.5, (z0 + z1) * 0.5)
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(size), center))
		mm.set_instance_color(i, plot_color[p])
		_add_box_collider(body, center, size)
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "BuildingMeshes"
	mmi.multimesh = mm
	body.add_child(mmi)

	# Open spaces: flat grass on the building tiles of empty plots.
	var grass := PlaneMesh.new()
	grass.size = Vector2.ONE
	grass.material = _make_material(GRASS_COLOR)
	var grass_mm := MultiMesh.new()
	grass_mm.transform_format = MultiMesh.TRANSFORM_3D
	grass_mm.mesh = grass
	grass_mm.instance_count = open_rects.size()
	for i in open_rects.size():
		var r := open_rects[i]
		var center := Vector3((r.position.x + r.size.x * 0.5) * tile_size, 0.005,
				(r.position.y + r.size.y * 0.5) * tile_size)
		grass_mm.set_instance_transform(i, Transform3D(
				Basis.from_scale(Vector3(r.size.x * tile_size, 1.0, r.size.y * tile_size)), center))
	var grass_mi := MultiMeshInstance3D.new()
	grass_mi.name = "OpenSpaces"
	grass_mi.multimesh = grass_mm
	_built.add_child(grass_mi)

	_build_diagonal_edges(body, corners, plot, plots_x, plot_height, plot_color, plot_open, open_plots_seen)
	open_plot_count = open_plots_seen.size()


## Palette colour for a random number r in [0, 1].
func _pick_building_color(r: float) -> Color:
	if building_palette.is_empty():
		return BUILDING_COLOR
	return building_palette[mini(floori(r * building_palette.size()), building_palette.size() - 1)]


func _free_building_tile(idx: int, used: PackedByteArray, corners: PackedByteArray) -> bool:
	return building_tiles[idx] == 1 and used[idx] == 0 and corners[idx] == CORNER_NONE


## Road-coloured triangles on the road half of every diagonal road tile
## (diagonal_corners), and half-tile building wedges on the tiles in `corners`.
## Without sidewalks both are the same tiles. With sidewalks the wedges are one
## setback further in, and the other half of a wedge tile is plain ground.
## Wedges in empty plots become grass triangles.
func _build_diagonal_edges(body: StaticBody3D, corners: PackedByteArray, plot: int,
		plots_x: int, plot_height: PackedFloat32Array, plot_color: PackedColorArray,
		plot_open: PackedByteArray, open_plots_seen: Dictionary) -> void:
	# Triangles in tile coordinates (0..1, x east, y south).
	var tri_sw := PackedVector2Array([Vector2(0, 0), Vector2(0, 1), Vector2(1, 1)])
	var tri_nw := PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(0, 1)])
	var tri_ne := PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1)])
	var tri_se := PackedVector2Array([Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	# For each corner type: the building half and the road half.
	var building_tri := {CORNER_NE: tri_sw, CORNER_SE: tri_nw, CORNER_SW: tri_ne, CORNER_NW: tri_se}
	var road_tri := {CORNER_NE: tri_ne, CORNER_SE: tri_se, CORNER_SW: tri_sw, CORNER_NW: tri_nw}
	# Road neighbour used for the road half's colour.
	var road_dir := {CORNER_NE: Vector2i(1, 0), CORNER_SE: Vector2i(1, 0),
			CORNER_SW: Vector2i(-1, 0), CORNER_NW: Vector2i(-1, 0)}

	var road_cells := _cells_by_corner(diagonal_corners)
	var wedge_cells := _cells_by_corner(corners)
	var building_mat := _make_material(Color.WHITE, true)
	var road_mat := _make_material(Color.WHITE, true)
	var grass_mat := _make_material(GRASS_COLOR)
	for type in [CORNER_NE, CORNER_SE, CORNER_SW, CORNER_NW]:
		# Road halves.
		var road_list: Array[Vector2i] = road_cells[type]
		if not road_list.is_empty():
			var road_mm := MultiMesh.new()
			road_mm.transform_format = MultiMesh.TRANSFORM_3D
			road_mm.use_colors = true
			road_mm.mesh = _make_triangle_mesh(road_tri[type], road_mat)
			road_mm.instance_count = road_list.size()
			for i in road_list.size():
				var c := road_list[i]
				var corner := Vector3(c.x * tile_size, 0.0, c.y * tile_size)
				road_mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(tile_size, 1.0, tile_size)), corner + Vector3.UP * 0.01))
				road_mm.set_instance_color(i, _road_tile_color(c.x + road_dir[type].x, c.y + road_dir[type].y))
			var road_mi := MultiMeshInstance3D.new()
			road_mi.name = "DiagonalRoad%d" % type
			road_mi.multimesh = road_mm
			_built.add_child(road_mi)

		# Building halves, split into built plots and empty (grass) plots.
		var built: Array[Vector2i] = []
		var open: Array[Vector2i] = []
		for c in wedge_cells[type]:
			var p := floori(float(c.y) / plot) * plots_x + floori(float(c.x) / plot)
			if plot_open[p] == 1:
				open.append(c)
				open_plots_seen[p] = true
			else:
				built.append(c)

		if not built.is_empty():
			var wedge_mm := MultiMesh.new()
			wedge_mm.transform_format = MultiMesh.TRANSFORM_3D
			wedge_mm.use_colors = true
			wedge_mm.mesh = _make_wedge_mesh(building_tri[type], building_mat)
			wedge_mm.instance_count = built.size()
			for i in built.size():
				var c := built[i]
				var p := floori(float(c.y) / plot) * plots_x + floori(float(c.x) / plot)
				var h := plot_height[p]
				var corner := Vector3(c.x * tile_size, 0.0, c.y * tile_size)
				wedge_mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(tile_size, h, tile_size)), corner))
				wedge_mm.set_instance_color(i, plot_color[p])
				_add_prism_collider(body, corner, building_tri[type], h)
			var wedge_mi := MultiMeshInstance3D.new()
			wedge_mi.name = "DiagonalWedges%d" % type
			wedge_mi.multimesh = wedge_mm
			body.add_child(wedge_mi)

		if not open.is_empty():
			var grass_mm := MultiMesh.new()
			grass_mm.transform_format = MultiMesh.TRANSFORM_3D
			grass_mm.mesh = _make_triangle_mesh(building_tri[type], grass_mat)
			grass_mm.instance_count = open.size()
			for i in open.size():
				var c := open[i]
				var corner := Vector3(c.x * tile_size, 0.005, c.y * tile_size)
				grass_mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(tile_size, 1.0, tile_size)), corner))
			var grass_mi := MultiMeshInstance3D.new()
			grass_mi.name = "OpenSpaceWedges%d" % type
			grass_mi.multimesh = grass_mm
			_built.add_child(grass_mi)


## Tiles per CORNER_* type (NE, SE, SW, NW), each a list of Vector2i.
func _cells_by_corner(corners: PackedByteArray) -> Dictionary:
	var cells := {}
	for type in [CORNER_NE, CORNER_SE, CORNER_SW, CORNER_NW]:
		var list: Array[Vector2i] = []
		cells[type] = list
	for y in height:
		for x in width:
			var type := corners[y * width + x]
			if cells.has(type):
				cells[type].append(Vector2i(x, y))
	return cells


## Collider for a prism standing on `corner` (the tile's north-west corner):
## footprint `poly` in tile units (0..1), `h` metres high.
func _add_prism_collider(body: StaticBody3D, corner: Vector3, poly: PackedVector2Array, h: float) -> void:
	var points := PackedVector3Array()
	for v in poly:
		points.append(corner + Vector3(v.x * tile_size, 0.0, v.y * tile_size))
		points.append(corner + Vector3(v.x * tile_size, h, v.y * tile_size))
	var shape := ConvexPolygonShape3D.new()
	shape.points = points
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)


## A prism with a triangular (or any convex) footprint, 1 unit high
## (scaled per building or sidewalk).
func _make_wedge_mesh(tri: PackedVector2Array, mat: Material) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bottom: Array[Vector3] = []
	var top: Array[Vector3] = []
	for v in tri:
		bottom.append(Vector3(v.x, 0.0, v.y))
		top.append(Vector3(v.x, 1.0, v.y))
	var n := top.size()
	var center := Vector3.ZERO
	for v in top:
		center += v
	center /= n
	for i in range(1, n - 1):
		_add_face(st, [top[0], top[i], top[i + 1]], Vector3.UP)
	for i in n:
		var j := (i + 1) % n
		var mid := (bottom[i] + bottom[j]) * 0.5
		var outward := Vector3(mid.x - center.x, 0.0, mid.z - center.z)
		_add_face(st, [bottom[i], bottom[j], top[j]], outward)
		_add_face(st, [bottom[i], top[j], top[i]], outward)
	var mesh := st.commit()
	mesh.surface_set_material(0, mat)
	return mesh


func _make_triangle_mesh(tri: PackedVector2Array, mat: Material) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_face(st, [Vector3(tri[0].x, 0.0, tri[0].y), Vector3(tri[1].x, 0.0, tri[1].y),
			Vector3(tri[2].x, 0.0, tri[2].y)], Vector3.UP)
	var mesh := st.commit()
	mesh.surface_set_material(0, mat)
	return mesh


## Adds one triangle facing `outward`, with the vertex order Godot draws as the front face.
func _add_face(st: SurfaceTool, v: Array, outward: Vector3) -> void:
	var a: Vector3 = v[0]
	var b: Vector3 = v[1]
	var c: Vector3 = v[2]
	if (b - a).cross(c - a).dot(outward) > 0.0:
		var t := b
		b = c
		c = t
	var n := outward.normalized()
	for p in [a, b, c]:
		st.set_normal(n)
		st.add_vertex(p)


## Invisible walls around the map so cars cannot drive off the edge.
func _build_walls() -> void:
	var body := StaticBody3D.new()
	body.name = "EdgeWalls"
	body.collision_layer = wall_collision_layer
	body.collision_mask = wall_collision_mask
	_built.add_child(body)
	var sx := width * tile_size
	var sz := height * tile_size
	var wall_h := 10.0
	var t := 1.0
	_add_box_collider(body, Vector3(sx * 0.5, wall_h * 0.5, -t * 0.5), Vector3(sx, wall_h, t))
	_add_box_collider(body, Vector3(sx * 0.5, wall_h * 0.5, sz + t * 0.5), Vector3(sx, wall_h, t))
	_add_box_collider(body, Vector3(-t * 0.5, wall_h * 0.5, sz * 0.5), Vector3(t, wall_h, sz))
	_add_box_collider(body, Vector3(sx + t * 0.5, wall_h * 0.5, sz * 0.5), Vector3(t, wall_h, sz))


## A blue "N" just outside the north edge, so you can see which way is north.
## Demo aid only: it is added to this node, so export_scene() leaves it out.
func _build_north_marker() -> void:
	var label := Label3D.new()
	label.name = "NorthMarker"
	label.text = "N"
	label.modulate = Color(0.2, 0.4, 1.0)
	label.font_size = 256
	label.pixel_size = 0.02 * tile_size
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = Vector3(width * tile_size * 0.5, 6.0, -tile_size * 3.0)
	add_child(label)
