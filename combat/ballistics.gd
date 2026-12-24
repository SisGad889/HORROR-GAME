extends Node3D
## Hits are limited by the nearest world surface. The creature itself uses
## the fully posed triangles, independently of the broad locomotion hull.
signal resolved(report:Dictionary)
const Part=preload("res://scene/loose_body.gd")
const SOLID:=1|2|64|128|256
const DISTANCE:=58.
@onready var rig:Node=$"../Weapons"
@onready var trauma:Node=$"../Trauma"
@onready var events:Node=$"../Events"
@onready var props:Node=$"../Debris"
@onready var water:Node=$"../Water"
@onready var partition:Node=get_node_or_null("../Breach")
const Spall=preload("res://combat/effects/spall.gd")
var spall:=Spall.new()
var surfaces:=preload("res://combat/effects/surfaces.gd").new()
var powder:=preload("res://combat/effects/powder.gd").new()
var wisp:=preload("res://combat/effects/wisp.gd").new()
var ray:=PhysicsRayQueryParameters3D.new()
var shots:=0
var creature_hits:=0
var through_hits:=0
var hard_hits:=0
var last_wet:=false
var last:Dictionary={}


func _ready() -> void:
    powder.name="Gases"
    add_child(powder)
    spall.name="SurfaceHits"
    add_child(spall)
    spall.setup(trauma.pieces,powder)
    trauma.pieces.landed.connect(water.fragment_landed)
    ray.collision_mask=SOLID
    ray.hit_back_faces=true
    # The chapter assembles its moving leaves after the weapon rig is ready.
    get_parent().ready.connect(_surfaces_ready,CONNECT_ONE_SHOT)
    rig.fired.connect(_shot)
    if rig._active:rig.knife=preload("res://combat/knife.gd").new(self)
    wisp.name="Wisp"
    add_child(wisp)
    if spall.display:_prepare_impacts()


func _prepare_impacts() -> void:
    # Forward+ can prepare the dynamic material variants during loading
    # without showing the meshes or running any gameplay effects.
    var cache:=Node3D.new()
    cache.name="ImpactMaterials"
    cache.hide()
    add_child(cache)
    var sample_meshes:Array[Mesh]=[spall.geometry[0],trauma.pieces.splinters[0]]
    var finishes:Array[Material]=[spall.masonry,trauma.pieces.tissue]
    for shader:Shader in [Spall.CHIP,Spall.SUBMERGED,trauma.actor.blood.RIVULET]:
        var surface:=ShaderMaterial.new()
        surface.shader=shader
        sample_meshes.append(spall.quad)
        finishes.append(surface)
    # These are also used as rigid fragments without bone weights.
    for surface in trauma.materials:
        sample_meshes.append(trauma.pieces.splinters[0])
        finishes.append(surface)
    for i in finishes.size():
        var item:=MeshInstance3D.new()
        item.mesh=sample_meshes[i]
        item.material_override=finishes[i]
        if i in [2,3,4]:item.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        cache.add_child(item)


func _surfaces_ready() -> void:
    surfaces.setup(get_parent())
    ray.exclude=surfaces.ignored


func barrier(origin:Vector3,direction:Vector3,distance:float) -> Dictionary:
    ray.from=origin
    ray.to=origin+direction*distance
    var wall:=get_world_3d().direct_space_state.intersect_ray(ray)
    return surfaces.nearest(origin,ray.to,wall)


func _shot(slot:int,origin:Vector3,direction:Vector3,muzzle:Transform3D,energy:float) -> void:
    shots+=1
    last_wet=false
    powder.fire(muzzle,slot==2)
    var wall:=barrier(origin,direction,DISTANCE)
    var limit:=origin.distance_to(wall.position) if wall else DISTANCE
    var report:={"slot":slot,"origin":origin,"direction":direction,"muzzle":muzzle,"energy":energy,"wounds":[]}
    var start:=origin
    # Every penetration cuts the skin immediately. Prepare one final
    # render mesh per changed section before this frame is drawn.
    for i in 3:
        if limit<.001 or energy<.27:break
        var hit:Dictionary=trauma.damage(start,direction,limit,0,energy,muzzle.basis.x,false,true)
        if hit.is_empty():break
        report.wounds.append(hit)
        if i==0:creature_hits+=1
        if not hit.through:
            wall={}
            break
        through_hits+=1
        var next:Vector3=hit.exit_pose.origin+direction*.023
        var travel:float=(next-start).dot(direction)
        if travel<=.0:
            wall={}
            break
        limit-=travel
        start=next
        energy*=clampf(.681-hit.channel*.82,.24,.64)
    if not report.wounds.is_empty():trauma.refresh_surface(true)
    if wall and limit>.0 and energy>=.25:
        report["surface"]=strike(wall,direction,energy)
        report["point"]=wall.position
        report["wet"]=last_wet
    last=report
    resolved.emit(report)


func material_at(hit:Dictionary) -> int:
    if hit.has("substance"):return hit.substance
    var body:Node=hit.collider
    if body is Part:
        if body.shell:return Spall.Surface.METAL
        if body.kind!=Part.Kind.STONE:return Spall.Surface.TIMBER
    if body.get_meta(&"steel",false):return Spall.Surface.METAL
    var label:=String(body.name).rstrip("0123456789")
    if label=="Floor" and hit.normal.y>.95 and water.grate_at(hit.position,.012):
        return Spall.Surface.METAL
    if label in ["Cage","Pipe","Rail"]:return Spall.Surface.METAL
    return Spall.Surface.MASONRY


func strike(hit:Dictionary,direction:Vector3,energy:float) -> String:
    hard_hits+=1
    last_wet=false
    var body:Object=hit.collider
    var p:Vector3=hit.position
    var n:Vector3=hit.normal
    if n.is_zero_approx():n=-direction
    if partition and partition.strike(body,p,n,direction,energy):return "breach"
    var hard:=energy>1.63
    var impulse:=sqrt(energy)
    if body is RigidBody3D:
        body.apply_impulse(direction*impulse*3.4,p-body.global_position)
    if body is Part:
        if body.shell:
            body.crush(p,n,energy*29.+13.)
            props.noise.emit("rim",p,4.2*impulse)
            spall.fracture(body,p,n,direction,energy,Spall.Surface.METAL)
            return "steel"
        if body.kind!=Part.Kind.STONE:
            body.strain(p,direction,energy*39.)
            props.noise.emit("wood",p,4.1*impulse)
            spall.fracture(body,p,n,direction,energy,Spall.Surface.TIMBER)
            return "wood"
    var floor_hit:=n.y>.95 and String(body.name).begins_with("Floor")
    var substance:=material_at(hit)
    var delay:float=get_node("../Player/Eyes").global_position.distance_to(p)/343.
    if substance==Spall.Surface.METAL:
        events.after(delay,"ratchet",p,-1.2,.681,.09)
        props.noise.emit("rim",p,4.7*impulse)
        spall.fracture(body,p,n,direction,energy,Spall.Surface.METAL)
        return "steel"
    if substance==Spall.Surface.TIMBER:
        props.noise.emit("wood",p,4.1*impulse)
        props.noise.emit("splinter",p,2.1*impulse)
        spall.fracture(body,p,n,direction,energy,substance)
        return "wood"
    if substance==Spall.Surface.SOFT:
        events.after(delay,"dust",p,-9.6,.81)
        spall.fracture(body,p,n,direction,energy,substance)
        return "soft"
    if substance==Spall.Surface.CERAMIC:
        events.after(delay,"chip",p,1.3,1.237)
        spall.fracture(body,p,n,direction,energy,substance)
        return "ceramic"
    last_wet=floor_hit and water.shot(p,direction,energy)
    if last_wet:
        events.after(delay,"spall",p,-5.7 if hard else -8.1,.81 if hard else .96)
    else:
        events.after(delay,"spall",p,-.5 if hard else -2.7,.88 if hard else 1.1)
        events.after(delay+.079,"dust",p,-5.,.97,.086)
    spall.fracture(body,p,n,direction,energy,Spall.Surface.MASONRY,last_wet)
    return "concrete"

