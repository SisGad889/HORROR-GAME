extends Node3D
## Opaque Forward+ surfaces. The visible water and floating flecks sample
## the same disturbances. No viewport, screen copy or per-drop mesh.
const WATER=preload("res://level/house/flood.gdshader")
const CONCRETE=preload("res://assets/basement/screed.jpg")
const BUMP=preload("res://assets/basement/screed_normal.jpg")
const GRIME=preload("res://assets/basement/screed_mask.jpg")
const PITCH:=.053

var rings:=PackedVector4Array()
var count:=0
var _material:=ShaderMaterial.new()
var _level:float
var _layers:int
var _wake:=[Vector4.ZERO,Vector4.ZERO]
var _velocity:=[Vector2.ZERO,Vector2.ZERO]
var _fronts:=PackedVector4Array([Vector4.ZERO,Vector4.ZERO])
var _hulls:=PackedVector4Array([Vector4.ZERO,Vector4.ZERO])
var _rng:=RandomNumberGenerator.new()


func build(zones:Array[Rect2],banks:Array[Dictionary],line:float,mask:int) -> void:
    name="Collector"
    top_level=true
    global_transform=Transform3D.IDENTITY
    _level=line
    _layers=mask
    _rng.seed=9275319
    rings.resize(20)
    _material.shader=WATER
    _material.set_shader_parameter("bed",CONCRETE)
    _material.set_shader_parameter("relief",BUMP)
    _material.set_shader_parameter("sediment",GRIME)
    _material.set_shader_parameter("depth",line)
    var scraps:=SurfaceTool.new()
    scraps.begin(Mesh.PRIMITIVE_TRIANGLES)
    for r in zones:
        var patch:=PlaneMesh.new()
        patch.size=r.size
        patch.subdivide_width=maxi(1,ceili(r.size.x/PITCH)-1)
        patch.subdivide_depth=maxi(1,ceili(r.size.y/PITCH)-1)
        var at:=r.get_center()
        _piece("Water",patch,_material,Vector3(at.x,line,at.y))
        _litter(scraps,r)
    _piece("Scum",scraps.commit(),_material,Vector3.ZERO)
    if not banks.is_empty():_sills(banks)


func _piece(label:String,mesh:Mesh,mat:Material,at:Vector3) -> void:
    var node:=MeshInstance3D.new()
    node.name=label+str(get_child_count())
    node.mesh=mesh
    node.material_override=mat
    node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    node.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
    node.extra_cull_margin=.085
    node.layers=_layers
    node.position=at
    add_child(node)


func _litter(tool:SurfaceTool,zone:Rect2) -> void:
    # Broken skins of paint, paper and brown leaves collect in small rafts.
    var r:=zone.grow(-.106)
    if not r.has_area():return
    for i in ceili(r.get_area()*1.53):
        var uv:=Vector2(_rng.randf(),_rng.randf())
        if i%3==0:
            var axis:=0 if r.size.x<r.size.y else 1
            uv[axis]=.086*uv[axis]+(.914 if i%2 else .0)
        var raft:=r.position+uv*r.size
        for j in _rng.randi_range(1,5):
            var offset:=Vector2(_rng.randfn(.0,.113),_rng.randfn(.0,.067))
            var p:=(raft+offset).clamp(r.position,r.end)
            var size:=_rng.randf_range(.006,.026) if j==0 else _rng.randf_range(.003,.011)
            var shape:=Vector2(size,size*_rng.randf_range(.37,1.08))
            var twist:=_rng.randf_range(-PI,PI)
            var seed:=Vector2(-1.-_rng.randf()*6.,_rng.randf())
            var ink:=Color(.038,.027,.014).lerp(Color(.237,.205,.157),pow(_rng.randf(),1.8))
            var border:=PackedVector3Array()
            var n:=_rng.randi_range(4,7)
            for k in n:
                var edge:=Vector2.from_angle(k*TAU/n)*shape*_rng.randf_range(.68,1.28)
                var v:=p+edge.rotated(twist)
                border.append(Vector3(v.x,_level+.0012+edge.x*.11,v.y))
            tool.set_normal(Vector3.UP)
            tool.set_uv(seed)
            tool.set_color(ink)
            for k in range(1,n-1):
                tool.add_vertex(border[0])
                tool.add_vertex(border[k])
                tool.add_vertex(border[k+1])


func _sills(banks:Array[Dictionary]) -> void:
    # Cast lip and narrow oxidised angle across each dry approach. Keep the
    # floor collision continuous for feet and for the existing IK solver.
    var mat:=StandardMaterial3D.new()
    mat.albedo_texture=CONCRETE
    mat.vertex_color_use_as_albedo=true
    mat.roughness=.54
    mat.metallic_specular=.33
    var lip:=SurfaceTool.new()
    lip.begin(Mesh.PRIMITIVE_TRIANGLES)
    var section:=[Vector2(-.008,-.006),Vector2(-.008,_level+.003),
        Vector2(.0,_level+.012),Vector2(.024,_level+.012),
        Vector2(.032,_level+.009),Vector2(.101,_level+.009),
        Vector2(.119,_level-.008),Vector2(.151,.029),Vector2(.151,-.004)]
    for b in banks:
        var dir:Vector3=b.out
        var side:=dir.cross(Vector3.UP)
        var half:float=b.width*.5
        for i in section.size()-1:
            var a:Vector2=section[i]
            var z:Vector2=section[i+1]
            var travel:=dir*(z.x-a.x)+Vector3.UP*(z.y-a.y)
            var normal:=side.cross(travel).normalized()
            var tint:=Color(.584,.261,.122) if i<4 else Color(.727,.682,.604)
            if i==3 or i==6:tint*=.45
            lip.set_normal(normal)
            lip.set_color(tint)
            for corner in [0,1,2,2,1,3]:
                var q:=z if corner%2 else a
                var lateral:=half if corner>1 else -half
                lip.set_uv(Vector2(lateral,q.x+q.y)*1.78)
                lip.add_vertex(b.p+dir*q.x+Vector3.UP*q.y+side*lateral)
    _piece("Thresholds",lip.commit(),mat,Vector3.ZERO)


func flow(index:int,at:Vector3,velocity:Vector3,immersed:bool,dt:float) -> void:
    # Follow the moving bow, retaining the last direction when the source
    # stops. The free wave continues forward as its amplitude decays.
    var old:Vector4=_wake[index]
    var v:=Vector2(velocity.x,velocity.z)
    var moving:=immersed and v.length_squared()>.0144
    if not moving and old==Vector4.ZERO:return
    var direction:=Vector2(old.z,old.w)
    var anchor:=Vector2(old.x,old.y)
    var speed:=v.length()
    if moving:
        var target:=v/speed*(.16+.84*smoothstep(.12,3.8,speed))
        direction=direction.lerp(target,1.-exp(-dt*11.))
        _velocity[index]=v
        anchor=Vector2(at.x,at.z)
    else:
        direction*=exp(-dt*2.83)
        _velocity[index]=_velocity[index].limit_length(1.05)*exp(-dt*.59)
        anchor+=_velocity[index]*dt
    _wake[index]=Vector4(anchor.x,anchor.y,direction.x,direction.y) if direction.length_squared()>.00006 else Vector4.ZERO


func draw_wakes(lag:float,items:Array) -> void:
    var fronts_changed:=false
    var hulls_changed:=false
    for i in 2:
        var w:Vector4=_wake[i]
        if w!=Vector4.ZERO:
            w.x-=_velocity[i].x*lag
            w.y-=_velocity[i].y*lag
        if w!=_fronts[i]:
            _fronts[i]=w
            fronts_changed=true
        var vessel:RigidBody3D=items[i]
        var frame:=vessel.global_transform
        if not vessel.sleeping:frame=vessel.get_global_transform_interpolated()
        var axis:=frame.basis.x if i==0 else frame.basis.y
        var pos:=frame.origin
        var hull:=Vector4(pos.x,pos.z,axis.x,axis.z)
        if pos.y>_level+(.137 if i==0 else .078):hull=Vector4.ZERO
        if hull!=_hulls[i]:
            _hulls[i]=hull
            hulls_changed=true
    if fronts_changed:_material.set_shader_parameter("fronts",_fronts)
    if hulls_changed:_material.set_shader_parameter("hulls",_hulls)


func draw_rings(n:int) -> void:
    if n!=count:
        count=n
        _material.set_shader_parameter("wave_count",count)
    if count>0:_material.set_shader_parameter("rings",rings)
