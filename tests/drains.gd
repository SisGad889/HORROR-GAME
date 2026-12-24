extends SceneTree
## Inspect the real rendered voids between the crossbars. The beam and the
## wet floor remain active. Run with Forward+ -- --test --stills NAME.
const MAIN=preload("res://Main.tscn")
const SHIFT=preload("res://level/Shift.tscn")
const PITS=[Vector3(-.69,0,-12.1),Vector3(.65,0,5.3),Vector3(15.,0,8.18)]
var lab:Node3D
var player:CharacterBody3D
var camera:Camera3D
var out:String
var bad:=0
var checks:=0


func check(ok:bool,what:String) -> void:
    checks+=1
    if ok:return
    bad+=1
    push_error(what)


func sample(im:Image,point:Vector3) -> float:
    var px:=Vector2i(camera.unproject_position(point)*Vector2(im.get_size())/root.get_visible_rect().size)
    if not Rect2i(1,1,im.get_width()-2,im.get_height()-2).has_point(px):
        return -1.
    var total:=.0
    for x in range(-1,2):
        for y in range(-1,2):
            total+=im.get_pixel(px.x+x,px.y+y).get_luminance()
    return total*255./9.


func view(label:String,focus:Vector3,axis:Vector3,stride:float,pit:=false,pitch:=-1.42) -> void:
    var height:=.935 if pitch< -1. else 1.25
    var back:=Vector3.BACK if pit else axis
    # Keep the lamp reflection off the sampled tines on square covers.
    if pit:back=back.rotated(Vector3.UP,.489)
    var eye:=focus+back*height/tan(-pitch)
    player.position=Vector3(eye.x,.002,eye.z)
    player.rotation.y=atan2(back.x,back.z)
    camera.position=Vector3(.0,height,.0)
    camera.rotation=Vector3(pitch,.0,.0)
    player.reset_physics_interpolation()
    for i in 27:await physics_frame
    await RenderingServer.frame_post_draw
    var im:=root.get_texture().get_image()
    check(im.save_png(out+label+".png")==OK,label+" capture")
    var voids:=PackedFloat32Array()
    var bars:=PackedFloat32Array()
    for i in range(-4,5):
        for j in range(-1,2):
            var point:=focus+axis*stride*i+axis.cross(Vector3.UP)*j*(.033 if not pit else .069)
            var slot:=sample(im,point+Vector3.UP*(.032 if pit else .011))
            var bar:=sample(im,point+Vector3.UP*(.038 if pit else .0185)+axis*stride*.5)
            if slot<.0 or bar<.0:continue
            bars.append(bar)
            voids.append(slot)
    bars.sort()
    voids.sort()
    check(voids.size()>=21,label+" framing")
    if voids.is_empty():return
    var mid:=floori(voids.size()*.5)
    print("SLOTS ",label," void median %.2f p90 %.2f iron %.2f"%[voids[mid],voids[floori(voids.size()*.9)],bars[mid]])
    check(voids[mid]<14.5 and voids[floori(voids.size()*.9)]<21.,label+" backfilled")
    check(bars[mid]-voids[mid]>5.,label+" iron lost")


func _initialize() -> void:
    await process_frame
    var args:=OS.get_cmdline_user_args()
    if DisplayServer.get_name()=="headless" or not args.has("--stills") or not args.has("--test"):
        push_error("Use Forward+ -- --test --stills NAME")
        quit(1)
        return
    out="res://.work/look/"+args[args.find("--stills")+1]+"/"
    DirAccess.make_dir_recursive_absolute(out)
    var chapter:=args.has("--shift")
    lab=(SHIFT if chapter else MAIN).instantiate()
    root.add_child(lab)
    player=lab.get_node("Player")
    camera=player.camera
    lab.get_node("Hunter").set_physics_process(false)
    # The nest occupies the north cover before the shutter opens.
    lab.get_node("Hunter").visible=false
    player.enabled=false
    player.set_lamp(true)
    var length:=22.016
    var stride:=length/roundi(length/.078)
    var pos:=Vector3(0,0,-14.4+180*stride)
    await view("channel",pos,Vector3.BACK,stride)
    await view("oblique",pos,Vector3.BACK,stride,false,-.715)
    length=(22. if chapter else 20.)-.121
    stride=length/roundi(length/.078)
    await view("return",Vector3(.121+64*stride,0,7.5),Vector3.RIGHT,stride)
    for i in PITS.size():
        await view("pit%d"%i,PITS[i]+Vector3.RIGHT*.02,Vector3.RIGHT,.04,true)
    await lab.get_node("Acoustics").stop_and_drain()
    await process_frame
    await RenderingServer.frame_post_draw
    lab.queue_free()
    for i in 3:await process_frame
    print("DRAINS ",checks-bad,"/",checks)
    quit(1 if bad else 0)
