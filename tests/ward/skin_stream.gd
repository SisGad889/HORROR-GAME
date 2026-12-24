extends SceneTree
## Only the test reads from the GPU. Compare every texel after groups of
## physics ticks, including a new through hit and a device restart.
const Compute=preload("res://combat/skin_compute.gd")
const Anatomy=preload("res://combat/geometry/skin_map.gd")
const Pose=preload("res://creature/pose.gd")
const MODEL=preload("res://assets/creature/Crawler.glb")
const DT:=1./60.
const WRIST:=[Vector3(-1.363912,.58393,.848445),Vector3(-.508979,.720695,.47068),Vector3(-.84938,-.509198,-.138821)]
class Actor extends CharacterBody3D:
    var skeleton:Skeleton3D
    var pose:Pose

var checks:=0
var failures:=0
var direct:=WoundMesh.new()
var staged:=WoundMesh.new()
var gpu:Compute


func _initialize() -> void:
    _exercise.call_deferred()


func check(valid:bool,what:String) -> void:
    checks+=1
    if not valid:
        failures+=1
        push_error(what)


func start_gpu() -> bool:
    gpu=Compute.new()
    gpu.setup(staged.map_size())
    while gpu.state==Compute.State.BUILDING:await process_frame
    if gpu.state==Compute.State.READY:return true
    gpu.stop()
    push_error("No R8 storage texture")
    quit(2)
    return false


func _exercise() -> void:
    var actor:=Actor.new()
    actor.visible=false
    var crawler:=MODEL.instantiate()
    actor.add_child(crawler)
    root.add_child(actor)
    actor.skeleton=crawler.get_node("Skeleton3D")
    actor.pose=Pose.new(actor.skeleton)
    var neutral:=actor.pose.frames
    if RenderingServer.get_rendering_device() and not await start_gpu():return
    var target:=Vector3(.32,1.71,2.4)
    var outlets:=PackedInt32Array()
    for wm:WoundMesh in [direct,staged]:
        check(Anatomy.bind_surface(actor,actor.skeleton.get_node("Dermis"),wm),"Bind skin")
        if wm==staged:wm.begin_stain_stream()
        var opening:=wm.strike(neutral,target,Vector3.FORWARD,3.8,0,1.,Vector3.RIGHT)
        check(not opening.is_empty(),"Initial wound")
        outlets.append(opening.anchor)
    var reference:=PackedByteArray()
    var mirror:=PackedByteArray()
    mirror.resize(staged.map_size()*staged.map_size())
    var wrist:={}
    var sent:=0
    var full:=0
    var high:=0
    for tick in 96:
        var signature:=0
        for i in 2:
            var wm:=direct if i==0 else staged
            if tick==19:
                wrist=wm.strike(neutral,WRIST[0]+WRIST[1]*.01,-WRIST[1],.71,0,1.,WRIST[2])
                check(wrist.get("through",false),"Wrist through hit")
            if tick<78:
                wm.feed(outlets[i],18.+sin(tick*.41)*1.25,.079,Vector3(.37,.1,.56))
                if wrist:
                    wm.feed(wrist.anchor,18.,.079,Vector3(.37,.1,.56))
                    wm.feed(wrist.exit,10.8,.062,Vector3(-.34,-.03,-.47))
            var next:=hash([wm.bleed(neutral,DT),wm.take_runoff(),wm.wash_eyes(Vector3.DOWN,.4*sin(.27*tick),DT)])
            if i==0:signature=next
            else:check(next==signature,"Different runoff at %d"%tick)
        if tick>48 and tick%4!=3:continue
        var atlas:=direct.take_stain()
        if not atlas.is_empty():
            full+=atlas.size()
            reference=atlas
        var packet:=staged.stain_writes()
        if not packet.is_empty():
            sent+=packet.size()
            high=maxi(high,packet.size())
            check(packet.size()==4+4*packet.decode_u32(0),"Packet bounds")
            if gpu:gpu.execute(packet)
            for k in range(4,packet.size(),4):
                var word:=packet.decode_u32(k)
                var j:=word&0x00ffffff
                if mirror[j]==word>>24:check(false,"Duplicate or unchanged pixel")
                mirror[j]=word>>24
        check(staged.stain_writes().is_empty(),"No idle packet")
        if reference.is_empty():continue
        check(mirror==reference,"CPU mirror %d"%tick)
        if tick%8==7:
            if gpu:
                await RenderingServer.frame_post_draw
                check(gpu.tex.get_image().get_data()==reference,"GPU image %d"%tick)
            check(staged.stain_snapshot()==reference,"CPU fallback after submission %d"%tick)
        if tick==55:
            if gpu:
                gpu.stop()
                if not await start_gpu():return
            mirror.fill(0)
            staged.begin_stain_stream()
    check(sent>0 and sent<full,"Sparse stream")
    if gpu:
        gpu.stop()
        gpu.stop()
        for i in 3:
            var scratch:=Compute.new()
            scratch.setup(staged.map_size())
            scratch.stop()
            await RenderingServer.frame_post_draw
            check(scratch.state==Compute.State.STOPPED,"Restart during setup")
    actor.free()
    print("SKIN STREAM ",checks-failures,"/",checks," sent ",sent," full ",full," max ",high)
    quit(1 if failures>0 else 0)
