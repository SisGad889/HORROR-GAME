extends "res://level/stations.gd"
## Short press moves a door to its end stop. Hold and release to leave a
## gap. Use the actual handle or the visible face of the moving panel.
const Plan=preload("res://level/house/plan.gd")
const Leaf=preload("res://level/house/leaf.gd")
const HOLD:=.183
@onready var plant:Node=$"../Machines"
@onready var plan:Plan=get_parent().plan
var _links:Dictionary={}
var _owners:Dictionary={}
var _nearest:Dictionary={}
var _held:Station
var _manipulating:=false
var _age:=.0


func _ready() -> void:
    _options=get_node_or_null("/root/Options")
    _desktop=DisplayServer.get_name()!="headless"
    _material.shader=GLINT
    _ray.collision_mask=SIGHT
    _ray.hit_from_inside=true
    for row in Plan.SUPPLIES:_stash(row[0],row[1],row[2],row[3])
    for key:String in plant.leaves:
        var leaf:Leaf=plant.leaves[key]
        _control(&"leaf",leaf.aim_point(),.315,2.38)
        _owners[leaf.body]=stations[-1]
        _nearest[stations[-1]]=leaf
        _links[stations[-1]]=key
    for key:String in plant.shutters:
        var item:Dictionary=plant.shutters[key]
        _control(&"raise",item.at+UP*1.12,.858,2.42)
        _owners[item.body]=stations[-1]
        _links[stations[-1]]=key
    _control(&"pressure",Plan.VENT+UP*1.1+Vector3.BACK*.478,.92,2.64)
    _owners[plant.pressure_grille]=stations[-1]
    _control(&"turn",Plan.TAP+Vector3.RIGHT*.101,.488,2.32)
    for key:String in plan.bells:
        _control(&"chime",plan.bells[key][0],.224,1.96)
        _links[stations[-1]]=key
    for key:String in plan.clangs:
        _control(&"relay",plan.clangs[key][0],.36,2.02)
        _links[stations[-1]]=key


func _allowed(item:Station) -> bool:
    match item.kind:
        &"leaf":return not _nearest[item].broken
        &"raise":return not plant.shutters[_links[item]].raising
        &"pressure",&"turn":return not plant.online
    return not item.taken


func _candidate() -> Station:
    var origin:Vector3=player.camera.global_position
    var forward:Vector3=-player.camera.global_basis.z
    _ray.from=origin
    _ray.to=origin+forward*2.65
    var hit:=get_world_3d().direct_space_state.intersect_ray(_ray)
    var panel:Station=_owners.get(hit.get("collider"))
    if panel and _allowed(panel) and origin.distance_squared_to(hit.position)<panel.range_m*panel.range_m:
        return panel
    for item:Station in _nearest:
        var leaf:Leaf=_nearest[item]
        if leaf.broken or origin.distance_squared_to(leaf.center)>17.:continue
        var n:=leaf.body.global_basis.z
        var at:=leaf.aim_point()
        item.at=at+n*signf((origin-at).dot(n))*.056
    for item:Station in _links:
        if item.kind!=&"raise":continue
        var e:Dictionary=plan.links[_links[item]]
        item.at=e.threshold+UP*1.13+e.axis*signf((origin-e.threshold).dot(e.axis))*.079
    return super._candidate()


func _name(item:Station) -> String:
    if not item:return ""
    match item.kind:
        &"leaf":
            var leaf:Leaf=_nearest[item]
            if not leaf.can_operate(player.global_position):return "Засов с другой стороны"
            if leaf.bolted:return "Отодвинуть засов"
            if _manipulating and _held==item:return "Отпустите, чтобы остановить"
            if leaf.obstructed and leaf.aperture()<.84 and (player.global_position-leaf.center).dot(leaf.through)>.0:
                return "Отступите от двери и попробуйте ещё раз"
            return ("Открыть" if leaf.opens_next() else "Закрыть")+"    ·    удерживайте для тихого хода"
        &"raise":
            var e:Dictionary=plan.links[_links[item]]
            return "Поднять решётку" if (player.global_position-e.threshold).dot(e.axis)>.0 else "Защёлка с другой стороны"
        &"pressure":return "Выход заперт давлением пара"
        &"turn":return "Перекрыть обратку   ·   удерживайте    %d %%"%roundi(100.*plant.torque)
        &"chime":return "Позвонить в квартиру" if _links[item]!="letter" else "Вызвать дежурного"
        &"relay":return "Ударить по трубе"
    return super._name(item)


func _use_control(site:Station) -> bool:
    match site.kind:
        &"leaf":
            var leaf:Leaf=_nearest[site]
            if leaf.command(player.global_position,false):return true
            message.emit("С этой стороны дверь не открыть")
        &"turn":return false
        &"raise":
            if plant.raise_shutter(_links[site],player.global_position):return true
            message.emit("Нужно зайти с другой стороны")
        &"pressure":message.emit("Красная труба уходит к вентилю ОБР. 3")
        &"chime",&"relay":return plant.sound(_links[site],site.kind==&"chime")
    action.emit(&"denied",site.at)
    return false


func _finish_gesture(use:bool) -> void:
    if not _held:return
    var site:=_held
    _held=null
    if site.kind==&"turn":plant.turns_held=false
    elif _manipulating:_nearest[site].stop_slow()
    elif use and _allowed(site):_use_control(site)
    _manipulating=false
    _age=.0


func _notification(what:int) -> void:
    if what==NOTIFICATION_PAUSED and _held:_finish_gesture(false)


func _unhandled_input(event:InputEvent) -> void:
    if event.is_echo() or locked or not player.enabled:return
    if event.is_action_released("interact") and _held:
        get_viewport().set_input_as_handled()
        _finish_gesture(true)
        return
    if not event.is_action_pressed("interact") or _held:return
    refresh()
    if not focus:return
    get_viewport().set_input_as_handled()
    if focus.kind==&"turn":
        _held=focus
        plant.turns_held=true
    elif focus.kind==&"leaf" and _nearest[focus].can_operate(player.global_position):
        _held=focus
        _age=.0
    else:interact()


func _physics_process(dt:float) -> void:
    refresh()
    if locked or not player.enabled:
        _finish_gesture(false)
        return
    if _held:
        _age+=dt
        if not Input.is_action_pressed("interact") or not _allowed(_held):
            _finish_gesture(false)
        elif _held.kind==&"turn":
            if focus!=_held:_finish_gesture(false)
        else:
            var door:Leaf=_nearest[_held]
            if player.global_position.distance_squared_to(door.center)>8.1:
                _finish_gesture(false)
            elif _age>=HOLD and not _manipulating:
                _manipulating=door.command(player.global_position,true)
    if not _options:return
    if not _hint:
        for id:String in Plan.LOW:
            if Plan.LOW[id]>1.71:continue
            if (player.global_position-plan.links[id].p).length_squared()>8.7:continue
            _hint=true
            message.emit("Удерживайте %s, чтобы пригнуться"%_options.key_name(&"crouch"))
            break

