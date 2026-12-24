extends Node3D
## Contact occlusion on the wet screed is driven by actual articulated
## fingertips. A hand lifted off the floor loses the local shadow.

@export_range(0.,3.,.01) var fixture_multiplier:=1.
@onready var actor: CharacterBody3D=$Hunter
@onready var ground: MultiMeshInstance3D=$Corridor/Surfaces/screed_block
@onready var lights: Node3D=$Corridor/Luminaires
var floor_mat: ShaderMaterial
var points:=PackedVector3Array()
var power:=PackedFloat32Array()
var filament:=PackedFloat32Array()
var age:=.0
var vapour:ShaderMaterial


func _ready() -> void:
    if DisplayServer.get_name()=="headless":
        set_process(false)
        return
    floor_mat=ground.material_override.duplicate()
    ground.material_override=floor_mat
    points.resize(16)
    _floor_vapour()
    for light in lights.get_children():
        light.light_energy*=fixture_multiplier
        power.append(light.light_energy)
        var material: StandardMaterial3D=light.get_node("Bulb").material_override.duplicate()
        light.get_node("Bulb").material_override=material
        filament.append(material.emission_energy_multiplier)


func _floor_vapour() -> void:
    var footprint:=AABB()
    for body in $Corridor/Collision.get_children():
        if not body.name.begins_with("Floor"):continue
        var floor_shape:CollisionShape3D=body.get_node("Shape")
        var size:Vector3=floor_shape.shape.size
        footprint=footprint.merge(AABB(floor_shape.global_position-size*.5,size))
    if not footprint.has_surface():return
    vapour=ShaderMaterial.new()
    vapour.shader=preload("res://shaders/drift.gdshader")
    vapour.set_shader_parameter("field",load("res://combat/effects/Vorticity.res"))
    var mist:=FogVolume.new()
    mist.name="GroundMist"
    mist.shape=RenderingServer.FOG_VOLUME_SHAPE_BOX
    mist.size=Vector3(footprint.size.x+1.,2.,footprint.size.z+1.)
    mist.position=Vector3(footprint.get_center().x,.79,footprint.get_center().z)
    mist.material=vapour
    add_child(mist)


func _process(dt: float) -> void:
    age+=dt
    if not actor.contacts.initialized: return
    if vapour:
        vapour.set_shader_parameter("hull",actor.global_position)
        vapour.set_shader_parameter("velocity",actor.motor.velocity)
    for i in 2:
        var a=actor.contacts.arms[i]
        var away:=Vector3(0.,100.,0.)
        points[i*8]=away if a.missing else a.points[-1]+a.orientation*Vector3(0.,-.25,.216)
        for k in a.fingers.size():
            points[i*8+k+1]=away if a.fingers[k].missing else a.fingers[k].tip
    floor_mat.set_shader_parameter("grips",points)
    floor_mat.set_shader_parameter("hull",actor.global_position)
    _flicker()


func _flicker() -> void:
    for j in power.size():
        var phase:=j*1.72+age
        var dip:=pow(maxf(.0,sin(phase*1.017)*cos(phase*2.83)),16.)
        var intensity: float=1.+.017*sin(phase*17.71)-dip*(.17+.13*sin(phase*31.12))
        var light: OmniLight3D=lights.get_child(j)
        light.light_energy=power[j]*intensity
        light.get_node("Bulb").material_override.emission_energy_multiplier=filament[j]*intensity
