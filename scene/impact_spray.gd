extends RefCounted
## Small water ejecta share two draws. Sweep the airborne beads against
## actual level geometry so a board can intercept them on their way back.
const FINISH=preload("res://shaders/impact_spray.gdshader")
const MAX_DROPS:=152
const MAX_SHEETS:=4
const GRAVITY:=9.81

class Drop:
    var previous:Vector3
    var point:Vector3
    var velocity:Vector3
    var size:float
    var radius:float

class Sheet:
    var frame:Transform3D
    var lift:float
    var drift:float
    var phase:float
    var radius:float
    var age:=.0

var water:Node3D
var random:=RandomNumberGenerator.new()
var ray:=PhysicsRayQueryParameters3D.new()
var drops:Array[Drop]=[]
var sheets:Array[Sheet]=[]
var beads:MultiMesh
var skirts:MultiMesh
var returns:=0


func setup(source:Node3D,display:bool) -> void:
    water=source
    random.seed=3470195
    ray.collision_mask=1|2|64|128|256
    if not display:return
    var ball:=SphereMesh.new()
    ball.radius=1.
    ball.height=2.
    ball.radial_segments=8
    ball.rings=4
    beads=_batch(ball,MAX_DROPS,false)
    skirts=_batch(_skirt(),MAX_SHEETS,true)


func _skirt() -> ArrayMesh:
    const SPOKES:=187
    const ROWS:=6
    var surface:=SurfaceTool.new()
    surface.begin(Mesh.PRIMITIVE_TRIANGLES)
    for i in SPOKES+1:
        var angle:=TAU*float(i)/SPOKES
        var v:=Vector3(cos(angle),.0,sin(angle))
        for j in ROWS+1:
            var y:=float(j)/ROWS
            surface.set_uv(Vector2(angle,y))
            surface.set_normal(v)
            surface.add_vertex(v*.1+Vector3.UP*.1*y)
        if i==0:continue
        for j in ROWS:
            var a:=(i-1)*(ROWS+1)+j
            var b:=a+ROWS+1
            for index in [a,b,a+1,b,b+1,a+1]:surface.add_index(index)
    return surface.commit()


func _batch(mesh:Mesh,limit:int,sheet:bool) -> MultiMesh:
    var material:=ShaderMaterial.new()
    material.shader=FINISH
    material.set_shader_parameter("sheet",sheet)
    if sheet:material.set_shader_parameter("field",load("res://combat/effects/Vorticity.res"))
    var group:=MultiMesh.new()
    group.transform_format=MultiMesh.TRANSFORM_3D
    group.use_custom_data=sheet
    group.use_colors=true
    group.mesh=mesh
    group.instance_count=limit
    group.visible_instance_count=0
    var node:=MultiMeshInstance3D.new()
    node.name="Crowns" if sheet else "Spray"
    node.material_override=material
    node.multimesh=group
    node.extra_cull_margin=1.28 if sheet else .0
    node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    node.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
    water.add_child(node)
    return group


func eject(at:Vector3,drift:Vector3,lift:float,count:int,crown:=false,radius:=.0) -> void:
    var p:=Vector3(at.x,.003,at.z)
    var phase:=random.randf()*TAU
    if crown:
        if sheets.size()>=MAX_SHEETS:sheets.pop_front()
        var sheet:=Sheet.new()
        sheet.frame=Transform3D(Basis(Vector3.UP,atan2(drift.x,drift.z)),p)
        sheet.drift=drift.length()
        sheet.lift=lift
        sheet.phase=phase
        sheet.radius=radius
        sheets.append(sheet)
    for i in count:
        if drops.size()>=MAX_DROPS:drops.pop_front()
        var angle:=phase+TAU*(i+random.randf())/count
        var radial:=Vector3(cos(angle),.0,sin(angle))
        var d:=Drop.new()
        d.radius=radius
        d.point=p+radial*(.018+1.33*radius)
        d.previous=d.point
        d.size=random.randf_range(.0011,.0034)*clampf(.56+.42*lift,.65,1.35)
        var v:=radial*random.randf_range(.11,.87)+Vector3.UP*random.randf_range(.32,1.63)
        if radius>.0:
            # Water is expelled across the outside of the pads. Even a
            # glancing strike sends beads out from under the spread hand.
            d.size*=1.48+4.18*radius
            v+=radial*random.randf_range(.68,1.62)
            # Fine spray peels away from the fast edge of the sheet.
            if i%3==0:
                v.y*=1.23
                d.size*=.69
                v+=radial*.37
        d.velocity=v*lift+drift*random.randf_range(.48,1.37)
        drops.append(d)


func advance(dt:float) -> void:
    for i in range(sheets.size()-1,-1,-1):
        var sheet:=sheets[i]
        sheet.age+=dt
        if sheet.age>.113*sheet.lift:sheets.remove_at(i)
    if drops.is_empty():return
    var space:=water.get_world_3d().direct_space_state
    for i in range(drops.size()-1,-1,-1):
        var d:=drops[i]
        d.previous=d.point
        d.velocity*=exp(-dt*(.31+.0014/d.size))
        d.point+=d.velocity*dt+Vector3.DOWN*(.5*GRAVITY*dt*dt)
        d.velocity.y-=GRAVITY*dt
        ray.from=d.previous
        ray.to=d.point
        var hit:=space.intersect_ray(ray)
        if hit:
            if d.size>.00335 and hit.normal.y>.84 and water.floors.has(hit.rid):
                if water.ripple_at(hit.position,.22+.025*d.velocity.length()):returns+=1
            drops.remove_at(i)
        elif d.point.y<-.01:drops.remove_at(i)


func draw(lag:float) -> void:
    if not beads:return
    var blend:=clampf(1.-lag*Engine.physics_ticks_per_second,.0,1.)
    for i in drops.size():
        var d:=drops[i]
        var axis:=d.velocity.normalized()
        var frame:=Basis.looking_at(axis,Vector3.UP if absf(axis.y)<.98 else Vector3.RIGHT)
        var streak:=1.+1.16*d.velocity.length()
        var radius:=d.size/pow(streak,1./3.)
        var size:=Vector3(radius,radius,radius*streak)
        beads.set_instance_transform(i,Transform3D(frame.scaled_local(size),d.previous.lerp(d.point,blend)))
        beads.set_instance_color(i,Color(d.radius,.0,.0))
    beads.visible_instance_count=drops.size()
    for i in sheets.size():
        var sheet:=sheets[i]
        skirts.set_instance_transform(i,sheet.frame)
        skirts.set_instance_color(i,Color(sheet.radius,.0,.0))
        skirts.set_instance_custom_data(i,Color(maxf(.0,sheet.age-lag),sheet.lift,sheet.drift,sheet.phase))
    skirts.visible_instance_count=sheets.size()
