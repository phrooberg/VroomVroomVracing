extends VehicleBody3D

@export var STEER_SPEED = 2.1
@export var STEER_LIMIT = 0.5
@export var BRAKE_STRENGTH = 20.0

@export var engine_force_value := 3000.0

@export var front_left_wheel: VehicleWheel3D
@export var front_right_wheel: VehicleWheel3D
@export var rear_left_wheel: VehicleWheel3D
@export var rear_right_wheel: VehicleWheel3D

@export var base_front_wheel_friction: float = 2.2
@export var base_rear_wheel_friction: float = 2.0
@export var speed: float = 0.0

var previous_speed := linear_velocity.length()
var _steer_target := 0.0
var slip_ratio = 1.0
var slip_angle = 0.0

@export var traffic_system : Node
var destmap_ID = 0
var agent_ID : int = -2
var claimed_square_in_occupancy_map : Vector2i
var local_dest : Vector2 = Vector2.ZERO
var time_idle : float = 0.0
@export var local_destination : Vector3 = Vector3(0,1,8)
@export var destination_line : MeshInstance3D
var m_material : ORMMaterial3D = ORMMaterial3D.new()

func _ready() -> void:
	local_destination = traffic_system.find_next_sqr(self)
	destination_line = MeshInstance3D.new()
	destination_line.mesh = ImmediateMesh.new()
	m_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m_material.albedo_color = Color.GREEN
	
	add_sibling.call_deferred(destination_line)

func _process(_delta) -> void:
	destination_line.mesh.clear_surfaces()
	destination_line.mesh.surface_begin(Mesh.PRIMITIVE_LINES, m_material)
	destination_line.mesh.surface_add_vertex(self.global_position)
	destination_line.mesh.surface_add_vertex(local_destination)
	destination_line.mesh.surface_end()

func _physics_process(delta: float) -> void:
	
	if(self.global_position.distance_to(local_destination) < 1.0):
		local_destination = traffic_system.find_next_sqr(self)
	
	var vehicle_forward_vector : Vector3 = Vector3.FORWARD.rotated(Vector3.UP, self.rotation.y)
	var destination_vector : Vector3 = (self.position - local_destination).normalized()
	var angle_diff = vehicle_forward_vector.signed_angle_to(destination_vector, Vector3.UP)
	print("Forward: ", vehicle_forward_vector, " Destination Vector: ", destination_vector)
	
	var steer_weight : float = 5.0
	
	_steer_target = steer_weight*clampf(angle_diff/PI, -1.0, 1.0)
	_steer_target *= STEER_LIMIT
	
	print("angle_diff: ", roundf(angle_diff*(180/PI)), " steer_target: ", _steer_target)
	
	speed = linear_velocity.length()
	brake = 5
	engine_force = 0.0
	
	if slip_ratio < 1.0:
		slip_ratio += 0.03
	else:
		slip_ratio = 1.0
	
	if true:
		engine_force = engine_force_value * sin(clampf(speed / 30, PI/3, PI))
		engine_force *= 0.25
		engine_force *= 1.02 - absf(angle_diff)/PI
		engine_force = maxf(engine_force, 0.0)
		print("Engine force: ", engine_force)
		#print(speed)
		slip_ratio = 1.0 - clampf(engine_force / 1200 / speed, 0.0, 1.0)
		
	#if Input.is_action_pressed(&"reverse"):
		#if speed > 8.0:
			#brake = 30
			#slip_ratio = 1.0 - clampf(speed / 200, 0.0, 1.0)
			#engine_force = 0.0
		#else:
			#engine_force = -engine_force_value

	steering = move_toward(steering, _steer_target, STEER_SPEED * clamp(speed / 10, 1, 2) * delta)
	previous_speed = linear_velocity.length()
	
	var wheel_direction = -front_left_wheel.global_transform.basis.x
	slip_angle = abs(wheel_direction.dot(linear_velocity.normalized()))
	#print(slip_angle)


	for wheel in [front_left_wheel, front_right_wheel]:
		wheel.wheel_friction_slip = base_front_wheel_friction - (slip_angle * clampf(speed / 50, 0.0, 3.0))
		
	for wheel in [rear_left_wheel, rear_right_wheel]:
		wheel.wheel_friction_slip = (base_rear_wheel_friction * slip_ratio) - (slip_angle / 20 * clampf(speed, 0.0, 3.0))
