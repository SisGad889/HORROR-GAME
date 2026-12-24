extends RefCounted
## Lamp-space visibility is conservative. If every ray to a convex object
## crosses an interior rectangle in solid masonry, no part casts a shadow
## on that lamp's atlas. Moving light sources always get the full scene.
const MOBILE:=1<<2
# Bits 0 and 1 belong to the world and the player. Keep 13 and 14 for
# the first-person meshes and the static reflection capture respectively.
const SLOTS:=[3,4,5,6,7,8,9,10,11,12,15,16,17,18,19]
const OCCLUSION_GUARD:=.082
const MAX_OFFSET:=.079

class Cone:
    var origin:Vector3
    var through:Vector3
    var planes:=PackedVector3Array()
    var supports:=PackedFloat32Array()

    func setup(source:Vector3,xf:Transform3D,box:Vector3) -> void:
        origin=xf.origin
        through=xf.basis.z*signf((source-origin).dot(xf.basis.z))
        var d:=(source-origin).dot(through)
        for k in 2:
            var axis:Vector3=xf.basis[k]
            var half:=box[k]*.5-OCCLUSION_GUARD
            var bias:=(source-origin).dot(axis)
            for s:float in [-1.,1.]:
                # Enforce both signs of the projected coordinate against
                # the inset rectangle without a perspective divide.
                planes.append(axis*(d*s)+through*(half-bias*s))
                supports.append(d*half)

    # Maximum signed distance over all eight AABB corners. A straddling
    # object remains active even when its centre lies behind a wall.
    func covers(center:Vector3,half:Vector3) -> bool:
        var eye:=center-origin
        if eye.dot(through)+half.dot(through.abs())>-.167:return false
        for i in planes.size():
            var plane:=planes[i]
            if eye.dot(plane)+half.dot(plane.abs())>supports[i]:return false
        return true


class Light:
    var channel:=0
    var center:Vector3
    var influence:=.0
    var cones:Array[Cone]=[]

    func collect(source:OmniLight3D,field:Node3D) -> void:
        center=source.position
        influence=source.omni_range
        for wall:StaticBody3D in field.get_children():
            if String(wall.name).rstrip("0123456789")!="Wall":continue
            var shape:CollisionShape3D=wall.get_node("Shape")
            if not shape.shape is BoxShape3D:continue
            var xf:=wall.transform*shape.transform
            var dims:Vector3=shape.shape.size
            if minf(dims.x,dims.y)<2.*OCCLUSION_GUARD:continue
            var local:=xf.affine_inverse()*center
            if absf(local.z)<.185 or absf(local.z)>influence:continue
            if absf(local.x)>influence+dims.x*.5:continue
            var cone:=Cone.new()
            cone.setup(center,xf,dims)
            cones.append(cone)

    func accepts(c:Vector3,h:Vector3) -> bool:
        var d:=((c-center).abs()-h).max(Vector3.ZERO)
        if d.length_squared()>influence*influence:return false
        for cone:Cone in cones:
            if cone.covers(c,h):return false
        return true


var lamps:Array[Light]=[]
var channels:=0


func collect(scene:Node3D) -> void:
    for source:OmniLight3D in scene.get_node("Luminaires").get_children():
        if not source.shadow_enabled:continue
        var item:=Light.new()
        item.collect(source,scene.get_node("Collision"))
        # Distant lights can share a bit. Overlap only schedules extra work,
        # since every cluster inherits the union of the relevant light bits.
        var max_d:=-INF
        for slot:int in SLOTS:
            var score:=INF
            for other in lamps:
                if other.channel!=1<<slot:continue
                score=minf(score,item.center.distance_to(other.center)-item.influence-other.influence)
            if score>max_d:
                max_d=score
                item.channel=1<<slot
        channels|=item.channel
        lamps.append(item)
        source.shadow_caster_mask=3|item.channel


func activity(bounds:AABB) -> int:
    var mask:=MOBILE
    var c:=bounds.get_center()
    var h:=bounds.size*.5+Vector3.ONE*MAX_OFFSET
    for light:Light in lamps:
        if (mask&light.channel)==0 and light.accepts(c,h):mask|=light.channel
    return mask


func props(group:Node3D,scene:Node3D) -> void:
    group.set_meta(&"mobile",MOBILE)
    group.set_meta(&"fixed",channels)
    var coverage:=PackedVector4Array()
    for light in lamps:
        var origin:=light.center
        coverage.append(Vector4(origin.x,origin.y,origin.z,light.influence))
        coverage.append(Vector4(light.channel,light.cones.size(),0.,0.))
        for cone in light.cones:
            var p:=cone.origin
            coverage.append(Vector4(p.x,p.y,p.z,.0))
            p=cone.through
            coverage.append(Vector4(p.x,p.y,p.z,-.167))
            for i in cone.planes.size():
                p=cone.planes[i]
                coverage.append(Vector4(p.x,p.y,p.z,cone.supports[i]))
    group.set_meta(&"coverage",coverage)
    for item:MeshInstance3D in scene.get_node("Equipment").get_children():
        if item.cast_shadow!=GeometryInstance3D.SHADOW_CASTING_SETTING_ON:continue
        var copy:=MeshInstance3D.new()
        copy.name="Fixed_"+String(item.name)
        copy.mesh=item.mesh
        copy.transform=item.transform
        copy.layers=activity(item.transform*item.get_aabb())
        copy.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
        copy.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
        group.add_child(copy)
        copy.owner=scene
        item.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
