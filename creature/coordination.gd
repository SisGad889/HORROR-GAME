extends Node
## Match independent decisions to opportunities for support. Nothing in
## this node sets a bone, moves a wrist or authorises a hit.
@export var enabled:=true
@export var vary_encounters:=true
@export var seed_value:=22891
@export_group("During a rush")
@export_range(.0,1.,.01) var paw_during_bites:=.36
@export_range(.0,1.,.01) var scream_during_bites:=.281
@export_group("During a paw strike")
@export_range(.0,1.,.01) var bite_during_slam:=.436
@export_range(.0,1.,.01) var scream_during_strike:=.331
@export_range(.0,1.,.01) var snap_during_strike:=.263
@export_group("Other combinations")
@export_range(.0,1.,.01) var scream_on_leap:=.468
@export_range(.0,1.,.01) var scream_on_corner:=.273
@export_range(.0,1.,.01) var air_bites_on_leap:=.346
@export_range(.0,1.,.01) var retch_on_effort:=.106
@onready var actor:CharacterBody3D=$".."
@onready var mood:Node=$"../Frenzy"
@onready var face:Node=$"../Behavior"
@onready var paws:Node=$"../Assault"
@onready var rush:Node=$"../BiteRush"
@onready var motor:Node=$"../Traction"
var random:=RandomNumberGenerator.new()
var clock:=.0
var layered:=false
var requested_hand:=-1.
var deadline:=.0
var paired_bite:=false
var mouth_pending:=.0
var corner_cooldown:=.0
var paired_paws:=0
var vocal_actions:=0
var last_roar:=-6.
var last_spit:=-6.


func reset() -> void:
    clock=.0
    random.seed=seed_value
    paired_bite=false
    mouth_pending=.0
    deadline=.0
    layered=false
    requested_hand=-1.
    paired_paws=0
    vocal_actions=0
    corner_cooldown=.0
    last_roar=-6.
    last_spit=-6.
    if not enabled or not vary_encounters or OS.get_cmdline_user_args().has("--test"):return
    random.randomize()
    choose_encounter(random.randi())


func choose_encounter(encounter_seed:int) -> void:
    random.seed=encounter_seed
    var start:=random.randf()
    # Vary initial intent. Readiness, room and support can still veto it.
    if start<.377:
        paws.next_grab=random.randf_range(.66,1.317)
        rush.next_rush=random.randf_range(4.62,6.27)
    elif start<.593:
        paws.next_jump=random.randf_range(1.11,1.94)
        rush.next_rush=random.randf_range(4.03,5.91)
    elif start>.872:
        mood.next_roar=random.randf_range(.316,.721)
        rush.next_rush=random.randf_range(1.18,2.77)
    paws.random.seed=random.randi()
    mood.random.seed=random.randi()
    mood.voice.random.seed=random.randi()
    actor.balance.rng.seed=random.randi()
    rush.rng.seed=random.randi()
    for arm in actor.contacts.arms:
        if arm.intent:arm.intent.rng.seed=random.randi()


func _vocal(chance:float) -> void:
    if mood.voice.active() or mood.owns_mouth() or not mood.roar_enabled:return
    if clock-last_roar<2.61-.867*mood.fury:return
    if random.randf()>=chance+.247*mood.fury:return
    mood.cry()
    vocal_actions+=1


func _exertion() -> bool:
    if mood.voice.active() or not mood.spit_enabled or clock<3.36 or clock-last_spit<6.87:return false
    if random.randf()>=retch_on_effort:return false
    mood.retch()
    return true


func on_rush() -> void:
    if not enabled:return
    _vocal(scream_during_bites)
    if paws.grab_enabled and random.randf()<paw_during_bites:
        requested_hand=clock+random.randf_range(.0,.245)
        deadline=clock+.55


func ready_for_paw() -> bool:
    return enabled and requested_hand>=.0 and clock>=requested_hand and clock<=deadline and rush.phase!=rush.Phase.RECOVER


func on_paw(vertical:bool) -> void:
    requested_hand=-1.
    if not enabled:return
    if rush.active():
        paired_paws+=1
        return
    if mood.owns_mouth() or face.strike!=0:return
    if vertical and _exertion():return
    _vocal(scream_during_strike)
    if vertical and face.can_bite and face.lockout<=.0 and random.randf()<bite_during_slam:
        paired_bite=true
        mouth_pending=clock+random.randf_range(.0,.084)
    elif random.randf()<snap_during_strike:
        mood.snap_burst(random.randi_range(1,2))
        layered=true


func on_leap() -> void:
    if not enabled or mood.owns_mouth() or face.strike!=0:return
    if _exertion():return
    _vocal(scream_on_leap)
    if random.randf()<air_bites_on_leap:
        mood.snap_burst(random.randi_range(1,2))
        layered=true


func take_bite_request() -> bool:
    if not enabled or not paired_bite or clock<mouth_pending:return false
    paired_bite=false
    return is_instance_valid(paws.reaching) and not actor.stop and face.visible_player


func tick(dt:float) -> void:
    clock+=dt
    if mood.voice.active():last_roar=clock
    if mood.owns_mouth():last_spit=clock
    if not enabled:return
    if layered and mood.remaining==0 and mood.state in [mood.Reflex.QUIET,mood.Reflex.REST]:
        layered=false
    if requested_hand>=.0 and (clock>deadline or not rush.active()):requested_hand=-1.
    if actor.stop or not mood.enabled or not face.visible_player:return
    if clock>=corner_cooldown and absf(motor.yaw_speed)>.538 and motor.velocity.length()>.98:
        corner_cooldown=clock+3.46
        _vocal(scream_on_corner)
