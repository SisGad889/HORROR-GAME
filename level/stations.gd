extends Node3D
## A pickup is selected along the actual sight line. The narrow angular
## cone can acquire a small badge next to the pistol without a UI cursor.
signal picked(kind:StringName,amount:int,at:Vector3)
signal action(kind:StringName,at:Vector3)
signal message(line:String)
signal prompt_changed(line:String)

const Map=preload("res://level/layout.gd")
const Switches=preload("res://level/machines.gd")
const Model=preload("res://level/pickup_model.gd")
const GLINT=preload("res://level/glint.gdshader")
const NAMES:={&"pistol":"Пистолет", &"revolver":"Револьвер", &"keycard":"Пропуск Б-2",
        &"medkit":"Аптечка", &"fuse":"Предохранитель 32 А", &"pistol_ammo":"9 × 19 мм", &"revolver_ammo":".357 Magnum"}
const SIGHT:=1|2|8|16|64|128|256
const UP:=Vector3.UP
const REACH:=2.17

class Station:
    var node:Node3D
    var kind:StringName
    var at:Vector3
    var amount:int
    var taken:=false
    var range_m:float
    var reach:float
    var edges:Array[GeometryInstance3D]=[]
    var control:=false

    func select(on:bool) -> void:
        if taken:return
        for edge in edges:edge.set_instance_shader_parameter("focus",1. if on else .0)


@onready var player:CharacterBody3D=$"../Player"
@onready var kit:Node=$"../Loadout"
@onready var machinery:Switches=$"../Machines"
var stations:Array[Station]=[]
var focus:Station
var total:=0
var prompt:=""
var locked:=false
var _material:=ShaderMaterial.new()
var _ray:=PhysicsRayQueryParameters3D.new()
var _desktop:=false
var _hint:=false
var _options:Node


func _collect_meshes(node:Node,station:Station,phase:float) -> void:
    if node is GeometryInstance3D:
        station.edges.append(node)
        node.material_overlay=_material
        node.set_instance_shader_parameter("mark_phase",phase)
    for child in node.get_children():_collect_meshes(child,station,phase)


func _stash(kind:StringName,n:int,p:Vector3,yaw:float) -> void:
    var site:=Station.new()
    site.at=p+UP*(.012 if kind==&"keycard" else .029)
    site.kind=kind
    site.amount=n
    site.reach=.254 if kind in [&"pistol",&"revolver",&"medkit"] else .188
    site.range_m=REACH
    var obj:=Model.create(kind)
    obj.name=kind
    obj.transform=Transform3D(Map.facing(yaw),p)
    add_child(obj,true)
    site.node=obj
    if _desktop:_collect_meshes(obj,site,fposmod(.41771*stations.size(),1.))
    stations.append(site)


func _control(kind:StringName,p:Vector3,size:float,range_m:=2.163) -> void:
    var site:=Station.new()
    site.kind=kind
    site.at=p
    site.reach=size
    site.range_m=range_m
    site.control=true
    stations.append(site)


func _ready() -> void:
    _options=get_node_or_null("/root/Options")
    _desktop=DisplayServer.get_name()!="headless"
    _material.shader=GLINT
    _ray.collision_mask=SIGHT
    _ray.hit_from_inside=true
    for row in Map.SUPPLIES:_stash(row[0],row[1],row[2],row[3])
    _control(&"entry",Switches.READER+Vector3.LEFT*.153,.422)
    _control(&"entry",Map.GATE+Vector3(-.122,1.281,.0),1.236,2.3)
    _control(&"hatch",Map.CRAWL+Vector3(-.126,.683,.0),.683)
    _control(&"power",Switches.BOARD+Vector3.LEFT*.369,.596,2.48)
    _control(&"outside",Switches.LIFT_PANEL+Vector3.LEFT*.138,.356)
    _control(&"outside",Map.LIFT+Vector3(-.147,1.374,.0),1.021)
    _control(&"ride",Switches.CARRIER+Vector3.LEFT*.138,.701,2.481)


func _allowed(item:Station) -> bool:
    if item.taken:return false
    match item.kind:
        &"entry",&"hatch":return not machinery.access
        &"power":return not machinery._start
        &"outside":return not machinery.ready_for_exit
        &"ride":return machinery.ready_for_exit and not machinery.departing and player.position.x>23.2
    return true


func _name(item:Station) -> String:
    if not item:return ""
    match item.kind:
        &"entry":return "Приложить пропуск" if kit.has_item(&"keycard") else "Шлюз 05   ·   нужен пропуск"
        &"power":return "Вставить предохранитель и включить питание" if kit.has_item(&"fuse") else "Щит лифта   ·   нужен предохранитель 32 А"
        &"hatch":return "Заслонка закрыта"
        &"outside":return "Кабина поднимается" if machinery.online else "Лифт обесточен"
        &"ride":return "Подняться на поверхность"
        &"pistol_ammo",&"revolver_ammo":return "Взять   %s   × %d"%[NAMES[item.kind],item.amount]
        &"pistol",&"revolver":return "Взять   %s   ·   %d патр."%[NAMES[item.kind],item.amount]
    return "Взять   %s"%NAMES[item.kind]


func _candidate() -> Station:
    var cam:Camera3D=player.camera
    var origin:=cam.global_position
    var forward:=-cam.global_basis.z
    var best:Station
    var score:=INF
    var space:=get_world_3d().direct_space_state
    _ray.from=origin
    for item in stations:
        if not _allowed(item):continue
        var ray:=item.at-origin
        var d:=ray.length()
        var along:=ray.dot(forward)
        if d>item.range_m or along<.076:continue
        var off:=ray-forward*along
        var support:=item.reach+(.044 if item==focus else .0)
        if not item.control:support+=minf(.153,.088*d)
        if off.length()>support or along<d*(.509 if item.control else .876):continue
        if not item.control and player.position.distance_squared_to(item.at)>5.58:continue
        var priority:=off.length()/d+.023*d+(.024 if item.control else .0)-(.016 if item==focus else .0)
        if priority>=score:continue
        _ray.to=item.at-ray*(.011/d)
        if not space.intersect_ray(_ray).is_empty():continue
        best=item
        score=priority
    return best


func refresh() -> void:
    var next:Station=null if locked or not player.enabled else _candidate()
    if focus!=next:
        if focus:focus.select(false)
        focus=next
        if next:next.select(true)
    var label:=_name(focus)
    if prompt==label:return
    prompt=label
    prompt_changed.emit(label)


func _use_control(site:Station) -> bool:
    match site.kind:
        &"entry":
            if not kit.has_item(&"keycard"):
                message.emit("Пропуск остался на посту дежурного, комната 02")
                action.emit(&"denied",site.at)
                return false
            machinery.open_gate()
        &"power":
            if not kit.consume(&"fuse"):
                message.emit("Запасная вставка лежит в электроцехе, комната 09")
                action.emit(&"denied",site.at)
                return false
            machinery.insert()
        &"outside":
            message.emit("Кабина в пути" if machinery.online else "Питание лифта включается в насосном зале")
            action.emit(&"denied",site.at)
            return false
        &"hatch":
            message.emit("Блокировка снимется вместе со шлюзом 05")
            action.emit(&"denied",site.at)
            return false
        &"ride":machinery.leave()
    action.emit(site.kind,site.at)
    return true


func interact() -> bool:
    if locked or not player.enabled or get_tree().paused:return false
    refresh()
    var site:=focus
    if not site:return false
    if site.control:
        var used:=_use_control(site)
        refresh()
        return used
    var kind:=site.kind
    var received:int=kit.collect(kind,site.amount)
    if received==0:
        message.emit("Нет места   ·   %s"%NAMES[kind])
        return false
    if kind in [&"pistol",&"revolver"]:site.amount=0
    else:site.amount-=received
    if site.amount<=0:
        site.taken=true
        site.node.hide()
    total+=received if kind not in [&"pistol_ammo",&"revolver_ammo"] else int(site.taken)
    var ammo:=kind==&"pistol_ammo" or kind==&"revolver_ammo"
    message.emit("%s   +%d"%[NAMES[kind],received] if ammo else NAMES[kind])
    picked.emit(kind,received,site.at)
    refresh()
    return true


func _unhandled_input(event:InputEvent) -> void:
    if event.is_action_pressed("interact") and not event.is_echo():
        get_viewport().set_input_as_handled()
        interact()


func _physics_process(_dt:float) -> void:
    refresh()
    if not machinery.access or _hint:return
    if (player.position-Map.CRAWL).slide(UP).length()<2.073 and _options:
        _hint=true
        message.emit("Удерживайте %s, чтобы пригнуться"%_options.key_name(&"crouch"))

