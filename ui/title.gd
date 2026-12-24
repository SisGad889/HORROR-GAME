extends Node3D
## A live view of the level, without gameplay bodies. Rain from the pipe
## disturbs the same wet-screed material as a footstep in the chapter.
const Menu:=preload("res://ui/menu.gd")
var menu:Menu
var _clock:=.0
var _last_sound:=-1000
var _leak:=.42
var _elapsed:=1.
var _wave:=PackedVector4Array()
var _slab:ShaderMaterial
var _lamp:OmniLight3D
var _bulb:StandardMaterial3D
var _power:=.0
var _glow:=.0
var _eye:Vector3
var _orientation:Vector3


func _ready() -> void:
    get_tree().auto_accept_quit=false
    Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
    menu=Menu.new()
    menu.name="Interface"
    add_child(menu)
    menu.title_actions()
    get_window().close_requested.connect(menu.quit)
    if DisplayServer.get_name()=="headless":
        set_process(false)
        return
    if sound_enabled():
        $Wind.play()
        get_viewport().gui_focus_changed.connect(_click)
    _eye=$Camera.position
    _orientation=$Camera.rotation
    _lamp=$Corridor/Luminaires/Landing
    _bulb=_lamp.get_node("Bulb").material_override.duplicate()
    _lamp.get_node("Bulb").material_override=_bulb
    _power=_lamp.light_energy
    _glow=_bulb.emission_energy_multiplier
    _slab=$Corridor/Surfaces/screed_block.material_override.duplicate()
    $Corridor/Surfaces/screed_block.material_override=_slab
    _slab.set_shader_parameter("water_level",.54)
    _wave.resize(20)


func sound_enabled() -> bool:
    var args:=OS.get_cmdline_user_args()
    return DisplayServer.get_name()!="headless" and not args.has("--mute") and (
        not args.has("--test") or args.has("--audio-test"))


func _click(control:Control) -> void:
    if menu.busy or not menu.frame.is_ancestor_of(control):return
    var tick:=Time.get_ticks_msec()
    if tick-_last_sound>80:$Click.play()
    _last_sound=tick


func drain() -> void:
    if not ($Wind.playing or $Click.playing):return
    get_viewport().gui_focus_changed.disconnect(_click)
    $Click.stop()
    $Wind.stop()
    # The audio thread retires its last block in wall time.
    var until:=Time.get_ticks_usec()+115000
    while Time.get_ticks_usec()<until:await get_tree().process_frame


func _process(dt:float) -> void:
    _clock+=dt
    var drift:=sin(_clock*.243)
    $Camera.position=_eye+Vector3(.027*drift,.012*sin(_clock*.38),.044*sin(_clock*.187))
    $Camera.rotation=_orientation+Vector3(.004*sin(_clock*.253),-.004*drift,.0)
    var fault:=pow(maxf(.0,cos(_clock*.813)*sin(_clock*1.976)),9.)
    var power:=1.+.014*sin(_clock*14.6)-fault*(.27+.191*cos(_clock*31.7))
    _lamp.light_energy=_power*power
    _bulb.emission_energy_multiplier=_glow*power
    _leak-=dt
    if _leak<=0.:
        _leak=2.31+.93*sin(_clock*1.3)+.29*sin(_clock*5.31)
        _elapsed=.0
        _slab.set_shader_parameter("wave_count",1)
    if _elapsed<.82:
        _elapsed+=dt
        _wave[0]=Vector4(-7.369,5.171,_elapsed,.54)
        _slab.set_shader_parameter("waves",_wave)
        if _elapsed>=.82:_slab.set_shader_parameter("wave_count",0)
