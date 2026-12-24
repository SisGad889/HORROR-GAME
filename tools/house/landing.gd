extends RefCounted
## A small, live slice of the landing for the title. No AI, HUD, collision
## map, bullet tree or other wings have to exist before pressing Start.
const BOUNDS:=AABB(Vector3(-12.,-.51,-3.18),Vector3(10.,4.39,11.67))
const LAMP:=Vector3(-8.642,2.46,7.018)
const PATH:="res://ui/Landing.scn"


static func _group(parent:Node,name_:String) -> Node3D:
    var node:=Node3D.new()
    node.name=name_
    parent.add_child(node)
    node.owner=parent
    return node


static func bake(source:Node3D,batches:Dictionary) -> void:
    var backdrop:=Node3D.new()
    backdrop.name="Corridor"
    var hard:=_group(backdrop,"Surfaces")
    var marks:=_group(backdrop,"Detail")
    var fixtures:=_group(backdrop,"Luminaires")
    for item:MultiMeshInstance3D in source.get_node("Surfaces").get_children():
        var ids:Array[Transform3D]=[]
        for xf:Transform3D in batches[String(item.name)]:
            if BOUNDS.intersects(xf*item.multimesh.mesh.get_aabb()):ids.append(xf)
        if ids.is_empty():continue
        var batch:=MultiMesh.new()
        batch.mesh=item.multimesh.mesh
        batch.transform_format=MultiMesh.TRANSFORM_3D
        batch.instance_count=ids.size()
        for i in ids.size():batch.set_instance_transform(i,ids[i])
        var copy:=MultiMeshInstance3D.new()
        copy.multimesh=batch
        copy.name=item.name
        copy.cast_shadow=item.cast_shadow
        copy.material_override=item.material_override
        hard.add_child(copy)
        copy.owner=backdrop
    for part:MeshInstance3D in source.get_node("Detail").get_children():
        if not BOUNDS.intersects(part.transform*part.mesh.get_aabb()):continue
        var copy:=part.duplicate()
        marks.add_child(copy,true)
        copy.owner=backdrop
    for lamp:OmniLight3D in source.get_node("Luminaires").get_children():
        if not BOUNDS.has_point(lamp.position):continue
        var light:=lamp.duplicate() as OmniLight3D
        if lamp.position.distance_squared_to(LAMP)<.01:
            light.name="Landing"
            light.light_color=Color("ffb060")
            light.light_energy=1.365
            light.light_volumetric_fog_energy=.86
            light.omni_range=6.128
        fixtures.add_child(light,true)
        light.owner=backdrop
        light.get_node("Bulb").owner=backdrop
    # A thin cold shaft visible around the end of the pipe. It rakes
    # the drips across the paint without lighting the lettering column.
    var pool:=SpotLight3D.new()
    pool.name="Return"
    var p:=Vector3(-6.19,2.478,5.646)
    pool.transform=Transform3D(Basis.looking_at(Vector3(-8.12,.834,5.31)-p),p)
    pool.light_energy=1.737
    pool.light_color=Color("b8d1d6")
    pool.light_specular=.689
    pool.spot_range=5.81
    pool.spot_angle=53.22
    pool.spot_attenuation=1.313
    pool.spot_angle_attenuation=.812
    pool.light_volumetric_fog_energy=.672
    pool.shadow_enabled=true
    pool.shadow_bias=.015
    fixtures.add_child(pool)
    pool.owner=backdrop
    var ambient:=OmniLight3D.new()
    ambient.position=Vector3(-8.22,1.94,.04)
    ambient.light_color=Color("91aabe")
    ambient.light_energy=.318
    ambient.omni_range=5.
    ambient.shadow_enabled=true
    fixtures.add_child(ambient)
    ambient.owner=backdrop
    var packed:=PackedScene.new()
    var error:=packed.pack(backdrop)
    if error==OK:error=ResourceSaver.save(packed,PATH,ResourceSaver.FLAG_COMPRESS)
    if error!=OK:push_error(error_string(error))
    print("Landing / ",hard.get_child_count()," batches / ",marks.get_child_count()," cells")
    backdrop.free()

