extends Sprite3D
@export var debug_mode : bool
@export var info_txt_box : Label
@export var base_texture: Texture2D
@export var test_car_tscn : Resource
var agents : Array = []
@export var N_test_cars : int
@export var followed_car : int = -1
@export var idle_time_weight : float = 1.0

var x_size = 0
var y_size = 0

# Contains distances to destinations Array(Array(float))
@export var N_maps : int
var destination_maps : Array = []
var viewed_map : int = 0

# Contains lane directions Array(Vector2)
var direction_map : Array = [] 

# Contains information on whether a square is occupied or not Array(int)
var occupancy_map : Array = []

func get_dst(x: int, y: int, destmap_ID : int) -> float:
	return destination_maps[destmap_ID][x][y]

func get_dst_v(v : Vector2i, destmap_ID : int) -> float:
	return destination_maps[destmap_ID][v.x][v.y]

func set_dst(x: int, y: int, val: float, destmap_ID : int):
	destination_maps[destmap_ID][x][y] = val
	
func set_dst_v(v : Vector2i, val: float, destmap_ID : int):
	destination_maps[destmap_ID][v.x][v.y] = val
	
func get_dir(x: int, y: int) -> Vector2:
	return 	direction_map[x][y]

func get_dir_v(v : Vector2i) -> Vector2:
	return direction_map[v.x][v.y]

func set_dir(x: int, y: int, val: float):
	direction_map[x][y] = val
	
func set_dir_v(v : Vector2i, val: float):
	direction_map[v.x][v.y] = val

func vec_NAN(vec : Vector2) -> bool:
	return (is_nan(vec.x) || is_nan(vec.y))

#var coord_offset_w : float = texture.get_width()/2.0 - 0.5
#var coord_offset_h : float = texture.get_height()/2.0 - 0.5

func to_map_coords(vec : Vector3) -> Vector2i:
	return Vector2i(floor(vec.x/pixel_size), floor(vec.z/pixel_size))
	
func to_world_coords(vec : Vector2i) -> Vector3:
	return Vector3((vec.x+0.5)*pixel_size, 0.23, (vec.y+0.5)*pixel_size)
	
func find_random_destination() -> Vector2i:
	var dest = Vector2i(0,0)
	while (true):
		dest.x = randi() % x_size
		dest.y = randi() % y_size
		if(!vec_NAN(get_dir(dest.x, dest.y))): 
			break # Break if valid square
	return dest

var N = Vector2i(0,-1)
var cN = Color.BLUE
var S = Vector2i(0,1)
var cS = Color.YELLOW
var W = Vector2i(-1,0)
var cW = Color.GREEN
var E = Vector2i(1,0)
var cE = Color.RED

var cNE = Color.from_rgba8(255,0,128,255)
var NE = N+E
var cNW = Color.from_rgba8(0,255,128,255)
var NW = N+W
var cSE = Color.from_rgba8(128,0,255,255)
var SE = S+E
var cSW = Color.from_rgba8(255,128,0,255)
var SW = S+W

var cAny = Color.WHITE
var cSideWalk = Color.from_rgba8(128,128,128,255)

func are_directions_compatible(dir_A : Vector2, dir_B : Vector2) ->bool:
	var angle_AB = dir_A.angle_to(dir_B)
	return (abs(angle_AB) < 1.6) # approx. +/- 45 degrees
	

func col_to_str(col : Color) ->String:
	if(col == cN): return "cN(B)"
	if(col == cS): return "cS(Y)"
	if(col == cW): return "cW(G)"
	if(col == cE): return "cE(R)"
	if(col == cNE): return "cNE(P)"
	if(col == cNW): return "cNW(C)"
	if(col == cSE): return "cSE(M)"
	if(col == cSW): return "cSW(O)"
	if(col == cAny): return "cAny(W)"
	if(col == cSideWalk): return "cSideWalk"
	if(col == Color.BLACK): return "BLACK"
	return str(col)
	
func col_to_vec(col : Color) ->Vector2:
	if(col == cN): return Vector2(N)
	if(col == cS): return Vector2(S)
	if(col == cW): return Vector2(W)
	if(col == cE): return Vector2(E)
	if(col == cNE): return Vector2(NE)
	if(col == cNW): return Vector2(NW)
	if(col == cSE): return Vector2(SE)
	if(col == cSW): return Vector2(SW)
	if(col == Color.BLACK): return Vector2(NAN,NAN)
	if(col == cSideWalk): return Vector2(NAN,NAN)
	if(col == cAny): return Vector2(0,0)
	else: push_error("Unknown color: ", col, " could not be converted to vector")
	return Vector2(NAN,NAN)

func is_passable_v(sqr_dir : Vector2, nbr_dir : Vector2, dir : Vector2) ->bool:
	if(vec_NAN(sqr_dir) || vec_NAN(nbr_dir)): return false
	return are_directions_compatible(sqr_dir, nbr_dir) && are_directions_compatible(sqr_dir, dir) && are_directions_compatible(dir, nbr_dir)

func within_bounds(pos : Vector2i) -> bool:
	return pos.x >= 0 && pos.x < x_size && pos.y >= 0 && pos.y < y_size

func visit_nbrs(pos : Vector2i, bfs_array : Array, destmap_ID : int) -> void:
	var c_val = get_dst_v(pos, destmap_ID) # Distance
	var c_dir = get_dir_v(pos) # Current lane direction
	var nbr_dir = Vector2(NAN, NAN)
	var nbr_val = INF
	
	#print("->", vec, " C: ", col_to_str(c_col), " v: ", c_val)
	for dir in [N,S,W,E,NE,NW,SE,SW]:
		if (!within_bounds(pos - dir)): continue
		
		nbr_dir = get_dir_v(pos - dir)
		nbr_val = get_dst_v(pos - dir, destmap_ID)
		#print("  <", vec-dir, "> P: ", is_passable(c_col, nbr_col, dir)," ", col_to_str(nbr_col), " | v:", get_sqr_v(vec + dir), " > ", c_val + 1.0)
		if(is_passable_v(c_dir, nbr_dir, dir) && nbr_val > c_val + dir.length()):
			set_dst_v(pos - dir, c_val + dir.length(), destmap_ID)
			bfs_array.append(pos - dir)

func initialize_traffic_maps() -> void:
	destination_maps.resize(N_maps)
	destination_maps.fill([]) # All destination-maps start from this template
	var dir_img = base_texture.get_image()
	dir_img.decompress()
	
	var initial_destmap_setup : Array = []
	for x in x_size:
		direction_map.append([])
		initial_destmap_setup.append([])
		
		occupancy_map.append([])
		occupancy_map[x].resize(y_size)
		occupancy_map[x].fill(-1)
		
		for y in y_size:
			direction_map[x].append(col_to_vec(dir_img.get_pixel(x, y)))
			if(dir_img.get_pixel(x, y) == Color.BLACK):
				initial_destmap_setup[x].append(-1.0) # Impassable square
			else:
				initial_destmap_setup[x].append(INF) # Passable square
	
	for destmap_ID in range(0, N_maps):
		destination_maps[destmap_ID] = initial_destmap_setup.duplicate(true)
		var dest = find_random_destination()
		set_dst_v(dest, 0.0, destmap_ID)
		var bfs_array = []
		var new_bfs_array = []
		visit_nbrs(dest, bfs_array, destmap_ID)
	
		while(bfs_array.size() != 0):
			new_bfs_array.clear()
			for vec in bfs_array:
				visit_nbrs(vec, new_bfs_array, destmap_ID)
			bfs_array = new_bfs_array.duplicate()

func draw_destination_map(destmap_ID : int) ->void:
	if(destmap_ID == -1): 
		draw_occupancy_map()
		return
	var destmap_img = Image.create(x_size, y_size, false, Image.FORMAT_RGBA8)
	var largest_value = 0
	for x in x_size:
		for y in y_size:
			if(get_dst(x,y, destmap_ID) > largest_value && get_dst(x,y, destmap_ID) != INF):
				largest_value = get_dst(x,y, destmap_ID)
	var sqr_val = 0.0
	for x in x_size:
		for y in y_size:
			sqr_val = get_dst(x, y, destmap_ID)
			if(sqr_val == -1): destmap_img.set_pixel(x,y, Color.BLACK)
			elif(sqr_val == INF): destmap_img.set_pixel(x,y, Color.ORANGE)
			elif(sqr_val == 0): destmap_img.set_pixel(x,y, Color.LIME_GREEN)
			else: 
				var col : Color = Color(0.4, 0.4, 0.4, 1.0)
				col.r = 1.0-pow(sqr_val/largest_value, 0.5)
				col.g = 1.0-pow(abs((sqr_val-(largest_value/4))/(largest_value/4)), 0.5)
				col.b = 1.0-pow(abs((sqr_val-(largest_value/1.5))/(largest_value/1.5)), 0.5)
				destmap_img.set_pixel(x, y, col)
	self.texture = ImageTexture.create_from_image(destmap_img)

func draw_occupancy_map() -> void:
	var occmap_img = Image.create(x_size, y_size, false, Image.FORMAT_RGBA8)
	for x in x_size:
		for y in y_size:
			if(occupancy_map[x][y] != -1):
				occmap_img.set_pixel(x, y, Color.RED)
			elif(vec_NAN(direction_map[x][y])):
				occmap_img.set_pixel(x, y, Color.BLACK)
			else:
				occmap_img.set_pixel(x, y, Color.WHITE)
				
	self.texture = ImageTexture.create_from_image(occmap_img)

# Returns true if agent can keep going to local destination.
# Returns false if agent cannot.
func register_agent_in_occupation_map(agent : Node) -> bool:
	# Physical position of agent
	var agent_sqr : Vector2i = to_map_coords(agent.agent_car.position)
	
	# Update claimed square if needed
	if (agent_sqr != agent.claimed_square_in_occupancy_map):
		occupancy_map[agent.claimed_square_in_occupancy_map.x][agent.claimed_square_in_occupancy_map.y] = -1
		occupancy_map[agent_sqr.x][agent_sqr.y] = agent.agent_ID
		agent.claimed_square_in_occupancy_map = agent_sqr
		
	var local_agent_destination : Vector2i = to_map_coords(agent.navigation_queue[0])
	var loc_dest_val = occupancy_map[local_agent_destination.x][local_agent_destination.y]
	
	return (loc_dest_val == -1 || loc_dest_val == agent.agent_ID)

var PLAYER_ID = -3
func register_player_in_occupation_map(agent : Node) -> void:
	#print("agent = ", agent)
	var player_sqr : Vector2i = to_map_coords(agent.get_parent().global_position)
		# Update claimed square if needed
	if (player_sqr != agent.claimed_square_in_occupancy_map):
		occupancy_map[agent.claimed_square_in_occupancy_map.x][agent.claimed_square_in_occupancy_map.y] = -1
		occupancy_map[player_sqr.x][player_sqr.y] = PLAYER_ID
		agent.claimed_square_in_occupancy_map = player_sqr

func _find_next_sqrs(agent : Node, current_sqr : Vector2i, depth : int, max_depth : int, sqr_array : Array) -> void:
	var agent_lane_dir : Vector2 = get_dir_v(current_sqr)
	var nbr_sqr : Vector2i
	var nbr_val : float = INF
	var nbr_lane_dir = Vector2(NAN, NAN)
	var lowest_val : float = INF
	var candidate_sqr : Vector2i = current_sqr
	for dir in [N, S, W, E, NE, NW, SE, SW]:
		nbr_val = get_dst_v(current_sqr + dir, agent.destmap_ID)
		nbr_lane_dir = get_dir_v(current_sqr + dir)
		
		# Add idle-time weight to neighbor value if it is not occupied
		nbr_sqr = Vector2i(current_sqr + dir)
		if(occupancy_map[nbr_sqr.x][nbr_sqr.y] == -1 && depth == 0): 
			nbr_val -= agent.time_idle * idle_time_weight
			
		if (nbr_val < lowest_val && nbr_val != -1 && is_passable_v(agent_lane_dir, nbr_lane_dir, dir)):
			lowest_val = nbr_val
			candidate_sqr = current_sqr + dir
			
	if (lowest_val == 0.0):
		agent.destmap_ID = randi_range(0, N_maps-1)
		if(agent.agent_ID == followed_car):
			viewed_map = agent.destmap_ID
			draw_destination_map(viewed_map)
	#if (lowest_val == INF):
	#	printerr("WARNING: Nav. Error at depth = ", depth, " ", agent.name, " -> destination: ", agent.destmap_ID, " cannot find a valid route.")
		
	sqr_array.append(to_world_coords(candidate_sqr))
	if(depth < max_depth):
		_find_next_sqrs(agent, candidate_sqr, depth+1, max_depth, sqr_array)

func find_next_sqrs(agent : Node, nav_depth : int) -> Array:
	var agent_sqr : Vector2i = to_map_coords(agent.agent_car.position)
	#print("World Position: ", agent.agent_car.position, " Map Position: ", agent_sqr)
	var sqr_array = []
	_find_next_sqrs(agent, agent_sqr, 0, nav_depth, sqr_array)
	return sqr_array
	
# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	x_size = base_texture.get_width()
	y_size = base_texture.get_height()
	
	initialize_traffic_maps()
	draw_destination_map(viewed_map)
	
	for n in range(0, N_test_cars):
		var car : Node3D = test_car_tscn.instantiate()
		var random_pos = find_random_destination()
		if(n == 0):		car.position = to_world_coords(Vector2i(5,5))
		else:			car.position = to_world_coords(random_pos)
		
		car.name = str("Car(", n, ")")
		
		var car_npc_controller : Node = car.get_child(-1)
		car_npc_controller.debug_mode = debug_mode
		car_npc_controller.destmap_ID = randi_range(0, N_maps-1)
		car_npc_controller.traffic_manager = self
		car_npc_controller.agent_ID = n
		car_npc_controller.dist_to_dest_threshhold *= pixel_size
		agents.append(car)
		add_sibling.call_deferred(car)
	
# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(_delta: float) -> void:
	#info_txt_box.text = str(roundi(delta*1000), "ms\nDestination-Map: ", viewed_map, " Followed Agent: ", followed_car, "/", N_test_cars-1)
	if(viewed_map == -1): draw_destination_map(viewed_map)
	
func _input(event):
	if(event.is_action_pressed("mapview_increment") && viewed_map < N_maps-1):
		viewed_map += 1
		draw_destination_map(viewed_map)
		print("Showing destination-map: ", viewed_map)
	if(event.is_action_pressed("mapview_decrement") && viewed_map > -1):
		viewed_map -= 1
		draw_destination_map(viewed_map)
		print("Showing destination-map: ", viewed_map)
	if(event.is_action_pressed("follow_car_inc") && followed_car < N_test_cars-1):
		followed_car += 1
	if(event.is_action_pressed("follow_car_dec") && followed_car > -1):
		followed_car -= 1
