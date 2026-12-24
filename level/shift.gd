extends "res://scene/basement.gd"
## Chapter one. A quiet arrival, an access interlock, a fuse and a lift.
## The exit never depends on killing the single inhabitant.

const Map=preload("res://level/layout.gd")
const SFX:={
    &"read":[2,-15.,&"Objects"], &"latch":[3,-8.,&"Steel"],
    &"lift":[2,-10.,&"Steel"], &"lever":[2,-11.,&"Objects"],
    &"start":[1,-8.,&"Objects"], &"denied":[2,-16.,&"Objects"],
    &"take":[3,-13.,&"Player"], &"carry":[3,-12.,&"Player"],
    &"dress":[2,-11.,&"Player"], &"injury":[3,-9.,&"Player"],
    &"pulse":[2,-13.,&"Player"]}
@onready var player:CharacterBody3D=$Player
@onready var control:Node=$Director
@onready var machinery:Node=$Machines
@onready var inventory:Node=$Loadout
@onready var supplies:Node=$Stations
@onready var interface:CanvasLayer=$Interface
@onready var vitals:Node=$Vitals
@onready var room:Node=$Acoustics
var elapsed:=.0
var complete:=false
var success:=false
var objective:=""
var outcome:Dictionary={}
var area:=""
var _health:=100
var _end_clock:=.0
var _options:Node
var _pulse_at:=.0
var _layer:ShaderMaterial
var _seen_ward:=false
var _capture_pitch:=.0
var _capture_roll:=.0
var _rand:=RandomNumberGenerator.new()


func _enter_tree() -> void:
    if DisplayServer.get_name()=="headless":return
    var blocks:=get_node_or_null("Corridor/StaticCasters")
    if blocks and blocks.has_meta(&"coverage"):
        var field:=preload("res://level/casters.gd").new()
        if not field.setup(self,blocks,blocks.get_meta(&"mobile")):field.free()


func _arrival() -> void:
    player.position=Map.SPAWN
    player.rotation.y=Map.SPAWN_YAW
    player.reset_physics_interpolation()


func _ready() -> void:
    super._ready()
    _rand.seed=14388
    _options=get_node_or_null("/root/Options")
    _arrival()
    $Weapons.sight(false)
    if not OS.get_cmdline_user_args().has("--test"):actor.layers.choose_encounter(randi())
    for label in SFX:
        room.register_takes(String(label),SFX[label][0],"level/")
    vitals.health_changed.connect(_health_change)
    vitals.lost.connect(_lost)
    vitals.killed.connect(_down)
    machinery.motor.connect(_cue)
    machinery.service_opened.connect(_open)
    machinery.powered.connect(_power)
    machinery.arrived.connect(_arrived)
    machinery.departed.connect(_won)
    supplies.prompt_changed.connect(interface.set_prompt)
    supplies.message.connect(interface.toast)
    supplies.picked.connect(_picked)
    supplies.action.connect(_action)
    inventory.changed.connect(_inventory)
    interface.use_medkit.connect(heal)
    interface.equip_requested.connect(_equip)
    interface.set_health(vitals.health,vitals.HEALTH)
    _inventory()
    _zone()
    _mission()
    if DisplayServer.get_name()!="headless":
        _use_static_shadows()
        _layer=ShaderMaterial.new()
        _layer.shader=preload("res://level/injury.gdshader")
        var field:=ColorRect.new()
        field.mouse_filter=Control.MOUSE_FILTER_IGNORE
        field.material=_layer
        field.name="Pulse"
        $Optics.add_child(field)
        field.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _use_static_shadows() -> void:
    var casters:=get_node_or_null("Corridor/StaticCasters")
    if not casters:return
    var view:=get_viewport()
    if not view.use_occlusion_culling:
        view.use_occlusion_culling=true
        tree_exiting.connect(func():view.use_occlusion_culling=false)
    # Moving lights require every caster, regardless of which fixed lamps
    # reach its room. The reflection pass uses only its static backdrop.
    var beam:SpotLight3D=$Player/Eyes/Beam
    var mobile:int=casters.get_meta(&"mobile")
    beam.shadow_caster_mask|=mobile


func _cue(kind:StringName,at:Vector3) -> void:
    if not SFX.has(kind):return
    var data:Array=SFX[kind]
    room.spatial_cue(String(kind),at,data[1],_rand.randf_range(.974,1.036),data[2])


func _inventory() -> void:
    interface.set_inventory(inventory.snapshot())


func _equip(slot:int) -> void:
    if inventory.owns(slot):$Weapons.select(slot)


func _picked(kind:StringName,_count:int,at:Vector3) -> void:
    _cue(&"carry" if kind in [&"pistol",&"revolver",&"pistol_ammo",&"revolver_ammo"] else &"take",at)
    if kind==&"revolver":_equip(2)
    if kind==&"keycard" or kind==&"fuse":_mission()


func _open() -> void:
    control.wake_at(Map.GATE)
    _mission()


func _power() -> void:
    control.listen(Map.BREAKER,26.,&"power",true)
    _mission()


func _arrived() -> void:
    control.listen(Map.LIFT,16.,&"car")
    _mission()


func _action(kind:StringName,at:Vector3) -> void:
    if kind==&"denied":_cue(kind,at)
    if kind==&"ride":
        supplies.locked=true
        $Weapons.squeeze(false)
        $Weapons.sight(false)
        _mission()


func _mission() -> void:
    var task:="Найдите пропуск на посту дежурного, комната 02"
    if machinery.departing:task="Подъём на поверхность"
    elif machinery.ready_for_exit:
        task="Поднимитесь на поверхность. Кнопка в кабине" if player.position.x>22.133 else "Идите к грузовому лифту 10"
    elif machinery.online:task="Дождитесь кабины у лифта 10"
    elif inventory.has_item(&"fuse"):task="Подайте питание на щите у восточной стены насосного зала"
    elif machinery.access:task="Найдите предохранитель в электроцехе 09 за насосным залом"
    elif inventory.has_item(&"keycard"):task="Откройте шлюз 05 в конце коридора"
    if objective==task:return
    objective=task
    interface.set_objective(task)


func _zone() -> void:
    var next:=Map.room(player.global_position)
    if next==area:return
    area=next
    interface.set_area(area)
    if machinery.ready_for_exit:_mission()


func heal() -> bool:
    if vitals.heal():
        _cue(&"dress",player.camera.global_position)
        interface.toast("Перевязка   ·   здоровье %d / %d"%[vitals.health,vitals.HEALTH])
        return true
    if vitals.health==vitals.HEALTH:interface.toast("Здоровье в норме")
    elif not inventory.has_item(&"medkit"):interface.toast("Нет аптечек")
    return false


func _health_change(current:int,maximum:int) -> void:
    interface.set_health(current,maximum)
    if current<_health:_cue(&"injury",player.camera.global_position)
    _health=current


func _down(_at:Vector3) -> void:
    if complete:return
    _mission()


func _lost(_cause:String) -> void:
    _end(false)


func _won() -> void:
    _end(true)


func _end(won:bool) -> void:
    if complete:return
    complete=true
    success=won
    supplies.locked=true
    player.enabled=false
    $Weapons.squeeze(false)
    $Weapons.sight(false)
    _capture_pitch=player.camera.rotation.x
    _capture_roll=player.camera.rotation.z
    vitals.game_over=true
    outcome={"time":elapsed,"shots":vitals.shots,"hits":vitals.hits,"kills":vitals.kills,
        "items":supplies.total,"health":vitals.health,"cause":vitals.loss}


func _physics_process(dt:float) -> void:
    var fade:=.0
    if complete:
        _end_clock+=dt
        fade=smoothstep(.043,.766,_end_clock)
        if not success:
            var u:=smoothstep(.0,.631,_end_clock)
            player.camera.rotation.z=lerpf(_capture_roll,.953,u*player.tremor_scale)
            player.camera.rotation.x=lerpf(_capture_pitch,.142,u)
            player.camera.position.y=lerpf(1.411,.433,u*u)
        if _end_clock>=.858 and _end_clock-dt<.858:
            interface.finish(success,outcome)
    else:
        elapsed+=dt
        _zone()
        if not _seen_ward and elapsed>4.965:
            _seen_ward=true
            if _options:
                interface.toast("%s   Фонарь       %s   Инвентарь"%[_options.key_name(&"flashlight"),_options.key_name(&"inventory")])
        if _health<=32 and elapsed>=_pulse_at:
            _pulse_at=elapsed+.818
            _cue(&"pulse",player.camera.global_position)
    if _layer:
        _layer.set_shader_parameter("pressure",1.-smoothstep(.0,46.,_health))
        _layer.set_shader_parameter("ache",vitals.pain)
        _layer.set_shader_parameter("fade",fade)
        _layer.set_shader_parameter("time",elapsed+_end_clock)


func _unhandled_input(event:InputEvent) -> void:
    if complete or machinery.departing or event.is_echo():return
    if event.is_action_pressed("medkit"):
        get_viewport().set_input_as_handled()
        heal()

