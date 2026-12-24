extends RefCounted
## One cellular partition. Shared contours are cut in the undeformed XY
## plane. Both coats and the exposed aggregate stay attached to each hull.
const FACE=preload("res://combat/props/plaster.gdshader")
const Z:=-6.02
const HALF:=.072
const LEFT:=-1.472
const RIGHT:=1.788
const TOP:=2.524
const BOTTOM:=.004
const ACROSS:=8
const ROWS:=7
const PIECES:=ACROSS*ROWS
const AXES:=Vector2(1.,1.24)

class Block extends RigidBody3D:
    var id:int
    var polygon:PackedVector2Array
    var links:=PackedInt32Array()
    var start:Vector3
    var area:=.0
    var fixed:=false
    var anchored:=false
    var damage:=.0
    var toughness:=1.
    var release_at:=INF
    var launch:=Vector3.ZERO
    var pivot:=Vector3.ZERO
    var last_velocity:=Vector3.ZERO
    var strike_speed:=.0
    var strike_at:=Vector3.ZERO
    var strike_n:=Vector3.ZERO
    var first_floor:=false
    var drawn:MeshInstance3D
    var hull:PackedVector3Array
    var shell:CollisionShape3D
    var released_shape:ConvexPolygonShape3D
    var half_size:Vector3

    func _contain(state:PhysicsDirectBodyState3D) -> void:
        # A kinematic pad can trap a slab between itself and the floor.
        # Resolve the position separately so recovery adds no launch energy.
        var xf:=state.transform
        var p:=xf.origin
        if p.y>.62 and p.y<2.15 and absf(p.x)<1.17:return
        var lower:=p
        var upper:=p
        var right:=-INF
        var turn:=INF
        for vertex in hull:
            var corner:=xf*vertex
            lower=lower.min(corner)
            upper=upper.max(corner)
            if corner.z<5.64 and corner.x>1.86:
                # The inside corner has two possible separating planes.
                if corner.x-1.86<=5.64-corner.z:right=maxf(right,corner.x)
                else:turn=minf(turn,corner.z)
        var step:=Vector3.ZERO
        var velocity:=state.linear_velocity
        if lower.y<-.003:
            step.y=-lower.y-.001
            velocity.y=maxf(.0,velocity.y)
        if upper.y>2.773:
            step.y=2.771-upper.y
            velocity.y=minf(.0,velocity.y)
        if lower.x< -1.863:
            step.x=-1.861-lower.x
            velocity.x=maxf(.0,velocity.x)
        if right>1.863:
            step.x=1.861-right
            velocity.x=minf(.0,velocity.x)
        if turn<5.637:
            step.z=5.639-turn
            velocity.z=maxf(.0,velocity.z)
        if step.is_zero_approx():return
        xf.origin+=step
        state.transform=xf
        state.linear_velocity=velocity


    func _integrate_forces(state:PhysicsDirectBodyState3D) -> void:
        if freeze:return
        _contain(state)
        var velocity:=state.linear_velocity
        var rotation_speed:=state.angular_velocity
        if velocity.length_squared()>95.:state.linear_velocity=velocity.limit_length(9.74)
        if rotation_speed.length_squared()>729.:state.angular_velocity=rotation_speed.limit_length(27.)
        for k in state.get_contact_count():
            var n:=state.get_contact_local_normal(k)
            var relative:=last_velocity-state.get_contact_collider_velocity_at_position(k)
            var hit:=maxf(-relative.dot(n),state.get_contact_impulse(k).length()/mass)
            if hit>strike_speed:
                strike_speed=hit
                strike_at=state.get_contact_collider_position(k)
                strike_n=n
        last_velocity=velocity

var blocks:Array[Block]=[]
var rng:=RandomNumberGenerator.new()
var paint:ShaderMaterial
var friction:=PhysicsMaterial.new()
var exposed:bool
var parent:Node3D
var blood:Node
var points:=PackedVector2Array()
var corners:=PackedVector2Array()
var tool:=SurfaceTool.new()
var face_origin:Vector2


func build(host:Node3D,liquid:Node) -> void:
    parent=host
    blood=liquid
    exposed=liquid.display
    rng.seed=968331
    friction.friction=.758
    friction.bounce=.103
    if exposed:
        paint=ShaderMaterial.new()
        paint.shader=FACE
        paint.set_shader_parameter("limewash",preload("res://assets/basement/limewash.png"))
        paint.set_shader_parameter("relief",preload("res://assets/basement/plaster_normal.jpg"))
        paint.set_shader_parameter("erosion",preload("res://assets/basement/plaster_mask.jpg"))
        paint.set_shader_parameter("stone",preload("res://assets/basement/screed.jpg"))
        paint.set_shader_parameter("pores",preload("res://assets/basement/screed_normal.jpg"))
        paint.set_shader_parameter("dirt",preload("res://assets/basement/screed_mask.jpg"))
    corners=_rectangle(LEFT,BOTTOM,RIGHT,TOP)
    for row in ROWS:
        for col in ACROSS:
            var x:float=(col+.5+rng.randf_range(-.342,.342))/ACROSS
            var y:float=(row+.5+rng.randf_range(-.364,.364))/ROWS
            points.append(Vector2(lerpf(LEFT,RIGHT,x),lerpf(BOTTOM,TOP,y)))
    # Short stubs of masonry stay keyed to the jambs and soffit. Cutting
    # their cells in the same pass keeps the intact skim continuous.
    for y in [.622,1.386,2.29]:points.append(Vector2(LEFT+.009,y))
    for y in [.274,1.13,1.74,2.398]:points.append(Vector2(RIGHT-.013,y))
    for x in [-1.208,-.673,-.358,.296,.854,1.454]:points.append(Vector2(x,TOP-.008))
    for i in points.size():
        var cell:=corners
        for other in points:
            var offset:=other-points[i]
            if offset.length_squared()>.99 or offset.is_zero_approx():continue
            cell=_clip(cell,offset*AXES,(points[i]+other)*.5)
        _build_block(cell,i>=PIECES)
    _connect_joints()
    # Returns close the opening around the live plumbing. Nothing cuts
    # through the overhead tubes at 2.584 m or the 238 mm left feed.
    _build_block(_rectangle(-1.858,BOTTOM,LEFT,1.807),true,true)
    _build_block(_rectangle(-1.858,2.095,LEFT,TOP),true,true)
    _build_block(_rectangle(RIGHT,BOTTOM,1.858,TOP),true,true)
    _build_block(_rectangle(-1.858,TOP,1.858,2.568),true,true)
    _build_block(_rectangle(-.817,2.568,1.67,2.768),true,true)


func _rectangle(left:float,bottom:float,right:float,top:float) -> PackedVector2Array:
    return PackedVector2Array([Vector2(left,bottom),Vector2(right,bottom),Vector2(right,top),Vector2(left,top)])


func _clip(cell:PackedVector2Array,n:Vector2,mid:Vector2) -> PackedVector2Array:
    var cut:=PackedVector2Array()
    var a:=cell[-1]
    var da:=n.dot(a-mid)
    for b in cell:
        var db:=n.dot(b-mid)
        if (db>.0)!=(da>.0):
            cut.append(a.lerp(b,da/(da-db)))
        if db<=.0:cut.append(b)
        a=b
        da=db
    return cut


func _connect_joints() -> void:
    # Each non-boundary edge lies on the bisector of two seed sites.
    for block in blocks:
        if block.fixed:continue
        var prev:=block.polygon[-1]
        for corner in block.polygon:
            var midpoint:=(corner+prev)*.5
            var span:=prev.distance_to(corner)
            prev=corner
            if span<.019:continue
            var own:=midpoint-points[block.id]
            var weight:=own.dot(own*AXES)
            for i in points.size():
                if i<=block.id:continue
                var delta:=midpoint-points[i]
                if absf(weight-delta.dot(delta*AXES))>.000013:continue
                if blocks[i].fixed:
                    block.anchored=true
                    break
                block.links.append(i)
                blocks[i].links.append(block.id)
                break


func _build_block(cell:PackedVector2Array,permanent:bool,trim:=false) -> void:
    var block:=Block.new()
    block.id=blocks.size()
    block.name=("Return" if permanent else "Masonry")+str(block.id)
    block.polygon=cell
    block.fixed=permanent
    block.toughness=rng.randf_range(.873,1.12)
    var bounds:=Rect2(cell[0],Vector2.ZERO)
    var a:=cell[-1]
    for b in cell:
        block.area+=.5*a.cross(b)
        bounds=bounds.expand(b)
        if absf(b.x-LEFT)<.001 or absf(b.x-RIGHT)<.001 or b.y>TOP-.001 or b.y<BOTTOM+.001:
            block.anchored=true
        a=b
    var center:=bounds.get_center()
    block.start=Vector3(center.x,center.y,Z)
    block.half_size=Vector3(bounds.size.x*.5,bounds.size.y*.5,HALF)
    block.position=block.start
    block.mass=maxf(.21,block.area*HALF*2.*rng.randf_range(363.,478.))
    block.physics_material_override=friction
    block.collision_layer=128
    block.collision_mask=64|256
    block.freeze=true
    block.sleeping=true
    block.continuous_cd=true
    block.can_sleep=true
    block.linear_damp=.091
    block.angular_damp=.597
    block.max_contacts_reported=4
    var hull:=ConvexPolygonShape3D.new()
    for b in cell:
        var xy:=b-center
        for sign_ in [-1,1]:
            block.hull.append(Vector3(xy.x,xy.y,sign_*HALF))
    hull.margin=.0021
    hull.points=block.hull
    block.shell=CollisionShape3D.new()
    block.shell.shape=hull
    block.add_child(block.shell)
    if not permanent:
        # The outer skim crumbles at the joint. A hairline of clearance
        # along each broken edge keeps the separating prisms from wedging.
        var center_of_core:=Vector3.ZERO
        for vertex in block.hull:center_of_core+=vertex/block.hull.size()
        var core:=PackedVector3Array()
        for vertex in block.hull:
            var inset:=(center_of_core-vertex).slide(Vector3.BACK).limit_length(.009)
            core.append(vertex+inset)
        block.released_shape=ConvexPolygonShape3D.new()
        block.released_shape.margin=.0021
        block.released_shape.points=core
    if exposed:
        var visual:=MeshInstance3D.new()
        visual.mesh=_cut_surface(cell,center,trim)
        visual.material_override=paint.duplicate()
        block.drawn=visual
        block.add_child(visual)
    parent.add_child(block)
    blocks.append(block)
    # BloodField charts use six planar faces. This disabled box supplies
    # their moving material coordinates. Only the exact hull enters Jolt.
    var chart:=CollisionShape3D.new()
    chart.name="Coating"
    var slab:=BoxShape3D.new()
    slab.size=Vector3(bounds.size.x,bounds.size.y,HALF*2.)
    chart.shape=slab
    chart.disabled=true
    block.add_child(chart)
    blood.track(chart,block.drawn)


func _boundary(a:Vector2,b:Vector2) -> bool:
    return (absf(a.x-b.x)<.00001 and (absf(a.x-LEFT)<.0001 or absf(a.x-RIGHT)<.0001)) or \
        (absf(a.y-b.y)<.00001 and (absf(a.y-TOP)<.0001 or absf(a.y-BOTTOM)<.0001))


func _cut_surface(cell:PackedVector2Array,center:Vector2,trim:bool) -> ArrayMesh:
    # Identical samples from both sides of each joint prevent light leaks.
    var rim:=PackedVector2Array()
    var hub:=Vector2.ZERO
    for i in cell.size():
        var a:=cell[i].snapped(Vector2.ONE*.00001)
        var b:=cell[(i+1)%cell.size()].snapped(Vector2.ONE*.00001)
        hub+=a/cell.size()
        var segments:=maxi(1,roundi(a.distance_to(b)/.052))
        var straight:=trim or _boundary(a,b)
        for k in segments:
            var point:=a.lerp(b,k/float(segments))
            if k>0 and not straight:
                var xy:=point.snapped(Vector2.ONE*.0001)
                point+=Vector2(sin(xy.dot(Vector2(162.,84.))),cos(xy.dot(Vector2(-135.,243.))))*.0084
            rim.append(point-center)
    hub-=center
    face_origin=center
    tool.begin(Mesh.PRIMITIVE_TRIANGLES)
    var rails:Array[PackedVector3Array]=[]
    for p in rim:
        var cut:=PackedVector3Array()
        var inward:=(hub-p).normalized()
        for depth:float in [-HALF,-.061,-.026,.018,.059,HALF]:
            var bevel:=absf(depth)<HALF
            var noise:=sin((p+center).dot(Vector2(459.,272.))+depth*194.)
            var factor:float=.22 if trim else 1.
            var inset:=factor*((.007 if absf(depth)>.05 else .013)+noise*.006) if bevel else .0
            var d:=depth
            if bevel:d+=noise*(.003 if absf(d)>.048 else .017)
            cut.append(Vector3(p.x+inward.x*inset,p.y+inward.y*inset,d))
        rails.append(cut)
    for i in rim.size():
        var j:=(i+1)%rim.size()
        var a:=rails[i]
        var b:=rails[j]
        for side in [-1,1]:
            var k:=0 if side<0 else a.size()-1
            _face(Vector3(hub.x,hub.y,side*HALF),a[k],b[k],Vector3.BACK*side)
        var edge:=rim[j]-rim[i]
        var outside:=Vector3(edge.y,-edge.x,0.).normalized()
        if outside.length_squared()<.9:continue
        for k in a.size()-1:
            var color:=.48 if k in [0,4] else 1.
            _facet(a[k],b[k],b[k+1],outside,color)
            _facet(a[k],b[k+1],a[k+1],outside,color)
    tool.index()
    return tool.commit()


func _face(a:Vector3,b:Vector3,c:Vector3,n:Vector3) -> void:
    tool.set_normal(n)
    tool.set_tangent(Plane(Vector3.RIGHT,1.))
    var reversed:=(b-a).cross(c-a).dot(n)>.0
    var i:=0
    for p:Vector3 in [a,c if reversed else b,b if reversed else c]:
        tool.set_color(Color(0.,1. if i==0 else .0,.0,1.))
        tool.set_uv(Vector2(p.x,p.y)+face_origin)
        tool.add_vertex(p)
        i+=1


func _facet(a:Vector3,b:Vector3,c:Vector3,n:Vector3,material:float) -> void:
    var actual:=(b-a).cross(c-a).normalized()
    if actual.length_squared()<.9:return
    var reversed:=actual.dot(n)>.0
    if not reversed:actual=-actual
    var axis:=Vector3.BACK.cross(n)
    tool.set_normal(actual)
    tool.set_tangent(Plane(axis.slide(actual).normalized(),1.))
    tool.set_color(Color(material,.0,.0,1.))
    for p:Vector3 in [a,c if reversed else b,b if reversed else c]:
        tool.set_uv(Vector2(p.dot(axis),p.z)+face_origin)
        tool.add_vertex(p)
