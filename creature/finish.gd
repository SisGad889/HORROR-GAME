extends Node
## Material overrides leave the original imported skin available for DCC checks.

@export_range(0., 1.) var moisture := .65
@export_range(0., 2.) var relief := 1.11

func _ready() -> void:
    if DisplayServer.get_name()=="headless":
        return
    var skin := ShaderMaterial.new()
    skin.shader = preload("res://shaders/skin.gdshader")
    skin.set_shader_parameter("skin_map",preload("res://assets/creature/Crawler_CrawlerSkin.jpg"))
    skin.set_shader_parameter("tangent_detail",preload("res://assets/creature/Crawler_CrawlerDetail.jpg"))
    skin.set_shader_parameter("tissue_map",preload("res://assets/creature/Crawler_CrawlerMoisture.jpg"))
    skin.set_shader_parameter("pores",preload("res://assets/creature/Follicles.jpg"))
    skin.set_shader_parameter("plexus",preload("res://assets/creature/Plexus.jpg"))
    skin.set_shader_parameter("moisture",moisture)
    skin.set_shader_parameter("relief",relief)
    var eyes := ShaderMaterial.new()
    eyes.shader = preload("res://shaders/eyes.gdshader")
    var lids := ShaderMaterial.new()
    lids.shader = preload("res://shaders/lids.gdshader")
    lids.set_shader_parameter("pores",preload("res://assets/creature/Follicles.jpg"))
    var mesh: MeshInstance3D = $"../Crawler/Skeleton3D/Dermis"
    mesh.set_surface_override_material(0,skin)
    mesh.set_surface_override_material(1,eyes)
    mesh.set_surface_override_material(2,lids)
    mesh.extra_cull_margin = .032
    mesh.lod_bias = 3.5
    var shadow:=MeshInstance3D.new()
    shadow.name="Shadow"
    shadow.mesh=preload("res://assets/creature/Occluder.res")
    shadow.skin=mesh.skin
    shadow.skeleton=mesh.skeleton
    shadow.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
    shadow.extra_cull_margin=mesh.extra_cull_margin
    mesh.get_parent().add_child.call_deferred(shadow)
    mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
