extends RefCounted
## Physical loss follows the topology of Dermis. One point mask also
## covers partial wounds which leave every whole limb connected.
const Arm=preload("res://creature/limb.gd")

var head_missing:=false
var jaw_missing:=false
var samples_removed:=0


func apply(actor:CharacterBody3D,hit:Dictionary,direction:Vector3) -> void:
    if actor.debris:
        var contact=actor.debris.contact
        var n:int=contact.cloud.retain_surface(hit.live)
        if n>=0:
            samples_removed+=contact.sample_count-n
            contact.sample_count=n
    var loss:Dictionary=hit.loss
    actor.behavior.lost_eyes|=int(loss.eyes)
    for arm:Arm in actor.contacts.arms:
        var i:=arm.id
        var palm:bool=(loss.palms&(1<<i))!=0
        arm.remaining_links=loss.links[i]
        for j in arm.fingers.size():
            if palm or (loss.digits[i]&(1<<j)):
                var finger:=arm.fingers[j]
                finger.missing=true
                finger.surface=false
                finger.locked=false
        if palm and not arm.missing:
            if actor.assault.reaching==arm:
                actor.assault.reaching=null
                actor.assault.drive=.0
                actor.assault.cutting=false
                actor.assault.tracked.clear()
                actor.assault.hammer.reset()
                actor.contacts.allow_cross_step=false
            actor.assault._free(arm,Arm.Phase.SEARCH)
            arm.missing=true
            arm.load=.0
            arm.force=Vector3.ZERO
            arm.grip=.0
    if loss.palms:
        actor.ik.trim_colliders(actor.contacts.arms)
    if loss.jaw and not jaw_missing:
        jaw_missing=true
        actor.get_node("Mandible").set_deferred("disabled",true)
        actor.behavior.can_bite=false
        actor.rush.reset()
        actor.rush.enabled=false
        actor.frenzy.spit_enabled=false
        actor.saliva.release_threads()
        actor.blood.close_mouth()
    if loss.head and not head_missing:
        head_missing=true
        actor.get_node("Cranium").set_deferred("disabled",true)
        actor.frenzy.enabled=false
        actor.assault.enabled=false
        actor.die(direction,hit.energy>1.3)
