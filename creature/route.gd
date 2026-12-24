extends Node
## Measure traversable space in Jolt at spawn. The path supplies steering
## only. Contact forces and collisions remain in charge of displacement.

@export var bounds := Rect2(-2.,-14.5,22.5,24.)
@export_range(.12,.6,.01) var cell := .25
@export_range(.35,.91,.01) var clearance := .816
@export_range(.5,3.,.05) var look_ahead := 1.46
@export_range(.05,.5,.01) var refresh_interval := .21

var graph := AStar3D.new()
var path := PackedVector3Array()
var timer := .0
var remaining := INF
var last_target := Vector3.INF
var ray := PhysicsRayQueryParameters3D.new()
var probe := PhysicsShapeQueryParameters3D.new()
var trace:=PhysicsIntersectRayResult3D.new()
var crossing:=PhysicsIntersectShapeResult3D.new()
var ready_to_use := false
var direction := Vector3.BACK
var component_origin:=Vector3.INF


func _connected_to(origin:Vector3) -> void:
    # A human can get into smaller rooms than the hunter. Do not select
    # a closer disconnected island in one of them as the path endpoint.
    var first:=graph.get_closest_point(origin)
    if first<0:return
    var reached:Dictionary[int,bool]={first:true}
    var work:=PackedInt64Array([first])
    var i:=0
    while i<work.size():
        for other in graph.get_point_connections(work[i]):
            if not reached.has(other):
                reached[other]=true
                work.append(other)
        i+=1
    for id in graph.get_point_ids():
        if not reached.has(id):graph.remove_point(id)


func build(space: PhysicsDirectSpaceState3D) -> void:
    graph.clear()
    var ids: Dictionary[Vector2i,int] = {}
    var size := Vector2i((bounds.size/cell).ceil())
    var shape := CylinderShape3D.new()
    shape.height = 1.69
    shape.radius = clearance
    shape.margin = .005
    probe.shape = shape
    probe.collision_mask = 1
    ray.collision_mask = 1
    ray.hit_from_inside = true
    crossing.max_intersections=1
    # Thousands of cells share the same eight axes and output slots.
    var offsets:=PackedVector3Array()
    for k in 8:
        offsets.append(Vector3.RIGHT.rotated(Vector3.UP,k*PI*.25)*2.)
    for i in size.x:
        for j in size.y:
            var grid := Vector2i(i,j)
            var p := Vector3(bounds.position.x+i*cell,0.,bounds.position.y+j*cell)
            ray.from = p+Vector3.UP*.81
            ray.to = p-Vector3.UP*.18
            if not space.intersect_ray_into(ray,trace) or trace.normal.y<.85:
                continue
            probe.transform = Transform3D(Basis.IDENTITY,p+Vector3.UP*.94)
            if space.intersect_shape_into(probe,crossing):
                continue
            var room := 2.0
            var at:=ray.from
            for offset in offsets:
                ray.to=at+offset
                if space.intersect_ray_into(ray,trace):
                    room=minf(room,at.distance_to(trace.position))
            var id := graph.get_point_count()
            graph.add_point(id,p,1.+1.85*pow(1.-room/2.,2.))
            ids[grid] = id
    const NEIGHBOURS:=[Vector2i(1,0),Vector2i(0,1),Vector2i(1,1),Vector2i(1,-1)]
    for key in ids:
        for d: Vector2i in NEIGHBOURS:
            if not ids.has(key+d):
                continue
            if d.y != 0 and d.x != 0 and (not ids.has(key+Vector2i(d.x,0)) or not ids.has(key+Vector2i(0,d.y))):
                continue
            graph.connect_points(ids[key],ids[key+d])
    if component_origin.is_finite():_connected_to(component_origin)
    ready_to_use = graph.get_point_count()>0
    timer = 0.


func steer(space: PhysicsDirectSpaceState3D, here: Vector3, goal: Vector3, dt: float) -> Vector3:
    here.y = 0.
    goal.y = 0.
    if not ready_to_use:
        build(space)
    timer -= dt
    if timer <= 0. or goal.distance_squared_to(last_target)>.53:
        timer=refresh_interval
        last_target=goal
        if not ready_to_use:
            return Vector3.ZERO
        path = graph.get_point_path(graph.get_closest_point(here),graph.get_closest_point(goal))
    if path.is_empty():
        return Vector3.ZERO
    var straight := goal-here
    var length := straight.length()
    ray.from = here+Vector3.UP*1.17
    ray.to = goal+Vector3.UP*1.17
    var clear := length<.01 or not space.intersect_ray_into(ray,trace)
    var next := path[-1]
    var first := 0
    for k in path.size():
        if here.distance_squared_to(path[k])<.17:
            first=k
        if here.distance_squared_to(path[k])>look_ahead*look_ahead:
            next=path[k]
            break
    remaining = length
    if not clear:
        remaining = here.distance_to(path[first])+goal.distance_to(path[-1])
        for k in range(first+1,path.size()):
            remaining += path[k-1].distance_to(path[k])
    if clear and length<3.41:
        next=next.lerp(goal,1.-smoothstep(2.14,3.41,length))
    var wanted := (next-here).normalized()
    if wanted.length_squared()>.01:
        var signed_angle := direction.signed_angle_to(wanted,Vector3.UP)
        direction = direction.rotated(Vector3.UP,signed_angle*(1.-exp(-dt*11.))).normalized()
    return direction
