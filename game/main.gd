extends Node3D

const BALL_R := 0.045
const TABLE_X := 2.60
const TABLE_Z := 1.40
const SURFACE_Y := 0.08

var cue_ball: RigidBody3D
var ball_root: Node3D
var balls: Array = []

var red_remaining := 8
var yellow_remaining := 8
var black_remaining := 1
var game_over := false

var status_label: Label
var count_label: Label

var dragging := false
var drag_start := Vector3.ZERO
var drag_end := Vector3.ZERO


func _ready():
    _build_world()
    _build_ui()
    _reset_game()


func _build_world():
    ball_root = Node3D.new()
    ball_root.name = "Balls"
    add_child(ball_root)

    var felt = _material(Color(0.025, 0.29, 0.13))
    var wood = _material(Color(0.20, 0.075, 0.025))
    var black = _material(Color(0.008, 0.008, 0.012))

    # Main table
    _static_box(
        Vector3(0, 0.04, 0),
        Vector3(TABLE_X, 0.08, TABLE_Z),
        felt
    )

    # Rails, leaving pocket openings
    for z in [-0.67, 0.67]:
        for x in [-0.65, 0.65]:
            _static_box(
                Vector3(x, 0.16, z),
                Vector3(1.0, 0.16, 0.12),
                wood
            )

    for x in [-1.27, 1.27]:
        for z in [-0.31, 0.31]:
            _static_box(
                Vector3(x, 0.16, z),
                Vector3(0.12, 0.16, 0.48),
                wood
            )

    # Pockets
    for x in [-1.18, 0.0, 1.18]:
        for z in [-0.58, 0.58]:
            _create_pocket(Vector3(x, 0.14, z), black)

    # Camera
    var camera = Camera3D.new()
    camera.position = Vector3(0, 3.5, 4.3)
    camera.current = true
    camera.fov = 48
    add_child(camera)
    # FIX: Camera ko tree mein add karne ke baad look_at call karein
    camera.look_at(Vector3(0, 0.05, 0), Vector3.UP)

    # Lighting
    var light = DirectionalLight3D.new()
    light.rotation_degrees = Vector3(-55, 30, 0)
    light.light_energy = 1.5
    add_child(light)

    var environment = WorldEnvironment.new()
    var env = Environment.new()
    env.background_mode = Environment.BG_COLOR
    env.background_color = Color(0.012, 0.025, 0.018)
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = Color(0.55, 0.65, 0.55)
    env.ambient_light_energy = 0.65
    environment.environment = env
    add_child(environment)


func _material(color: Color) -> StandardMaterial3D:
    var mat = StandardMaterial3D.new()
    mat.albedo_color = color
    mat.roughness = 0.28
    return mat


func _static_box(pos: Vector3, size: Vector3, mat):
    var body = StaticBody3D.new()
    body.position = pos

    var shape = CollisionShape3D.new()
    var box = BoxShape3D.new()
    box.size = size
    shape.shape = box
    body.add_child(shape)

    var visual = MeshInstance3D.new()
    var mesh = BoxMesh.new()
    mesh.size = size
    visual.mesh = mesh
    visual.material_override = mat
    body.add_child(visual)

    add_child(body)


func _create_pocket(pos: Vector3, mat):
    var area = Area3D.new()
    area.position = pos

    var collision = CollisionShape3D.new()
    var sphere = SphereShape3D.new()
    sphere.radius = 0.12
    collision.shape = sphere
    area.add_child(collision)

    area.body_entered.connect(_on_pocket)
    add_child(area)

    var visual = MeshInstance3D.new()
    var cylinder = CylinderMesh.new()
    cylinder.top_radius = 0.105
    cylinder.bottom_radius = 0.105
    cylinder.height = 0.008
    visual.mesh = cylinder
    visual.material_override = mat
    visual.position = pos
    add_child(visual)


func _create_ball(pos: Vector3, color: Color, kind: String):
    var body = RigidBody3D.new()
    body.position = pos
    body.mass = 0.17
    body.gravity_scale = 0.0
    body.linear_damp = 0.55
    body.angular_damp = 0.45
    body.can_sleep = false
    body.continuous_cd = true

    var physics = PhysicsMaterial.new()
    physics.friction = 0.12
    physics.bounce = 0.90
    body.physics_material_override = physics

    body.set_meta("ball_type", kind)

    var shape = CollisionShape3D.new()
    var sphere = SphereShape3D.new()
    sphere.radius = BALL_R
    shape.shape = sphere
    body.add_child(shape)

    var visual = MeshInstance3D.new()
    var mesh = SphereMesh.new()
    mesh.radius = BALL_R
    mesh.height = BALL_R * 2.0
    mesh.radial_segments = 32
    mesh.rings = 16

    visual.mesh = mesh
    visual.material_override = _material(color)
    body.add_child(visual)

    ball_root.add_child(body)
    balls.append(body)

    return body


func _reset_game():
    for child in ball_root.get_children():
        child.free()

    balls.clear()

    red_remaining = 8
    yellow_remaining = 8
    black_remaining = 1
    game_over = false

    # White cue ball
    cue_ball = _create_ball(
        Vector3(-0.82, 0.125, 0),
        Color.WHITE,
        "white"
    )

    # Exactly 16 colored balls
    for row in range(4):
        for col in range(4):
            var x = 0.28 + col * 0.12
            var z = -0.22 + row * 0.145

            if (row + col) % 2 == 0:
                _create_ball(
                    Vector3(x, 0.125, z),
                    Color(0.85, 0.025, 0.025),
                    "red"
                )
            else:
                _create_ball(
                    Vector3(x, 0.125, z),
                    Color(0.95, 0.77, 0.035),
                    "yellow"
                )

    # Black last ball
    _create_ball(
        Vector3(0.98, 0.125, 0),
        Color(0.008, 0.008, 0.012),
        "black"
    )

    _set_status("READY TO PLAY")
    _update_counts()


func _on_pocket(body: Node3D):
    if not body is RigidBody3D:
        return

    if body.is_queued_for_deletion():
        return

    var kind = str(body.get_meta("ball_type", ""))

    if kind == "white":
        body.linear_velocity = Vector3.ZERO
        body.angular_velocity = Vector3.ZERO
        body.call_deferred(
            "set_global_position",
            Vector3(-0.82, 0.125, 0)
        )
        _set_status("CUE BALL RETURNED")
        return

    if kind == "red":
        red_remaining -= 1
    elif kind == "yellow":
        yellow_remaining -= 1
    elif kind == "black":
        black_remaining = 0
        game_over = true

        if red_remaining == 0 and yellow_remaining == 0:
            _set_status("YOU WIN! BLACK BALL POCKETED")
        else:
            _set_status("FOUL! BLACK POCKETED TOO EARLY")

    body.queue_free()
    balls.erase(body)

    if red_remaining == 0 and yellow_remaining == 0:
        if black_remaining == 1 and not game_over:
            _set_status("ALL COLORS CLEARED! POT BLACK")
    _update_counts()


func _update_counts():
    if count_label:
        count_label.text = (
            "RED: %02d     YELLOW: %02d     BLACK: %02d"
            % [red_remaining, yellow_remaining, black_remaining]
        )


func _set_status(value: String):
    if status_label:
        status_label.text = value


func _build_ui():
    var layer = CanvasLayer.new()
    add_child(layer)

    var root = Control.new()
    root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    layer.add_child(root)

    count_label = Label.new()
    count_label.position = Vector2(24, 18)
    count_label.add_theme_font_size_override("font_size", 25)
    count_label.add_theme_color_override(
        "font_color", Color(1, 1, 1)
    )
    root.add_child(count_label)

    status_label = Label.new()
    status_label.position = Vector2(24, 64)
    status_label.add_theme_font_size_override("font_size", 19)
    status_label.add_theme_color_override(
        "font_color", Color(0.85, 0.95, 0.83)
    )
    root.add_child(status_label)

    var reset = Button.new()
    reset.text = "NEW GAME"
    reset.position = Vector2(1090, 18)
    reset.size = Vector2(165, 55)
    reset.add_theme_font_size_override("font_size", 20)
    reset.pressed.connect(_reset_game)
    root.add_child(reset)

    var hint = Label.new()
    hint.text = "TOUCH + DRAG TO AIM  |  RELEASE TO SHOOT"
    hint.position = Vector2(24, 650)
    hint.add_theme_font_size_override("font_size", 19)
    hint.add_theme_color_override(
        "font_color", Color(1, 1, 1)
    )
    root.add_child(hint)


func _screen_to_table(screen_pos: Vector2) -> Vector3:
    var camera = get_viewport().get_camera_3d()
    var origin = camera.project_ray_origin(screen_pos)
    var direction = camera.project_ray_normal(screen_pos)

    var plane = Plane(Vector3.UP, SURFACE_Y)
    var hit = plane.intersects_ray(origin, direction)

    if hit == null:
        return Vector3.ZERO

    return hit


func _start_drag(screen_pos: Vector2):
    if game_over or cue_ball == null:
        return

    drag_start = _screen_to_table(screen_pos)
    drag_end = drag_start
    dragging = true


func _finish_drag(screen_pos: Vector2):
    if not dragging:
        return

    dragging = false
    drag_end = _screen_to_table(screen_pos)

    if game_over or cue_ball == null:
        return

    var pull = drag_start - drag_end
    pull.y = 0

    if pull.length() < 0.025:
        return

    var shot = Vector3(pull.x, 0, pull.z)
    shot = shot.normalized() * min(pull.length() * 3.0, 2.5)

    cue_ball.apply_central_impulse(shot)
    _set_status("SHOT PLAYING")


func _input(event):
    if event is InputEventScreenTouch:
        if event.pressed:
            _start_drag(event.position)
        else:
            _finish_drag(event.position)

    elif event is InputEventScreenDrag:
        if dragging:
            drag_end = _screen_to_table(event.position)

    elif event is InputEventMouseButton:
        if event.button_index == MOUSE_BUTTON_LEFT:
            if event.pressed:
                _start_drag(event.position)
            else:
                _finish_drag(event.position)

    elif event is InputEventMouseMotion and dragging:
        drag_end = _screen_to_table(event.position)
