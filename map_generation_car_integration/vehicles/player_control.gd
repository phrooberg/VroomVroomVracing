extends Node

signal accelerate
signal reverse
signal turn_right
signal turn_left


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	pass # Replace with function body.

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
