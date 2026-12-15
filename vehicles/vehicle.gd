extends VehicleBody3D

#TODO separate all the car data out from physics handling to allow for different car setups
# How fast the wheels turn
@export var steer_speed = 3.5
# How fast the wheels return to forward position when no steering input is given
# TODO Make it adjust steer_speed also, not just steer target as that is still limited by steer_speed.
# NOTE: Must be 0 < x < 1.0 as it's applied multiplicatively
@export var steer_return_speed = 0.5
# How far the wheels can turn
@export var steer_limit = 0.5

# Engine power
@export var engine_force_value := 3000.0
# Braking force applied by engine, slowing the car down when not accelerating. 
@export var engine_brake_force := 5
# Current Gear, currently assumes 6 gears: 5 forward + reverse (gear 0)
@export var gear := 1

# Strength of braking force
@export var BRAKE_STRENGTH = 35.0

# Wheels, exported to be accesible to car body
@export var front_left_wheel: VehicleWheel3D
@export var front_right_wheel: VehicleWheel3D
@export var rear_left_wheel: VehicleWheel3D
@export var rear_right_wheel: VehicleWheel3D

# Wheel friction
# Lower on the rear simulates rear wheel drive (kind of, technically it's always all wheel drive)
# TODO increase grip at higher speeds to turn correctly
@export var base_front_wheel_friction: float = 2.2
@export var base_rear_wheel_friction: float = 2.0

# Default values
@export var speed: float = 0.0
@export var _steer_target = 0.0
@export var slip_ratio = 1.0
@export var slip_angle = 0.0
@export var Acc_Force_Amplitude = 1.0

func _physics_process(delta: float) -> void:
	speed = linear_velocity.length()
	
	# Apply steering
	steering = move_toward(steering, _steer_target, steer_speed * delta)
	_steer_target *= steer_return_speed # Reset steer target
	
	# Apply engine braking
	brake = engine_brake_force
	
	# Gradually decrease engine force
	engine_force *= 0.95
	
	# duct tape test solution, TODO clean up and make nicer
	var lower_gear_force = (sin(clampf(speed / 30, 0, 2*PI) + (2 - (gear - 1))) / (gear - 1))
	var current_gear_force = (sin(clampf(speed / 30, 0, 2*PI) + (2 - gear)) / gear)
	var higher_gear_force = (sin(clampf(speed / 30, 0, 2*PI) + (2 - (gear + 1))) / (gear + 1))
	print(lower_gear_force)
	print(current_gear_force)
	print(higher_gear_force)
	
	if higher_gear_force > current_gear_force: #Shift up
		gear += 1
		print("gear up")
	elif lower_gear_force > current_gear_force && gear > 1: #Shift down
		gear -= 1
		print("gear down")
	
	# Restore grip when not accelerating or braking
	# TODO clean up into a nicer method that doesn't just set it to 1
	if slip_ratio < 1.0:
		slip_ratio += 0.03 
	else:
		slip_ratio = 1.0
	# Calculate slip angle for front wheels (wheel directions relative to car direction)
	# NOTE it assumes both wheels are pointing the same direction.
	var wheel_direction = -front_left_wheel.global_transform.basis.x
	slip_angle = abs(wheel_direction.dot(linear_velocity.normalized()))
	if slip_angle < 0.5:
		slip_angle *= 0.1
		
	# Apply slip angle for front wheels
	for wheel in [front_left_wheel, front_right_wheel]:
		wheel.wheel_friction_slip = base_front_wheel_friction - (slip_angle * clampf(speed / 50, 0.0, 3.0))
		
	# Apply slip angle for rear wheels
	for wheel in [rear_left_wheel, rear_right_wheel]:
		wheel.wheel_friction_slip = (base_rear_wheel_friction * slip_ratio) - (slip_angle / 20 * clampf(speed, 0.0, 3.0))


func _on_player_control_accelerate() -> void:
	engine_force = engine_force_value * (sin(clampf(speed / 30, 0, 2*PI) + (2 - gear)) / gear)
	slip_ratio = 1.0 - clampf(engine_force / 1000 / speed, 0.0, 0.93)
	if slip_ratio > 0.8:
		slip_ratio = 1.0
	


func _on_player_control_reverse() -> void:
	if speed > 8.0:
		slip_ratio = clampf(BRAKE_STRENGTH / speed, 0.0, 1.0)
		# Decrease brake strength by slip ratio to simulate wheels slipping 
		# (reducing brake force as braking then only happens by friction between tire and ground, 
		# rather than wheel and brakes)
		brake = BRAKE_STRENGTH * (mass / 100) * slip_ratio / clampf((speed ** 2), 0.0, 5.0)
		engine_force = 0.0
	else:
		engine_force = -engine_force_value
		#gear = 0


func _on_player_control_turn_left() -> void:
	_steer_target = 1.0 # Positive number means turn left
	_steer_target *= steer_limit

func _on_player_control_turn_right() -> void:
	_steer_target = -1.0 # Negative number means turn right
	_steer_target *= steer_limit
