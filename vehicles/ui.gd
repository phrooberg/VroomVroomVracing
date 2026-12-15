extends Label

var car: VehicleBody3D
var speed_kmh : float
var gear : int
# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	# Somehow this is the best way I can find to do this
	car = get_parent().get_parent().get_parent()
	

# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	speed_kmh = car.speed * 3.6
	gear = car.gear
	text = ("%.0f" % speed_kmh) + " km/h" + "\n%s" % gear
