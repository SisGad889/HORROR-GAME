extends Node
## Damage, moving tools and falling fragments share the same room as the
## crawler. Samples have no baked echo. Each contact supplies a world point.
const LIBRARY:={
    "discharge":[-1.08,&"Muzzle"], "magnum":[-.183,&"Muzzle"],
    "ratchet":[-10.71,&"Player"], "unlock":[-8.6,&"Player"],
    "close":[-8.1,&"Player"], "empty":[-10.21,&"Player"], "loadsix":[-9.83,&"Player"],
    "rend":[-5.31,&"Tissue"], "fracture":[-7.5,&"Tissue"],
    "strip":[-5.71,&"Tissue"], "spray":[-11.31,&"Water"],
    "spall":[-5.2,&"Rubble"], "chipstone":[-13.45,&"Rubble"],
    "magin":[-8.3,&"Player"],
    "magout":[-10.2,&"Player"], "cycle":[-8.1,&"Player"],
    "lock":[-9.2,&"Player"], "dry":[-13.2,&"Player"],
    "sheath":[-12.1,&"Player"], "whip":[-8.7,&"Player"],
    "brass":[-13.2,&"Steel"], "chip":[-11.4,&"Stone"],
    "socket":[-4.1,&"Tissue"], "crown":[-4.6,&"Tissue"],
    "pierce":[-5.3,&"Tissue"], "cut":[-4.9,&"Tissue"],
    "plunge":[-5.2,&"Tissue"], "tear":[-10.8,&"Tissue"],
    "out":[-5.3,&"Tissue"], "pulp":[-17.8,&"Water"],
    "breakwall":[-2.6,&"Stone"], "dust":[-12.4,&"Stone"],
    "plaster":[-10.3,&"Stone"]
}
signal contact(label:String,at:Vector3)
@onready var sound:Node=$"../Acoustics"
@onready var wounds:Node=$"../Trauma"
var last:Dictionary={}
var amounts:Dictionary={}
var delayed:Array[Dictionary]=[]
@onready var ears:Camera3D=$"../Player/Eyes"


func _ready() -> void:
    if sound.active_audio:
        for id in LIBRARY:sound.register_takes(id,6 if id in ["magnum","discharge"] else 4,"combat/")
    wounds.injured.connect(_impact)
    wounds.withdrew.connect(_pull)
    wounds.pieces.landed.connect(_land)


func emit_at(label:String,at:Vector3,db:=.0,pitch:=1.,gap:=.0) -> void:
    var now:=Engine.get_physics_frames()
    if gap>.0 and int(last.get(label,-1000))+int(ceil(gap*Engine.physics_ticks_per_second))>now:return
    last[label]=now
    amounts[label]=amounts.get(label,0)+1
    contact.emit(label,at)
    if not sound.active_audio:return
    var voice:Array=LIBRARY[label]
    sound.spatial_cue(label,at,voice[0]+db,pitch,voice[1])


func after(delay:float,label:String,at:Vector3,db:=.0,pitch:=1.,gap:=.0) -> void:
    if delay<=.008:
        emit_at(label,at,db,pitch,gap)
        return
    delayed.append({"seconds":delay,"cue":label,"source":at,"db":db,"pitch":pitch,"gap":gap})


func _physics_process(dt:float) -> void:
    for i in range(delayed.size()-1,-1,-1):
        var event:=delayed[i]
        event.seconds-=dt
        if event.seconds<=dt*.5:
            delayed.remove_at(i)
            emit_at(event.cue,event.source,event.db,event.pitch,event.gap)


func _impact(result:Dictionary) -> void:
    var energy:float=result.get("energy",1.)
    var heavy:bool=energy>1.63 and result.method==wounds.Tool.BULLET
    var delay:=ears.global_position.distance_to(result.point)/343.
    if result.tooth:
        after(delay,"crown",result.point)
    elif result.eye>=0:
        after(delay,"socket",result.point,1.1,.884)
    elif result.method==wounds.Tool.SLICE:
        after(delay,"cut",result.point)
    elif result.method==wounds.Tool.THRUST:
        after(delay,"plunge",result.point)
    else:
        after(delay,"pierce",result.point,.31,.89 if heavy else 1.)
    if result.through:
        after(delay+.026,"tear",result.exit_pose.origin,-.46,.771)
    if result.tooth:return
    if heavy or result.get("severed",false):
        after(delay+.031,"rend",result.point,.54,.886,.044)
        after(delay+.104,"spray",result.point,.32,.852,.159)
    if result.get("bone_hit",false) or (heavy and result.zone in [1,2]):
        after(delay+.014,"fracture",result.point,.5,.861,.049)
    if result.get("severed",false) or result.get("joined",0)>0:
        after(delay+.053,"strip",result.point,-1.13,.887,.111)
    elif result.zone==4 and result.method==wounds.Tool.SLICE:
        after(delay+.054,"spray",result.point,-1.7,.854,.164)


func _pull(_id:int,position:Vector3) -> void:
    emit_at("out",position,.0,.914,.046)
    after(.112,"spray",position,-3.17,.836,.256)


func _land(kind:String,at:Vector3,speed:float) -> void:
    var gain:=linear_to_db(clampf(speed*.234,.091,1.14))
    match kind:
        "Tooth":emit_at("chip",at,gain,.91,.059)
        "Case":emit_at("brass",at,gain,1.,.051)
        "Sliver":emit_at("chipstone",at,gain-2.,1.24,.099)
        "Stone":emit_at("chipstone",at,gain,.91,.041)
        "Magazine":emit_at("lock",at,gain-2.,.693,.072)
        _:emit_at("pulp",at,gain-1.6,.933,.095)

