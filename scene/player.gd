extends CharacterBody3D

@export_range(1.,5.,.05) var walk_speed := 2.67
@export_range(.6,1.,.01) var reverse_stride:=.87
@export_range(.0004,.005,.00005) var sensitivity := .00195
@export_range(0.,.04) var walking_bob := .014
@export_range(.0,1.4,.01) var tremor_scale:=1.
@export var enabled := true
@onready var camera: Camera3D = $Eyes
@onready var light: SpotLight3D = $Eyes/Beam
var feet:=preload("res://scene/footing.gd").new()
var test_sprint:=false
var test_crouch:=false
var remains:CharacterBody3D
var step_up:=.0
var crouch:=.0
var invert_y:=false
var _headroom:PhysicsShapeQueryParameters3D
var _options:Node
@onready var capsule:CollisionShape3D=$Capsule
signal injured(kind:StringName, strength:float)
var phase := .0
var sway := Vector2.ZERO
var shove := Vector3.ZERO
var jolt := .0
var tremor:=Vector2.ZERO
var tremor_velocity:=Vector2.ZERO
var last_motion := Vector2.ZERO
var impact_count := 0
var swipe_impacts:=0
signal lamp_changed(on: bool)
var lamp_on := true
var mouse_control := true
var test_input := Vector2.ZERO
var speed_fraction := .0

func _ready() -> void:
    mouse_control = not OS.get_cmdline_user_args().has("--test") and DisplayServer.get_name() != "headless"
    _options=get_node_or_null("/root/Options")
    if _options:
        _settings(&"")
        _options.changed.connect(_settings)
    if mouse_control:
        Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
    capsule.shape=capsule.shape.duplicate()
    _headroom=PhysicsShapeQueryParameters3D.new()
    var test:=CapsuleShape3D.new()
    test.height=1.106
    test.radius=.286
    _headroom.shape=test
    _headroom.collision_mask=collision_mask|64
    _headroom.exclude=[get_rid()]
    if not InputMap.has_action("sprint"):
        var shift:=InputEventKey.new()
        shift.physical_keycode=KEY_SHIFT
        InputMap.add_action("sprint")
        InputMap.action_add_event("sprint",shift)
    for name_ in ["left","right","forward","back"]:
        if not InputMap.has_action(name_):
            var event := InputEventKey.new()
            event.physical_keycode = {"forward":KEY_W, "back":KEY_S, "left":KEY_A, "right":KEY_D}[name_]
            InputMap.add_action(name_)
            InputMap.action_add_event(name_,event)


func _settings(key:StringName) -> void:
    sensitivity=_options.sensitivity
    tremor_scale=_options.tremor_scale
    invert_y=_options.invert_y
    if key==&"" or key==&"fov":camera.fov=_options.fov


func _posture(dt:float,wants_low:bool) -> void:
    if not wants_low and crouch==.0:return
    var dest:=1. if wants_low else .0
    var next:=move_toward(crouch,dest,dt*3.93)
    var height:=1.71-.53*smoothstep(.0,1.,next)
    if next<crouch:
        _headroom.transform=Transform3D(Basis.IDENTITY,global_position+Vector3.UP*1.162)
        if not get_world_3d().direct_space_state.intersect_shape(_headroom,1).is_empty():return
    crouch=next
    capsule.position.y=height*.5
    capsule.shape.height=height


func _unhandled_input(event: InputEvent) -> void:
    if not mouse_control or not enabled:
        return
    if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
        Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
    if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
        rotate_y(-event.screen_relative.x*sensitivity)
        var delta:Vector2=event.screen_relative*sensitivity
        if invert_y:delta.y=-delta.y
        camera.rotation.x=clampf(camera.rotation.x-delta.y,-1.47,1.47)
        last_motion+=delta
    if (_options and event.is_action_pressed("flashlight")) or (not _options and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode==KEY_F):
        set_lamp(not lamp_on)


func set_lamp(on: bool) -> void:
    if lamp_on!=on: lamp_changed.emit(on)
    lamp_on = on
    light.visible = on


func ground_impact(point: Vector3, speed: float) -> void:
    if not enabled or not is_on_floor():return
    var delta:=to_local(point)
    var amplitude:=(1.-smoothstep(1.6,8.35,delta.length()))*minf(1.35,speed/2.15)
    tremor_velocity+=Vector2(-1.07,clampf(delta.x*.183+.236,-.5,.5))*tremor_scale*amplitude


func struck(direction:Vector3,speed:float) -> void:
    if not enabled:return
    swipe_impacts+=1
    impact_count+=1
    var strength:=smoothstep(.74,12.4,speed)
    injured.emit(&"swipe",strength)
    jolt=.122*strength
    shove=direction.slide(Vector3.UP).normalized()*(1.64+strength*3.06)
    tremor_velocity+=Vector2(-.536,.484*direction.dot(global_basis.x))*strength*tremor_scale


func bitten(direction: Vector3, closing_speed:=.0) -> void:
    impact_count += 1
    injured.emit(&"bite",smoothstep(.689,2.454,closing_speed))
    jolt = .115
    # A running impact moves the player farther than a stationary bite.
    var knockback:=2.2+1.805*smoothstep(.689,2.454,closing_speed)
    shove = direction.normalized() * knockback


func _physics_process(dt: float) -> void:
    if not enabled:
        return
    var u := Input.get_vector("left","right","forward","back") if mouse_control else test_input
    var sprint:=Input.is_action_pressed("sprint") if mouse_control else test_sprint
    _posture(dt,Input.is_action_pressed("crouch") if mouse_control and _options else test_crouch)
    if crouch>.01:sprint=false
    # Shorter backward steps. Project onto the motion axes so cutting
    # diagonally or easing off an analogue stick cannot give a speed bonus.
    var direction:=u.normalized()
    var reverse:=pow(maxf(.0,direction.y),2.)
    var along:=1.-(1.-reverse_stride)*reverse
    var pace:=1.61-.214*reverse-.122*direction.x*direction.x if sprint else along
    var target := global_basis * Vector3(u.x,0.,u.y) * walk_speed * pace
    # Carry the eye over the fallen torso, even when it fills a narrow
    # passage. The rise is limited by the actual headroom at the new step.
    var rise:=.0
    if is_instance_valid(remains):
        var local:=remains.to_local(global_position)
        var span:=Vector2(local.x*1.14,(local.z-.037)*.612).length()
        rise=(1.-smoothstep(.336,1.429,span))*(1.021+.247*crouch)
        if rise>.0:
            _headroom.transform=Transform3D(Basis.IDENTITY,global_position+Vector3.UP*(.899+rise-.532*crouch))
            if not get_world_3d().direct_space_state.intersect_shape(_headroom,1).is_empty():rise=.0
            target*=1.-rise*.46
    step_up=move_toward(step_up,rise,2.944*dt)
    if crouch>.0:target*=1.-.577*smoothstep(.0,1.,crouch)
    velocity.x = move_toward(velocity.x,target.x+shove.x,dt*22.)
    velocity.z = move_toward(velocity.z,target.z+shove.z,dt*22.)
    velocity.y = minf(velocity.y,.0)-dt*18.
    shove = shove.move_toward(Vector3.ZERO,dt*9.5)
    move_and_slide()
    speed_fraction = lerpf(speed_fraction,clampf(Vector2(velocity.x,velocity.z).length()/walk_speed,0.,1.),1.-exp(-10.*dt))
    feet.advance(self,dt,walk_speed,walking_bob)
    phase=feet.phase
    sway = sway.lerp(last_motion.limit_length(.135),1.-exp(-dt*12.))
    last_motion = Vector2.ZERO
    jolt *= exp(-dt*10.)
    tremor_velocity-=dt*(tremor*1521.+tremor_velocity*17.)
    tremor+=dt*tremor_velocity
    camera.position = feet.camera_pos+Vector3(.0,1.444+tremor.x+step_up,.0)
    if crouch>.0:camera.position.y-=.53*smoothstep(.0,1.,crouch)
    camera.rotation.z = feet.roll+jolt*.64*tremor_scale+tremor.y
