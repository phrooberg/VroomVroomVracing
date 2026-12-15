extends VehicleBody3D

#TODO separate all the car data out from physics handling to allow for different car setups
# How fast the wheels turn
@export var steer_speed = 3.5
# How fast the wheels return to forward position when no steering input is given
# TODO Make it adjust steer_speed also, not just steer target as that is still limited by steer_speed.
# NOTE: Must be 0 < x < 1.0 as it's applied multiplicatively
@export var steer_return_speed = 0.5
# How far the wheels can turn
@export var steer_limit = 0.7

# Engine power
@export var engine_force_value := 1000.0
# Braking force applied by engine, slowing the car down when not accelerating. 
@export var engine_brake_force := 5

# Strength of braking force
@export var BRAKE_STRENGTH = 25.0

# Wheels, exported to be accesible to car body
@export var front_left_wheel: VehicleWheel3D
@export var front_right_wheel: VehicleWheel3D
@export var rear_left_wheel: VehicleWheel3D
@export var rear_right_wheel: VehicleWheel3D

@export var gear = 1

# Default values
@export var speed: float = 0.0
@export var _steer_target = 0.0
@export var slip_ratio = 1.0
@export var slip_angle = 0.0

# NPC control: top speed
@export	var top_speed_kmh = 50 # Actual top speed will be a tiny amount below this
@export	var top_speed_ms = top_speed_kmh / 3.6

func set_speed(new_speed_kmh : float) -> void:
	top_speed_kmh = new_speed_kmh
	top_speed_ms = top_speed_kmh / 3.6

func _ready() -> void:
	front_left_wheel.wheel_friction_slip = 3.0
	front_right_wheel.wheel_friction_slip = 3.0
	rear_left_wheel.wheel_friction_slip = 3.0
	rear_right_wheel.wheel_friction_slip = 3.0
	
func _physics_process(delta: float) -> void:
	speed = linear_velocity.length()
	
	# Apply steering
	steering = move_toward(steering, _steer_target, steer_speed * delta)
	_steer_target *= steer_return_speed # Reset steer target
	
	# Apply engine braking
	brake = engine_brake_force
	
	# Gradually decrease engine force
	engine_force *= 0.95

#NOTE brake function in case you want to have a brake that doesn't go into reverse
func _on_NPC_control_brake() -> void:
	brake = BRAKE_STRENGTH * (mass / 500)
	engine_force = 0.0

func _on_NPC_control_accelerate() -> void:
	engine_force = engine_force_value * (1/(exp((speed/top_speed_ms)**top_speed_ms)))
	#print(speed)

func _on_NPC_control_reverse() -> void:
	if speed > 6.0:
		brake = BRAKE_STRENGTH * (mass / 500)
		engine_force = 0.0
	else:
		engine_force = -engine_force_value

func _on_NPC_control_turn_left() -> void:
	_steer_target = 1.0 # Positive number means turn left
	_steer_target *= steer_limit

func _on_NPC_control_turn_right() -> void:
	_steer_target = -1.0 # Negative number means turn right
	_steer_target *= steer_limit
