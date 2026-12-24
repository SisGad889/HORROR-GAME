extends Node
## One-shot events follow collision times, including missed bites. The drag
## and breathing layers follow the mass centre and jaw as they move.

@export_range(-42.,-6.,.25) var room_gain := -24.75
@export_range(-42.,-6.,.25) var slide_gain := -22.5
@export_range(-34.,-4.,.25) var breathing_gain := -14.
@export_range(-12.,9.,.25) var teeth_boost := 2.
@export_range(-24.,.0,.25) var strike_gain := -6.5
@export_range(-24.,.0,.25) var impact_gain := -9.1
@export_range(-24.,.0,.25) var bark_gain := -6.7
@export_range(-24.,.0,.25) var slam_gain := -5.8
@export var enabled := true
@onready var actor: CharacterBody3D=$"../Hunter"
@onready var player: CharacterBody3D=$"../Player"

const AIR=preload("res://assets/audio/plant.ogg")
const DRAG=preload("res://assets/audio/drag.ogg")
const SWITCH=preload("res://assets/audio/click0.wav")
const TAKES=["palm","adhere","peel","claw","pipe","step","splash","snap","breath","strike","bark","heave","spew","wet","roar","yelp","inrush",
    "teeth","slam","rake","knuckle","wood","splinter","drum","rock","slosh"]

const IMPACTS=["drum","rim","dent","fold","nail","wood","endgrain","splinter","rock","concrete"]
const LAYERS={
    "splinter":[.163,-7.3,.878,&"Timber"],"wood":[.056,-13.1,.971,&"Timber"],
    "endgrain":[.072,-13.9,.984,&"Timber"],"drum":[.136,-9.5,.963,&"Steel"],
    "fold":[.204,-8.6,.978,&"Steel"],"dent":[.153,-11.2,.965,&"Steel"],
    "rim":[.11,-12.1,.974,&"Steel"],"nail":[.097,-15.1,1.04,&"Steel"],
    "concrete":[.074,-14.5,.936,&"Stone"],"rock":[.082,-14.5,1.13,&"Stone"],
    "slosh":[.09,-14.6,.913,&"Water"],"splash":[.071,-16.3,1.15,&"Water"]
}
const CRIES=["roar","answer","yelp"]
const LARYNX=["gasp","inrush","strike","breath","bark","sob","heave","spew","moan","release"]
@export_range(.0,1.8,.01) var reflections:=1.
@export_range(-21.,.0,.25) var chest_balance:=-4.85
@export_range(-8.,8.,.25) var bellow_gain:=2.75
var response:=preload("res://scene/reflections.gd").new()
var chest:=AudioStreamPlayer3D.new()
var chest_level:=-12.
var strain:=AudioStreamPlayer3D.new()
var gullet:=AudioStreamPlayer3D.new()
var patter:=AudioStreamPlayer3D.new()
var strain_level:=-13.
var next_moan:=.184
var cue_count:Dictionary={}
var sustained:=""
var gated:=.0
var active_audio:=false
var loops:Array[AudioStreamPlayer3D]=[]
var friction_frames:=0
@onready var objects:Node=get_node_or_null("../Debris")
signal heard(name_:String,position:Vector3,seconds:float)
var room:=AudioStreamPlayer.new()
var click:=AudioStreamPlayer.new()
var belly:=AudioStreamPlayer3D.new()
var lungs:=AudioStreamPlayer3D.new()
var strike:=AudioStreamPlayer3D.new()
var cry:=AudioStreamPlayer3D.new()
var cry_level:=.0
var random:=RandomNumberGenerator.new()
var bank: Dictionary={}
var voices: Array[AudioStreamPlayer3D]=[]
var hunter_tracks:Array[AudioStreamPlayer3D]=[]
var hunter_voices:Dictionary[AudioStreamPlayer3D,bool]={}
var last_plant:=-1.
var last_take: Dictionary={}
var last_footstep:=0
var drip_cooldown:=.0
var last_breath:=-1
var elapsed:=.0
var event_count:=0


func _spatial(voice: AudioStreamPlayer3D, channel: StringName, near: float) -> void:
    voice.bus=channel
    voice.unit_size=near
    voice.max_distance=29.
    voice.attenuation_filter_cutoff_hz=5200.
    voice.attenuation_filter_db=-12.
    voice.panning_strength=.87
    add_child(voice)


func _ready() -> void:
    random.seed=503311
    var args:=OS.get_cmdline_user_args()
    var silent: bool=(DisplayServer.get_name()=="headless" or args.has("--test")) and not args.has("--audio-test")
    if not enabled or args.has("--mute") or silent:
        for unused in [room,click,belly,lungs,strike,cry,chest,strain,gullet,patter]:
            unused.free()
        set_physics_process(false)
        return
    if player.mouse_control:
        get_tree().auto_accept_quit=false
        get_window().close_requested.connect(_close_window)
    active_audio=true
    response.strength=reflections
    var armed:=get_node_or_null("../Trauma")!=null
    response.setup(player.camera,armed)
    for label in TAKES:
        if label not in LARYNX and label not in CRIES and label not in IMPACTS:_load(label,3,"")
    for label in ["gullet","patter"]:_load(label,3,"foley/")
    for label in ["weight","wall","skid"]:_load(label,4,"foley/")
    for label in IMPACTS:_load(label,4,"foley/")
    for track in ["rolling","scraping"]:
        var emitter:=AudioStreamPlayer3D.new()
        _spatial(emitter,&"Steel" if track=="rolling" else &"Timber",2.4)
        emitter.stream=load("res://assets/audio/foley/"+track+".wav")
        emitter.volume_db=-76.
        loops.append(emitter)
    for label in CRIES:
        _load(label,6,"voice/")
        _load(label+"_chest",6,"voice/")
    for label in LARYNX:_load(label,4,"voice/")
    room.stream=AIR
    room.bus=&"Ambience"
    room.volume_db=room_gain
    add_child(room)
    room.play()
    click.stream=SWITCH
    click.bus=&"Player"
    click.volume_db=-17.
    add_child(click)
    _spatial(belly,&"Foley",2.63)
    _spatial(lungs,&"Throat",3.41)
    _spatial(strike,&"Throat",2.36)
    _spatial(cry,&"Throat",4.053)
    _spatial(chest,&"Chest",4.43)
    _spatial(strain,&"Throat",3.621)
    _spatial(gullet,&"Water",3.41)
    _spatial(patter,&"Water",3.24)
    hunter_tracks.assign([belly,lungs,strike,cry,chest,strain,gullet])
    belly.stream=DRAG
    belly.volume_db=-70.
    belly.max_db=slide_gain+2.
    for i in (40 if armed else 26):
        var voice:=AudioStreamPlayer3D.new()
        _spatial(voice,&"Foley",2.9)
        voices.append(voice)
    actor.balance.bumped.connect(_collision)
    actor.rage.stumbled.connect(_stumble)
    actor.assault.hammer.slammed.connect(_slam)
    actor.assault.stretched.connect(_swing)
    actor.assault.hand_contact.connect(_paw)
    actor.assault.clenched.connect(_knuckles)
    actor.assault.launched.connect(_takeoff)
    actor.assault.landed.connect(_touchdown)
    actor.contacts.placed.connect(_placed)
    actor.contacts.released.connect(_detached)
    actor.behavior.windup.connect(_gasp)
    actor.behavior.snapped.connect(_snap)
    actor.behavior.teeth_closed.connect(_teeth)
    actor.frenzy.bark.connect(_bark)
    actor.frenzy.chatter.connect(_clack)
    actor.frenzy.retching.connect(_retch)
    actor.frenzy.expulsion.connect(_spit)
    actor.frenzy.inrush.connect(_inhale)
    actor.frenzy.roared.connect(_roar)
    actor.frenzy.exhaled.connect(_release)
    actor.blood.hit_surface.connect(_blood_impact)
    if objects:objects.noise.connect(_material)
    actor.saliva.landed.connect(_drip)
    player.lamp_changed.connect(_switched)


func register_takes(id:String,count:int,folder:String) -> void:
    if active_audio and not bank.has(id):_load(id,count,folder)


func spatial_cue(label:String,at:Vector3,level:float,pitch:float,bus:StringName) -> void:
    if not active_audio or not bank.has(label):return
    var vocal:=bus==&"Throat" or bus==&"Chest"
    if vocal and not _awake():return
    _cue(label,at,level,pitch,bus,vocal)
    response.place(bus,at,level)


func _load(id:String,count:int,folder:String) -> void:
    bank[id]=[]
    for i in count:
        bank[id].append(load("res://assets/audio/%s%s%d.wav"%[folder,id,i]))


func _take(id: String) -> AudioStream:
    var count:int=bank[id].size()
    var i:=random.randi_range(0,count-1)
    if count>1 and i==last_take.get(id,-1):i=(i+random.randi_range(1,count-1))%count
    last_take[id]=i
    return bank[id][i]


func _play(voice: AudioStreamPlayer3D,label: String,position: Vector3,level: float,pitch: float,seconds:=.0) -> void:
    voice.global_position=position
    voice.stream=_take(label)
    voice.volume_db=level+random.randf_range(-1.,1.)
    voice.max_db=level+1.4
    var variation:=random.randf_range(.978,1.023) if voice.bus==&"Muzzle" else random.randf_range(.913,1.072)
    voice.pitch_scale=voice.stream.get_length()/seconds if seconds>.0 else pitch*variation
    voice.play()
    event_count+=1
    cue_count[label]=cue_count.get(label,0)+1
    heard.emit(label,position,voice.stream.get_length()/voice.pitch_scale)


func _awake() -> bool:
    return active_audio and not actor.passive and not actor.dead


func _cue(label: String,pos: Vector3,level: float,pitch:=1.,channel:=&"Foley",hunter:=true) -> void:
    if not enabled or voices.is_empty() or (hunter and not _awake()):return
    var voice: AudioStreamPlayer3D
    for available in voices:
        if not available.playing:
            voice=available
            break
        if not voice or available.volume_db<voice.volume_db: voice=available
    if voice.playing and voice.volume_db>level: return
    # A pooled player can change owner on every hit. Only retire sounds
    # from the creature when it dies, even on a shared bus.
    if hunter:hunter_voices[voice]=true
    else:hunter_voices.erase(voice)
    voice.bus=channel
    voice.panning_strength=.47 if channel==&"Muzzle" else .87
    voice.attenuation_filter_cutoff_hz=14600. if channel==&"Muzzle" else 5200.
    if channel==&"Muzzle":
        voice.unit_size=1.04
    elif channel==&"Player":
        voice.unit_size=1.77
    else:
        voice.unit_size=3.13
    _play(voice,label,pos,level,pitch)


var last_cue:Dictionary={}


func _material(kind:String,at:Vector3,speed:float) -> void:
    if last_cue.get(kind,-1.)>elapsed:return
    var g:=linear_to_db(clampf(speed*.463,.177,1.18))
    var profile:Array=LAYERS[kind]
    last_cue[kind]=elapsed+profile[0]
    var bus:StringName=profile[3]
    response.place(bus,at,profile[1]+g)
    _cue(kind,at,profile[1]+g,profile[2]*random.randf_range(.882,1.079),bus,false)


func _rolling(dt:float) -> void:
    if not objects or not objects.enabled_here:return
    for i in loops.size():
        var emitter:=loops[i]
        var part:RigidBody3D=objects.rolling if i==0 else objects.scraping
        var gain:=-76.
        if part and is_instance_valid(part):
            var speed:float=part.roll if i==0 else part.slip
            gain=(-16.3 if i==0 else -20.6)+linear_to_db(clampf(speed*.346,.066,1.08))
            emitter.pitch_scale=lerpf(emitter.pitch_scale,clampf(.66+speed*.227,.658,1.71),1.-exp(-dt*13.))
            emitter.global_position=part.global_position
            if not emitter.playing:
                emitter.play()
                response.place(emitter.bus,part.global_position,gain)
            friction_frames+=1
        emitter.volume_db=lerpf(emitter.volume_db,gain,1.-exp(-dt*(19. if gain>emitter.volume_db else 11.)))
        if not part and emitter.volume_db< -65. and emitter.playing:emitter.stop()


func _placed(index: int,position: Vector3,pipe: bool) -> void:
    if not _awake() or actor.clock<.15:return
    var intensity:=clampf(actor.motor.velocity.length()/actor.motor.speed,.0,1.)
    var gain:=impact_gain-4.*(1.-intensity)
    if index<2:
        var arm=actor.contacts.arms[index]
        var pace:float=actor.rage.pace
        _cue("palm",position,gain-.8,.9-.07*pace)
        if not arm.grounded():return
        # A forelimb planted against the wall carries no slab impulse.
        # Two palms set down together share the body's weight.
        var lean:=clampf(arm.side*actor.balance.tilt*4.,-1.,1.)
        var shared:=1.-smoothstep(.0,.112,elapsed-last_plant)
        var pressure:=gain-1.6+lean*1.72+3.46*pace-5.8*shared
        if arm.hold.deck:pressure-=3.4
        _cue("weight",position,pressure,.987-.076*pace)
        last_plant=elapsed
    elif index<4:
        _cue("adhere",position,gain-8.5,.87)
    else:
        _cue("pipe" if pipe else "claw",position,gain-8.9,.813)


func _collision(point:Vector3,_normal:Vector3,speed:float) -> void:
    if not _awake():return
    var fury:float=actor.rage.level
    var g:=linear_to_db(clampf(.243+speed*.383,.29,1.235))
    var edge:=impact_gain+g-1.24+1.57*fury
    _cue("slam",point,slam_gain+g-2.34+1.44*fury,.852-.037*fury)
    _cue("wall",point,edge,.98-.08*fury,&"Stone")
    response.place(&"Stone",point,edge)
    _cue("rock",point,impact_gain+g-8.1,1.104,&"Stone")
    player.ground_impact(point,minf(1.38,speed*.73))


func _stumble(point:Vector3,force:float) -> void:
    if force<=.0:return
    var g:=linear_to_db(clampf(force,.065,1.))
    _cue("skid",point,impact_gain+g+1.38,1.09-.24*force)


func _paw(point:Vector3,speed:float) -> void:
    _cue("slam",point,slam_gain+linear_to_db(clampf(speed*.092,.36,1.14)),1.169)
    _cue("wet",point,impact_gain-.51,.94)


func _slam(_index:int,point:Vector3,normal:Vector3,velocity:Vector3,_body:RID) -> void:
    var gain:=linear_to_db(clampf(-velocity.dot(normal)/12.,.21,1.19))
    _cue("slam",point,slam_gain+gain,.837)
    _cue("knuckle",point,impact_gain+gain-1.6,1.127)
    _cue("weight",point,impact_gain+gain-2.2,.897)
    last_plant=elapsed


func _swing(index: int,mode: int) -> void:
    if not strike.playing:_cue("bark",actor.behavior.mouth,bark_gain-2.7,.872+.054*mode,&"Throat")
    _cue("rake",actor.contacts.arms[index].wrist,impact_gain-3.8,[.981,1.132,.857,.718][mode])


func _knuckles(index: int) -> void:
    _cue("knuckle",actor.contacts.arms[index].wrist,impact_gain-2.5,.892)


func _takeoff(pos: Vector3) -> void:
    _cue("peel",pos+actor.global_basis.z*.38,impact_gain-4.,.682)
    if not strike.playing and actor.behavior.strike==0:
        _cue("bark",actor.behavior.mouth,bark_gain-1.6,.81,&"Throat")


func _touchdown(pos: Vector3,speed: float) -> void:
    if actor.passive:return
    # The collapse solver also emits landed, once, on physical contact.
    # That final impact must survive the shutdown of voluntary movement.
    var fall:bool=actor.dead and actor.collapse!=null
    var g:=clampf(speed/2.26,.24,1.15)
    _cue("slam",pos,slam_gain+linear_to_db(g),.846 if fall else .96,&"Foley",not fall)
    _cue("weight",pos,impact_gain+linear_to_db(g)-1.4,.861,&"Foley",not fall)
    last_plant=elapsed
    _cue("wet",pos+actor.global_basis.z*.58,impact_gain-3.7,g*.893,&"Foley",not fall)


func _detached(index: int,position: Vector3) -> void:
    if index in [2,3]:
        _cue("peel",position,-22.3,.884)


func _gasp() -> void:
    if not _awake():return
    lungs.stop()
    _play(strike,"strike",actor.behavior.mouth,strike_gain,.948)


func _snap(contact: bool, at: Vector3) -> void:
    if contact:_cue("snap",at,strike_gain+teeth_boost-1.6,.837,&"Throat")


func _teeth(point: Vector3, force: float) -> void:
    if force<=.0:return
    _cue("teeth",point,strike_gain+teeth_boost-1.57+linear_to_db(force),.827+.135*force,&"Throat")


func _bark(force: float) -> void:
    if force<=.0:return
    _cue("bark",actor.behavior.mouth,bark_gain+linear_to_db(force),.76+force*.23,&"Throat")


func _clack(force: float) -> void:
    _cue("snap",actor.behavior.mouth,bark_gain+teeth_boost-5.8+linear_to_db(maxf(.02,force)),1.28-force*.16,&"Throat")


func _inhale() -> void:
    if not _awake():return
    var voice=actor.frenzy.voice
    var gasp:bool=voice.stage==voice.Stage.GASP
    _play(lungs,"gasp" if gasp else "inrush",actor.behavior.mouth,bark_gain-(1.14 if gasp else 3.47),1.,voice.length)
    gated=elapsed+voice.length+.04


func _roar(seconds: float) -> void:
    if not _awake():return
    var voice=actor.frenzy.voice
    if seconds<=.0 or voice.intensity<=.0:return
    sustained=("answer" if voice.second else "yelp") if voice.two else "roar"
    # The roar follows the jaw. Keep impact and bite transients on their
    # existing mix, and let the large chest carry through the short gasps.
    var gain:=strike_gain+bellow_gain+linear_to_db(voice.intensity)
    gain+=(-1.08 if sustained=="yelp" else .4)+actor.rage.level*.82
    _play(cry,sustained,actor.behavior.mouth,gain,1.,seconds)
    cry_level=cry.volume_db
    var depth:=sustained+"_chest"
    var selected:int=last_take[sustained]
    chest.global_position=actor.motor.center+Vector3.UP*.386
    chest.stream=bank[depth][selected]
    chest.pitch_scale=cry.pitch_scale
    chest_level=cry_level+chest_balance
    chest.volume_db=chest_level
    chest.max_db=chest_level+1.
    chest.play()
    gated=elapsed+seconds+.13


func _release() -> void:
    if not _awake():return
    _play(strain,"release",actor.behavior.mouth,breathing_gain+2.6,.982)
    strain_level=strain.volume_db
    gated=elapsed+.54
    next_moan=maxf(next_moan,elapsed+random.randf_range(1.19,2.77))


func _strain(dt:float,free:bool) -> void:
    var b=actor.behavior
    if elapsed>=next_moan and free and not strain.playing:
        var kind:="moan" if next_moan<.2 or random.randf()>.304 else "sob"
        _play(strain,kind,b.mouth,breathing_gain+2.7,.985)
        strain_level=strain.volume_db
        next_moan=elapsed+random.randf_range(5.32,8.91)
    if not strain.playing:return
    strain.global_position=b.mouth
    var voice=actor.frenzy.voice
    var suppress:bool=actor.frenzy.owns_mouth() or b.strike!=0 or voice.stage in [voice.Stage.INTAKE,voice.Stage.EXHALE,voice.Stage.GASP]
    var closed:=1.-smoothstep(-.215,.26,b.jaw_angle)
    var target:=strain_level-(14. if suppress else 2.8*closed)
    strain.attenuation_filter_cutoff_hz=lerpf(5540.,2130.,closed)
    strain.volume_db=lerpf(strain.volume_db,target,1.-exp(-dt*32.))


func _retch() -> void:
    _cue("heave",actor.behavior.mouth,bark_gain-.46,.91,&"Throat")


func _spit(force: float) -> void:
    if force<=.0:return
    _cue("spew",actor.behavior.mouth,bark_gain-1.18,force*.91,&"Throat")


func _drip(point: Vector3,r: float) -> void:
    if drip_cooldown>.0 or r<.006: return
    drip_cooldown=random.randf_range(.187,.432)
    _cue("splash",point,-28.3,.95)


func _switched(on: bool) -> void:
    if not enabled: return
    click.pitch_scale=1.02 if on else .887
    click.play()


func _physics_process(dt: float) -> void:
    elapsed+=dt
    drip_cooldown-=dt
    var b=actor.behavior
    var torso:Vector3=actor.motor.center+Vector3.UP*.386
    response.update(b.mouth,torso,dt)
    _rolling(dt)
    if last_footstep!=player.feet.count:
        last_footstep=player.feet.count
        var strength:float=player.feet.weight
        _cue("step",player.feet.contact,-15.8+(strength-1.)*7.,.85+strength*.047,&"Player",false)
    if actor.passive:
        if patter.playing:patter.stop()
    else:
        _outpour(dt)
    if not _awake():
        for voice in hunter_tracks:
            if voice.playing:voice.stop()
        for voice in hunter_voices:
            if voice.playing:voice.stop()
        hunter_voices.clear()
        gated=.0
        return
    var intensity:=clampf(actor.motor.velocity.length()/actor.motor.speed,.0,1.)
    belly.global_position=actor.motor.center-Vector3.UP*.43
    if not belly.playing:
        belly.volume_db=-70.
        belly.play()
    belly.pitch_scale=.61+.37*intensity
    var drag:=slide_gain+linear_to_db(maxf(.002,intensity)) if not actor.motor.in_flight else -68.
    belly.volume_db=lerpf(belly.volume_db,drag,1.-exp(-dt*21.))
    lungs.global_position=b.mouth
    strike.global_position=b.mouth
    cry.global_position=b.mouth
    chest.global_position=torso
    if cry.playing:
        var open:=smoothstep(-.158,.213,b.jaw_angle)
        cry.volume_db=lerpf(cry.volume_db,cry_level-13.2*(1.-open),1.-exp(-dt*54.))
        cry.attenuation_filter_cutoff_hz=lerpf(1720.,8940.,open)
        chest.volume_db=lerpf(chest.volume_db,chest_level-1.6*(1.-open),1.-exp(-dt*38.))
    var free:bool=elapsed>=gated and b.strike==0 and not actor.frenzy.owns_mouth() and not actor.frenzy.voice.active()
    _strain(dt,free)
    var breath_cycle:=floori(b.breath_time/TAU)
    if last_breath!=breath_cycle and elapsed>.071:
        last_breath=breath_cycle
        if free and elapsed>.28 and not strain.playing:
            _play(lungs,"breath",b.mouth,breathing_gain+intensity*1.86,.87+intensity*.068)


func silence() -> void:
    enabled=false
    active_audio=false
    set_physics_process(false)
    for voice in get_children():
        voice.stop()
        voice.stream=null


func _exit_tree() -> void:
    silence()
    response.release()


func stop_and_drain() -> void:
    if not active_audio:return
    silence()
    # The mixer runs in real time even when the game is paused, frame
    # limited or recording a movie. Let it retire the outstanding voices.
    var until:=Time.get_ticks_usec()+115000
    while Time.get_ticks_usec()<until:
        await get_tree().process_frame


func _close_window() -> void:
    if not enabled:return
    await stop_and_drain()
    get_tree().quit()


func _blood_impact(point: Vector3,speed: float,volume_ml: float) -> void:
    if actor.passive or actor.blood.landing_ml>7. or patter.playing:return
    var amount:=clampf(speed*volume_ml/19.,.01,1.)
    _cue("wet",point,-20.4+amount*6.6,.89+amount*.25,&"Foley",false)


func _stream_sound(source:AudioStreamPlayer3D,kind:String,at:Vector3,strength:float,db:float,dt:float) -> void:
    if strength>.034 and not source.playing:
        _play(source,kind,at,db-8.,.813)
    if not source.playing:return
    if strength>.008:
        source.global_position=source.global_position.lerp(at,1.-exp(-dt*39.))
    var target:=db+linear_to_db(clampf(sqrt(strength),.00037,1.12))
    var change:=38. if target>source.volume_db else 11.6
    source.volume_db=lerpf(source.volume_db,target,1.-exp(-dt*change))
    if source.volume_db< -58.:source.stop()


func _outpour(dt:float) -> void:
    # The fall time changes with the jaw height. Track actual impacts
    # rather than playing a second cue at a fixed delay after the gag.
    var b=actor.blood
    if not actor.dead:_stream_sound(gullet,"gullet",b.oral.tip,b.flux_ml/234.,-12.31,dt)
    _stream_sound(patter,"patter",b.landing,b.landing_power/456.,-13.84,dt)
