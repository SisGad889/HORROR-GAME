extends Node
## Resolution and frame pacing affect the renderer only. The physics rate is fixed.
const UNLIMITED:=241
const VIEW:={
    "cap":[30,UNLIMITED,1], "scale_percent":[50,100,1], "reflections":[],
    "fog_quality":[0,3,1], "shadows":[0,2,1], "dlss":[0,3,1], "antialias":[0,3,1],
    "dlss_taa":[], "dlss_model":[0,2,1],
    "brightness":[65,150,1], "sync":[], "screen":[0,2,1],
}
var cap:=60
var scale_percent:=100
var reflections:=true
var fog_quality:=2
var shadows:=1
var dlss:=0
var dlss_taa:=true
var dlss_model:=0
var dlss_issue:=""
var antialias:=3
var brightness:=100
var sync:=false
var screen:=0
var environment:Environment
var _brightness:=1.
var _dlss_mode:=0
var _dlss_size:=Vector2i.ZERO
var _normal_scaling:=Viewport.SCALING_3D_MODE_BILINEAR


func _dlss_service() -> Object:
    return Engine.get_singleton(&"BasementDLSS") if Engine.has_singleton(&"BasementDLSS") else null


func dlss_available() -> bool:
    var service:=_dlss_service()
    return service!=null and service.is_available()


func dlss_supports(method:StringName) -> bool:
    var service:=_dlss_service()
    return service!=null and service.has_method(method)


func _configure_dlss(service:Object,enabled:bool) -> void:
    if service.has_method(&"set_stabilization"):service.set_stabilization(enabled and dlss_taa)
    if service.has_method(&"set_transformer"):service.set_transformer(dlss_model if enabled else 0)


func _apply_resolution() -> void:
    var view:=get_viewport()
    # Canvas coordinates are stretched. NGX needs the actual output pixels.
    var size:=get_window().size
    var service:=_dlss_service()
    var active:=_dlss_mode!=0
    var requested:bool=dlss!=0 and service!=null and service.is_available()
    if active or dlss:dlss_issue=""
    if dlss:
        # These can change independently of the output size and quality.
        if requested:_configure_dlss(service,true)
        if requested and (size.x<=0 or size.y<=0):return
        if requested and _dlss_mode==dlss and _dlss_size==size:
            # A new scene needs a clean history, not a new quality request.
            service.reset_history()
            return
        var ratio:float=service.set_quality(dlss,size) if requested else 1.
        if requested and is_finite(ratio) and ratio>=.1 and ratio<1. and service.is_available():
            if not active and view.scaling_3d_mode!=Viewport.SCALING_3D_MODE_FSR2:
                _normal_scaling=view.scaling_3d_mode
            # Stabilization runs on the resolved NGX image, never on its input.
            view.use_taa=false
            view.screen_space_aa=Viewport.SCREEN_SPACE_AA_DISABLED
            # The custom renderer uses this path for motion vectors and jitter.
            # Only select it after the native DLSS backend accepted the size.
            view.scaling_3d_mode=Viewport.SCALING_3D_MODE_FSR2
            view.scaling_3d_scale=ratio
            _dlss_mode=dlss
            _dlss_size=size
            service.reset_history()
            set_process(true)
            return
        dlss=0
        dlss_issue="DLSS недоступен. Восстановлены обычные настройки графики."
        if service:
            print("DLSS ",size," ",service.get_status())
            if service.is_available():
                dlss_issue="DLSS недоступен при этом разрешении. Измените размер окна."
    _restore_resolution(service if active or requested else null)


func _restore_resolution(service:Object) -> void:
    var view:=get_viewport()
    set_process(false)
    if _dlss_mode or view.scaling_3d_mode==Viewport.SCALING_3D_MODE_FSR2:
        view.scaling_3d_mode=_normal_scaling
    if service:
        _configure_dlss(service,false)
        service.set_quality(0,get_window().size)
    _dlss_mode=0
    _dlss_size=Vector2i.ZERO
    view.scaling_3d_scale=scale_percent*.01
    view.screen_space_aa=(antialias%3) as Viewport.ScreenSpaceAA
    view.use_taa=antialias==3


func bind_world(world:WorldEnvironment) -> void:
    if world and world.environment:
        if world.environment==environment:return
        environment=world.environment.duplicate()
        world.environment=environment
        _brightness=environment.adjustment_brightness
    else:
        environment=null
    apply_video()


func apply_video(key:StringName=&"") -> void:
    var view:=get_viewport()
    if not key or key==&"cap":Engine.max_fps=0 if cap==UNLIMITED else cap
    if DisplayServer.get_name()!="headless":_apply_window(key)
    if not key or key==&"dlss" or (dlss and key in [&"dlss_taa",&"dlss_model"]) or \
            (not dlss and key in [&"scale_percent",&"antialias"]):
        _apply_resolution()
    if not key or key==&"shadows":
        view.positional_shadow_atlas_size=[2048,4096,4096][shadows]
        RenderingServer.positional_soft_shadow_filter_set_quality([
            RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW,
            RenderingServer.SHADOW_QUALITY_SOFT_LOW,
            RenderingServer.SHADOW_QUALITY_SOFT_HIGH][shadows])
    if not key or key==&"fog_quality":
        if environment:environment.volumetric_fog_enabled=fog_quality>0
        if fog_quality>0:
            var dimension:int=[0,64,96,128][fog_quality]
            RenderingServer.environment_set_volumetric_fog_volume_size(dimension,dimension)
    if environment:
        environment.ssr_enabled=reflections
        environment.adjustment_enabled=true
        environment.adjustment_brightness=_brightness*brightness*.01


func _apply_window(key:StringName) -> void:
    if not key or key==&"sync":
        var vsync:=DisplayServer.VSYNC_ENABLED if sync else DisplayServer.VSYNC_DISABLED
        if DisplayServer.window_get_vsync_mode()!=vsync:
            DisplayServer.window_set_vsync_mode(vsync)
    if not key or key==&"screen":
        var window:=get_window()
        var fullscreen:=window.mode in [Window.MODE_FULLSCREEN,Window.MODE_EXCLUSIVE_FULLSCREEN]
        if (screen==2)!=fullscreen:
            window.mode=Window.MODE_FULLSCREEN if screen==2 else Window.MODE_WINDOWED
        window.borderless=screen==1
