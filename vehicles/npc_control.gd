extends Node

signal accelerate
signal reverse
signal turn_right
signal turn_left
signal brake

var CRUISING_INTERVAL : float = 0.2617993878 # = 15' 
var REVERSE_INTERVAL : float = 2.7925268032 # = 160'
var REVERSE_DST_CUTOFF : float = 5.0
var MAX_SPEED_kmh : float = 75

var traffic_system : Node
var agent_car : Node3D
var destmap_ID = 0
var agent_ID : int = -2
var claimed_square_in_occupancy_map : Vector2i

var local_dest : Vector2 = Vector2.ZERO
var time_idle : float = 0.0
var local_destination : Vector3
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


func _ready() -> void:
	agent_car = self.get_parent()
	print(agent_car)
	if(traffic_system == null):
		traffic_system = get_node("/root/TrafficManager").get_script()
	
	if(traffic_system != null):
		local_destination = traffic_system.find_next_sqr(self)
	
	destination_line = MeshInstance3D.new()
	destination_line.mesh = ImmediateMesh.new()
	m_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m_material.albedo_color = Color.GREEN
	
	get_node("/root/Node").add_child.call_deferred(destination_line)
	destination_line.name = str("DestinationLine(", agent_ID, ")")

func _process(_delta) -> void:
	destination_line.mesh.clear_surfaces()
	destination_line.mesh.surface_begin(Mesh.PRIMITIVE_LINES, m_material)
	destination_line.mesh.surface_add_vertex(agent_car.position)
	destination_line.mesh.surface_add_vertex(local_destination)
	destination_line.mesh.surface_end()
	
	if(agent_car.global_position.distance_to(local_destination) < 1.0):
		local_destination = traffic_system.find_next_sqr(self)
	
	var vehicle_forward_vector : Vector3 = Vector3.FORWARD.rotated(Vector3.UP, agent_car.rotation.y)
	var destination_vector : Vector3 = (agent_car.position - local_destination).normalized()
	var dst : float = destination_vector.length()
	var angle_diff = vehicle_forward_vector.signed_angle_to(destination_vector, Vector3.UP)
	
	agent_car.set_speed(dst) # 10m -> 10km/h
	
	if(abs(angle_diff) > CRUISING_INTERVAL):
		if(angle_diff < 0.0):
			_turn_right()
		if(angle_diff > 0.0):
			_turn_left()
			
	if(abs(angle_diff) > REVERSE_INTERVAL && dst < REVERSE_DST_CUTOFF):
		_reverse()
	else:
		_accelerate()
	
