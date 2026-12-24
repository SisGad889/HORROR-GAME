extends Node
## A noise gives the hunter a location, not the identity of a moving target.
## Only an unobstructed view updates the pursuit track. Movement itself is
## always computed by the same palm contacts, momentum and obstacle tests.

enum Mode { DORMANT, CHECK, PURSUE, SEARCH, PATROL, DEAD }

signal transition(before:Mode,after:Mode)
signal noticed(where:Vector3,source:StringName)
const Map=preload("res://level/layout.gd")
const SIGHT:=1|2|64|128
const UP:=Vector3.UP

@onready var actor:CharacterBody3D=$"../Hunter"
@onready var player:CharacterBody3D=$"../Player"
@onready var passage:Node=$"../Breach"
var state:=Mode.DORMANT
var clock:=.0
var state_since:=.0
var gate_open:=false
var last_known:=Vector3.INF
var saw_at:=-100.
var confidence:=.0
var sight_samples:=0
var last_sound_at:=-100.
var last_reason:=&""
var heard_at:=Vector3.INF
var goal:=Map.NEST
var recoveries:=0
var rng:=RandomNumberGenerator.new()
var _sense:=.0
var _feet:=0
var _pressure:=.0
var _latency:=.0
var _waiting:=.0
var _previous:=Map.NEST
var _slow:=.0
var _escape:=.0
var _diversion:=Vector3.ZERO
var _trail:=Vector3.ZERO
var _visits:=PackedFloat32Array()
var _lost:=.0
var _exposed:=false
var _checks:=0
var _look:=Vector3.ZERO
var _pass:PhysicsRayQueryParameters3D=PhysicsRayQueryParameters3D.new()


func _ready() -> void:
    process_physics_priority=-12
    actor.route.bounds=Rect2(-16.,-14.5,38.,24.)
    actor.route.component_origin=Map.NEST
    actor.passive=true
    actor.stop=true
    actor.can_see_target=false
    actor.behavior.visible_player=false
    actor.goal_override=Map.NEST
    actor.look_at_memory=Map.NEST+Vector3.BACK*3.22
    _pass.collision_mask=SIGHT
    _pass.hit_from_inside=true
    _visits.resize(Map.PATROL.size())
    rng.seed=987213 if OS.get_cmdline_user_args().has("--test") else randi()
    $"../Ballistics".resolved.connect(_shot)
    $"../Debris".noise.connect(_debris)
    player.lamp_changed.connect(_lamp)


func _mode(next:Mode) -> void:
    if state==next or state==Mode.DEAD:return
    var prev:=state
    state=next
    state_since=clock
    _waiting=.0
    _slow=.0
    _escape=.0
    _checks=0
    _latency=.0
    actor.passive=next==Mode.DORMANT
    actor.stop=actor.passive or state==Mode.DEAD
    actor.route.timer=.0
    transition.emit(prev,next)


func _clear(from:Vector3,to:Vector3) -> bool:
    _pass.from=from
    _pass.to=to
    return actor.get_world_3d().direct_space_state.intersect_ray(_pass).is_empty()


func _shot(report:Dictionary) -> void:
    listen(report.origin,38. if int(report.slot)==2 else 29.,&"shot",not report.wounds.is_empty())


func _debris(kind:String,at:Vector3,strength:float) -> void:
    if state==Mode.DORMANT or actor.global_position.distance_squared_to(at)<9.:return
    if player.global_position.distance_squared_to(at)>4.4:return
    if strength<.237 or kind in ["roll","scrape"]:return
    listen(at,clampf(6.6*strength,2.1,9.3),&"object")


func _lamp(_on:bool) -> void:
    if state!=Mode.DORMANT:listen(player.global_position,2.86,&"switch")


func wake_at(at:Vector3) -> void:
    gate_open=true
    listen(at,26.,&"shutter",true)


func listen(where:Vector3,radius:float,source:StringName,force:=false) -> bool:
    if actor.dead or state==Mode.DEAD or not is_inside_tree():return false
    var offset:=where-actor.global_position
    var d:=offset.slide(UP).length()
    if not force:
        if d>radius:return false
        if state==Mode.DORMANT and source!=&"shot":return false
        var gain:=1.
        if not _clear(actor.global_position+UP*1.17,Vector3(where.x,1.083,where.z)):
            gain=.488 if source==&"shot" else .323
        if d>radius*gain:return false
    if _exposed and state==Mode.PURSUE:
        if not force or source!=&"shot" or last_known.distance_to(where)<2.78:return false
        _exposed=false
        actor.can_see_target=false
        actor.behavior.visible_player=false
    if not force and _pressure>radius*.973 and clock-last_sound_at<.514:return false
    last_reason=source
    last_sound_at=clock
    _pressure=radius
    heard_at=Vector3(where.x,.0,where.z)
    if state==Mode.DORMANT:
        _mode(Mode.CHECK)
        # A beat to turn toward the impact before striking the concrete.
        _latency=.438
    elif force or state!=Mode.PURSUE or clock-saw_at>.4:
        _mode(Mode.CHECK)
    _waiting=.0
    _checks=0
    goal=_approach(heard_at)
    actor.route.timer=.0
    actor.route.remaining=INF
    noticed.emit(heard_at,source)
    return true


func _approach(point:Vector3) -> Vector3:
    var at:=Vector3(point.x,.0,point.z)
    if at.x<-1.89:
        if not gate_open:return Vector3(.0,.0,2.52)
        if at.z<.94:
            return Vector3(-14.14,.0,1.861) if at.x<-9.50 else Vector3(-7.81,.0,1.861)
        if at.z>4.1:
            return Vector3(-12.096,.0,3.126) if at.x<-10.55 else Vector3(-6.91,.0,3.126)
    if at.z<-9.46 and at.x>9.4:
        return Vector3(12.49 if at.x<15.1 else 20.17,.0,-8.367)
    return at


func _visible() -> bool:
    var origin:Vector3=actor.global_position+actor.global_basis.z*.593+UP*1.317
    if actor.clock>.17 and actor.behavior.skull_position.is_finite():
        origin=actor.behavior.skull_position+UP*.112
    var to:Vector3=player.camera.global_position
    var line:=to-origin
    var d:=line.length()
    if d>21.36:return false
    var planar:=line.slide(UP).normalized()
    var facing:=actor.global_basis.z.dot(planar)
    var head:Transform3D=actor.pose.frames[actor.pose.ids[&"Skull"]]
    if head.basis.z.is_finite():facing=lerpf(facing,head.basis.z.dot(planar),.486)
    var pursuing:=state==Mode.PURSUE
    var cone:=-.37 if pursuing else .071
    if d>1.91 and facing<cone:return false
    var target_light:=.0
    if player.lamp_on:
        var beam:float=player.light.global_basis.z.dot(line.normalized())
        target_light=.428+.572*smoothstep(.633,.95,beam)
    var moving:=smoothstep(.2,2.8,player.velocity.slide(UP).length())
    var range_:float=9.16+12.19*target_light+3.26*moving-3.84*player.crouch
    if pursuing:range_+=4.23
    if d>range_:return false
    if _clear(origin,to):return true
    if _clear(origin,to-UP*(.446-.112*player.crouch)):return true
    return false


func _observe(dt:float) -> void:
    sight_samples+=1
    var seen:=_visible()
    var proximity:float=actor.global_position.distance_to(player.global_position)
    var gain:=7.4 if player.lamp_on else 4.9
    if actor.rage.is_active:gain+=3.8
    if proximity<2.6:gain+=15.
    confidence=clampf(confidence+dt*(gain if seen else -3.64),.0,1.)
    _exposed=seen and (state==Mode.PURSUE or confidence>=.7)
    if _exposed:
        last_known=player.global_position
        last_known.y=.0
        _trail=player.velocity.slide(UP).limit_length(2.4)
        saw_at=clock
        _mode(Mode.PURSUE)
        _lost=.0
        goal=_approach(last_known)
        _waiting=.0
    elif state==Mode.PURSUE:
        _lost=clock-saw_at
        if _lost>.33 and _trail.length_squared()>.01:
            var guess:=last_known+_trail*.377
            if _clear(last_known+UP,guess+UP):goal=_approach(guess)
            _trail=Vector3.ZERO
        if _lost>1.168:
            _mode(Mode.SEARCH)
            _look=last_known
    actor.can_see_target=_exposed
    if not _exposed:actor.behavior.visible_player=false


func _patrol(near:Vector3,local:bool) -> Vector3:
    var score:=-INF
    var chosen:=0
    for i in Map.PATROL.size():
        var mark:Vector3=Map.PATROL[i]
        var d:=actor.global_position.distance_to(mark)
        if d<2.826 or (not gate_open and mark.x<-1.86):continue
        var rank:=rng.randf_range(-1.85,1.85)+minf(8.,clock-_visits[i])*.754
        rank-=absf(d-6.23)*.451
        if local:rank-=mark.distance_to(near)*.522
        if not _clear(actor.global_position+UP,mark+UP):rank-=2.17
        if rank>score:
            score=rank
            chosen=i
    _visits[chosen]=clock+1.6
    return Map.PATROL[chosen]


func _wander() -> void:
    if state==Mode.PURSUE or state==Mode.DORMANT:return
    var near:=actor.global_position.distance_squared_to(goal)<1.76
    if not near and actor.route.remaining<2.6 and actor.route.last_target.distance_squared_to(goal)<.4 and actor.route.path.size():
        near=actor.global_position.distance_to(actor.route.path[-1])<.957
    if near and _waiting==.0:
        _waiting=clock+rng.randf_range(.412,1.38)
        _look=goal+actor.global_basis.z.rotated(UP,rng.randf_range(-1.08,1.08))*2.72
        actor.stop=true
    if _waiting>.0 and clock>=_waiting:
        actor.stop=false
        _waiting=.0
        if state==Mode.CHECK:_mode(Mode.SEARCH)
        elif state==Mode.SEARCH and _checks>=2:_mode(Mode.PATROL)
        var at:=heard_at if last_sound_at>saw_at else last_known
        goal=_patrol(at,state==Mode.SEARCH)
        _checks+=1
    if clock-state_since>19.5 and state!=Mode.PATROL:
        _mode(Mode.PATROL)
        goal=_patrol(goal,false)


func _unstick(dt:float) -> void:
    if _escape>.0:
        _escape-=dt
        return
    if actor.stop or actor.motor.in_flight or actor.assault.reaching or actor.global_position.distance_to(goal)<2.57:
        _slow=.0
        return
    if actor.global_position.distance_squared_to(_previous)>.137:
        _previous=actor.global_position
        _slow=.0
        return
    _slow+=dt
    if _slow<1.705:return
    _slow=.0
    # Return to a roomy point behind the turn, then recompute the path.
    # This never teleports, disables collisions or targets an unseen player.
    var graph:AStar3D=actor.route.graph
    var target:Vector3=actor.global_position-actor.global_basis.z*1.98+actor.global_basis.x*actor.contacts.center_offset*3.9
    var id:=graph.get_closest_point(target)
    if id<0:return
    _diversion=graph.get_point_position(id)
    actor.route.timer=.0
    _escape=.964
    recoveries+=1
    if recoveries%3==0 and state!=Mode.PURSUE:goal=_patrol(goal,false)


func _physics_process(dt:float) -> void:
    clock+=dt
    if actor.dead:
        _mode(Mode.DEAD)
        return
    if state==Mode.DORMANT:
        if passage.broken:listen(Vector3(0.,0.,-5.73),18.,&"break",true)
        else:return
    if _feet!=player.feet.count:
        _feet=player.feet.count
        var speed:=player.velocity.slide(UP).length()
        var wet:=.8 if $"../Water".depth_at(player.feet.contact)>.0 else .0
        var audible:=lerpf(1.72,6.874,smoothstep(.54,2.68,speed))+5.03*smoothstep(2.68,4.14,speed)
        if speed>.241:listen(player.feet.contact,(audible+wet)*(1.-.274*player.crouch),&"step")
    _pressure*=exp(-dt*2.7)
    _sense-=dt
    if _sense<=.0:
        _sense=.088 if state==Mode.PURSUE else .132
        _observe(_sense)
    _latency=maxf(.0,_latency-dt)
    _wander()
    _unstick(dt)
    actor.stop=_latency>.0 or _waiting>.0
    actor.goal_override=_diversion if _escape>.0 else goal
    actor.look_at_memory=_look if _waiting>.0 else (heard_at if state==Mode.CHECK else goal)
    var intercept:=state==Mode.PURSUE and _exposed and _escape<=.0
    actor.stop_distance=-1. if intercept else .416
    var cruising:=state in [Mode.SEARCH,Mode.PATROL]
    actor.hunt_pace=(.68 if state==Mode.SEARCH else .459) if cruising else 1.
    if actor.rage.is_active and cruising:actor.hunt_pace*=.807

