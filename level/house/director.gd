extends "res://level/director.gd"
## Sound gives an investigation point. Doors get evidence only from actual
## sampled crossings, and the wide-passage graph contains no player data.
const Plan=preload("res://level/house/plan.gd")
const DoorSearch=preload("res://level/house/prowl.gd")
@onready var plan:Plan=get_parent().plan
@onready var plant:Node=$"../Machines"
@onready var flood:Node=$"../Water"
var prowl:=DoorSearch.new()
var _trail_weight:Dictionary={}
var _sleep_tick:=.0
var _nearby:Dictionary={}


func _ready() -> void:
    super._ready()
    plan.route_for(actor.route)
    actor.goal_override=Plan.NEST
    actor.look_at_memory=Plan.NEST+Vector3.LEFT*3.
    _previous=Plan.NEST
    goal=Plan.NEST
    preload("res://level/house/clearance.gd").new().setup(actor,plan)
    prowl.setup(actor,plant.leaves.values(),rng.randi())
    plant.sound_event.connect(_mechanical)
    flood.splash_noise.connect(_splash)
    noticed.connect(_heard)
    # Room entrances are not shortcuts through solid partitions. Match
    # a sound from inside a cupboard to the corridor outside its door.
    for e:Dictionary in plan.links.values():
        if not Plan.DOORS.has(e.id):continue
        if plan.destination.has(e.a):
            if not _nearby.has(e.b):_nearby[e.b]=[]
            _nearby[e.b].append(e)


func _exit_tree() -> void:
    if is_instance_valid(actor) and is_instance_valid(actor.assault):
        actor.assault.door_search=null


func _debris(kind:String,at:Vector3,strength:float) -> void:
    if state!=Mode.DORMANT:
        super._debris(kind,at,strength)
        return
    if kind in ["roll","scrape"] or strength<.237:return
    if player.global_position.distance_squared_to(at)<=4.4:
        listen(at,clampf(6.6*strength,2.1,9.3),&"object")


func _lamp(_on:bool) -> void:
    listen(player.global_position,2.86,&"switch")


func _splash(at:Vector3,radius:float) -> void:
    # Vibration propagates down the wet collector around the first bend.
    var carried:float=radius*(1.59 if flood.wet(actor.global_position) else 1.14)
    listen(at,carried,&"splash")


func _mechanical(kind:StringName,at:Vector3,radius:float) -> void:
    if radius<=.0:return
    if kind in [&"break",&"thud"] and actor.global_position.distance_squared_to(at)<8.:return
    if kind==&"pipe" and at.distance_squared_to(Plan.TAP)<.36:
        # The return line conducts this one hit. A distant listener hears
        # the closest support, never the player's location across the map.
        var closest:=at
        var here:=actor.global_position
        if here.distance_to(at)>21.:
            for label in ["chute","gauge","wheel","warp","tilt","loft","dry","three","bend","elbow","draft"]:
                var joint:Vector3=plan.centers[label]
                if here.distance_squared_to(joint)<here.distance_squared_to(closest):closest=joint
        listen(closest,24.,kind)
    else:listen(at,radius,kind)


func _heard(at:Vector3,source:StringName) -> void:
    if source not in [&"ring",&"strike",&"gate",&"steam",&"pipe"] or at.distance_squared_to(actor.global_position)<68.:
        prowl.heard(at)


func listen(where:Vector3,radius:float,source:StringName,force:=false) -> bool:
    if actor.dead or state==Mode.DEAD:return false
    if source==&"step" and flood.wet(where):return false
    if not force:
        var ear:Vector3=actor.global_position+UP*1.17
        var d:=ear.slide(UP).distance_to(where.slide(UP))
        if d>radius:return false
        var path:=where+UP*maxf(.0,.85-where.y)
        if not _clear(ear,path):
            var reach:=.396
            if source in [&"shot",&"ring",&"gate",&"strike",&"pipe"]:reach=.715
            if source==&"splash" and flood.wet(ear):reach=.752
            if d>radius*reach:return false
        if _exposed and state==Mode.PURSUE:return false
        if _pressure>radius*.973 and clock-last_sound_at<.514:return false
        if state==Mode.PURSUE and clock-saw_at<.42:return false
    return super.listen(where,radius,source,true)


func _approach(point:Vector3) -> Vector3:
    var at:=point.slide(UP)
    var tile:=plan.locate(at)
    var net:AStar3D=actor.route.graph
    if not tile.room and Plan.DOORS.has(tile.id) and plan.destination.has(tile.a):
        return plan.centers[tile.a]
    if tile.room and _nearby.has(tile.id):
        var best:=INF
        var choice:=at
        for e:Dictionary in _nearby[tile.id]:
            var d:=at.distance_to(e.threshold)+actor.global_position.distance_to(e.threshold)*.21
            if d<best:
                best=d
                choice=plan.centers[e.a]
        return choice
    var candidate:=net.get_closest_point(at)
    if candidate<0:return actor.global_position
    var projected:=net.get_point_position(candidate)
    if projected.distance_squared_to(at)>.87:return projected
    return at


func _observe(dt:float) -> void:
    super._observe(dt)
    if _exposed:prowl.observe(player.global_position)


func _visible() -> bool:
    if not super._visible():return false
    if player.lamp_on or state==Mode.PURSUE:return true
    var at:Vector3=player.camera.global_position
    var d:=actor.global_position.distance_squared_to(at)
    if d<6.25:return true
    var exposed:float=get_parent().illumination(at)
    var motion:float=smoothstep(.04,3.8,player.velocity.slide(UP).length())
    var sight:float=3.4+7.13*exposed+2.81*motion-1.465*player.crouch
    return d<=sight*sight


func _patrol(near:Vector3,local:bool) -> Vector3:
    var at:=actor.global_position
    var best:=-INF
    var chosen:=at
    var key:=""
    var net:AStar3D=actor.route.graph
    var start:=net.get_closest_point(at)
    if start<0:return at
    for label:String in plan.destination:
        var p:Vector3=plan.centers[label]
        var d:=at.distance_to(p)
        if d<3. or d>25.:continue
        var trail:=net.get_point_path(start,plan.destination[label])
        var cost:=trail.size()*.415
        if trail.is_empty() or cost>29.:continue
        var salt:float=minf(22.,clock-_trail_weight.get(label,-80.))
        var score:=rng.randf_range(-2.87,2.87)+salt*.455-absf(cost-11.3)*.361
        if local and near.is_finite():score-=p.distance_to(near)*.491
        if score>best:
            key=label
            best=score
            chosen=p
    _trail_weight[key]=clock
    return chosen


func _physics_process(dt:float) -> void:
    if state==Mode.DORMANT and not actor.dead:
        if _feet!=player.feet.count:
            _feet=player.feet.count
            var speed:=player.velocity.slide(UP).length()
            if speed>.241 and player.global_position.distance_squared_to(actor.global_position)<164.:
                var audible:=lerpf(1.72,6.874,smoothstep(.54,2.68,speed))+5.03*smoothstep(2.68,4.14,speed)
                listen(player.feet.contact,audible*(1.-.274*player.crouch),&"step")
        _sleep_tick-=dt
        if _sleep_tick<=.0:
            var sample:=.118
            _sleep_tick=sample
            if actor.global_position.distance_squared_to(player.global_position)<480.:_observe(sample)
    super._physics_process(dt)
    if not prowl.update(dt,_exposed):return
    actor.stop_distance=.145
    actor.goal_override=prowl.goal
    actor.look_at_memory=prowl.look
    actor.stop=prowl.halt
    actor.can_see_target=false
    actor.behavior.visible_player=false

