extends "res://level/shift.gd"
## One continuous space. The only required mechanism is the return valve.
const Plan=preload("res://level/house/plan.gd")
var plan:=Plan.new()
var checkpoint:=-1
var tile:Dictionary={}
var found_exit:=false
var _at_vent:=false
var _area_seen:Dictionary={}
var _occlusion:=PhysicsRayQueryParameters3D.new()


func _arrival() -> void:
    player.position=Plan.SPAWN
    player.rotation.y=.0
    player.reset_physics_interpolation()


func _ready() -> void:
    super._ready()
    _occlusion.collision_mask=1
    var cages:Array[RID]=[]
    for node:StaticBody3D in $Corridor/Collision.find_children("Cage*","StaticBody3D",false,false):cages.append(node.get_rid())
    _occlusion.exclude=cages
    if floor_mat:_flicker()
    machinery.shortcut.connect(_shortcut)
    _inventory()


func _use_static_shadows() -> void:
    var view:=get_viewport()
    if not view.use_occlusion_culling:
        view.use_occlusion_culling=true
        tree_exiting.connect(func():view.use_occlusion_culling=false)


func _inventory() -> void:
    var data:Dictionary=inventory.snapshot()
    data["steam"]=not machinery.online
    data["routes"]=plan.shortcut_count
    data["opened"]=plan.shortcut_count-plan.locks.size()
    interface.set_inventory(data)


func _shortcut(_key:String) -> void:
    _inventory()
    if complete:return
    interface.toast("Короткий путь открыт")
    _mission()


func _power() -> void:
    _inventory()
    _mission()
    interface.toast("Гул в трубе стих")


func _action(kind:StringName,at:Vector3) -> void:
    if kind==&"denied":_cue(kind,at)


func _zone() -> void:
    var p:=player.global_position
    var here:=Vector2(p.x,p.z)
    if tile.is_empty() or not tile.rect.has_point(here):
        tile=plan.locate(p)
        var phase:int=tile.zone
        if phase<=Plan.BENT:checkpoint=maxi(checkpoint,phase)
        var next:String=Plan.PHASE[phase]
        if tile.id in ["draft","out","out-draft","three-out"]:next="Лестничная клетка"
        if tile.id in ["flat27","wrong"]:next="Квартира 27"
        if tile.id=="watch":next="Пост дежурного"
        if tile.id=="storage":next="Кладовая"
        if tile.id=="flat30":next="Квартира 30"
        if tile.id=="flat26":next="Квартира 26"
        if tile.id=="fitter":next="Слесарная"
        if tile.id=="blind":next="Лестничный пролёт"
        if next!=area:
            area=next
            interface.set_area(area,not _area_seen.has(area))
            _area_seen[area]=true
        _mission()
    if not machinery.online and not found_exit and p.distance_squared_to(Plan.VENT)<29.:
        found_exit=true
        _mission()
    if not _at_vent and not machinery.online and p.distance_squared_to(Plan.TAP)<14.:
        _at_vent=true
        _mission()


func _mission() -> void:
    var task:="Найдите лестницу во двор. Подъезд № 3"
    if machinery.online:
        task="Возвращайтесь к цифре 3. Поднимитесь во двор"
        if tile.zone==Plan.BENT:task="Лестница свободна. Ищите проход в сушилку"
        if tile.zone==Plan.SHORT:task="Выйдите через сушилку к подъезду № 3"
        if tile.zone==Plan.EXIT:task="Поднимитесь по лестнице во двор"
    elif _at_vent and tile.id in ["heel","tilt-heel","heel-fall"]:task="Перекройте красный вентиль ОБР. 3"
    elif tile.zone==Plan.SHORT and checkpoint<=Plan.WET:
        task="Засов с другой стороны. Через воду можно пройти к квартирам"
    elif checkpoint>=Plan.BENT:task="Идите по сводчатому коридору к вентилю ОБР. 3"
    elif checkpoint>=Plan.PLANT:task="Идите вдоль трубы ОБР. 3. Ищите красные полосы"
    elif checkpoint>=Plan.FLATS:task="За квартирой 27 найдите тепловой узел"
    elif checkpoint>=Plan.WET:
        task="Пересеките коллектор. Ищите проход к квартирам"
    elif found_exit:
        task="Выход перекрыт паром. За цифрой 3 ищите коллектор"
    if task==objective:return
    objective=task
    interface.set_objective(task)


func illumination(at:Vector3) -> float:
    var light:=.0
    for node:OmniLight3D in lights.get_children():
        if not node.visible:continue
        var distance:=at.distance_squared_to(node.global_position)
        var radius2:=node.omni_range*node.omni_range
        if distance>=radius2:continue
        _occlusion.from=at
        _occlusion.to=node.global_position
        if not get_world_3d().direct_space_state.intersect_ray(_occlusion).is_empty():continue
        light+=minf(1.,node.light_energy*.67)*(1.-distance/radius2)
        if light>1.:return 1.
    return light


var _relight_at:=-1.
var _live:Array[int]=[]
var _visible_cell:=Vector2i(-2000,-2000)


func _flicker() -> void:
    if not is_instance_valid(player):return
    var here:=player.global_position
    var cell:=Vector2i(floori(here.x*.5),floori(here.z*.5))
    if _visible_cell!=cell or age>=_relight_at:
        _visible_cell=cell
        _relight_at=age+.437
        _live.clear()
        for i in power.size():
            var light:OmniLight3D=lights.get_child(i)
            var d:=light.position.distance_squared_to(here)
            light.visible=d<26.*26.
            if light.visible:_live.append(i)
        var grid:=get_node_or_null("Irradiance")
        if grid:
            for probe:VoxelGI in grid.get_children():
                var p:Vector3=(here-probe.position).abs()-probe.size*.5
                probe.visible=maxf(p.x,p.z)<17.
    for i in _live:
        var light:OmniLight3D=lights.get_child(i)
        var fault:float=light.get_meta(&"flutter")
        if fault<.001:continue
        var t:=age+1.3761*i
        var tremor:=.018*sin(t*16.173)+.03*cos(t*3.71)
        var drop:=smoothstep(.751,.985,sin(t*1.126)*cos(t*3.61))
        var brownout:float=1.+fault*(tremor-drop*(.89+.083*sin(t*51.41)))
        light.light_energy=power[i]*brownout
        light.get_node("Bulb").material_override.emission_energy_multiplier=filament[i]*brownout

