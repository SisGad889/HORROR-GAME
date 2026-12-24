extends SceneTree
## The headless renderer normally skips Saliva._process. Exercise both
## sides of a fracture and the raw instance rows without a video device.
const Query:=preload("res://creature/solid_queries.gd")
var batch:=SalivaFilaments.new()
var checks:=0
var failures:=0


func check(ok:bool,what:String) -> void:
    checks+=1
    if not ok:failures+=1
    print(("PASS " if ok else "FAIL ")+what)


func _initialize() -> void:
    var a:=PackedVector3Array()
    var b:=PackedVector3Array()
    for i in 11:
        a.append(Vector3(.011*sin(.7*i),.52-.04*i,-.135))
        b.append(a[-1]+Vector3(.003,.004,.003*cos(i)))
    var before:=hash([a,b])
    var begin:=b[0]+Vector3.RIGHT*.013
    var end:=b[-1]+Vector3.DOWN*.019
    var solved:=batch.solve(b,a,begin,end,true,.041,4,Vector3(1.,-.7,3.),.97,.946,1./60.,.356,.032)
    check(solved[0][0]==begin and solved[0][-1]==end,"Both moving anchors stay attached")
    check(solved[1].slice(1,10)==b.slice(1,10) and before==hash([a,b]),"Verlet history and retained arrays")
    var loose:=batch.solve(b,a,begin,end,false,.041,4,Vector3(1.,-.7,3.),.97,.946,1./60.,.356,.032)
    check(loose[0][0]==begin and loose[0][-1]!=end and loose[1][-1]==b[-1],"Loose tip keeps its velocity")

    var profile:=PackedVector2Array()
    for j in 7:profile.append(Vector2.from_angle(j*TAU/6.))
    var mesh:=ArrayMesh.new()
    var film:=ShaderMaterial.new()
    var intact:=batch.strand(a,b,.37,-1,profile,.003,.95,.8)
    var split:=batch.strand(b,solved[0],.49,4,profile,.003,.95,.6)
    check(intact[3]==a[3].lerp(b[3],.37) and split[5]==b[5].lerp(solved[0][5],.49),"Interpolation uses the active physics interval")
    batch.publish(mesh,film)
    check(mesh.get_surface_count()==1 and mesh.surface_get_material(0)==film,"One draw surface per mouth")
    var data:=mesh.surface_get_arrays(0)
    var points:PackedVector3Array=data[Mesh.ARRAY_VERTEX]
    var normals:PackedVector3Array=data[Mesh.ARRAY_NORMAL]
    var indices:PackedInt32Array=data[Mesh.ARRAY_INDEX]
    var offset:=0
    var ring:=0
    var valid:=true
    for shape in [[intact,0,10],[split,0,4],[split,5,10]]:
        if offset:
            valid=valid and indices[offset]==indices[offset-1] and indices[offset+1]==indices[offset+2]
            offset+=2
        for i in range(shape[1],shape[2]+1):
            for j in 7:
                var index:=ring*7+j
                var delta:Vector3=points[index]-shape[0][i]
                valid=valid and delta.length()<.008 and delta.normalized().dot(normals[index])>.9999
                if i==shape[1]:continue
                valid=valid and indices[offset]==index-7 and indices[offset+1]==index
                offset+=2
            ring+=1
    check(valid and offset==indices.size() and ring*7==points.size(),"All strip vertices, normals and indices, no triangles spanning a fracture")
    batch.publish(mesh,film)
    check(mesh.get_surface_count()==0,"No leftover geometry after the final thread breaks")

    var expected:=PackedFloat32Array()
    for dir in [Vector3.ZERO,Vector3.UP,Vector3(.6,-.13,.91)]:
        var xf:=Query.along(dir)
        xf.x*=.023
        xf.y*=.023*2.7
        xf.z*=.023
        var mid:=Vector3(.1,.2,.3)
        var flying:bool=dir!=Vector3.ZERO
        batch.bead(mid,dir,.023,2.7,flying)
        expected.append_array(PackedFloat32Array([
            xf.x.x,xf.y.x,xf.z.x,mid.x,xf.x.y,xf.y.y,xf.z.y,mid.y,
            xf.x.z,xf.y.z,xf.z.z,mid.z,float(flying),0.,0.,0.]))
    check(batch.bead_buffer()==expected,"Beads keep all transform rows and the airborne flag")
    check(batch.bead_buffer().is_empty(),"No stale instances on an empty frame")

    await physics_frame
    var space:=root.world_3d.direct_space_state
    var ray:=PhysicsRayQueryParameters3D.new()
    var drops:Array[SalivaDrop]=[]
    var start:=Vector3(.1,2.,-.3)
    var speed:=Vector3(1.,.82,-.6)
    for mist in [false,true]:
        var bead:=SalivaDrop.new()
        bead.launch(start,speed,.004,mist)
        drops.append(bead)
    var dt:=1./60.
    batch.advance(drops,space,ray,dt,Callable())
    var free:=speed+Vector3.DOWN*9.81*dt
    var drag:=speed/(1.+.00034/.004*speed.length()*dt)+Vector3.DOWN*9.81*dt
    check(drops.size()==2 and drops[0].velocity==free and drops[1].velocity==drag and
            drops[1].p==start+drag*dt and drops[0].age==dt,"Exact spray drag and free fall in one batch")
    batch.spray(drops,dt*.35,1.14)
    var rows:=batch.bead_buffer()
    check(rows.size()==32 and rows[12]==1. and rows[28]==1. and
            Vector3(rows[19],rows[23],rows[27])==drops[1].p-drag*(dt*.35),"Interpolated spray remains in emission order")
    batch.advance(drops,space,ray,1.84,Callable())
    check(drops.is_empty(),"Expiry retires every adjacent droplet")
    print("SALIVA BATCH checks=%d failures=%d"%[checks,failures])
    quit(1 if failures>0 else 0)
