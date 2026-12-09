extends Node2D

# Table Settings
const TABLE_WIDTH := 1100.0
const TABLE_HEIGHT := 600.0
const BALL_RADIUS := 14.0

# Physics
var friction := 0.98
var is_moving := false
var is_user_turn := true
var player_ball_type := "" # "red" or "yellow"
var bot_ball_type := ""

# UI & Cue
var power_bar: ProgressBar
var turn_label: Label
var cue_line: Line2D
var is_dragging := false
var drag_start := Vector2.ZERO
var drag_end := Vector2.ZERO
var max_power := 1500.0

# Game Objects
var white_ball: RigidBody2D
var balls: Array[RigidBody2D] = []
var pockets: Array[Area2D] = []

func _ready():
    _setup_table()
    _setup_ui()
    _spawn_balls()
    _update_turn_ui()

func _setup_table():
    # Background (Wall)
    var bg = ColorRect.new()
    bg.color = Color(0.1, 0.1, 0.1)
    bg.size = Vector2(1280, 720)
    add_child(bg)
    
    # Wooden Border
    var border = ColorRect.new()
    border.color = Color(0.4, 0.2, 0.1)
    border.size = Vector2(TABLE_WIDTH + 60, TABLE_HEIGHT + 60)
    border.position = Vector2((1280 - border.size.x)/2, (720 - border.size.y)/2)
    add_child(border)
    
    # Green Felt
    var table = ColorRect.new()
    table.color = Color(0.0, 0.4, 0.1)
    table.size = Vector2(TABLE_WIDTH, TABLE_HEIGHT)
    table.position = Vector2(1280/2 - TABLE_WIDTH/2, 720/2 - TABLE_HEIGHT/2)
    add_child(table)
    
    # Table Boundaries (Invisible Walls)
    _create_wall(Vector2(1280/2, 720/2 - TABLE_HEIGHT/2), Vector2(TABLE_WIDTH, 20))
    _create_wall(Vector2(1280/2, 720/2 + TABLE_HEIGHT/2), Vector2(TABLE_WIDTH, 20))
    _create_wall(Vector2(1280/2 - TABLE_WIDTH/2, 720/2), Vector2(20, TABLE_HEIGHT))
    _create_wall(Vector2(1280/2 + TABLE_WIDTH/2, 720/2), Vector2(20, TABLE_HEIGHT))
    
    # Pockets
    var p_positions = [
        Vector2(1280/2 - TABLE_WIDTH/2, 720/2 - TABLE_HEIGHT/2),
        Vector2(1280/2, 720/2 - TABLE_HEIGHT/2),
        Vector2(1280/2 + TABLE_WIDTH/2, 720/2 - TABLE_HEIGHT/2),
        Vector2(1280/2 - TABLE_WIDTH/2, 720/2 + TABLE_HEIGHT/2),
        Vector2(1280/2, 720/2 + TABLE_HEIGHT/2),
        Vector2(1280/2 + TABLE_WIDTH/2, 720/2 + TABLE_HEIGHT/2)
    ]
    for pos in p_positions:
        _create_pocket(pos)

    # Cue Line (Visual)
    cue_line = Line2D.new()
    cue_line.width = 6
    cue_line.default_color = Color(0.8, 0.6, 0.3)
    cue_line.visible = false
    add_child(cue_line)

func _create_wall(pos: Vector2, size: Vector2):
    var wall = StaticBody2D.new()
    wall.position = pos
    var shape = CollisionShape2D.new()
    var rect = RectangleShape2D.new()
    rect.size = size
    shape.shape = rect
    wall.add_child(shape)
    add_child(wall)

func _create_pocket(pos: Vector2):
    var area = Area2D.new()
    area.position = pos
    var shape = CollisionShape2D.new()
    var circle = CircleShape2D.new()
    circle.radius = 30.0
    shape.shape = circle
    area.add_child(shape)
    
    var visual = Polygon2D.new()
    var points = PackedVector2Array()
    for i in range(20):
        var angle = i * (TAU / 20)
        points.append(Vector2(cos(angle), sin(angle)) * 30.0)
    visual.polygon = points
    visual.color = Color(0, 0, 0)
    area.add_child(visual)
    
    area.body_entered.connect(_on_pocket_entered)
    add_child(area)
    pockets.append(area)

func _setup_ui():
    # Power Bar (Left Side)
    power_bar = ProgressBar.new()
    power_bar.max_value = 100
    power_bar.value = 0
    power_bar.position = Vector2(50, 200)
    power_bar.size = Vector2(30, 300)
    power_bar.fill_mode = ProgressBar.FILL_BOTTOM_TO_TOP
    power_bar.show_percentage = false
    add_child(power_bar)
    
    # Turn Label
    turn_label = Label.new()
    turn_label.position = Vector2(50, 50)
    turn_label.add_theme_font_size_override("font_size", 32)
    add_child(turn_label)

func _spawn_balls():
    white_ball = _create_ball(Vector2(1280/2 - 300, 720/2), Color(1, 1, 1), "white")
    
    # Triangle formation for 15 balls (Mix of Red and Yellow)
    var start_pos = Vector2(1280/2 + 200, 720/2)
    var colors = [
        "red", "yellow", "red", "yellow", "red", 
        "yellow", "black", "yellow", "red", "yellow", 
        "red", "yellow", "red", "yellow", "red"
    ]
    
    var index = 0
    for row in range(5):
        for col in range(row + 1):
            var pos = start_pos + Vector2(row * 25, (col - row/2.0) * 25)
            var c_str = colors[index]
            var c = Color(1, 1, 1)
            if c_str == "red": c = Color(0.8, 0.1, 0.1)
            elif c_str == "yellow": c = Color(0.9, 0.8, 0.1)
            elif c_str == "black": c = Color(0.1, 0.1, 0.1)
            
            _create_ball(pos, c, c_str)
            index += 1

func _create_ball(pos: Vector2, color: Color, type: String):
    var body = RigidBody2D.new()
    body.position = pos
    body.mass = 1.0
    body.gravity_scale = 0.0
    body.linear_damp = 2.0
    body.angular_damp = 2.0
    
    var physics = PhysicsMaterial.new()
    physics.friction = 0.1
    physics.bounce = 0.95
    body.physics_material_override = physics
    
    var shape = CollisionShape2D.new()
    var circle = CircleShape2D.new()
    circle.radius = BALL_RADIUS
    shape.shape = circle
    body.add_child(shape)
    
    # Visuals (Drawing a circle)
    var visual = Polygon2D.new()
    var points = PackedVector2Array()
    for i in range(16):
        var angle = i * (TAU / 16)
        points.append(Vector2(cos(angle), sin(angle)) * BALL_RADIUS)
    visual.polygon = points
    visual.color = color
    body.add_child(visual)
    
    body.set_meta("type", type)
    add_child(body)
    balls.append(body)
    return body

func _process(delta):
    _check_movement()
    if is_user_turn and not is_moving and not is_dragging:
        cue_line.visible = false

func _check_movement():
    is_moving = false
    for ball in balls:
        if ball.linear_velocity.length() > 5.0:
            is_moving = true
            break
            
    # Agar sab ruk gayi hain aur pehle chal rahi thin
    if not is_moving and not is_user_turn:
        _bot_turn()

func _input(event):
    if not is_user_turn or is_moving: return

    if event is InputEventScreenTouch or event is InputEventMouseButton:
        if event.pressed:
            is_dragging = true
            drag_start = get_global_mouse_position()
        else:
            if is_dragging:
                is_dragging = false
                _shoot_ball(drag_start, get_global_mouse_position())
                
    elif event is InputEventScreenDrag or event is InputEventMouseMotion:
        if is_dragging:
            var current_mouse = get_global_mouse_position()
            var pull_vector = drag_start - current_mouse
            var power = min(pull_vector.length(), 300.0)
            
            # Update Power Bar
            power_bar.value = (power / 300.0) * 100
            
            # Update Cue Line
            cue_line.visible = true
            cue_line.points = PackedVector2Array([white_ball.position, white_ball.position + (pull_vector.normalized() * -100)])

func _shoot_ball(start: Vector2, end_pos: Vector2):
    var pull_vector = start - end_pos
    if pull_vector.length() < 10: 
        power_bar.value = 0
        return
        
    var power = min(pull_vector.length(), 300.0)
    var force = pull_vector.normalized() * (power * 5.0) # Adjust multiplier for speed
    
    white_ball.apply_central_impulse(force)
    power_bar.value = 0
    turn_label.text = "SHOT PLAYING..."
    is_user_turn = false

func _bot_turn():
    turn_label.text = "BOT IS THINKING..."
    await get_tree().create_timer(1.0).timeout
    
    var target_ball = null
    var min_dist = 9999.0
    
    for ball in balls:
        if ball == white_ball: continue
        var b_type = ball.get_meta("type", "")
        if b_type == "red" or b_type == "yellow": # Basic logic: aim at any colored ball
            var dist = white_ball.position.distance_to(ball.position)
            if dist < min_dist:
                min_dist = dist
                target_ball = ball
                
    if target_ball:
        var dir = (target_ball.position - white_ball.position).normalized()
        white_ball.apply_central_impulse(dir * (randf_range(400, 800))) # Random power
        turn_label.text = "BOT SHOT PLAYING..."
    
    await get_tree().create_timer(2.0).timeout
    is_user_turn = true
    _update_turn_ui()

func _on_pocket_entered(body: RigidBody2D):
    if body == white_ball:
        # Reset white ball
        white_ball.position = Vector2(1280/2 - 300, 720/2)
        white_ball.linear_velocity = Vector2.ZERO
        return
        
    var b_type = body.get_meta("type", "")
    print("Potted: ", b_type)
    body.queue_free()
    balls.erase(body)

func _update_turn_ui():
    if is_user_turn:
        turn_label.text = "YOUR TURN"
    else:
        turn_label.text = "BOT TURN"
