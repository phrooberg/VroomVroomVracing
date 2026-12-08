class_name MapGenerator
extends Node3D
## Builds a simple 3D city from a PNG image at runtime.
##
## Rules:
##   - black (or very dark / transparent) = building
##   - anything else = road (white or any colour, e.g. traffic lane colours)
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
@export var building_min_height := 4.0
@export var building_max_height := 14.0
## The map is split into plots of this many tiles per side; each plot is one building.
@export var max_building_tiles := 4
## Tint road tiles with their colour from the PNG (for example traffic lane colours).
@export var show_lane_colors := true
## Pixels whose brightest channel is at or below this count as black (building).
@export_range(0.0, 1.0) var dark_threshold := 0.1
## Seed for building heights and shades. The same image, seed and settings
## always give the same city. 0 = a different city every run.
@export var map_seed := 1234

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

const CITY_MAP_PATH := "res://map_generation/maps/City.png"
## Version of the metadata stored on the GeneratedMap node (see README).
const MAP_DATA_VERSION := 1
const ROAD_COLOR := Color(0.22, 0.22, 0.24)
const GROUND_COLOR := Color(0.45, 0.45, 0.42)
const BUILDING_COLOR := Color(0.62, 0.6, 0.57)
const CORNER_NONE := 0
const CORNER_NE := 1  # building tile with road to the north and east
const CORNER_SE := 2
const CORNER_SW := 3
const CORNER_NW := 4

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

	_build_ground()
	_build_roads()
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
func _find_diagonal_corners() -> PackedByteArray:
	var raw := PackedByteArray()
	raw.resize(width * height)
	for y in height:
		for x in width:
			if road[y * width + x] == 1:
				continue
			var n := is_road(Vector2i(x, y - 1))
			var s := is_road(Vector2i(x, y + 1))
			var e := is_road(Vector2i(x + 1, y))
			var w := is_road(Vector2i(x - 1, y))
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


## Buildings. The map is divided into plots of max_building_tiles x
## max_building_tiles tiles. Each plot is one building with one height: its
## building tiles are merged into as few boxes as possible, and tiles on a
## diagonal road edge become half-tile wedges.
func _build_buildings(rng: RandomNumberGenerator) -> void:
	var plot := maxi(1, max_building_tiles)
	var plots_x := ceili(float(width) / plot)
	var plots_y := ceili(float(height) / plot)
	var plot_height := PackedFloat32Array()
	var plot_shade := PackedFloat32Array()
	for i in plots_x * plots_y:
		plot_height.append(rng.randf_range(building_min_height, building_max_height))
		plot_shade.append(rng.randf_range(0.8, 1.1))

	var corners := _find_diagonal_corners()
	diagonal_corners = corners
	var used := PackedByteArray()
	used.resize(width * height)
	var rects: Array[Rect2i] = []
	for y in height:
		for x in width:
			var idx := y * width + x
			if road[idx] == 1 or used[idx] == 1 or corners[idx] != CORNER_NONE:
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
		mm.set_instance_color(i, _shaded(plot_shade[p]))
		_add_box_collider(body, center, size)
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "BuildingMeshes"
	mmi.multimesh = mm
	body.add_child(mmi)

	_build_diagonal_edges(body, corners, plot, plots_x, plot_height, plot_shade)


func _shaded(shade: float) -> Color:
	return Color(BUILDING_COLOR.r * shade, BUILDING_COLOR.g * shade, BUILDING_COLOR.b * shade)


func _free_building_tile(idx: int, used: PackedByteArray, corners: PackedByteArray) -> bool:
	return road[idx] == 0 and used[idx] == 0 and corners[idx] == CORNER_NONE


## Half-tile wedges for building tiles on a diagonal road, plus a road-coloured
## triangle on the other half of the tile.
func _build_diagonal_edges(body: StaticBody3D, corners: PackedByteArray, plot: int,
		plots_x: int, plot_height: PackedFloat32Array, plot_shade: PackedFloat32Array) -> void:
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

	var cells := {}
	for type in [CORNER_NE, CORNER_SE, CORNER_SW, CORNER_NW]:
		cells[type] = []
	for y in height:
		for x in width:
			var type := corners[y * width + x]
			if type != CORNER_NONE:
				cells[type].append(Vector2i(x, y))

	var building_mat := _make_material(Color.WHITE, true)
	var road_mat := _make_material(Color.WHITE, true)
	for type in cells:
		var list: Array = cells[type]
		if list.is_empty():
			continue
		var wedge_mm := MultiMesh.new()
		wedge_mm.transform_format = MultiMesh.TRANSFORM_3D
		wedge_mm.use_colors = true
		wedge_mm.mesh = _make_wedge_mesh(building_tri[type], building_mat)
		wedge_mm.instance_count = list.size()
		var road_mm := MultiMesh.new()
		road_mm.transform_format = MultiMesh.TRANSFORM_3D
		road_mm.use_colors = true
		road_mm.mesh = _make_triangle_mesh(road_tri[type], road_mat)
		road_mm.instance_count = list.size()

		for i in list.size():
			var c: Vector2i = list[i]
			var p := floori(float(c.y) / plot) * plots_x + floori(float(c.x) / plot)
			var h := plot_height[p]
			var corner := Vector3(c.x * tile_size, 0.0, c.y * tile_size)
			wedge_mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(tile_size, h, tile_size)), corner))
			wedge_mm.set_instance_color(i, _shaded(plot_shade[p]))
			road_mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(tile_size, 1.0, tile_size)), corner + Vector3.UP * 0.01))
			road_mm.set_instance_color(i, _road_tile_color(c.x + road_dir[type].x, c.y + road_dir[type].y))

			var points := PackedVector3Array()
			for v in building_tri[type]:
				points.append(corner + Vector3(v.x * tile_size, 0.0, v.y * tile_size))
				points.append(corner + Vector3(v.x * tile_size, h, v.y * tile_size))
			var shape := ConvexPolygonShape3D.new()
			shape.points = points
			var col := CollisionShape3D.new()
			col.shape = shape
			body.add_child(col)

		var wedge_mi := MultiMeshInstance3D.new()
		wedge_mi.name = "DiagonalWedges%d" % type
		wedge_mi.multimesh = wedge_mm
		body.add_child(wedge_mi)
		var road_mi := MultiMeshInstance3D.new()
		road_mi.name = "DiagonalRoad%d" % type
		road_mi.multimesh = road_mm
		_built.add_child(road_mi)


## A prism with a triangular footprint, 1 unit high (scaled per building).
func _make_wedge_mesh(tri: PackedVector2Array, mat: Material) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bottom: Array[Vector3] = []
	var top: Array[Vector3] = []
	for v in tri:
		bottom.append(Vector3(v.x, 0.0, v.y))
		top.append(Vector3(v.x, 1.0, v.y))
	var center := (top[0] + top[1] + top[2]) / 3.0
	_add_face(st, [top[0], top[1], top[2]], Vector3.UP)
	for i in 3:
		var j := (i + 1) % 3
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
