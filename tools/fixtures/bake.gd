extends SceneTree
## Convert the deterministic Python batches to native Godot meshes.
const BASE := "res://level/fixtures/"
const STAGE := "res://.work/furnish/"
const MATERIAL := BASE+"workshop.res"
var output := BASE
var errors := 0


func save(asset:Resource, path:String) -> void:
    var code := ResourceSaver.save(asset,path,ResourceSaver.FLAG_COMPRESS|ResourceSaver.FLAG_CHANGE_PATH)
    if code == OK:
        asset.take_over_path(path)
    if code != OK:
        push_error(error_string(code)+" "+path)
        errors += 1


func sheets() -> ShaderMaterial:
    var material := ShaderMaterial.new()
    material.shader = load(BASE+"workshop.gdshader")
    material.shader.get_shader_uniform_list()
    for key in ["oxide","relief","inscriptions"]:
        var texels := Image.new()
        var infile := ProjectSettings.globalize_path(STAGE+key+".png")
        if texels.load(infile) != OK or texels.generate_mipmaps() != OK:
            push_error("Could not read "+infile)
            errors += 1
            return material
        var tex := ImageTexture.create_from_image(texels)
        save(tex,BASE+key+".res")
        material.set_shader_parameter(key,tex)
    save(material,MATERIAL)
    return material


func add_surface(mesh:ArrayMesh, kind:String, material:ShaderMaterial) -> void:
    var source := FileAccess.open(STAGE+kind+".batch",FileAccess.READ)
    if not source:
        push_error(kind+" mesh data is missing")
        errors += 1
        return
    var n := source.get_32()
    var faces := source.get_32()
    var middle := source.get_32()
    var distant := source.get_32()
    var arrays := []
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX] = source.get_buffer(n*12).to_vector3_array()
    arrays[Mesh.ARRAY_NORMAL] = source.get_buffer(n*12).to_vector3_array()
    arrays[Mesh.ARRAY_TANGENT] = source.get_buffer(n*16).to_float32_array()
    arrays[Mesh.ARRAY_TEX_UV] = source.get_buffer(n*8).to_vector2_array()
    arrays[Mesh.ARRAY_TEX_UV2] = source.get_buffer(n*8).to_vector2_array()
    arrays[Mesh.ARRAY_COLOR] = source.get_buffer(n*16).to_color_array()
    arrays[Mesh.ARRAY_CUSTOM0] = source.get_buffer(n*8)
    arrays[Mesh.ARRAY_INDEX] = source.get_buffer(faces*12).to_int32_array()
    var lods:Dictionary = {}
    var reduced := source.get_buffer(middle*12).to_int32_array()
    var simple := source.get_buffer(distant*12).to_int32_array()
    if middle < faces and middle > 0:
        lods[.006] = reduced
    if distant < middle and distant > 0:
        lods[.016] = simple
    if source.get_position() != source.get_length():
        push_error(kind+" invalid batch length")
        errors += 1
        return
    var surface := mesh.get_surface_count()
    var flags := Mesh.ARRAY_CUSTOM_RGBA_HALF << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays,[],lods,flags)
    if mesh.get_surface_count() != surface+1:
        push_error(kind+" surface not created")
        errors += 1
        return
    mesh.surface_set_material(surface,material)
    mesh.surface_set_name(surface,kind)
    print("Baked ",kind," ",mesh.get_aabb()," ",faces," / ",middle," / ",distant," faces")


func mesh_for(kind:String, material:ShaderMaterial) -> void:
    var mesh := ArrayMesh.new()
    mesh.resource_name = kind
    add_surface(mesh,kind,material)
    if kind=="iv":
        add_surface(mesh,"iv_glass",load(BASE+"glass.tres"))
    if errors>0:return
    save(mesh,output+kind+".res")


func _initialize() -> void:
    var args := OS.get_cmdline_user_args()
    if args.has("--stage"):
        if args.has("--maps"):
            push_error("Use the existing material when staging a mesh update")
            quit(1)
            return
        output = STAGE+"pending/"
        DirAccess.make_dir_recursive_absolute(output)
    var material:ShaderMaterial = sheets() if args.has("--maps") else load(MATERIAL)
    for name in args:
        if name == "--all":
            for kind in preload("res://level/fixtures/catalog.gd").SIZES:
                mesh_for(kind,material)
        elif not name.begins_with("--") and errors==0:
            mesh_for(name,material)
    quit(1 if errors else 0)
