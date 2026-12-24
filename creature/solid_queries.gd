extends RefCounted
## Reuse the query RIDs. Jolt returns alternating points on the query and
## the obstacle. Their difference gives a world-space separation vector.

var sphere := SphereShape3D.new()
var capsule := CapsuleShape3D.new()
var ball_query := PhysicsShapeQueryParameters3D.new()
var link_query := PhysicsShapeQueryParameters3D.new()
var ray := PhysicsRayQueryParameters3D.new()
var space: PhysicsDirectSpaceState3D
var zone: MotionQueries


func _init() -> void:
    ball_query.shape=sphere
    ball_query.collision_mask=3
    link_query.shape=capsule
    link_query.collision_mask=3
    ray.collision_mask=3
    sphere.margin=.001
    capsule.margin=.001


static func along(axis: Vector3) -> Basis:
    var y := axis.normalized()
    if y.length_squared()<.9:
        return Basis.IDENTITY
    var x := y.cross(Vector3.UP if absf(y.y)<.98 else Vector3.BACK).normalized()
    return Basis(x,y,x.cross(y))


func trace(a: Vector3,b: Vector3) -> Dictionary:
    if zone:return zone.trace(space,ray,a,b)
    ray.from=a
    ray.to=b
    return space.intersect_ray(ray)


func sphere_contacts(p: Vector3,r: float) -> PackedVector3Array:
    sphere.radius=r
    ball_query.transform=Transform3D(Basis.IDENTITY,p)
    return space.collide_shape(ball_query,12)


func sphere_push(p: Vector3,r: float) -> Vector3:
    if zone:return zone.push(space,ball_query,sphere,p,r)
    # DirectSpaceState returns Array[Vector3]. Most probes are clear.
    # Skip packing those arrays when only the deepest correction is used.
    sphere.radius=r
    ball_query.transform=Transform3D(Basis.IDENTITY,p)
    var pairs:=space.collide_shape(ball_query,12)
    if pairs.is_empty():return Vector3.ZERO
    var push:=Vector3.ZERO
    # Box end caps at a continuous wall seam can be returned first.
    # A shallower contact there must not hide the actual wall plane.
    for k in range(0,pairs.size(),2):
        var correction := pairs[k+1]-pairs[k]
        if correction.length_squared()>push.length_squared():
            push=correction
    return push


func sphere_sweep(start: Vector3, end: Vector3, radius: float) -> float:
    sphere.radius=radius
    ball_query.transform=Transform3D(Basis.IDENTITY,start)
    ball_query.motion=end-start
    var fraction := space.cast_motion(ball_query)[0]
    ball_query.motion=Vector3.ZERO
    return fraction


func capsule_push(a: Vector3,b: Vector3,r: float) -> Vector3:
    capsule.radius=r
    capsule.height=2.*r+a.distance_to(b)
    link_query.transform=Transform3D(along(b-a),(a+b)*.5)
    if zone:return zone.capsule(space,link_query,a,b,r)
    var pairs := space.collide_shape(link_query,2)
    if pairs.is_empty():return Vector3.ZERO
    var push:=Vector3.ZERO
    for i in range(0,pairs.size(),2):
        var delta:=pairs[i+1]-pairs[i]
        if delta.length_squared()>push.length_squared(): push=delta
    return push
