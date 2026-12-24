extends "res://tools/house/traces.gd"
## godot --audio-driver Dummy --script tools/house/build.gd
const Homes=preload("res://tools/house/homes.gd")
const Rooms=preload("res://tools/house/rooms.gd")
const Postal=preload("res://tools/house/post.gd")
const Linen=preload("res://tools/house/linen.gd")
const Erosion=preload("res://tools/house/erosion.gd")


func _initialize() -> void:
    blockout=false
    _build_network()
    tilted=SurfaceTool.new()
    tilted.begin(Mesh.PRIMITIVE_TRIANGLES)
    _arching.begin(Mesh.PRIMITIVE_TRIANGLES)
    _structure()
    surfaces.name="Detail"
    scene.add_child(surfaces)
    surfaces.owner=scene
    _curved_materials()
    _lights()
    _bank_field()
    kit.setup(plan,parts)
    _services()
    _wayfinding()
    Hardware.new().bake(kit)
    _crooked()
    Homes.new().bake(kit)
    Rooms.new().bake(kit)
    Postal.new().bake(kit)
    Linen.new().bake(kit)
    kit.flush(scene,surfaces,"Interiors")
    _traces()
    Erosion.new().build(scene,surfaces,materials.plaster,walls)
    _batch()
    preload("res://tools/house/landing.gd").bake(scene,batches)
    _localize()
    _save()

