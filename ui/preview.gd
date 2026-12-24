extends TextureRect
## Render the chapter's actual prop once, in an isolated tabletop view.
## The menu can then keep the simulation and its camera completely frozen.
const FPS:=preload("res://combat/models/fps/Hands.res")
const REVOLVER:=preload("res://combat/models/Revolver.glb")
var view:SubViewport


func _ready() -> void:
    expand_mode=EXPAND_IGNORE_SIZE
    stretch_mode=STRETCH_KEEP_ASPECT_CENTERED
    custom_minimum_size=Vector2(256,165)
    mouse_filter=MOUSE_FILTER_IGNORE


func expose(slot:int) -> void:
    if view or DisplayServer.get_name()=="headless":return
    view=SubViewport.new()
    view.size=Vector2i(640,412)
    view.world_3d=World3D.new()
    view.transparent_bg=true
    view.msaa_3d=Viewport.MSAA_4X
    view.render_target_update_mode=SubViewport.UPDATE_ONCE
    view.gui_disable_input=true
    view.handle_input_locally=false
    add_child(view)
    var prop:Node3D=Node3D.new() if slot==0 else REVOLVER.instantiate()
    view.add_child(prop)
    var metal:=StandardMaterial3D.new()
    if slot==0:
        for part in ["Frame","Trigger","Slide","Magazine"]:
            var model:=MeshInstance3D.new()
            model.mesh=FPS.parts[part]
            prop.add_child(model)
        metal.albedo_texture=preload("res://combat/models/fps/Material_diffuse.png")
        metal.normal_texture=preload("res://combat/models/fps/Material_normal.png")
    else:
        metal.albedo_texture=preload("res://combat/models/maps/python_d.png")
        metal.normal_texture=preload("res://combat/models/maps/python_n.png")
    metal.normal_enabled=true
    metal.metallic=.29
    metal.roughness=.47
    var bounds:=AABB()
    for part:MeshInstance3D in prop.find_children("*","MeshInstance3D",true,false):
        part.material_override=metal
        bounds=bounds.merge(part.global_transform*part.get_aabb())
    var target:=bounds.get_center()
    var camera:=Camera3D.new()
    view.add_child(camera)
    camera.position=target+Vector3(-.69,.105,-.134)
    camera.look_at(target)
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    camera.size=maxf(bounds.size.z*.69,bounds.size.y*1.22)
    camera.current=true
    _light(Vector3(-.88,.5,-.4),Color("fff1d6"),2.72)
    _light(Vector3(.5,.8,.54),Color("ffd0a2"),4.39)
    _light(Vector3(-.52,-.64,.24),Color("a7c3d5"),1.07)
    texture=view.get_texture()


func _light(direction:Vector3,tint:Color,power:float) -> void:
    var unit:=DirectionalLight3D.new()
    unit.light_color=tint
    unit.light_energy=power
    view.add_child(unit)
    unit.position=direction
    unit.look_at(Vector3.ZERO)
