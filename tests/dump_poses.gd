extends "res://tests/capture.gd"
## Record world skinning matrices for tools/skin_audit.py. No renderer needed.
func _initialize() -> void:
    await process_frame
    var lab:=preload("res://Main.tscn").instantiate()
    root.add_child(lab)
    var hunter=lab.get_node("Hunter")
    var p=lab.get_node("Player")
    var retreat:=OS.get_cmdline_user_args().has("--retreat")
    if not retreat: p.position=Vector3(19,0,7.5)
    if OS.get_cmdline_user_args().has("--reverse"):
        hunter.reset_at(Transform3D(Basis(Vector3.UP,-PI/2.),Vector3(16.48,0.,7.5)))
        p.position=Vector3(0.,0.,-12.5)
    p.enabled=retreat
    var rig=hunter.pose
    DirAccess.make_dir_recursive_absolute("res://.work")
    var filename:="poses.bin"
    for argument in OS.get_cmdline_user_args():
        if argument.begins_with("--record="):
            filename=argument.trim_prefix("--record=").get_file()
    var out:=FileAccess.open("res://.work/"+filename,FileAccess.WRITE)
    if not out:
        push_error("Could not write skin matrices to .work/"+filename)
        lab.free()
        quit(1)
        return
    var names:=PackedStringArray()
    for i in rig.frames.size():
        names.append(rig.skeleton.get_bone_name(i))
    out.store_line(",".join(names))
    var sample:=PackedVector3Array()
    sample.resize(1+rig.frames.size()*4)
    var stride:=1 if OS.get_cmdline_user_args().has("--dense") else 6
    for i in 2050:
        await physics_frame
        if retreat: drive(p,hunter,i/60.)
        if i==0 or (i-1)%stride!=0: continue
        sample[0]=hunter.position
        for j in rig.frames.size():
            var f: Transform3D=rig.frames[j]
            sample[j*4+1]=f.basis.x
            sample[j*4+2]=f.basis.y
            sample[j*4+3]=f.basis.z
            sample[j*4+4]=f.origin
        out.store_buffer(sample.to_byte_array())
    print("Final centre ",hunter.position," contact count ",hunter.contacts.valid_count)
    out.close()
    lab.free()
    quit()
