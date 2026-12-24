extends Node3D
## All boards and fittings stay in the level. Planks are child shapes of
## a welded compound until the load on its fastenings exceeds the limit.
const Stock=preload("res://scene/stock.gd")
const Part=preload("res://scene/loose_body.gd")
const UP:=Vector3.UP
@export var enabled:=true
@export var layout_seed:=530891
@export_range(10.,200.,1.) var nail_strength:=47.
@export_range(.01,1.,.01) var avoidance:=.626
@export_range(.2,2.,.01) var strength:=1.
@onready var actor:CharacterBody3D=$"../Hunter"
@onready var player:CharacterBody3D=$"../Player"
@onready var water:Node=get_node_or_null("../Water")
var stock:=Stock.new()
var contact=preload("res://scene/contact_skin.gd").new()
var rng:=RandomNumberGenerator.new()
var bodies:Array[Part]=[]
var registers:Dictionary={}
var pieces:=0
var broken:=0
var falling:=0
var stepped:=0
var walloped:=0
var moves:=0
var course:=.0
var loudest:=.0
var ground_strikes:=0
var dents:=0
var collapsed:=0
var crushing:Array[Part]=[]
var max_dent:=.0
var rolling_impacts:=0
var rolled:=.0
var rolling:Part
var scraping:Part
var rolling_gain:=.0
var scraping_gain:=.0
var effort:=.0
var elapsed:=.0
var cost:=0
var _coupling_frame:=-1
var enabled_here:=false
var peak_height:=.0
var hits:=0
signal noise(kind:String,at:Vector3,energy:float)
signal separated(at:Vector3,pieces:int,velocity:Vector3)


func _ready() -> void:
    var args:=OS.get_cmdline_user_args()
    enabled_here=enabled and (not args.has("--test") or args.has("--props"))
    # The static walls and pipes still constrain the skin when the
    # movable set is switched off for the empty corridor.
    contact.setup(actor)
    if not enabled_here:
        set_physics_process(false)
        return
    stock.rng.seed=layout_seed+21
    rng.seed=layout_seed
    actor.contacts.placed.connect(_on_plant)
    actor.assault.hammer.slammed.connect(_on_slam)
    actor.assault.landed.connect(_on_land)
    _layout()


func _layout() -> void:
    _pallet("Freight",Vector3(.874,.0,-4.315),-.118)
    _drum("Oxide",Vector3(-.571,0.,-3.63),Color("76392a"),.29)
    _plank("Cleft",Vector3(-1.064,.0,-5.24),.681,Vector3(.917,.034,.141))
    _plank("Lath",Vector3(.328,.0,-2.841),.184,Vector3(1.165,.04,.16))
    _drum("Enamel",Vector3(.891,0.,1.436),Color("305451"),2.46)
    _pallet("Dock",Vector3(-.984,.0,2.77),.154)
    _plank("Sliver",Vector3(.665,0.,4.319),.517,Vector3(.877,.041,.134))
    _drum("Drain",Vector3(-.747,.0,5.753),Color("7d633d"),1.97)
    _pallet("Turn",Vector3(3.62,.0,8.418),PI*.5-.128)
    _drum("Sump",Vector3(4.616,.0,6.638),Color("373e43"),-1.42)
    _plank("Scrap",Vector3(6.23,.0,7.648),-1.23,Vector3(.923,.032,.136))
    _plank("Split",Vector3(9.057,.0,7.33),-1.72,Vector3(.843,.034,.135))
    _drum("Tar",Vector3(13.458,.0,8.205),Color("663c2d"),1.53)
    _pallet("Heaped",Vector3(15.13,.0,6.413),1.476)
    for pos:Vector3 in [Vector3(.621,.0,-3.468),Vector3(-1.332,.0,-3.149),Vector3(-.74,.0,-2.62),
        Vector3(-1.581,.0,1.077),Vector3(.549,.0,2.284),Vector3(-1.427,.0,3.682),Vector3(.443,.0,5.619),
        Vector3(3.247,.0,6.341),Vector3(4.704,.0,8.084),Vector3(12.599,.0,6.928),Vector3(16.,.0,6.629)]:
        _stone("Chip%d"%pieces,pos)


func _body(label:String,kind:int,origin:Transform3D) -> Part:
    var part:=Part.new()
    part.name=label
    part.kind=kind as Part.Kind
    var surface:=PhysicsMaterial.new()
    surface.friction=.54 if kind==Part.Kind.DRUM else .678
    surface.bounce=.137 if kind==Part.Kind.DRUM else .114
    part.physics_material_override=surface
    part.initial=origin
    part.transform=origin
    bodies.append(part)
    add_child(part)
    registers[part.get_rid()]=part
    return part


func _piece(part:Part,local:Transform3D,size:Vector3,kilo:float,tint:Color,nails:=PackedVector3Array()) -> void:
    var collider:=CollisionShape3D.new()
    collider.transform=local
    collider.name="Piece%d"%pieces
    var drum:=part.kind==Part.Kind.DRUM
    if drum:
        part.shell=DrumShell.new()
        var can:=CylinderShape3D.new()
        can.radius=size.x*.5
        can.height=size.y
        can.margin=.003
        collider.shape=can
    else:
        var box:=BoxShape3D.new()
        box.size=size
        box.margin=.0023
        collider.shape=box
    part.add_child(collider)
    part.members.append(collider)
    part.part_masses.append(kilo)
    part.diameter=maxf(part.diameter,size.length())
    part.mass=kilo if part.members.size()==1 else part.mass+kilo
    var mesh:MeshInstance3D
    if actor.blood.display:
        mesh=MeshInstance3D.new()
        mesh.name="Surface"
        var stone:=part.kind==Part.Kind.STONE
        mesh.mesh=stock.drum() if drum else stock.timber(size,nails,stone)
        mesh.material_override=stock.material(size,drum,tint,stone)
        collider.add_child(mesh)
    var wet_id:int=actor.blood.track(collider,mesh)
    if part.shell:actor.blood.solver.attach_shell(wet_id,part.shell)
    pieces+=1


func _drum(label:String,at:Vector3,tint:Color,yaw:float) -> Part:
    var body:=_body(label,Part.Kind.DRUM,Transform3D(Basis(UP,yaw),at+UP*(Stock.DRUM.y*.5+.002)))
    _piece(body,Transform3D.IDENTITY,Stock.DRUM,rng.randf_range(18.14,26.61),tint)
    body.angular_damp=.48
    body.sleeping=true
    return body


func _stone(label:String,at:Vector3) -> Part:
    var size:=Vector3(rng.randf_range(.123,.227),rng.randf_range(.037,.081),rng.randf_range(.086,.145))
    var pose:=Transform3D(Basis(UP,rng.randf_range(-PI,PI)),at+UP*(size.y*.5+.002))
    var part:=_body(label,Part.Kind.STONE,pose)
    _piece(part,Transform3D.IDENTITY,size,1920.*size.x*size.y*size.z,Color("897461"))
    part.sleeping=true
    return part


func _wood() -> Color:
    var value:=rng.randf_range(.818,1.121)
    var c:=Color(.951*value,.856*value,.721*value)
    return c.lerp(Color(.704,.789,.737),rng.randf_range(.0,.25))


func _plank(label:String,at:Vector3,yaw:float,size:Vector3) -> Part:
    var body:=_body(label,Part.Kind.BOARD,Transform3D(Basis(UP,yaw),at+UP*(size.y*.5+.002)))
    _piece(body,Transform3D.IDENTITY,size,size.x*size.y*size.z*544.,_wood())
    body.sleeping=true
    return body


func _pallet(label:String,at:Vector3,yaw:float) -> Part:
    var body:=_body(label,Part.Kind.PALLET,Transform3D(Basis(UP,yaw),at+UP*.076))
    var rails:=[-.458,.0,.458]
    for i in 6:
        var w:=.148 if i in [0,5] else .112
        var z:float=[-.383,-.213,-.071,.071,.213,.383][i]
        var pins:=PackedVector3Array()
        for x:float in rails:
            for j in [-1,1]:pins.append(Vector3(x+j*.011,.0156,w*j*.274))
        var deck:=Vector3(rng.randf_range(1.083,1.094),.031,w)
        _piece(body,Transform3D(Basis.IDENTITY,Vector3(0.,.0585,z)),deck,deck.x*deck.y*w*478.,_wood(),pins)
    for x:float in rails:
        _piece(body,Transform3D(Basis(UP,PI*.5),Vector3(x,.0,.0)),Vector3(.912,.086,.073),2.72,_wood())
    for z:float in [-.389,.0,.389]:
        var pins:=PackedVector3Array()
        for x:float in rails:pins.append(Vector3(x,-.0155,.0))
        _piece(body,Transform3D(Basis.IDENTITY,Vector3(0.,-.0585,z)),Vector3(1.077,.031,.13),1.92,_wood(),pins)
    body.sleeping=true
    return body


func dodge(heading:Vector3,dt:float) -> Vector3:
    var lane:=.0
    var urgency:=.0
    var f:=heading.slide(UP).normalized()
    var right:=UP.cross(f)
    # A shoulder-wide path is preferred. The other hand can still shove
    # a drum out of the way. Nothing brakes the motor when both lanes close.
    for body in bodies:
        if body.kind!=Part.Kind.DRUM or body.crushing or body.flattened():continue
        var offset:=body.global_position-actor.global_position
        var along:=offset.dot(f)
        if along<.935 or along>4.46:continue
        var across:=offset.dot(right)
        if absf(across)>1.21:continue
        var side:=-signf(across)
        if absf(across)<.083:side=signf(course) if absf(course)>.05 else 1.
        var position_:Vector3=actor.global_position+UP*.681+f*minf(2.42,along)
        var room:float=actor.contacts._wall_distance(position_,right*side)
        var freedom:=smoothstep(1.142,1.764,room)
        var need:=(1.-smoothstep(.33,1.125,absf(across)))*smoothstep(.95,1.88,along)*(1.-smoothstep(2.75,4.46,along))
        if need*freedom>urgency:
            urgency=need*freedom
            lane=side*urgency
    course=lerpf(course,lane,1.-exp(-dt*5.49))
    effort=maxf(effort,absf(course))
    if absf(course)<.00001:return heading
    return (heading+right*course*avoidance*(1.-actor.contacts.squeeze)).normalized()


func _on_plant(index:int,point:Vector3,_pipe:bool) -> void:
    if actor.clock<.1:return
    var a=actor.contacts.arms[index]
    if not a.hold or not registers.has(a.hold.rid):return
    var p:Part=registers[a.hold.rid]
    p.sleeping=false
    p.stepped=true
    stepped+=1
    var push:=.68+minf(1.74,actor.motor.velocity.length())*.523
    p.strain(point,-a.hold.normal,push*9.3)


func press_contact(body:Part,hit:PackedVector3Array) -> bool:
    # A descending hand can also crush the shell during a stride or landing.
    # A glancing scrape carries little of the creature's effective mass.
    if hit[3].x<-.003 or hit[3].y<3.86 or hit[1].y>-.724:return false
    var incoming:=hit[2]
    if incoming.y> -4.13 or hit[0].y<body.global_position.y+.095:return false
    if not body.press(hit[0],-hit[1],incoming,actor.motor.mass*.054):return false
    _compressed(body,hit[0],incoming)
    return true


func _compressed(body:Part,point:Vector3,v:Vector3) -> void:
    crushing.append(body)
    collapsed+=1
    body.last_push=actor.clock
    body.apply_impulse(v.slide(UP).limit_length(2.4)*body.mass*.092,(point-body.global_position)*.32)
    noise.emit("fold",point,clampf(body.crush_rate*.695,2.,5.73))


func _on_slam(_index:int,point:Vector3,n:Vector3,v:Vector3,rid:RID) -> void:
    if not registers.has(rid):return
    var body:Part=registers[rid]
    walloped+=1
    var speed:=maxf(.0,-n.dot(v))
    body.strain(point,-n,speed*12.)
    if body.shell and speed>body.impact:
        body.contact_point=point
        body.contact_normal=n
        body.last_surface=16
        body.impact=speed
    if body.shell and body.press(point,n,v,actor.motor.mass*.113):
        _compressed(body,point,v)
        return
    if body.crushing or body.flattened():return
    body.apply_impulse((v.slide(n)*.326-n*speed*.477).limit_length(6.)*minf(body.mass,12.),point-body.global_position)


func _on_land(point:Vector3,speed:float) -> void:
    for body in bodies:
        if body.members.size()<2:continue
        var distance:=point.distance_to(body.global_position)
        if distance<1.225:body.strain(point,Vector3.DOWN,speed*32.*(1.-smoothstep(.76,1.225,distance)))


func _separate(body:Part) -> void:
    var tension:=body.stress
    var point:=body.loaded_at
    var normal:=body.normal
    var count:=body.members.size()
    var vel:=body.linear_velocity
    var spin:=body.angular_velocity
    var com:=body.to_global(body.center_of_mass)
    var label:=body.name
    var freed:Array[Part]=[]
    var origin:=body.global_transform
    registers.erase(body.get_rid())
    bodies.erase(body)
    body.collision_layer=0
    body.collision_mask=0
    # Positions, mesh children, nail heads and wet maps come across intact.
    for i in count:
        var c:=body.members[i]
        var pose:=c.global_transform
        var part:=_body("%s_%02d"%[label,i],Part.Kind.SLAT,pose)
        var mass_:=body.part_masses[i]
        part.members.append(c)
        part.part_masses.append(mass_)
        part.mass=mass_
        part.diameter=c.shape.size.length()
        c.reparent(part,true)
        c.transform=Transform3D.IDENTITY
        part.reset_physics_interpolation()
        var offset:=pose.origin-com
        part.linear_velocity=vel+spin.cross(offset)
        part.angular_velocity=spin
        freed.append(part)
    body.queue_free()
    var speed:=clampf(sqrt(tension/nail_strength)*strength,.433,2.38)
    var tangent:Vector3=actor.motor.velocity.slide(UP)
    var lateral:=actor.global_basis.x
    for part in freed:
        var rel:=part.global_position-point
        var away:=rel.slide(UP).normalized()
        var along:=smoothstep(.787,.912,absf(part.global_basis.x.dot(lateral)))
        var distance:=rel.length()
        var transfer:=(1.-smoothstep(.0,1.32,distance))*speed
        var height:=smoothstep(-.043,.044,part.global_position.y-origin.origin.y)
        var edge:=rel.dot(lateral)
        var force:=tangent*.41+away*(.56+.388*height)+lateral*clampf(edge*1.52,-.72,.72)
        force+=UP*maxf(.0,.11+height*(.484+along*.142)+normal.y*.295)
        var lever:=(point-part.global_position).limit_length(.271)
        part.apply_impulse(force.limit_length(2.35)*part.mass*transfer,lever)
    broken+=1
    noise.emit("splinter",point,speed*2.35)
    noise.emit("nail",point,speed*1.14)
    separated.emit(point,count,vel)


func _buckle(part:Part) -> void:
    var speed:=part.impact
    var energy:=.5*part.mass*minf(8.9,speed)*minf(8.9,speed)
    if part.last_surface&(8|16):energy*=1.24
    var delta:=part.crush(part.contact_point,part.contact_normal,energy)
    if delta<=.0:return
    dents+=1
    part.next_dent=elapsed+.147
    max_dent=maxf(max_dent,part.shell.depth())
    noise.emit("dent",part.contact_point,clampf(delta*28.,.39,3.8))


func _impact(part:Part) -> void:
    var drum:=part.kind==Part.Kind.DRUM
    var stone:=part.kind==Part.Kind.STONE
    var location:=part.to_local(part.contact_point)
    var surface:=part.global_basis.transposed()*part.contact_normal
    var sample:="rock" if stone else "wood"
    if drum:
        sample="rim" if absf(location.y)>.367 and absf(surface.y)>.159 else "drum"
    elif not stone and part.members.size()==1 and absf(location.x)>part.members[0].shape.size.x*.344 and absf(surface.x)>.204:
        sample="endgrain"
    var gain:=clampf(pow(part.mass/3.2,.213),.54,1.31)
    var energy:=part.impact*gain
    if part.last_surface&1:
        ground_strikes+=1
        noise.emit("concrete",part.contact_point,energy)
    if not drum and part.last_surface&2:noise.emit("rim",part.contact_point,energy*.56)
    noise.emit(sample,part.contact_point,energy)
    part.next_sound=elapsed+(.171 if drum else .105)
    loudest=maxf(loudest,part.impact)
    hits+=1


func _friction(part:Part,dt:float) -> void:
    if not part.touches_ground:return
    var distance:=player.global_position.distance_to(part.global_position)
    var near:=1./(1.+distance*.176)
    if part.kind==Part.Kind.DRUM and part.roll>.239:
        part.seam+=part.roll*dt
        rolled+=part.roll*dt
        if part.seam>1.824:
            part.seam-=1.824
            rolling_impacts+=1
            noise.emit("rim",part.global_position,clampf(part.roll*.321,.122,.618))
        var weight:=part.roll*near
        if weight>rolling_gain:
            rolling_gain=weight
            rolling=part
    if part.slip>.433 and part.kind!=Part.Kind.STONE:
        var weight:=part.slip*near
        if weight>scraping_gain:
            scraping_gain=weight
            scraping=part


func press_step(dt:float) -> void:
    for i in range(crushing.size()-1,-1,-1):
        var body:=crushing[i]
        var shortened:=body.advance_press(dt)
        if not body.crushing:
            crushing.remove_at(i)
            if shortened>.0 or body.crush_work>211.:
                var spot:=body.to_global(body.shell.material(body.crushed_at))
                noise.emit("rim",spot,clampf(body.crush_work*.0026,1.08,4.27))


func prepare_coupling(dt:float) -> void:
    var start:=Time.get_ticks_usec()
    _coupling_frame=Engine.get_physics_frames()
    contact.begin(dt)
    for i in range(bodies.size()-1,-1,-1):
        contact.plan(bodies[i])
    contact.cloud.dispatch(actor.motor.center)
    cost=Time.get_ticks_usec()-start
    contact.last_usec=cost


func couple(dt:float) -> void:
    if Engine.get_physics_frames()!=_coupling_frame:prepare_coupling(dt)
    var start:=Time.get_ticks_usec()
    contact.cloud.finish()
    contact.last_usec+=Time.get_ticks_usec()-start
    contact.touch(dt)
    contact.fit(dt)
    cost+=Time.get_ticks_usec()-start


func _physics_process(dt:float) -> void:
    if Engine.get_physics_frames()!=_coupling_frame:
        cost=0
        contact.last_usec=0
    elapsed+=dt
    var start:=Time.get_ticks_usec()
    rolling_gain=.0
    scraping_gain=.0
    rolling=null
    scraping=null
    for arm in actor.contacts.arms:
        if not arm.planted() or not registers.has(arm.hold.rid):continue
        var part:Part=registers[arm.hold.rid]
        var press:float=actor.motor.mass*9.81*arm.load
        var shove:Vector3=(-arm.force*.48-arm.hold.normal*press).limit_length(part.mass*79.)
        if part.crushing:
            part.press_load+=press
        elif part.flattened():part.apply_central_force(shove.slide(UP)*.27)
        else:part.apply_force(shove,arm.hold.point-part.global_position)
        part.strain(arm.hold.point,-arm.hold.normal,press*dt*.61)
    for i in range(bodies.size()-1,-1,-1):
        var part:=bodies[i]
        part.age+=dt
        if part.sleeping and part.stress<=.0:continue
        if part.kind==Part.Kind.DRUM and not part.toppled and absf(part.global_basis.y.y)<.46:
            part.toppled=true
            falling+=1
        _friction(part,dt)
        if part.shell and part.impact>1.17 and part.next_dent<elapsed:_buckle(part)
        if part.impact>.688 and part.age>.038 and part.next_sound<elapsed:_impact(part)
        if part.stress>nail_strength and part.members.size()>1:
            _separate(part)
            continue
        part.stress*=exp(-dt*5.134)
        part.impact=.0
        part.shock=.0
    moves=contact.pushes
    cost+=Time.get_ticks_usec()-start
