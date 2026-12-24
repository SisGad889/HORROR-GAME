extends Node
## Damage applies once at the end of a shot. The strongest wound counts
## in full. Additional structures traversed contribute a bounded fraction.
signal health_changed(current:int,maximum:int)
signal lost(cause:String)
signal killed(at:Vector3)
signal damaged(zone:int,damage:int)

const HEALTH:=100
const MASS:=2800
const Affliction=preload("res://combat/affliction.gd")
@onready var player:CharacterBody3D=$"../Player"
@onready var actor:CharacterBody3D=$"../Hunter"
@onready var kit:Node=$"../Loadout"
@onready var affliction:Node=$"../Affliction"
var health:=HEALTH
var remaining:=MASS
var shots:=0
var hits:=0
var taken:=0
var kills:=0
var blocked:=.0
var loss:=""
var dose:=.0
var pain:=.0
var ragdoll:RefCounted
var game_over:=false

static func weight(hit:Dictionary) -> int:
    var zone:int=hit.zone
    if zone in [50,51]:return 185
    if zone in [60,61]:return 125
    if zone>=100 and zone<135:return 64
    if zone==4:return 137
    if zone==1:return 133 if Affliction.facial(hit) else 139
    if zone==2:return 123
    if zone==3:return 85
    if zone>=30 and zone<=35:return 31
    if zone>=20 and zone<=25:return 51
    if zone>=10 and zone<=15:return 74
    return 105


static func impact(wounds:Array,slot:int) -> int:
    var largest:=0
    var subtotal:=0
    var seen:Dictionary={}
    for hit:Dictionary in wounds:
        if seen.has(hit.zone):continue
        seen[hit.zone]=true
        var strength:=weight(hit)
        largest=maxi(largest,strength)
        subtotal+=strength
    var power:=2.05 if slot==2 else 1.
    return roundi((largest+minf(17.,.135*(subtotal-largest)))*power)


func _ready() -> void:
    $"../Ballistics".resolved.connect(_projectile)
    player.injured.connect(_hurt)


func _projectile(result:Dictionary) -> void:
    if game_over:return
    shots+=1
    if remaining==0 or result.wounds.is_empty():return
    hits+=1
    var loss_hp:=impact(result.wounds,result.slot)
    if actor.injuries.head_missing:loss_hp=remaining
    remaining=maxi(0,remaining-loss_hp)
    damaged.emit(result.wounds[0].zone,loss_hp)
    if remaining>0:return
    kills=1
    affliction.active=false
    actor.die(result.direction,result.slot==2)
    ragdoll=actor.collapse
    killed.emit(actor.global_position)


func _hurt(kind:StringName,strength:float) -> void:
    if game_over or health<=0 or actor.dead or actor.passive or blocked>.0:return
    var jaw:=kind==&"bite"
    var damage:=roundi(lerpf(42.,61.,strength) if jaw else lerpf(19.,42.,strength))
    taken+=damage
    health=maxi(0,health-damage)
    pain=clampf(float(damage)/46.,.0,1.)
    blocked=.494 if jaw else .393
    health_changed.emit(health,HEALTH)
    if health==0:
        loss="Монстр настиг вас и сомкнул челюсти." if jaw else "Вас сбил удар тяжёлой лапы."
        lost.emit(loss)


func heal() -> bool:
    if health<=0 or health>=HEALTH or game_over or dose>.0:return false
    if not kit.consume(&"medkit"):return false
    health=mini(HEALTH,health+56)
    dose=1.09
    health_changed.emit(health,HEALTH)
    return true


func _physics_process(dt:float) -> void:
    blocked=maxf(.0,blocked-dt)
    dose=maxf(.0,dose-dt)
    pain=move_toward(pain,.0,dt*1.46)

