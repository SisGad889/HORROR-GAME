extends Node
## One instance per Shift. The weapon mechanism shares the same round counts
## as the inventory. Reserve ammunition changes hands only at insertion.
signal changed()

const CAPACITY:=preload("res://combat/action.gd").CAPACITY
const WEAPONS:=[&"pistol",&"",&"revolver"]
const AMMO:=[&"pistol_ammo",&"",&"revolver_ammo"]
const LIMITS:={&"pistol_ammo":48,&"revolver_ammo":24,&"medkit":3,&"keycard":1,&"fuse":3}

var rounds:=PackedInt32Array([0,0,0])
var slot:=-1
var _items:Dictionary[StringName,int]={}
var _loading:=-1
var _reserved:=0


func count_item(kind:StringName) -> int:
    return _items.get(kind,0)


func has_item(kind:StringName) -> bool:
    return count_item(kind)>0


func owns(id:int) -> bool:
    return (id==0 or id==2) and has_item(WEAPONS[id])


func collect(kind:StringName,amount:int=1) -> int:
    if amount<0 or (is_inside_tree() and get_tree().paused):return 0
    var taken:=0
    if kind==&"pistol" or kind==&"revolver":
        if has_item(kind):return 0
        var id:=WEAPONS.find(kind)
        rounds[id]=mini(amount,CAPACITY[id])
        _items[kind]=1
        if slot<0:slot=id
        taken=1
    elif LIMITS.has(kind):
        var count:=count_item(kind)
        taken=mini(amount,LIMITS[kind]-count)
        if taken>0:_items[kind]=count+taken
    if taken>0:changed.emit()
    return taken


# The inventory can ask for a selection or use an item while it owns pause.
# Normal keyboard and mouse controls remain gated by the weapon rig.
func consume(kind:StringName,amount:int=1) -> bool:
    if amount<=0 or not LIMITS.has(kind):return false
    var count:=count_item(kind)
    var held:=_reserved if _loading>=0 and AMMO[_loading]==kind else 0
    if amount>count-held:return false
    _items[kind]=count-amount
    changed.emit()
    return true


func equip(id:int) -> bool:
    if not owns(id):return false
    if slot!=id:
        slot=id
        changed.emit()
    return true


func spend_round(id:int) -> bool:
    if id!=slot or not owns(id) or _loading>=0 or rounds[id]<=0:return false
    if is_inside_tree() and get_tree().paused:return false
    rounds[id]-=1
    changed.emit()
    return true


func begin_reload(id:int) -> int:
    if id!=slot or not owns(id) or _loading>=0:return 0
    if is_inside_tree() and get_tree().paused:return 0
    _reserved=mini(CAPACITY[id]-rounds[id],count_item(AMMO[id]))
    if _reserved<=0:return 0
    _loading=id
    return rounds[id]+_reserved


func seat(id:int) -> void:
    if _loading!=id or _reserved<=0:return
    var kind:StringName=AMMO[id]
    rounds[id]+=_reserved
    _items[kind]-=_reserved
    _loading=-1
    _reserved=0
    changed.emit()


func snapshot() -> Dictionary:
    return {
        "pistol":owns(0),"revolver":owns(2),"slot":slot,
        "pistol_ammo":count_item(&"pistol_ammo"),"revolver_ammo":count_item(&"revolver_ammo"),
        "pistol_loaded":rounds[0],"revolver_loaded":rounds[2],
        "medkit":count_item(&"medkit"),"fuse":count_item(&"fuse"),"keycard":count_item(&"keycard")
    }
