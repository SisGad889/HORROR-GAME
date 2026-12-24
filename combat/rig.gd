extends Node3D
## All input, including a press and release between two ticks, goes through
## the same physics step as the weapon pose, clearance test and shot signal.
signal fired(slot_id:int,origin:Vector3,direction:Vector3,muzzle:Transform3D,energy:float)

const Arms=preload("res://combat/arms.gd")
const Action=preload("res://combat/action.gd")
const Stride=preload("res://combat/stride.gd")
const Recoil=preload("res://combat/recoil.gd")
const Blade=preload("res://combat/knife.gd")
const Hud=preload("res://combat/weapon_hud.gd")
const Query=preload("res://creature/solid_queries.gd")
const TIPS:=[Vector3(0.,0.,-.19303),Vector3(0.,.0043,-.219),Vector3(0.,.022,-.22951)]
const SIGHTS:=[.01767,.0,.04420]
const FOCUS_FOV:=45.5
const CANT:=.074
const ZERO_POINT:=Vector3(.0,.0,-5.)
const SOLID:=1|2|64|128|256

var arms:=Arms.new()
var action:=Action.new()
var motion:=Recoil.new()
var stride:=Stride.new()
var slot:=0
var aim:=.0
var paired:=false
var rounds:=action.rounds
var fatigue:=.0
var ready_to_fire:=false
var loadout:Node
var knife:Variant:
    set(value):
        if not loadout:knife=value
var hud:Hud

var _active:=false
var _test:=false
var _options:Node
var _player:CharacterBody3D
var _eyes:Camera3D
var _sweep:=Query.new()
var _rest_fov:=58.5
var _last_kick:=Vector2.ZERO
var _last_view:=Basis.IDENTITY
var _watching:=false
var _offset:=.0
var _azimuth:=.0
var _wanted:=0
var _lowered:=.0
var _held:=false
var _sighted:=false
var _looking:=false
var _queued:=.0
var _approach:=.0
var _aligned:=.0
var _inspect:=.0
var _support:=.0
var _retreat:=.0
var _corner:Dictionary={}
var _fouled:=false


func _ready() -> void:
    process_physics_priority=4
    var args:=OS.get_cmdline_user_args()
    _test=args.has("--test")
    if _test and not args.has("--combat"):
        set_physics_process(false)
        set_process_unhandled_input(false)
        return
    _player=get_node("../Player")
    _eyes=_player.camera
    _rest_fov=_eyes.fov
    _sweep.ray.collision_mask=SOLID
    _sweep.ray.hit_from_inside=true
    _sweep.ball_query.collision_mask=SOLID|8|16
    loadout=get_node_or_null("../Loadout")
    arms.setup(get_parent())
    action.setup(get_parent(),arms)
    action.carrier=motion.body
    motion.gait_driven=true
    if loadout:
        action.loadout=loadout
        action.rounds=loadout.rounds
        rounds=action.rounds
        slot=-1
        _wanted=loadout.slot
        loadout.changed.connect(_selection)
        arms.help(.0,.0)
    if arms.displaying:
        var layer:=CanvasLayer.new()
        layer.layer=4
        add_child(layer)
        hud=Hud.new()
        hud.show_ammo=not loadout
        layer.add_child(hud)
    _options=get_node_or_null("/root/Options")
    if _options:
        _options.changed.connect(_option)
        _option(&"fov")
        _option(&"crosshair")
    if not _test:get_window().focus_exited.connect(_release_buttons)
    _active=true


func _option(key:StringName) -> void:
    if key==&"fov":
        _rest_fov=_options.fov
        if aim==.0 and _inspect==.0:_eyes.fov=_rest_fov
    elif key==&"crosshair" and hud:
        hud.crosshair=_options.crosshair
        hud.queue_redraw()


func reseed(seed_:int) -> void:
    motion.random.seed=seed_
    stride.random.seed=seed_^0xd90b
    _player.feet.random.seed=seed_^0xb707
    action.random.seed=seed_^0x5ca1
    if knife is Blade:knife.dice.seed=seed_^0x413b


func _allowed() -> bool:
    if not _active or not is_inside_tree() or get_tree().paused:return false
    return _test or (_player.enabled and Input.mouse_mode==Input.MOUSE_MODE_CAPTURED and get_window().has_focus())


func _notification(what:int) -> void:
    if not _active:return
    if what==NOTIFICATION_PAUSED:
        _release_buttons()
        if hud:hud.hide()
    elif what==NOTIFICATION_UNPAUSED and hud:hud.show()


func _release_buttons() -> void:
    _held=false
    _sighted=false
    _looking=false
    _queued=.0
    ready_to_fire=false
    if slot==1 and knife!=null:
        if get_tree().paused and knife.has_method("suspend"):knife.suspend()
        else:knife.cancel()


func _matches(event:InputEvent,binding:StringName,fallback:int) -> bool:
    if InputMap.has_action(binding):return event.is_action(binding)
    if event is InputEventMouseButton:return event.button_index==-fallback
    return event is InputEventKey and (event.physical_keycode if event.physical_keycode else event.keycode)==fallback


func _unhandled_input(event:InputEvent) -> void:
    if not _allowed() or not _player.mouse_control or event.is_echo():return
    if not (event is InputEventKey or event is InputEventMouseButton or event is InputEventAction):return
    var pressed:=event.is_pressed()
    if _matches(event,&"fire",-MOUSE_BUTTON_LEFT):squeeze(pressed)
    elif _matches(event,&"aim",-MOUSE_BUTTON_RIGHT):sight(pressed)
    elif _matches(event,&"inspect",KEY_X):inspect(pressed)
    elif not pressed:return
    elif _matches(event,&"grip",KEY_Q):brace(not paired)
    elif _matches(event,&"reload",KEY_R):reload()
    elif _matches(event,&"weapon_1",KEY_1):select(0)
    elif _matches(event,&"weapon_2",KEY_2):select(2 if loadout else 1)
    elif _matches(event,&"weapon_3",KEY_3):select(2)
    elif event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
        if loadout:select(0 if _wanted==2 else 2)
        else:select(posmod(_wanted+(1 if event.button_index==MOUSE_BUTTON_WHEEL_DOWN else -1),3))
    else:return
    get_viewport().set_input_as_handled()


func select(next:int) -> void:
    if not _allowed() or next<0 or next>=3 or next==_wanted:return
    if loadout:
        loadout.equip(next)
        return
    _release_buttons()
    _wanted=next


func _selection() -> void:
    if _wanted==loadout.slot:return
    _release_buttons()
    _wanted=loadout.slot


func _drawn() -> bool:
    return slot>=0 and _wanted==slot and _lowered==.0


func squeeze(held:bool) -> void:
    if not _allowed() or slot<0 or held==_held:return
    _held=held
    if slot==1:
        if knife!=null and _drawn() and _inspect==.0:knife.stab(held)
    elif held and _drawn() and not action.loading and not _looking and _inspect==.0:
        _queued=.051


func sight(held:bool) -> void:
    if not _allowed() or slot<0 or held==_sighted:return
    _sighted=held
    if slot==1 and knife!=null and _drawn() and _inspect==.0:knife.slice(held)


func brace(active:bool) -> void:
    if not _allowed() or slot<0 or slot==1:return
    paired=active
    if hud:hud.show_status()


func reload() -> void:
    if not _allowed() or not _drawn() or slot==1:return
    _queued=.0
    _looking=false
    var stress:=clampf(motion.slip*.65+absf(_player.jolt)*7.+stride.exertion*.54,.0,1.)
    action.reload(slot,fatigue,_player.speed_fraction,stress)
    if action.loading:ready_to_fire=false
    if hud:hud.show_status()


func inspect(held:bool) -> void:
    if not _allowed() or action.loading or not _drawn():return
    if held and (_held or _sighted):return
    _looking=held
    if held:
        _queued=.0
        ready_to_fire=false
        if hud:hud.show_status()


func _transitions(dt:float) -> void:
    action.advance(dt,slot,_held and _drawn() and not _looking)
    if _wanted!=slot and not action.loading:
        _lowered=1. if slot<0 else move_toward(_lowered,1.,dt*6.37)
        if _lowered==1. and (slot<0 or slot==1 or action.can_cycle(slot)):
            slot=_wanted
            action.show_rounds(slot)
            action.trigger=.0
            action.age=1.
            action.events.emit_at("sheath",_eyes.global_position,-.8,1. if slot==1 else .813)
            if hud:hud.show_status()
    else:
        _lowered=move_toward(_lowered,.0,dt*4.623)
    _support=move_toward(_support,1. if paired and slot!=1 else .0,dt*3.154)
    var raised:=_sighted and slot!=1 and not action.loading and _drawn() and not _looking
    # A resting weapon is already close to the eye. A long step carries
    # the barrel low, so a full presentation starts from farther down.
    if not raised:_approach=maxf(.0,motion.lift.offset.x)
    aim=stride.raise_weapon(dt,raised,_approach,slot==2,fatigue)
    _inspect=move_toward(_inspect,1. if _looking else .0,dt*3.57)
    _aligned=smoothstep(.0,.73,aim)
    var inspect_mix:=smoothstep(.0,1.,_inspect)
    arms.torch.lower=.54*aim+.439*inspect_mix
    arms.torch.close_work=move_toward(arms.torch.close_work,1. if slot==1 and _drawn() else .0,dt*6.32)
    _eyes.fov=lerpf(lerpf(_rest_fov,FOCUS_FOV,aim),39.,inspect_mix)


func _steer(dt:float) -> void:
    var support:=arms.contact(_support,action.handling)
    # Remove the previous optical response before measuring a change of look.
    # This prevents the camera's kick from feeding the next kick.
    var local:=_eyes.rotation-Vector3(_last_kick.x,_last_kick.y,.0)
    var world:=_player.global_basis*Basis.from_euler(Vector3(local.x,local.y,.0))
    var turn:=Vector2.ZERO
    if _watching:
        var diff:=(_last_view.transposed()*world).get_euler()
        if diff.length()<1.29:turn=Vector2(diff.y,diff.x)
    _watching=true
    _last_view=world
    var velocity:Vector3=_player.global_basis.transposed()*_player.velocity
    velocity.y=.0
    var rate:=maxf(.1,_player.walk_speed)
    var balance:=(velocity/rate).limit_length(1.)
    motion.balance=motion.balance.lerp(balance,1.-exp(-dt*11.7))
    motion.heavy=slot==2
    motion.pull=action.trigger
    motion.tick(dt,support,aim,_player.speed_fraction,turn,_player.phase,_player.jolt)
    fatigue=motion.fatigue
    stride.tick(dt,_player,motion,turn,support,slot,action.handling,action.load_time,action.load_effort)
    arms.torch.step_offset=stride.light_position
    arms.torch.step_rotation=stride.light_rotation
    var low:=maxf(.0,-balance.z)*smoothstep(.48,1.,_player.speed_fraction)
    var ready:=smoothstep(.0,1.28,action.age)*(1.-aim)
    var loading:=action.handling
    var move:=maxf(low,_approach if _sighted else .0)*ready*(1.-loading) if slot!=1 else .0
    motion.lift.step(dt,Vector3(move,support,aim),11.4+aim*17.+loading*8.,.811)
    arms.begin(dt,slot,_support,aim,_player.speed_fraction,_player.phase,action.age,
        action.loading,action.reload_key,action.load_time,action.handling,stride.clip_weight)
    # In a two-hand hold the sights sit a little above the centre of the
    # photograph. Counter-rotate the view so presenting the gun preserves aim.
    _offset=aim*support*CANT
    var compensating:Vector3=aim*(motion.view.offset+stride.view)*_player.tremor_scale
    _offset+=compensating.x
    _azimuth=compensating.y
    var kick:Vector2=motion.head*_player.tremor_scale-Vector2(_offset,_azimuth)
    _eyes.rotation.x+=kick.x-_last_kick.x
    _eyes.rotation.y+=kick.y-_last_kick.y
    if _player.enabled and _player.is_physics_processing():
        _eyes.rotation.z+=motion.roll*_player.tremor_scale
    _last_kick=kick


func _idle() -> Transform3D:
    var pose:Transform3D
    if slot==1:
        pose=Transform3D(Basis.from_euler(Vector3(.707,.221,-.34)),Vector3(.151,-.061,-.407))
    else:
        var grip:=smoothstep(.38,1.,_support)
        var at:=Vector3(.15,-.054,-.394).lerp(Vector3(.055,-.059,-.443),grip)
        at+=Vector3(.018,-.085,.054)*motion.lift.offset.x
        at+=Vector3(-.052,.014,-.044)*(motion.lift.offset.y-grip)
        # Converge at room distance from either offset hip position. Roll
        # around the bore so a change of grip doesn't move that point.
        var tilt:=Basis.looking_at(ZERO_POINT-at-Vector3.UP*TIPS[slot].y)*Basis(Vector3.BACK,lerpf(-.124,-.031,grip))
        var sight_line:=Vector3(.0,-SIGHTS[slot],-.463-.06*grip)
        pose=Transform3D(tilt.slerp(Basis.IDENTITY,aim),at.lerp(sight_line,aim))
        pose=pose.rotated(Vector3.RIGHT,_offset).rotated(Vector3.UP,_azimuth)
    if _inspect>.0:
        var view:=Transform3D(Basis.from_euler(Vector3(.166,1.083,-.39)),Vector3(.025,-.029,-.296))
        if slot==2:view.origin.x=.068
        if slot==1:view=Transform3D(Basis.from_euler(Vector3(.32,1.03,-.8)),Vector3(.103,-.042,-.358))
        pose=pose.interpolate_with(view,smoothstep(.0,1.,_inspect))
    if action.loading:
        var service:=action.reload_pose(slot)
        if slot==0:
            # Turn the magazine well towards the incoming hand. Rotate both
            # contact frames together so the hand still seats on the catch.
            service.origin+=Vector3(-.026,-.008,.056)
            service.basis=Basis.from_euler(Vector3(.147,.217,-.125))*service.basis
        pose=pose.interpolate_with(service,action.handling)
    pose=arms.present_offset(slot,pose,_support,_lowered,_wanted!=slot)
    if _lowered>.0:
        var away:=Transform3D(Basis.from_euler(Vector3(-.69,.062,-.36)),Vector3(.201,-.51,-.244))
        pose=pose.interpolate_with(away,smoothstep(.0,1.,_lowered))
    var weight:=(1.-_lowered)*(1.-_inspect*.82)*(.391 if slot==1 else 1.)
    pose.origin+=stride.position*weight
    pose.basis=Basis.from_euler(stride.rotation*weight)*pose.basis
    # Body reactions are computed about the moving centre of mass.
    pose.origin+=pose.basis*motion.shift
    pose.basis=pose.basis*motion.direction
    if aim>.0 and slot!=1:
        # After the arms settle the shooter trims the lateral sight error.
        # The correction is too slow and too small to suppress recoil or panning.
        var error:=(pose*Vector3(.0,SIGHTS[slot],.0)).slide(pose.basis.z)
        var steady:=exp(-motion.wrist.velocity.length()*.78-motion.trunk.velocity.length()*1.27)
        pose.origin-=error.limit_length(.0024)*(.71*aim*aim*steady)
    return pose


func _clearance(pose:Transform3D,dt:float) -> Transform3D:
    _sweep.space=get_world_3d().direct_space_state
    var eye:=_eyes.global_position
    var end:=_eyes.to_global(pose*TIPS[slot])
    var room:=_sweep.sphere_sweep(eye,end,.036)
    _corner=_sweep.trace(eye,end) if room<1. else {}
    var depth:=(1.-room)*eye.distance_to(end)
    # The eye-to-tip diagonal can miss a jamb clipping the rear of a long
    # barrel. Check the real leading edge and its path from the shoulder too.
    var local_rear:=Vector3(.0,TIPS[slot].y,.0)
    var rear:=_eyes.to_global(pose*local_rear)
    var path:=_sweep.sphere_sweep(eye,rear,.028)
    var channel:=_sweep.sphere_sweep(rear,end,.022)
    var touched:=_sweep.trace(rear,end)
    if path<1.:
        depth=maxf(depth,rear.distance_to(end)+(1.-path)*eye.distance_to(rear))
    if channel<1.:
        depth=maxf(depth,(1.-channel)*rear.distance_to(end))
    if touched:
        depth=maxf(depth,end.distance_to(touched.position)+.024)
        if _corner.is_empty():_corner=touched
    _fouled=false
    _retreat=maxf(depth,move_toward(_retreat,.0,dt*.894))
    if _retreat<=.0:return pose
    var pull:=minf(_retreat,maxf(.0,-pose.origin.z-.221))
    # Once the hip dot fades, withdraw along the bore. Both sights then
    # stay on the shot ray even as the arm extends again after clearing cover.
    pose.origin+=Vector3(-.13,-.29,1.).lerp(pose.basis.z,_aligned)*pull
    var lower:=smoothstep(.105,.345,_retreat)*(1.-_aligned)
    pose.basis=pose.basis.rotated(Vector3.RIGHT,-lower*.667)
    # At contact distance even the folded pose can be too long for the
    # gap between a door jamb and the eye. Keep the flash in the room.
    var tucked:=_eyes.to_global(pose*TIPS[slot])
    var fit:=_sweep.sphere_sweep(eye,tucked,.029)
    if fit<1.:
        fit=maxf(.15,fit)
        var tip:Vector3=pose*TIPS[slot]
        var slide:=pose.basis.z*(fit-1.)*tip.dot(pose.basis.z)
        pose.origin+=(tip*(fit-1.)).lerp(slide,_aligned)
    rear=_eyes.to_global(pose*local_rear)
    tucked=_eyes.to_global(pose*TIPS[slot])
    _fouled=not _sweep.trace(rear,tucked).is_empty() or not _sweep.trace(eye,rear).is_empty()
    return pose


func preparing_shot(dt:float) -> bool:
    if _queued<=.0 or slot<0 or slot==1 or rounds[slot]<=0:return false
    return not action.loading and action.age+dt+.00001>=Action.PERIOD[slot]


func _fire(dt:float) -> void:
    ready_to_fire=false
    if slot==1 or not _drawn() or _looking or _inspect>.0:
        _queued=maxf(.0,_queued-dt)
        return
    var gun:=arms.models[slot]
    var muzzle:=Transform3D(gun.global_basis.orthonormalized(),gun.to_global(TIPS[slot]))
    var center:=-muzzle.basis.z
    if hud:
        var intercept:=_eyes.unproject_position(muzzle.origin+center*4.5)
        hud.intercept=intercept/_eyes.get_viewport().get_visible_rect().size
    if not action.can_cycle(slot):
        _queued=maxf(.0,_queued-dt)
        return
    if _blocked(center):
        _queued=.0
        return
    ready_to_fire=rounds[slot]>0
    if _queued<=.0:return
    _queued=.0
    var direction:=motion.shot(muzzle.basis) if ready_to_fire else center
    if _blocked(direction):return
    if hud:hud.show_status()
    ready_to_fire=false
    if not action.pull(slot,muzzle.origin):return
    motion.impulse(slot==2,action.locked)
    fatigue=motion.fatigue
    fired.emit(slot,muzzle.origin,direction,muzzle,3.24 if slot==2 else 1.)


func _blocked(direction:Vector3) -> bool:
    if _fouled:return true
    if _corner.is_empty():return false
    # A direct shot into the cover is allowed. At a corner two unrelated
    # faces can share the same static body, so check the impact point too.
    var origin:=_eyes.global_position
    var wall:=_sweep.trace(origin,origin+direction*.9)
    return wall.is_empty() or wall.rid!=_corner.rid or wall.position.distance_to(_corner.position)>.287


func _physics_process(dt:float) -> void:
    if not _allowed():
        if _held or _sighted or _queued>.0:_release_buttons()
        return
    _transitions(dt)
    _steer(dt)
    if slot<0:
        arms.react(motion,slot,stride)
        arms.help(.0,.0)
        return
    var pose:=_idle()
    var reach:=aim
    var tension:=clampf(motion.pressure,.0,1.)
    if slot==1 and knife!=null:
        pose=knife.tick(dt,pose,arms,_drawn() and _inspect==.0 and not _looking)
        reach=knife.reach
        tension=knife.tension
    else:
        pose=_clearance(pose,dt)
    arms.models[slot].transform=pose
    action.drive(slot,pose)
    _fire(dt)
    arms.react(motion,slot,stride)
    arms.present(slot,pose,tension,action.trigger,reach,dt)
    arms.help(_support,action.handling)
    if hud:
        hud.tick(dt,rounds[slot],Action.CAPACITY[slot],paired,action.loading,_aligned,
            maxf(_inspect,_lowered),ready_to_fire)
