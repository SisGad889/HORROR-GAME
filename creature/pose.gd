extends RefCounted
## Each frame maps positions in the neutral GLB to world space. Convert the
## entire hierarchy to local Skeleton3D poses once after all solvers finish.

const SPEC = preload("res://assets/creature/anatomy.json")
static var size:float = SPEC.data.size
var skeleton: Skeleton3D
var local_pose:=RigTransforms.new()
var submitted:=0
var rest := PackedVector3Array()
var parents := PackedInt32Array()
var frames: Array[Transform3D] = []
var ids: Dictionary[StringName, int] = {}
var root_frame := Transform3D.IDENTITY
var spine := PackedInt32Array()
var tissue := PackedInt32Array()


func _init(sk: Skeleton3D) -> void:
    skeleton = sk
    for i in sk.get_bone_count():
        ids[sk.get_bone_name(i)] = i
        rest.append(sk.get_bone_global_rest(i).origin)
        parents.append(sk.get_bone_parent(i))
        frames.append(sk.global_transform)
    for i in 7:
        spine.append(ids["Spine%d"%i])
    for i in SPEC.data.soft.size():
        tissue.append(ids["Tissue%d"%i])


func unwind(j:int,axis:Vector3,wanted:Basis,step:float) -> Basis:
    return DigitChains.unwind(frames[j].basis,axis,wanted,step)


func set_frame(j: int, point: Vector3, basis: Basis) -> void:
    frames[j] = Transform3D(basis, point-basis*rest[j])


func offset(j: int, rotation := Basis.IDENTITY, translation := Vector3.ZERO) -> void:
    var inherited := frames[parents[j]]
    set_frame(j, inherited * (rest[j]+translation), inherited.basis*rotation)


func joint(j: int) -> Vector3:
    return frames[j]*rest[j]


func submit() -> void:
    submitted=local_pose.submit(skeleton,root_frame,frames,rest,parents)
