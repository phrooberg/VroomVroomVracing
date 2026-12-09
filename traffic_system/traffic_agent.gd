extends Node2D

@export var traffic_system : Node
@export var destination_ui_point : Sprite2D
var destmap_ID = 0
var agent_ID : int = -2
var claimed_square_in_occupancy_map : Vector2i
var local_dest : Vector2 = Vector2.ZERO
var time_idle : float = 0.0
var speed : float = 6.0 + 6.0*randf()
var debug : bool = false

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	local_dest = traffic_system.find_next_sqr(self)

# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	
	var distance = local_dest.distance_to(self.position)
	var travel_dir : Vector2 = (self.position - local_dest)
	travel_dir = travel_dir.normalized()
	
	if(debug): print("Pos: ", self.position, "Dest: ", local_dest, "Dist: ", distance)
	
	if(traffic_system.register_agent_in_collision_map(self)):
		time_idle = 0.0
		self.position -= travel_dir * delta * speed
		self.look_at(local_dest)
	else: time_idle += delta
	
	if(traffic_system.followed_car == agent_ID):
		print(time_idle)
		self.modulate = Color(1.0, 0.0, 0.0, 1.0)
	else:
		self.modulate = Color(1.0, 1.0, 1.0, 0.5)
		
	
	if(distance < 0.25 || time_idle > 2.0):
		local_dest = traffic_system.find_next_sqr(self)
		
