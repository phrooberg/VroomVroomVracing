extends Node

signal accelerate
signal reverse
signal turn_right
signal turn_left
signal brake

@export var debug_mode : bool

var CRUISING_INTERVAL : float = 0.3490658504 # = 20' 
var REVERSE_INTERVAL : float = 2.7925268032 # = 160'
var REVERSE_DST_CUTOFF : float = 5.0
var MAX_SPEED_kmh : float = 30
var MAX_SPEED_ms : float = MAX_SPEED_kmh / 3.6
var NAV_DEPTH : int = 6
var dist_to_dest_threshhold : float = 0.75

var SPEED_FALL_OFF_EXPONENT : float = 1.0 # Larger value => quicker cut-off	
var MIN_SPEED_RATIO : float = 0.05 # minimum speed of MIN_SPEED_RATIO * MAX_SPEED_kmh

func calc_speed_multiplier(avg_angle : float) -> float:
	return maxf(MIN_SPEED_RATIO, pow((cos(2*avg_angle)+1)/2, SPEED_FALL_OFF_EXPONENT))

var traffic_manager : Node
var agent_car : Node3D
var destmap_ID = 0
var agent_ID : int = -2
var claimed_square_in_occupancy_map : Vector2i

var local_dest : Vector2 = Vector2.ZERO
var time_idle : float = 0.0
var navigation_queue : Array
var destination_line : MeshInstance3D

var m_material : ORMMaterial3D = ORMMaterial3D.new()

func _accelerate() -> void:
	emit_signal("accelerate")
		
func _reverse() -> void:
	emit_signal("reverse")
	
func _turn_right() -> void:
	emit_signal("turn_right")
		
func _turn_left() -> void:
	emit_signal("turn_left")

func _brake() -> void:
	emit_signal("brake")

var _weighted_avg_dir : Vector3 = Vector3.ZERO
func draw_destination_line() -> void:	
	destination_line.mesh.clear_surfaces()
	destination_line.mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP, m_material)
	destination_line.mesh.surface_add_vertex(agent_car.position + _weighted_avg_dir*10)
	destination_line.mesh.surface_add_vertex(agent_car.position)
	
	for n in range(navigation_queue.size()):
		destination_line.mesh.surface_add_vertex(navigation_queue[n])
		
	destination_line.mesh.surface_end()
		
func calc_straightness() -> float:
	# For some reason the 'vehicle_forward_vector' must be negated
	var vehicle_forward_vector : Vector3 = -Vector3.FORWARD.rotated(Vector3.UP, agent_car.rotation.y)
	var weigthed_avg_dir : Vector3 = navigation_queue[0] - agent_car.position
	
	for n in range(navigation_queue.size()):
		weigthed_avg_dir += (navigation_queue[n] - agent_car.position)  / (n+1)
	
	weigthed_avg_dir = weigthed_avg_dir.normalized()
	_weighted_avg_dir = weigthed_avg_dir
	var weigthed_avg_angle_diff = vehicle_forward_vector.signed_angle_to(weigthed_avg_dir, Vector3.UP)
	return weigthed_avg_angle_diff

func _ready() -> void:
	agent_car = self.get_parent()
	if(traffic_manager == null):
		traffic_manager = get_node("/root/TrafficManager").get_script()
	
	if(traffic_manager != null):
		navigation_queue = traffic_manager.find_next_sqrs(self, NAV_DEPTH)
	
	destination_line = MeshInstance3D.new()
	destination_line.mesh = ImmediateMesh.new()
	m_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m_material.albedo_color = Color.GREEN
	
	get_node("/root/Node").add_child.call_deferred(destination_line)
	destination_line.name = str("DestinationLine(", agent_ID, ")")

func _process(_delta) -> void:
	if (debug_mode): draw_destination_line()
	
	if(agent_car.global_position.distance_to(navigation_queue[0]) < dist_to_dest_threshhold):
		navigation_queue = traffic_manager.find_next_sqrs(self, NAV_DEPTH)
	
	var vehicle_forward_vector : Vector3 = Vector3.FORWARD.rotated(Vector3.UP, agent_car.rotation.y)
	var destination_vector : Vector3
	var straightness_factor : float = 0.0
	if(navigation_queue.size() != 0):
		destination_vector = (agent_car.position - navigation_queue[0]).normalized()
		straightness_factor = calc_straightness()
	else:
		destination_vector = Vector3.ZERO
		
	var dst : float = destination_vector.length()
	var angle_diff = vehicle_forward_vector.signed_angle_to(destination_vector, Vector3.UP)
	
	# 3.142  PI = 180 degrees
	var adjusted_speed : float = calc_speed_multiplier(straightness_factor)*MAX_SPEED_kmh
	agent_car.set_speed(adjusted_speed)
	#print(	"  Straightness: ", straightness_factor, 
	#		"\n  Max Speed: ", adjusted_speed, 
	#		"\n  Velocity: ", agent_car.linear_velocity.length())
	
	if(abs(angle_diff) > CRUISING_INTERVAL):
		if(angle_diff < 0.0):
			_turn_right()
		if(angle_diff > 0.0):
			_turn_left()
		
	if(traffic_manager.register_agent_in_occupation_map(self)):
		if(abs(angle_diff) > REVERSE_INTERVAL && dst < REVERSE_DST_CUTOFF):
			_reverse()
		elif (agent_car.linear_velocity.length() < adjusted_speed):
			_accelerate()
			time_idle = 0
		else:
			_brake()
	else:
		_brake()
	
	time_idle += _delta
