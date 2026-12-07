extends Node3D
## Demo for MapGenerator: shows the city map (maps/City.png) with a simple camera.
## Open map_demo.tscn and press F6 (Cmd+R on Mac).
##
## Controls:
##   WASD or arrows  move camera
##   Q / E           rotate
##   mouse wheel     zoom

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
		+ "WASD/arrows move · Q/E rotate · wheel zoom")


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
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
