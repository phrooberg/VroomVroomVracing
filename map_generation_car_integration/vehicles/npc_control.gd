extends Node

signal accelerate
signal reverse
signal turn_right
signal turn_left

func _accelerate() -> void:
		emit_signal("accelerate")
		
func _reverse() -> void:
		emit_signal("reverse")
		
func _turn_right() -> void:
		emit_signal("turn_right")
		
func _turn_left() -> void:
		emit_signal("turn_left")

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	pass # Replace with function body.


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(_delta: float) -> void:
	pass
