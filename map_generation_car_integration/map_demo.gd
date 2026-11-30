extends Node3D
## Demo for MapGenerator. Open map_demo.tscn and press F6.
##
## Controls:
##   1 / 2 / 3  load the large example maps in map_generation/maps/
##   4 ... 9    load the 64 x 64 example maps with diagonal roads
##   G          generate a brand-new random city
##   M          save the current map (one pixel per tile) to user://
##   WASD       move camera, Q / E rotate, mouse wheel zoom
##   Drag a PNG file onto the game window to build a map from it.

const EXAMPLE_MAPS := [
	"res://map_generation/maps/city_1.png",
	"res://map_generation/maps/city_2.png",
	"res://map_generation/maps/city_3.png",
	"res://map_generation/maps/diagonal_01.png",
	"res://map_generation/maps/diagonal_02.png",
	"res://map_generation/maps/diagonal_03.png",
	"res://map_generation/maps/diagonal_04.png",
	"res://map_generation/maps/diagonal_05.png",
	"res://map_generation/maps/diagonal_06.png",
]

@onready var map: MapGenerator = $MapGenerator
#@onready var camera: Camera3D = $Camera3D
@onready var info: Label = $UI/Info

var _target := Vector3.ZERO
var _yaw := 0.0
var _distance := 150.0
var _last_build_ms := 0


func _ready() -> void:
	map.map_generated.connect(_on_map_generated)
	get_window().files_dropped.connect(_on_files_dropped)
	if map.width > 0:
		_on_map_generated()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9:
				_timed(func(): map.generate_from_file(EXAMPLE_MAPS[event.keycode - KEY_1]))
			KEY_G:
				_timed(func(): map.generate_from_image(MapGenerator.make_random_city_image(48, 48)))
			KEY_M:
				var path := "user://generated_map_%d.png" % Time.get_unix_time_from_system()
				map.tile_image.save_png(path)
				print("Saved map to ", ProjectSettings.globalize_path(path))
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
	#camera.position = _target + offset
	#camera.look_at(_target, Vector3.UP)


func _timed(build: Callable) -> void:
	var start := Time.get_ticks_msec()
	build.call()
	_last_build_ms = Time.get_ticks_msec() - start
	_on_map_generated()


func _on_map_generated() -> void:
	_target = map.get_map_center()
	_distance = maxf(map.width, map.height) * map.tile_size * 0.9
	_update_camera()
	var img := map.source_image
	info.text = ("Map: %d x %d px image -> %d x %d tiles (%d px per tile), %d road tiles%s\n" % [
			img.get_width(), img.get_height(), map.width, map.height, map.used_pixels_per_tile,
			map.get_road_cells().size(),
			", built in %d ms" % _last_build_ms if _last_build_ms > 0 else ""]
		+ "1-3 large maps · 4-9 diagonal maps · G random city · M save tile map PNG\n"
		+ "WASD/arrows move · Q/E rotate · wheel zoom · drop a PNG on the window to load it")


func _on_files_dropped(files: PackedStringArray) -> void:
	for f in files:
		if f.to_lower().ends_with(".png"):
			_timed(func(): map.generate_from_file(f))
			return
