extends Node3D
## Demo for MapGenerator: shows the city map (maps/City.png) with a simple camera.
## Open map_demo.tscn and press F6 (Cmd+R on Mac).
##
## Controls:
##   WASD or arrows  move camera
##   Q / E           rotate
##   mouse wheel     zoom
##   M               save the tile map as a PNG (one pixel per tile)
##   X               export the 3D map as a reusable scene (.scn)

## Where X saves the 3D map. res:// can only be written when the game is run
## from the editor; an exported game saves to user:// instead.
const SCENE_EXPORT_PATH := "res://map_generation/exported/city_map.scn"
const SCENE_EXPORT_PATH_USER := "user://city_map.scn"

@onready var map: MapGenerator = $MapGenerator
@onready var camera: Camera3D = $Camera3D
@onready var info: Label = $UI/Info

var _target := Vector3.ZERO
var _yaw := 0.0
var _distance := 150.0


func _ready() -> void:
	# MapGenerator is a child, so it has already built the map in its own _ready().
	_target = map.get_map_center()
	_distance = maxf(map.width, map.height) * map.tile_size * 0.9
	_update_camera()
	var img := map.source_image
	if img == null:
		info.text = "City map could not be loaded, see the Output panel."
		return
	info.text = ("City: %d x %d px image -> %d x %d tiles (%d px per tile), %d road tiles\n" % [
			img.get_width(), img.get_height(), map.width, map.height, map.used_pixels_per_tile,
			map.get_road_cells().size()]
		+ "Sidewalk pieces: %d, open plots: %d (building density %.2f), cut corners: %d, centre-line dashes: %d\n" % [
			map.sidewalk_piece_count, map.open_plot_count, map.building_density,
			map.cut_corner_count, map.marking_dash_count]
		+ "WASD/arrows move · Q/E rotate · wheel zoom · M save tile map PNG · X export 3D map scene")


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_M:
				var path := "user://generated_map_%d.png" % Time.get_unix_time_from_system()
				if map.export_png(path) == OK:
					print("Saved tile map PNG to ", ProjectSettings.globalize_path(path))
			KEY_X:
				var path := SCENE_EXPORT_PATH if OS.has_feature("editor") else SCENE_EXPORT_PATH_USER
				var had_previous := FileAccess.file_exists(path)
				if map.export_scene(path) == OK:
					print("Exported 3D map scene to ", path, " (", ProjectSettings.globalize_path(path), ")")
					if had_previous:
						print("Previous export kept as ", MapGenerator.get_backup_path(path))
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_distance = maxf(20.0, _distance * 0.9)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_distance = minf(3000.0, _distance * 1.1)


func _process(delta: float) -> void:
	var move := Vector2.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): move.y -= 1
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): move.y += 1
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): move.x -= 1
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): move.x += 1
	if Input.is_key_pressed(KEY_Q): _yaw += delta * 1.5
	if Input.is_key_pressed(KEY_E): _yaw -= delta * 1.5
	_target += Vector3(move.x, 0, move.y).rotated(Vector3.UP, _yaw) * _distance * 0.8 * delta
	_update_camera()


func _update_camera() -> void:
	var offset := Vector3(0, _distance * 0.9, _distance * 0.4).rotated(Vector3.UP, _yaw)
	camera.position = _target + offset
	camera.look_at(_target, Vector3.UP)
