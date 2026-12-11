extends Label

var car: VehicleBody3D
# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	# Somehow this is the best way I can find to do this
	car = get_parent().get_parent().get_parent()

# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	text = "Steer Angle: %.4f" % car.steering + "\n\n"
	
	text += "Engine Force: %.1f" % car.engine_force + "\n"
	text += "Brake Force: %.1f" % car.brake + "\n\n"
	
	text += "Slip Ratio: %.3f" % car.slip_ratio + "\n"
	text += "Slip Angle: %.4f" % car.slip_angle + "\n\n"
	
	text += "Grip:\nFL: %.1f " % car.front_left_wheel.wheel_friction_slip 
	text += "FR: %.1f\n" % car.front_right_wheel.wheel_friction_slip
	text += "RL: %.1f " % car.rear_left_wheel.wheel_friction_slip
	text += "RR: %.1f" % car.rear_right_wheel.wheel_friction_slip
