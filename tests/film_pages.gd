extends "res://tests/film_views.gd"
## Readbacks are confined to this test. The live game only writes to the
## array. Compare all bytes including gutters, transforms and recycled slots.
const Compute=preload("res://creature/film_compute.gd")


func _initialize() -> void:
    if DisplayServer.get_name()=="headless":
        push_error("Film layer readback needs a graphics device")
        quit(2)
        return
    call_deferred("_exercise")


func make_cpu(batch:BloodField) -> Texture2DArray:
    var dst:=Texture2DArray.new()
    var blank:=Image.create_empty(batch.page_size(),batch.page_size(),false,Image.FORMAT_RG8)
    var pages:Array[Image]=[]
    pages.resize(batch.page_limit())
    pages.fill(blank)
    check(dst.create_from_images(pages)==OK,"Texture layer allocation")
    return dst


func verify_layers(atlas:TextureLayered,patches:MultiMesh,tiles:Dictionary) -> void:
    for k in tiles:
        var image:=atlas.get_layer_data(k)
        check(image and image.get_data()==tiles[k][1],"Texels in layer %d"%k)
        var pose:Transform3D=tiles[k][0]
        pose.basis=pose.basis.scaled(Vector3.ONE*.896)
        check(pose.is_equal_approx(patches.get_instance_transform(k)),"Pose in layer %d"%k)


func _exercise() -> void:
    var direct:=sample()
    var batch:=sample()
    var atlas:TextureLayered
    var gpu:Compute
    var sent:=0
    var assigned:=0
    if OS.get_cmdline_user_args().has("--compute"):
        gpu=Compute.new()
        batch.set_scatter(true)
        gpu.setup(batch)
        while gpu.state==Compute.State.BUILDING:await process_frame
        check(gpu.state==Compute.State.READY,"No RG8 storage texture")
        if gpu.state!=Compute.State.READY:
            gpu.stop()
            quit(2)
            return
        atlas=gpu.tex
    else:
        atlas=make_cpu(batch)
    var patches:=MultiMesh.new()
    patches.transform_format=MultiMesh.TRANSFORM_3D
    patches.mesh=QuadMesh.new()
    patches.instance_count=batch.page_limit()
    var coats:={}
    var tiles:={}
    var faces:={}
    for step in 214:
        for s:BloodField in [direct,batch]:
            if step<134:
                spill(s,step)
            elif step%6==0:
                for i in 16:
                    var p:=Vector3((i-8)*.896,.08,4.48+.896*((step-134)/6%8))
                    s.emit_stream(p,p,Vector3.DOWN*4.,14.,.14,i+200)
            s.step(DT,2,ALPHA if s==batch else -1.)
        if step%5!=0 and step!=133 and step!=213:continue
        var away:=step%17<12 and step<130
        if away:turn_away(batch)
        else:batch.set_view([],Vector3.ZERO)
        for part in batch.take_coatings():
            var img:=Image.create_from_data(part.width,part.height,false,Image.FORMAT_RG8,part.data)
            var texture:=ImageTexture.create_from_image(img)
            coats[part.shape]=texture
            batch.bind_coating(part.shape,texture.get_rid())
        var count:=tiles.size()
        if gpu:
            var packet:=batch.stream_pages(patches.get_rid())
            if not packet.is_empty():
                count=packet.decode_u32(8)
                assigned+=packet.decode_u32(4)
                sent+=packet.size()
                gpu.execute(packet)
        else:
            count=batch.present_film(atlas.get_rid(),patches.get_rid())
        capture(direct,tiles,faces)
        check(count==tiles.size(),"Slot count")
        await RenderingServer.frame_post_draw
        if step in [65,133,213]:
            check(not away,"Camera sees both direct and batch results")
            verify_layers(atlas,patches,tiles)
            for k in faces:
                check(coats.has(k) and coats[k].get_image().get_data()==faces[k],"Coating %d"%k)
    check(tiles.size()==batch.page_limit() and faces.size()==16,"Stress case populated")
    if gpu:
        check(assigned>batch.page_limit(),"No layer reuse in test")
        batch.set_scatter(false)
        gpu.stop()
        gpu.stop()
        atlas=make_cpu(batch)
        check(batch.present_film(atlas.get_rid(),patches.get_rid())==tiles.size(),"Fallback count")
        await RenderingServer.frame_post_draw
        verify_layers(atlas,patches,tiles)
        for i in 3:
            var transient:=Compute.new()
            transient.setup(batch)
            transient.stop()
            await RenderingServer.frame_post_draw
            check(transient.state==Compute.State.STOPPED,"Restart during setup")
    print("Film array ",checks-failures,"/",checks," tiles ",tiles.size()," objects ",faces.size()," scatter bytes ",sent," layer assignments ",assigned)
    quit(1 if failures>0 else 0)
