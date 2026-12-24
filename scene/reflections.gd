extends RefCounted
## First reflections from image sources. Surface returns and the distant
## axial echo arrive before the shared, diffuse late reverberation of Vault.
const AXES:=[Vector3.RIGHT,Vector3.LEFT,Vector3.UP,Vector3.DOWN,Vector3.BACK,Vector3.FORWARD]
const SPEED:=343.
const CHANNELS:=[&"Throat",&"Chest",&"Foley",&"Timber",&"Steel",&"Stone",&"Water",&"Player"]
var effects:Dictionary={}
var sources:Dictionary={}
var active_until:Dictionary={}
var positions:Dictionary={}
var ears:Camera3D
var ray:=PhysicsRayQueryParameters3D.new()
var space:PhysicsDirectSpaceState3D
var now:=.0
var remaining:=.0
var occluded:=false
var direct_minimum:=1.
var longest:=.0
var strength:=1.
var checks:=0
var arrivals:=0


func setup(camera:Camera3D,combat:=false) -> void:
    ears=camera
    ray.collision_mask=1|128 if combat else 1
    var buses:=CHANNELS.duplicate()
    if combat:buses.append_array([&"Muzzle",&"Tissue",&"Rubble"])
    for label in buses:
        var bus:=AudioServer.get_bus_index(label)
        if bus<0:
            push_error("Missing room bus "+label)
            continue
        var effect:=CorridorEcho.new()
        effects[label]=effect
        AudioServer.add_bus_effect(bus,effect,0)


func release() -> void:
    for label in effects:
        var index:=AudioServer.get_bus_index(label)
        if index<0:continue
        for i in range(AudioServer.get_bus_effect_count(index)-1,-1,-1):
            if AudioServer.get_bus_effect(index,i)==effects[label]:
                AudioServer.remove_bus_effect(index,i)
    effects.clear()


func place(label:StringName,at:Vector3,level:float) -> void:
    # Let the loudest nearby impact define the reflections in a cluster.
    if not effects.has(label):return
    if active_until.get(label,.0)>now and level<sources.get(label,-80.)-1.:return
    active_until[label]=now+.087
    positions[label]=at
    sources[label]=level
    if space:_solve(label,at)


func _wall(a:Vector3,b:Vector3) -> Dictionary:
    ray.from=a
    ray.to=b
    checks+=1
    return space.intersect_ray(ray)


func _tap(path:PackedVector4Array,ear:Vector3,image:Vector3,direct:float,gain:float,hz:float) -> void:
    var from:=image-ear
    var distance:=maxf(.021,from.length())
    var seconds:=maxf(.000621,(distance-direct)/SPEED)
    longest=maxf(longest,seconds)
    var magnitude:=gain*clampf((direct+1.23)/(distance+1.23),.106,.99)*strength
    var pan:=clampf(ears.global_basis.x.dot(from/distance)*.881,-.91,.91)
    path.append(Vector4(seconds,sqrt(1.-pan)*magnitude,sqrt(1.+pan)*magnitude,hz))
    arrivals+=1


func _solve(label:StringName,source:Vector3) -> void:
    var ear:=ears.global_position
    var at:=source
    at.y=clampf(at.y,.041,2.695)
    var d:=at.distance_to(ear)
    var path:=PackedVector4Array()
    var blocked:=d>.159 and not _wall(ear,at).is_empty()
    var low:=label==&"Chest"
    var gain:=.329 if blocked else 1.
    var cutoff:=1197. if blocked else (2810. if low else 18600.)
    if label==&"Throat":
        occluded=blocked
        direct_minimum=minf(direct_minimum,gain)
    var factor:float=.197 if label==&"Player" else (.281 if label in [&"Steel",&"Throat"] else .243)
    if label==&"Muzzle":factor=.627
    if label in [&"Tissue",&"Rubble"]:factor=.296
    if low:factor=.159
    var lateral:=Vector3.ZERO
    var width:=.0
    var axis:=0
    # Retain fixed slots so a change of wall doesn't swap delay line taps.
    for normal:Vector3 in AXES:
        var collision:=_wall(at,at+normal*38.)
        var tap:=false
        if collision:
            var plane:Vector3=collision.normal
            var point:Vector3=collision.position
            var distance:float=(at-point).dot(plane)
            if distance>.004 and (ear-point).dot(plane)>.0:
                var mirror:=at-plane*2.*distance
                var q:Vector3=ear.direction_to(mirror)
                var denom:=q.dot(plane)
                if denom<-.00001:
                    var surface:=ear+q*(point-ear).dot(plane)/denom
                    # A near, clipped corner cannot generate an unimpeded
                    # first reflection from the continuation of that wall.
                    var visible:=not _wall(ear,surface+plane*.024)
                    if visible and not _wall(at,surface+plane*.024):
                        var alternate:=1. if axis%2==0 else .89
                        var hf:=clampf(8528.-mirror.distance_to(ear)*134.,1890.,8591.)
                        var amplitude:=factor*alternate
                        if blocked:amplitude*=.579
                        if distance>.011 and distance<.17:amplitude*=.617
                        _tap(path,ear,mirror,d,amplitude,hf if not low else 2360.)
                        tap=true
                    if absf(plane.y)<.22 and distance>.587 and distance<2.8 and width<distance:
                        width=distance
                        lateral=plane
        if not tap:path.append(Vector4(.009,.0,.0,4600.))
        axis+=1
    if width>.0:
        var across:=_wall(at,at+lateral*6.)
        if across:
            var span:=width+at.distance_to(across.position)
            # Second-order returns between opposite concrete faces.
            for sign_:float in [-1.,1.]:
                _tap(path,ear,at+sign_*lateral*2.*span,d,factor*.662,3950.)
                _tap(path,ear,at+sign_*lateral*4.*span,d,factor*.396,2810.)
    if label==&"Muzzle" and width>.0 and not blocked:
        # Higher-order returns from the parallel concrete sides stay
        # audible for a short time over the direct muzzle impulse.
        var back:=_wall(at,at+lateral*6.)
        if back:
            var full:=width+at.distance_to(back.position)
            for dir:float in [-1.,1.]:
                _tap(path,ear,at+lateral*dir*6.*full,d,.288,2410.)
    if blocked:
        # Diffraction around the inside corner. This is the first arrival
        # on the broken path, quieter and duller than direct line of sight.
        var corner:=Vector3(1.71,lerpf(at.y,ear.y,.47),5.804)
        var via:=at.distance_to(corner)+ear.distance_to(corner)
        _tap(path,ear,ear+ear.direction_to(corner)*via,d,.412,1961.)
    effects[label].set_paths(path,gain,cutoff)


func update(head:Vector3,chest:Vector3,dt:float) -> void:
    now+=dt
    remaining-=dt
    if remaining>.0:return
    remaining=.044
    space=ears.get_world_3d().direct_space_state
    positions[&"Throat"]=head
    positions[&"Chest"]=chest
    positions[&"Foley"]=chest
    positions[&"Player"]=ears.global_position-Vector3.UP*1.14
    for label in positions:
        if active_until.has(label) and now>active_until[label]+1.231:continue
        _solve(label,positions[label])
