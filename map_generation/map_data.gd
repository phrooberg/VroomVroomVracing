class_name MapData
extends RefCounted
## Optional helper that reads the road grid stored on an exported city map
## (city_map.scn) or on a live MapGenerator map, without building anything.
##
## The exported scene does not need this script. Use it only if you want the
## lookups below; it does not depend on any other script in the project.
##
##   var city := preload("res://map_generation/exported/city_map.scn").instantiate()
##   add_child(city)
##   var data := MapData.from_node(city)
##   if data and data.is_drivable(car.global_position): ...
##
## Grid coordinates: tile (x, y), x to the east, y to the south (y = 0 is the
## north edge). The map root's origin is the north-west corner of tile (0, 0);
## one tile covers tile_size x tile_size metres in the root's local X/Z plane.
## World positions go through the root node's global transform, so a moved,
## rotated or scaled map works.

const SUPPORTED_VERSION := 1

## Diagonal half-tile types, as stored in "map_diagonals" (see README).
const CORNER_NONE := 0
const CORNER_NE := 1  # road half faces north-east
const CORNER_SE := 2
const CORNER_SW := 3
const CORNER_NW := 4
const TURN_FULL := 5

var width := 0
var height := 0
var tile_size := 4.0
var seed_used := 0
## 1 = road, 0 = building (diagonal half-tiles are 0). Index y * width + x.
var road := PackedByteArray()
## CORNER_* per tile. Index y * width + x.
var diagonals := PackedByteArray()
## Turning space at cut block corners (see README): 0 = none, CORNER_* = the
## road half of the tile, TURN_FULL = the whole tile. Not part of `road`.
## All 0 for maps exported before corner cuts existed.
var turn_areas := PackedByteArray()

var _root: Node3D


## Reads the metadata from a map root (the GeneratedMap node, or the root of an
## exported city_map.scn). Returns null and prints an error when the metadata
## is missing, from an unsupported version, or inconsistent.
static func from_node(map_root: Node3D) -> MapData:
	if map_root == null:
		push_error("MapData: map root is null")
		return null
	for key in ["map_format_version", "map_width", "map_height", "map_tile_size", "map_road", "map_diagonals"]:
		if not map_root.has_meta(key):
			push_error("MapData: '%s' has no '%s' metadata; is it an exported city map?" % [map_root.name, key])
			return null
	var version: int = map_root.get_meta("map_format_version")
	if version != SUPPORTED_VERSION:
		push_error("MapData: map data version %d is not supported (expected %d)" % [version, SUPPORTED_VERSION])
		return null
	var data := MapData.new()
	data.width = map_root.get_meta("map_width")
	data.height = map_root.get_meta("map_height")
	data.tile_size = map_root.get_meta("map_tile_size")
	data.road = map_root.get_meta("map_road")
	data.diagonals = map_root.get_meta("map_diagonals")
	data.seed_used = map_root.get_meta("map_seed", 0)
	var count := data.width * data.height
	# Optional: maps exported before corner cuts have no turn areas.
	data.turn_areas = map_root.get_meta("map_turn_areas", PackedByteArray())
	if data.turn_areas.is_empty() and count > 0:
		data.turn_areas.resize(count)
	if count <= 0 or data.tile_size <= 0.0 or data.road.size() != count or data.diagonals.size() != count \
			or data.turn_areas.size() != count:
		push_error("MapData: metadata on '%s' is inconsistent" % map_root.name)
		return null
	data._root = map_root
	return data


func is_inside(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < width and cell.y < height


## True when the whole tile is road. Out-of-bounds tiles are not road.
## Diagonal half-tiles are not road here; use is_drivable() for positions.
func is_road(cell: Vector2i) -> bool:
	return is_inside(cell) and road[cell.y * width + cell.x] == 1


## CORNER_* value of a tile (CORNER_NONE outside the map).
func get_diagonal(cell: Vector2i) -> int:
	return diagonals[cell.y * width + cell.x] if is_inside(cell) else CORNER_NONE


## All full road tiles. Builds a new array on every call (tens of thousands of
## tiles), so call it once and keep the result; never call it every frame.
func get_road_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for y in height:
		for x in width:
			if road[y * width + x] == 1:
				cells.append(Vector2i(x, y))
	return cells


## Global position of the centre of a tile, at height y above the map root.
func grid_to_world(cell: Vector2i, y := 0.0) -> Vector3:
	return _to_global(Vector3((cell.x + 0.5) * tile_size, y, (cell.y + 0.5) * tile_size))


## Tile that contains a global position. The result can be outside the map;
## check it with is_inside().
func world_to_grid(pos: Vector3) -> Vector2i:
	var local := _to_local(pos)
	return Vector2i(floori(local.x / tile_size), floori(local.z / tile_size))


## Global position of the centre of the map, on the ground.
func get_map_center() -> Vector3:
	return _to_global(Vector3(width * tile_size * 0.5, 0.0, height * tile_size * 0.5))


## True when a global position is on the road surface: on a road tile, on the
## road half of a diagonal half-tile, or on the turning space of a cut corner.
## Height is ignored. Points outside the map, on buildings or exactly on a
## diagonal wall are not drivable.
## This tests one point only: it does not mean a whole vehicle fits there.
func is_drivable(pos: Vector3) -> bool:
	var local := _to_local(pos)
	var gx := local.x / tile_size
	var gz := local.z / tile_size
	var cell := Vector2i(floori(gx), floori(gz))
	if not is_inside(cell):
		return false
	var idx := cell.y * width + cell.x
	if road[idx] == 1:
		return true
	if turn_areas[idx] == TURN_FULL:
		return true
	# Position inside the tile, 0..1: u to the east, v to the south.
	var u := gx - cell.x
	var v := gz - cell.y
	return _on_road_half(diagonals[idx], u, v) or _on_road_half(turn_areas[idx], u, v)


## True when tile is a whole turning tile or a cut half-tile at a block corner.
## These tiles are never road in is_road() or get_road_cells().
func is_turn_area(cell: Vector2i) -> bool:
	return is_inside(cell) and turn_areas[cell.y * width + cell.x] != 0


func _on_road_half(type: int, u: float, v: float) -> bool:
	match type:
		CORNER_NE:
			return u > v
		CORNER_SE:
			return u + v > 1.0
		CORNER_SW:
			return v > u
		CORNER_NW:
			return u + v < 1.0
	return false


func _to_global(local: Vector3) -> Vector3:
	if is_instance_valid(_root) and _root.is_inside_tree():
		return _root.global_transform * local
	return local


func _to_local(pos: Vector3) -> Vector3:
	if is_instance_valid(_root) and _root.is_inside_tree():
		return _root.global_transform.affine_inverse() * pos
	return pos
