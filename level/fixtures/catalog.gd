extends RefCounted
## Fixed props in metres. The pivot is the floor centre and +Z is the front.
## One shared ArrayMesh resource per kind. Placement and collision belong to the level.
const SIZES := {
    &"lockers":Vector3(1.14,1.94,.53), &"bench":Vector3(1.54,.45,.4),
    &"desk":Vector3(1.48,.81,.72), &"chair":Vector3(.48,.86,.53),
    &"shelf":Vector3(1.42,2.01,.48), &"cart":Vector3(.94,.91,.51),
    &"gurney":Vector3(.78,1.07,2.08), &"sink":Vector3(.74,1.12,.55),
    &"console":Vector3(1.68,1.42,.74), &"motor":Vector3(2.45,1.32,1.17),
    &"tank":Vector3(1.45,2.41,1.45), &"radio":Vector3(.41,.25,.25),
    &"files":Vector3(.53,.124,.39), &"crates":Vector3(.90,.74,.59),
    &"screen":Vector3(1.66,1.825,.48), &"iv":Vector3(.495,1.982,.495),
    &"forms":Vector3(.673,.024,.481), &"rack":Vector3(1.42,2.01,.48)
}


static func create(kind:StringName) -> Node3D:
    if not SIZES.has(kind):
        push_error("Unknown fixture %s"%kind)
        return null
    var asset:=load("res://level/fixtures/%s.res"%kind) as ArrayMesh
    if not asset:
        return null
    var item:=MeshInstance3D.new()
    item.name=kind
    item.mesh=asset
    return item
