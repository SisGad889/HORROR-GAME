extends Node
## Damage to the face enables the recurrent retching reflex. A bullet may
## cross three surfaces, so it is counted at resolution, once per shot.
signal unlocked
var face_hits:=0
@onready var actor:CharacterBody3D=$"../Hunter"
var active:=true
@onready var mood:Node=$"../Hunter/Frenzy"


static func facial(hit:Dictionary) -> bool:
    var area:int=hit.zone
    if area in [3,50,51,60,61] or (area>=100 and area<135):return true
    if area!=1 and area!=2:return false
    # The unposed skin position follows the painted surface, independently
    # of skull rotation. The cranium behind the ears and the nape do not count.
    var p:Vector3=hit.rest
    return p.z>.813 and p.y>.516 and p.y<2.125 and absf(p.x-.02)<.668


func _ready() -> void:
    reset()
    $"../Ballistics".resolved.connect(_projectile)
    $"../Trauma".injured.connect(_edge)


func reset() -> void:
    active=true
    face_hits=0
    mood.spit_enabled=false
    actor.rage.reset()


func _projectile(result:Dictionary) -> void:
    for hit:Dictionary in result.wounds:
        if facial(hit):
            _wound()
            return


func _edge(hit:Dictionary) -> void:
    if hit.method!=0 and facial(hit):_wound()


func _wound() -> void:
    if not active or actor.dead or actor.injuries.jaw_missing:return
    face_hits+=1
    if face_hits!=2:return
    actor.rage.armed=true
    mood.spit_enabled=true
    mood.next_spit=mood.clock+mood.random.randf_range(.283,.723)
    unlocked.emit()

