extends SceneTree
## Build only the reflectors of VoxelGI. Every photon in the probe is
## injected at runtime by one of the visible luminaires or the flashlight.
## The static proxies use the same boxes and cylinders as the solid world.

const ROOMS := [
    [Vector3(0.,1.384,-7.95),Vector3(6.88,3.47,14.)],
    [Vector3(0.,1.384,3.8),Vector3(6.88,3.47,14.)],
    [Vector3(7.82,1.384,7.5),Vector3(14.,3.47,6.88)],
    [Vector3(16.55,1.384,7.5),Vector3(10.,4.9,4.9)],
]

const WARD:=[
    [Vector3(-9.,1.44,-1.364),Vector3(15.96,3.98,8.)],
    [Vector3(-9.,1.44,5.72),Vector3(15.96,3.98,8.)],
    [Vector3(.0,1.384,-7.95),Vector3(6.88,3.47,14.)],
    [Vector3(.0,1.384,3.8),Vector3(6.88,3.47,14.)],
    [Vector3(6.996,2.1,-4.342),Vector3(11.,5.72,22.)],
    [Vector3(17.192,2.1,-4.342),Vector3(11.,5.72,22.)],
    [Vector3(8.234,1.384,7.5),Vector3(13.86,3.494,6.879)],
    [Vector3(19.768,1.384,7.5),Vector3(13.86,3.494,6.879)]
]

func _initialize() -> void:
    await process_frame
    var shell:=Node3D.new()
    var grid:=Node3D.new()
    grid.name="Irradiance"
    root.add_child(shell)
    root.add_child(grid)
    var ward:=OS.get_cmdline_user_args().has("--ward")
    var draft:=OS.get_cmdline_user_args().has("--draft")
    var source:="res://scene/Basement.tscn"
    if ward:source="res://.work/chapter/ward.scn" if draft else "res://level/Ward.scn"
    var rooms:=WARD if ward else ROOMS
    var folder:="res://.work/chapter/" if draft else "res://level/"
    var house:=OS.get_cmdline_user_args().has("--house")
    if house:
        source="res://level/house/Basement.scn"
        folder="res://level/house/"
        rooms=[]
        # Adjacent reflectors overlap the joints, so the flashlight can
        # straddle a threshold. Omit unbuilt cells outside the footprint.
        var plan:=preload("res://level/house/plan.gd").new()
        for ix in 6:
            for iz in 4:
                var c:=Vector3(-44.+19.5*ix,1.66,-15.75+19.2*iz)
                var box:=Rect2(Vector2(c.x,c.z)-Vector2.ONE*10.48,Vector2.ONE*20.96)
                for tile in plan.tiles:
                    if box.intersects(tile.rect):
                        rooms.append([c,Vector3(20.96,5.17,20.96)])
                        break
    var scene:Node3D=load(source).instantiate()
    for solid: StaticBody3D in scene.get_node("Collision").get_children():
        if solid.name.begins_with("Cage"):continue
        var shape: Shape3D=solid.get_node("Shape").shape
        var proxy:=MeshInstance3D.new()
        var surface:=StandardMaterial3D.new()
        if shape is BoxShape3D:
            var box:=BoxMesh.new()
            box.size=shape.size
            proxy.mesh=box
            surface.albedo_color=Color(.457,.473,.431)
            if solid.name.begins_with("Floor"):surface.albedo_color=Color(.351,.313,.275)
            if solid.name.begins_with("Ceiling"):surface.albedo_color=Color(.389,.346,.321)
        elif shape is CylinderShape3D:
            var cylinder:=CylinderMesh.new()
            cylinder.top_radius=shape.radius
            cylinder.bottom_radius=shape.radius
            cylinder.height=shape.height
            cylinder.radial_segments=16
            proxy.mesh=cylinder
            surface.albedo_color=Color(.245,.159,.119)
        proxy.transform=solid.transform*solid.get_node("Shape").transform
        proxy.material_override=surface
        proxy.gi_mode=GeometryInstance3D.GI_MODE_STATIC
        shell.add_child(proxy)
    scene.free()
    var pack:=PackedScene.new()
    for i in rooms.size():
        var probe:=VoxelGI.new()
        probe.name="Section%d"%(i+1)
        probe.position=rooms[i][0]
        probe.subdiv=VoxelGI.SUBDIV_128
        probe.size=rooms[i][1]
        grid.add_child(probe)
        probe.owner=grid
        probe.bake(shell)
        var data:=probe.data
        data.dynamic_range=2.84
        data.energy=1.
        data.normal_bias=1.16
        data.interior=true
        data.propagation=.636
        data.use_two_bounces=true
        var path:="res://assets/basement/Reflectors%d.res"%i
        if ward or house:path=folder+"Reflectors%d.res"%i
        var result:=ResourceSaver.save(data,path,ResourceSaver.FLAG_COMPRESS)
        if result!=OK or data.get_data_cells().size()==0:
            push_error("Could not save voxel data for "+probe.name)
            quit(1)
            return
        data.take_over_path(path)
        print(probe.name," cells ",data.get_octree_size()," bytes ",data.get_data_cells().size())
    var status:=pack.pack(grid)
    if status==OK:status=ResourceSaver.save(pack,folder+"Bounce.tscn" if (ward or house) else "res://scene/Irradiance.tscn")
    shell.free()
    grid.free()
    quit(0 if status==OK else 1)
