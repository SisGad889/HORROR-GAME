extends RefCounted
## Surface constraints on the weighted shoulder seam. Jolt supplies contact
## normals for the predicted skin. Distribute each correction to the same
## particles that skin the sample, with gradient w_i*n and its lumped mass.

const Pose=preload("res://creature/pose.gd")
const Query=preload("res://creature/solid_queries.gd")
const MARGIN:=.079

class Anchor:
    var indices:=PackedInt32Array()
    var bones:=PackedInt32Array()
    var offsets:=PackedVector3Array()
    var weights:=PackedFloat32Array()
    var denominator:=.0
    var normal:=Vector3.ZERO
    var lower:=.0
    var reacting:=false

var samples:Array[Anchor]=[]
var contacts:Array[Anchor]=[]
var engaged:=0
var lattice:TissueLattice

func bind(pose: Pose,inverse_mass: PackedFloat32Array,solver:TissueLattice) -> void:
    samples.clear()
    lattice=solver
    for data in Pose.SPEC.data.shoulder:
        var anchor:=Anchor.new()
        var p:=Vector3(data[0][0],data[0][1],data[0][2])
        for k in 4:
            var w: float=data[2][k]
            if w<=.00001:continue
            var id:=pose.ids[StringName(data[1][k])]
            var idx:=pose.tissue.find(id)
            anchor.indices.append(idx)
            anchor.weights.append(w)
            anchor.bones.append(pose.parents[id] if idx>=0 else id)
            anchor.offsets.append(p-pose.rest[id] if idx>=0 else p)
            if idx>=0:anchor.denominator+=w*w*inverse_mass[idx]
        assert(anchor.denominator>.000001)
        if not lattice.bind_shoulder(anchor.indices,anchor.bones,anchor.offsets,anchor.weights,anchor.denominator):
            push_error("Invalid shoulder attachment")
            return
        samples.append(anchor)


func query(pose: Pose,solid: Query,points: PackedVector3Array,velocity: PackedVector3Array,dt: float,clearance: float) -> void:
    contacts.clear()
    engaged=0
    var hits:=lattice.shoulder_contacts(solid.space,pose.frames,points,velocity,dt,MARGIN,clearance)
    for i in range(0,hits.size(),3):
        var a:=samples[hits[i]]
        a.normal=hits[i+1]
        a.lower=hits[i+2]
        a.reacting=false
        contacts.append(a)


func finish(reacting:PackedByteArray) -> void:
    for i in contacts.size():
        contacts[i].reacting=reacting[i]!=0
        engaged+=reacting[i]
