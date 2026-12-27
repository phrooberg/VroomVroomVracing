extends Node

signal accelerate
signal reverse
signal turn_right
signal turn_left

var claimed_square_in_occupancy_map : Vector2i
var traffic_manager : Node3D

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	traffic_manager = get_node("/root/Node/TrafficManager")

# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(_delta: float) -> void:
	if Input.is_action_pressed(&"accelerate"):
		emit_signal("accelerate")
		
	if Input.is_action_pressed(&"reverse"):
		emit_signal("reverse")
		
	if Input.is_action_pressed(&"turn_right"):
		emit_signal("turn_right")
		
	if Input.is_action_pressed(&"turn_left"):
		emit_signal("turn_left")
	
	if(traffic_manager != null):
		traffic_manager.register_player_in_occupation_map(self)
