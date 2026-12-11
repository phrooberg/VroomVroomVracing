extends Node

signal accelerate
signal reverse
signal turn_right
signal turn_left


var CRUISING_INTERVAL : float = 0.25 # about 15 degrees
@export var traffic_system : Node
var destmap_ID = 0
var agent_ID : int = -2
var claimed_square_in_occupancy_map : Vector2i
var local_dest : Vector2 = Vector2.ZERO
var time_idle : float = 0.0
@export var local_destination : Vector3
@export var destination_line : MeshInstance3D
var m_material : ORMMaterial3D = ORMMaterial3D.new()

func _accelerate() -> void:
	emit_signal("accelerate")
		
func _reverse() -> void:
	emit_signal("reverse")
	
func _turn_right() -> void:
	emit_signal("turn_right")
		
func _turn_left() -> void:
	emit_signal("turn_left")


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
	
	_turn_right()
	_accelerate()
	return
	
	
	if(self.global_position.distance_to(local_destination) < 1.0):
		local_destination = traffic_system.find_next_sqr(self)
	
	var vehicle_forward_vector : Vector3 = Vector3.FORWARD.rotated(Vector3.UP, self.rotation.y)
	var destination_vector : Vector3 = (self.position - local_destination).normalized()
	var angle_diff = vehicle_forward_vector.signed_angle_to(destination_vector, Vector3.UP)
	
	if(abs(angle_diff) > CRUISING_INTERVAL):
		if(angle_diff < 0.0):
			print("_turn_left")
			_turn_left()
		if(angle_diff > 0.0):
			print("_turn_right")
			_turn_right()
			
	_accelerate()
	#if(randf() > 0.50):
		#print("_accelerate")
	
	
