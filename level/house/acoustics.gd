extends "res://scene/sound.gd"
## Local sources for Entrance 3. Machine events are heard at the actual
## mechanism. Nothing played here feeds the director's hearing model.
const Plan=preload("res://level/house/plan.gd")
const FOLEY:="res://level/house/foley/"
const TUB:=Vector3(-44.30,.65,24.9)
const STOVE:=Vector3(30.22,.98,-6.72)
const FLAT26:=Vector3(36.3,1.3,-22.3)
const FLAT30:=Vector3(59.6,.8,-3.9)
const OTHER27:=Vector3(2.1,1.4,43.48)
const GAUGE:=Plan.STEAM
const LEAK:=Plan.LEAK
const TAKES_HERE:={
    &"hinge":3,&"panel":3,&"ceramic":2,&"chime":1,&"spindle":2,&"shutter":2,
    &"hammer":3,&"drop":4,&"enamel":3,&"cloth":3,&"saucer":2,&"vent":2,
    &"steam":1,&"kettle":1,&"water":1,&"motor":1
}
# Gain at the source, reference radius from Machines, pitch.
const CONTACTS:={
    &"door":[&"hinge",-9.,6.4,1.], &"latch":[&"bolt",-9.,7.,1.],
    &"thud":[&"panel",-7.,10.,.98], &"break":[&"splinter",-5.,21.,.93],
    &"ring":[&"chime",-9.,14.,1.], &"strike":[&"hammer",-7.,15.,1.09],
    &"valve":[&"spindle",-7.,9.,.95], &"gate":[&"shutter",-7.,15.,.95],
    &"steam":[&"vent",-10.,10.,1.], &"crock":[&"ceramic",-8.,10.,1.],
    &"pipe":[&"hammer",-9.,13.,.84], &"water":[&"slosh",-12.,8.,.91]
}
# Mechanical beds, never tied to a camera or a mission clock. The final
# column marks the parts of the return line that lose pressure at the tap.
const BEDS:=[
    [&"steam",LEAK,-7.5,26.,4.7,1.,true],
    [&"steam",GAUGE,-17.,13.,2.85,.78,true],
    [&"kettle",STOVE,-11.5,13.8,2.25,1.,false],
    [&"water",Vector3(11.76,.18,-4.53),-17.,16.,3.,1.,false],
    [&"motor",Vector3(-37.63,2.13,19.31),-19.,12.5,2.15,.84,false],
    [&"motor",Plan.TAP,-14.5,16.,3.1,.98,true],
    [&"motor",Vector3(29.33,1.9,31.8),-17.,15.,2.37,1.13,true]
]
# Quiet irregular events. Distances are local to the emitter, not triggers
# for the plot. A distant timer cannot build a queue for the next room.
const SPOTS:=[
    [&"hammer",Vector3(-49.21,1.45,32.43),-12.5,15.,9.,19.,.79,false],
    [&"enamel",TUB,-11.5,14.,1.41,4.26,.94,false],
    [&"vent",Vector3(-43.8,2.02,31.66),-15.,14.,8.,18.,.65,false],
    [&"cloth",Vector3(-36.36,1.31,28.36),-15.,10.,5.,12.,.81,false],
    [&"hammer",Vector3(-26.66,1.81,22.72),-13.,15.,6.,14.,.92,false],
    [&"drop",Vector3(-16.77,.09,15.46),-15.,10.,2.3,6.1,1.05,false],
    [&"hammer",Vector3(-13.32,2.25,5.31),-15.,15.,8.,16.,.86,true],
    [&"drop",Vector3(2.5,.1,5.67),-12.,10.,1.6,5.4,.95,false],
    [&"drop",Vector3(12.54,.12,-4.27),-11.,12.,.96,3.54,.88,false],
    [&"drop",Vector3(22.36,.1,3.23),-14.,11.,2.1,5.3,1.11,false],
    [&"cloth",FLAT26,-10.,13.,4.7,13.,.95,false],
    [&"saucer",STOVE,-12.,11.,6.8,16.,.95,false],
    [&"cloth",FLAT30,-12.,11.,7.,17.,.72,false],
    [&"hammer",GAUGE,-14.,16.,3.8,9.3,.96,true],
    [&"drop",Vector3(41.45,.09,31.46),-13.,12.,2.1,6.2,.79,false],
    [&"hammer",Vector3(24.6,1.74,44.38),-11.,17.,4.8,11.,.88,true],
    [&"saucer",OTHER27,-13.,12.,8.,15.,.673,false],
    [&"hammer",Plan.TAP,-9.,17.,1.77,3.21,.767,true],
    [&"drop",Vector3(-11.49,.08,36.64),-15.,9.,2.4,5.8,.84,false],
    [&"cloth",Vector3(11.46,1.49,25.68),-13.,9.,6.6,15.,.87,false],
    [&"drop",Vector3(-16.49,.11,-5.88),-11.,11.,1.3,3.9,1.05,false]
]


class HouseEcho extends "res://scene/reflections.gd":
    # This private graph only supplies possible diffraction paths. Even a
    # bolted route becomes acoustically open if the actual panel is broken.
    var map:=Plan.new()

    func _init() -> void:
        for id:String in map.locks.keys():map.lock(id,false)

    func _around(ear:Vector3,at:Vector3,direct:float) -> PackedVector3Array:
        var a:=map.locate(ear)
        var b:=map.locate(at)
        if a.id==b.id:return PackedVector3Array()
        var best:=minf(direct+9.,31.)
        var start:=-1
        var end:=-1
        for u in ([a.a] if a.room else [a.a,a.b]):
            var i:int=map.node_ids[u]
            for v in ([b.a] if b.room else [b.a,b.b]):
                var j:int=map.node_ids[v]
                var via:=ear.distance_to(map.centers[u]+Vector3.UP)+map.distance_cost(i,j)
                via+=at.distance_to(map.centers[v]+Vector3.UP)
                if via<best:
                    best=via
                    start=i
                    end=j
        if start<0:return PackedVector3Array()
        var path:=map.walker.get_point_path(start,end)
        if path.size()>4:return PackedVector3Array()
        var prev:=ear
        for i in path.size():
            path[i]+=Vector3.UP
            if prev.distance_squared_to(path[i])>.0004 and _wall(prev,path[i]):return PackedVector3Array()
            prev=path[i]
        if prev.distance_squared_to(at)>.0004 and _wall(prev,at):return PackedVector3Array()
        return path

    func _solve(label:StringName,source:Vector3) -> void:
        var ear:=ears.global_position
        var at:=source
        at.y=clampf(at.y,.041,2.695)
        var d:=ear.distance_to(at)
        if d>30.:
            effects[label].set_paths(PackedVector4Array(),.0,720.)
            return
        var hit:=_wall(ear,at) if d>.159 else {}
        if hit.is_empty():
            # Keep the original measured image sources in a clear room.
            super._solve(label,source)
            return
        var gain:=.128
        var cutoff:=666.
        var path:=PackedVector4Array()
        var panel:Node=hit.collider.get_parent()
        if hit.position.distance_to(at)<.089:
            # A knock produced by the door itself reaches both faces.
            gain=.79
            cutoff=5120.
        elif panel and panel.has_method(&"aperture"):
            var opening:=sqrt(clampf(panel.aperture(),.0,1.))
            gain=lerpf(.221,.63,opening)
            cutoff=lerpf(998.,4140.,opening)
        elif d>2.:
            var turns:=_around(ear,at,d)
            if not turns.is_empty():
                var via:=ear.distance_to(turns[0])+turns[-1].distance_to(at)
                for i in range(1,turns.size()):via+=turns[i-1].distance_to(turns[i])
                var direction:=ear.direction_to(turns[0])
                var leak:=.47*pow(.78,turns.size()-1)
                _tap(path,ear,ear+direction*via,d,leak,2260.)
                _tap(path,ear,ear+direction*(via+4.56),d,leak*.37,1380.)
            else:
                var back:=_wall(at,ear)
                if back and back.rid!=hit.rid:
                    gain=.047
                    cutoff=414.
        if label==&"Throat":
            occluded=true
            direct_minimum=minf(direct_minimum,gain)
        effects[label].set_paths(path,gain,cutoff)


class Lane:
    var voice:=AudioStreamPlayer3D.new()
    var bus:StringName
    var due:=.0
    var source:=-1
    var gain:=.0
    var priority:=-100.


@onready var machinery:Node=$"../Machines"
var _echo:=HouseEcho.new()
var _dice:=RandomNumberGenerator.new()
var _sounds:Dictionary={}
var _previous:Dictionary={}
var _bus_names:Array[StringName]=[]
var _ambient:Array[Lane]=[]
var _actions:Array[Lane]=[]
var _running:Array[Lane]=[]
var _timers:=PackedFloat32Array()
var _queued:Array[Array]=[]
var _air:=AudioEffectReverb.new()
var _off:=false
var _pressure:=1.
var _next_scan:=.0
var _next_rattle:=.0


func _ready() -> void:
    response=_echo
    super._ready()
    if not active_audio:return
    _dice.seed=6458271
    _off=machinery.online
    _pressure=.0 if _off else 1.
    for label:StringName in TAKES_HERE:
        var takes:Array[AudioStream]=[]
        for i in TAKES_HERE[label]:
            var clip:AudioStreamWAV=load(FOLEY+String(label)+str(i)+".wav")
            if label in [&"steam",&"kettle",&"water",&"motor"]:
                clip=clip.duplicate()
                clip.loop_begin=0
                clip.loop_end=roundi(clip.get_length()*clip.mix_rate)
                clip.loop_mode=AudioStreamWAV.LOOP_FORWARD
            takes.append(clip)
        _sounds[label]=takes
    _sounds[&"bolt"]=[preload("res://assets/audio/level/latch0.wav"),
        preload("res://assets/audio/level/latch1.wav"),preload("res://assets/audio/level/latch2.wav")]
    for label in ["slosh","splinter","wood","rock","nail","breath"]:_sounds[StringName(label)]=bank[label]
    var air_bus:=_bus(&"Ambience")
    _air.predelay_msec=19.
    _air.predelay_feedback=.086
    _air.dry=.97
    _air.wet=.18
    _air.hipass=.153
    _air.spread=.89
    AudioServer.add_bus_effect(AudioServer.get_bus_index(air_bus),_air)
    for i in 3:
        _running.append(_lane(air_bus))
        _ambient.append(_lane(air_bus))
    for i in 5:_actions.append(_lane(&"Objects"))
    for spot:Array in SPOTS:_timers.append(_dice.randf_range(.43,spot[4]))
    machinery.connect(&"sound_event",_machine)


func _bus(destination:StringName) -> StringName:
    var index:=AudioServer.bus_count
    var id:=StringName("House%d_%d"%[get_instance_id(),_bus_names.size()])
    AudioServer.add_bus()
    AudioServer.set_bus_name(index,id)
    AudioServer.set_bus_send(index,destination)
    _bus_names.append(id)
    return id


func _lane(destination:StringName) -> Lane:
    # One direct low-pass and one set of early reflections per active voice.
    # The distant kettle cannot low-pass a door that is right beside the ear.
    var lane:=Lane.new()
    lane.bus=_bus(destination)
    var effect:=CorridorEcho.new()
    _echo.effects[lane.bus]=effect
    AudioServer.add_bus_effect(AudioServer.get_bus_index(lane.bus),effect)
    _spatial(lane.voice,lane.bus,2.32)
    lane.voice.attenuation_filter_cutoff_hz=8750.
    lane.voice.attenuation_filter_db=-4.
    return lane


func _exit_tree() -> void:
    super._exit_tree()
    for i in range(_bus_names.size()-1,-1,-1):
        var index:=AudioServer.get_bus_index(_bus_names[i])
        if index>0:AudioServer.remove_bus(index)
    _bus_names.clear()


func _clip(label:StringName) -> AudioStream:
    var takes:Array=_sounds[label]
    var index:=_dice.randi_range(0,takes.size()-1)
    if takes.size()>1 and index==_previous.get(label,-1):index=(index+1)%takes.size()
    _previous[label]=index
    return takes[index]


func _machine(kind:StringName,at:Vector3,strength:float) -> void:
    strength=absf(strength)
    if not active_audio or not enabled or strength<=.0 or not at.is_finite():return
    if not CONTACTS.has(kind):return
    var spec:Array=CONTACTS[kind]
    var intensity:=clampf(strength/float(spec[2]),.11,1.39)
    var gain:float=spec[1]+linear_to_db(intensity)
    var pitch:float=spec[3]*_dice.randf_range(.958,1.038)
    var range_m:=clampf(8.+strength*1.33,9.,29.)
    if kind==&"door" and strength<3.:pitch*=.716
    _later(spec[0],at,gain,pitch,range_m)
    match kind:
        &"break":_later(&"panel",at,gain-2.,.76,range_m,.016)
        &"thud":_later(&"wood",at,gain-6.,.89,range_m,.027)
        &"gate":_later(&"bolt",at,gain-4.,.78,range_m,.056)
        &"pipe":_later(&"nail",at,gain-10.,.78,range_m,.098)


func _later(label:StringName,at:Vector3,gain:float,pitch:float,reach:float,delay:=.0) -> void:
    var distance:float=player.camera.global_position.distance_to(at)
    if distance>=reach or _queued.size()>=24:return
    _queued.append([elapsed+delay+distance/343.,label,at,gain,pitch,reach])


func _emit_at(pool:Array[Lane],label:StringName,at:Vector3,gain:float,pitch:float,reach:float) -> void:
    var distance:float=player.camera.global_position.distance_to(at)
    if distance>=reach:return
    var score:=gain-linear_to_db(maxf(1.,distance/2.32))
    var lane:Lane=pool[0]
    for item in pool:
        if not item.voice.playing:
            lane=item
            break
        if item.priority<lane.priority:lane=item
    if lane.voice.playing and lane.priority>=score:return
    var voice:=lane.voice
    lane.priority=score
    voice.stream=_clip(label)
    voice.global_position=at
    voice.volume_db=gain
    voice.max_db=gain+.7
    voice.max_distance=reach
    voice.pitch_scale=pitch
    _echo._solve(lane.bus,at)
    lane.due=elapsed+.094
    voice.play()
    cue_count[label]=cue_count.get(label,0)+1
    event_count+=1


func _beds(eye:Vector3) -> void:
    for lane in _running:
        if lane.source<0:continue
        var bed:Array=BEDS[lane.source]
        if eye.distance_to(bed[1])>=bed[3] or (bed[6] and _pressure<.0005):
            lane.voice.stop()
            lane.source=-1
    for i in BEDS.size():
        var bed:Array=BEDS[i]
        if (bed[6] and _pressure<.0005) or eye.distance_to(bed[1])>=bed[3]-.08:continue
        var spare:Lane
        for item in _running:
            if item.source==i:
                spare=null
                break
            if item.source<0:spare=item
        if not spare:continue
        spare.source=i
        spare.gain=-74.
        var voice:=spare.voice
        voice.stream=_clip(bed[0])
        voice.global_position=bed[1]
        voice.unit_size=bed[4]
        voice.max_distance=bed[3]
        voice.volume_db=spare.gain
        voice.max_db=spare.gain
        voice.pitch_scale=bed[5]
        _echo._solve(spare.bus,bed[1])
        voice.play(fposmod(elapsed*voice.pitch_scale+i*.713,voice.stream.get_length()))


func _listen(dt:float) -> void:
    var eye:Vector3=player.camera.global_position
    _beds(eye)
    var tile:=_echo.map.locate(eye)
    var domestic:bool=tile.zone==Plan.FLATS or tile.id in ["bed","watch","wrong","fitter"]
    var wet:bool=tile.zone==Plan.WET
    var blend:=1.-exp(-dt*3.1)
    _air.room_size=lerpf(_air.room_size,.49 if domestic else (.81 if wet else .69),blend)
    _air.damping=lerpf(_air.damping,.72 if domestic else (.36 if wet else .51),blend)
    _air.wet=lerpf(_air.wet,.124 if domestic else (.27 if wet else .206),blend)
    for pool in [_running,_actions,_ambient]:
        for lane:Lane in pool:
            if lane.voice.playing and lane.due<=elapsed:
                _echo._solve(lane.bus,lane.voice.global_position)
                lane.due=elapsed+.078
    for i in SPOTS.size():
        var spot:Array=SPOTS[i]
        if _off and spot[7]:continue
        _timers[i]-=dt
        if _timers[i]>.0:continue
        _timers[i]=_dice.randf_range(spot[4],spot[5])
        if eye.distance_to(spot[1])>=spot[3]:continue
        var pitch:float=spot[6]*_dice.randf_range(.91,1.094)
        var gain:float=spot[2]+_dice.randf_range(-2.2,1.1)
        _emit_at(_ambient,spot[0],spot[1],gain,pitch,spot[3])
        if spot[0]==&"vent" and _dice.randf()<.56:
            _emit_at(_ambient,&"breath",spot[1],gain-8.,pitch*1.14,12.)
    if elapsed>_next_rattle and _awake() and actor.motor.velocity.length_squared()>2.56:
        var contact:Vector3=actor.motor.center
        if eye.distance_to(contact)<13.:
            _next_rattle=elapsed+_dice.randf_range(1.7,3.7)
            var roof:=_echo._wall(contact,contact+Vector3.UP*2.88)
            if roof:_emit_at(_ambient,&"rock",roof.position-Vector3.UP*.08,-17.8,.9,13.)


func _physics_process(dt:float) -> void:
    if not active_audio:return
    super._physics_process(dt)
    if _off!=machinery.online:
        _off=machinery.online
        if _off:
            _later(&"hammer",Plan.TAP,-13.,.718,21.,.29)
            _later(&"hammer",Plan.TAP,-20.,.645,18.,.944)
    _pressure=machinery.venting if _off else 1.
    _next_scan+=dt
    if _next_scan>=.084:
        _listen(_next_scan)
        _next_scan=.0
    for lane in _running:
        if lane.source<0:continue
        var bed:Array=BEDS[lane.source]
        var target:float=bed[2]
        if bed[6]:target+=linear_to_db(maxf(.0001,_pressure))
        lane.gain=lerpf(lane.gain,target,1.-exp(-dt*9.))
        lane.voice.volume_db=lane.gain
        lane.voice.max_db=lane.gain+.4
    for i in range(_queued.size()-1,-1,-1):
        var event:Array=_queued[i]
        if elapsed<event[0]:continue
        _queued.remove_at(i)
        _emit_at(_actions,event[1],event[2],event[3],event[4],event[5])
