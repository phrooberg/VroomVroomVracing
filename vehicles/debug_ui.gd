extends Label

var car: VehicleBody3D
var traffic_manager : Node3D
# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	# Somehow this is the best way I can find to do this
	car = get_parent().get_parent().get_parent()
	traffic_manager = get_node("/root/Node/TrafficManager")

# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(_delta: float) -> void:
	text = "Steer Angle: %.4f" % car.steering + "\n\n"
	
	text += "Engine Force: %.1f" % car.engine_force + "\n"
	text += "Brake Force: %.1f" % car.brake + "\n\n"
	
	text += "Slip Ratio: %.3f" % car.slip_ratio + "\n"
	text += "Slip Angle: %.4f" % car.slip_angle + "\n\n"
	
	text += "Grip:\nFL: %.1f " % car.front_left_wheel.wheel_friction_slip 
	text += "FR: %.1f\n" % car.front_right_wheel.wheel_friction_slip
	text += "RL: %.1f " % car.rear_left_wheel.wheel_friction_slip
	text += "RR: %.1f" % car.rear_right_wheel.wheel_friction_slip
	
	# Traffic manager stuff
	if(traffic_manager == null):
		text += "\n\nNo Traffic Manager Found"
		return
	text += str("\n\nNPC cars: ", traffic_manager.N_test_cars)
	text += str("\nViewed Map: ", traffic_manager.viewed_map)
	text += str("\nFollowed Car: ", traffic_manager.followed_car)
