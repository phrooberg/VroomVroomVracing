extends VehicleBody3D

#TODO separate all the car data out from physics handling to allow for different car setups
# How fast the wheels turn
@export var steer_speed = 2.1
# How fast the wheels return to forward position when no steering input is given
# NOTE: Must be 0 < x < 1.0 as it's applied multiplicatively
@export var steer_return_speed = 0.7
# How far the wheels can turn
@export var steer_limit = 0.5

# Engine power
@export var engine_force_value := 3000.0
# Braking force applied by engine, slowing the car down when not accelerating. 
@export var engine_brake_force := 5

# Strength of braking force
@export var BRAKE_STRENGTH = 30.0

# Wheels, exported to be accesible to car body
@export var front_left_wheel: VehicleWheel3D
@export var front_right_wheel: VehicleWheel3D
@export var rear_left_wheel: VehicleWheel3D
@export var rear_right_wheel: VehicleWheel3D

# Wheel friction
# Lower on the rear simulates rear wheel drive (kind of, technically it's always all wheel drive)
# TODO some weird behaviour (massive snap oversteer) is caused by this, fix by adding actual RWD
@export var base_front_wheel_friction: float = 2.2
@export var base_rear_wheel_friction: float = 2.0

# Default values
var speed = 0.0
var _steer_target = 0.0
var slip_ratio = 1.0
var slip_angle = 0.0

func _physics_process(delta: float) -> void:
	_steer_target = Input.get_axis(&"turn_right", &"turn_left")
	print(_steer_target)
	_steer_target *= STEER_LIMIT
	speed = linear_velocity.length()
	
	# Apply steering
	steering = move_toward(steering, _steer_target, steer_speed * delta)
	_steer_target *= steer_return_speed # Reset steer target
	
	# Apply engine braking
	brake = engine_brake_force
	
	# Cut engine force
	# TODO replace with a rev system
	engine_force = 0.0
	
	# Restore grip when not accelerating
	if slip_ratio < 1.0:
		slip_ratio += 0.03 
	else:
		slip_ratio = 1.0
	
	# Calculate slip angle for front wheels (wheel directions relative to car direction)
	# NOTE it assumes both wheels are pointing the same direction.
	var wheel_direction = -front_left_wheel.global_transform.basis.x
	slip_angle = abs(wheel_direction.dot(linear_velocity.normalized()))

	# Apply slip angle for front wheels
	for wheel in [front_left_wheel, front_right_wheel]:
		wheel.wheel_friction_slip = base_front_wheel_friction - (slip_angle * clampf(speed / 50, 0.0, 3.0))
		
	# Apply slip angle for rear wheels
	for wheel in [rear_left_wheel, rear_right_wheel]:
		wheel.wheel_friction_slip = (base_rear_wheel_friction * slip_ratio) - (slip_angle / 20 * clampf(speed, 0.0, 3.0))


func _on_player_control_accelerate() -> void:
	engine_force = engine_force_value * sin(clampf(speed / 30, PI/3, PI))
	slip_ratio = 1.0 - clampf(engine_force / 1200 / speed, 0.0, 1.0)


func _on_player_control_reverse() -> void:
	if speed > 8.0:
		brake = BRAKE_STRENGTH
		slip_ratio = 1.0 - clampf(speed / 200, 0.0, 1.0)
		engine_force = 0.0
	else:
		engine_force = -engine_force_value


func _on_player_control_turn_left() -> void:
	_steer_target = 1.0 # Positive number means turn left
	_steer_target *= steer_limit

func _on_player_control_turn_right() -> void:
	_steer_target = -1.0 # Negative number means turn right
	_steer_target *= steer_limit
