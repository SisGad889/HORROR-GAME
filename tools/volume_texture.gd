extends SceneTree

func _initialize() -> void:
    var n:=int(OS.get_cmdline_user_args()[-1])
    var src:=FileAccess.open("res://.work/turbulence.raw",FileAccess.READ)
    var planes:Array[Image]=[]
    for z in n:
        planes.append(Image.create_from_data(n,n,false,Image.FORMAT_RGBA8,src.get_buffer(4*n*n)))
    var texture:=ImageTexture3D.new()
    var error:=texture.create(Image.FORMAT_RGBA8,n,n,n,false,planes)
    if error==OK:
        if texture.get_data().size()!=n:
            quit(2)
            return
        error=ResourceSaver.save(texture,"res://combat/effects/Vorticity.res",ResourceSaver.FLAG_COMPRESS)
    print("Volume texture ",n," cells per side, result ",error)
    quit(error)

