extends RefCounted
## A short cohesive blood filament joins the outlet to the torn edge.
## The bridge shears under tension. After that its drops join BloodField.

const LIMIT:=32
const LINKS:=9
const SOURCE:=(1<<20)+381000

class Filament:
    var body:RigidBody3D
    var lip:Vector3
    var last:Vector3
    var from:Vector3
    var start:Vector3
    var source:int
    var anchor:int
    var width:float
    var strain:float
    var age:=.0
    var parted:=false

var fibers:Array[Filament]=[]
var lattice:=MultiMesh.new()
var visible:=false
var blood:Node3D
var count:=0
var broken:=0
var drops:=.0
var link_count:=0


func setup(host:Node3D,liquid:Node3D,graphics:bool) -> void:
    blood=liquid
    visible=graphics
    if not visible:return
    var group:=MultiMeshInstance3D.new()
    group.name="Capillary"
    var filament:=CylinderMesh.new()
    filament.height=1.
    filament.top_radius=.93
    filament.bottom_radius=1.
    filament.radial_segments=7
    filament.rings=0
    filament.cap_bottom=false
    filament.cap_top=false
    var material:=StandardMaterial3D.new()
    material.albedo_color=Color("48000a")
    material.roughness=.147
    material.clearcoat_enabled=true
    material.clearcoat=.634
    material.clearcoat_roughness=.11
    material.cull_mode=BaseMaterial3D.CULL_DISABLED
    filament.material=material
    lattice.transform_format=MultiMesh.TRANSFORM_3D
    lattice.mesh=filament
    lattice.instance_count=LIMIT*LINKS
    lattice.visible_instance_count=0
    group.multimesh=lattice
    group.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    group.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
    host.add_child(group)
    group.top_level=true


func attach(body:RigidBody3D,pos:Vector3,xf:Transform3D,index:int,width:float) -> void:
    if fibers.size()>=LIMIT:fibers.pop_front()
    var fiber:=Filament.new()
    fiber.body=body
    fiber.lip=body.to_local(pos)
    fiber.last=pos
    fiber.start=xf.affine_inverse()*pos
    fiber.from=pos
    fiber.anchor=index
    fiber.width=clampf(width*.076,.0029,.0086)
    fiber.strain=clampf(.164+3.83*width,.183,.621)
    fiber.source=SOURCE+count*5
    count+=1
    fibers.append(fiber)


func _bridge(a:Vector3,b:Vector3,r:float) -> void:
    var line:=b-a
    if line.length_squared()<.0000001:return
    var y:=line.normalized()
    var z:=y.cross(Vector3.UP if absf(y.y)<.934 else Vector3.RIGHT).normalized()
    var x:=y.cross(z)
    lattice.set_instance_transform(link_count,Transform3D(Basis(x*r,line,z*r),(a+b)*.5))
    link_count+=1


func step(dt:float,frames:Array) -> void:
    link_count=0
    for i in range(fibers.size()-1,-1,-1):
        var fiber:=fibers[i]
        if not is_instance_valid(fiber.body) or fiber.body.is_queued_for_deletion() or fiber.age>.492:
            fibers.remove_at(i)
            continue
        fiber.age+=dt
        var now:Vector3=fiber.body.to_global(fiber.lip)
        var velocity:Vector3=((now-fiber.last)/dt).limit_length(11.)
        if not fiber.parted:
            var xf:Transform3D=frames[fiber.anchor]
            var mouth:=xf*fiber.start
            var length:=mouth.distance_to(now)
            var pull:=length/fiber.strain
            if pull>1. or fiber.age>.136 or fiber.body.sleeping:
                fiber.parted=true
                broken+=1
                for j in 6:
                    var t:float=(j+.37)/6.
                    var p:=mouth.lerp(now,t)+Vector3.DOWN*.028*sin(t*PI)
                    var ml:=fiber.width*(204.+453.*sin(t*PI))
                    var velocity_at_break:Vector3=velocity*t+((mouth-fiber.from)/dt).limit_length(4.)*(1.-t)
                    blood.emit_jet(p,p,velocity_at_break*.66,ml,.048,-1)
                    drops+=ml
            elif visible:
                var a:=mouth
                for j in LINKS:
                    var t:float=(j+1.)/LINKS
                    var r:=fiber.width*(1.-.6*pull)*(.51+absf(t-.5))*(.89+.31*cos(14.*t+float(fiber.source%31)))
                    var b:=mouth.lerp(now,t)
                    b.y-=minf(.046,4.9*fiber.age*fiber.age)*sin(t*PI)*(1.-pull*.57)
                    _bridge(a,b,r)
                    a=b
            fiber.from=mouth
        if velocity.length_squared()>.14 and fiber.age>.039:
            var pressure:=1.-smoothstep(.072,.435,fiber.age)
            var volume:=dt*pressure*fiber.width*21370.
            if volume>.09:
                blood.emit_jet(fiber.last,now,velocity*.617+Vector3.DOWN*.12,volume,.073,fiber.source)
                drops+=volume
        fiber.last=now
    if visible:lattice.visible_instance_count=link_count

