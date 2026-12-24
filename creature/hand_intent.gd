extends RefCounted
## A new reach is sampled at contact, never once per frame. Each hand has
## a separate stream so losing a wall doesn't resynchronise the other three.

var rng:=RandomNumberGenerator.new()
var stride:=1.
var tempo:=1.
var distance:=.0
var height:=.0
var arc:=Vector2.ZERO
var roll:=.0
var hesitation:=.0
var grasp_time:=.0
var hunting:=Vector3.ZERO
var flight:=Vector3.ZERO
var delay:=.0
var effort:=.0


func _init(seed_value: int, index: int) -> void:
    rng.seed=seed_value+104729*index
    plan(false,false)
    search()


func plan(hook: bool, pipe: bool) -> void:
    var dart:=rng.randf()<.28
    stride=rng.randf_range(.609,.852) if dart else rng.randf_range(.915,1.234)
    tempo=rng.randf_range(.736,.925) if dart else rng.randf_range(.866,1.173)
    distance=rng.randf_range(-.15,.016) if dart else rng.randf_range(-.053,.168)
    height=rng.randf_range(-.134,.115) if hook else rng.randf_range(-.154,.193)
    arc=Vector2(rng.randf_range(.49,1.32),rng.randf_range(-.121,.082) if hook else rng.randf_range(-.149,.152))
    roll=rng.randf_range(-.39,.472)
    hesitation=rng.randf_range(-.397,.376)
    grasp_time=rng.randf_range(.086,.181)+(.043 if pipe else .0)
    effort=.0


func search() -> void:
    hunting=Vector3(rng.randf_range(-.107,.203),rng.randf_range(-.175,.124),rng.randf_range(-.195,.214))


func spring() -> void:
    flight=Vector3(rng.randf_range(-.163,.118),rng.randf_range(-.193,.12),rng.randf_range(-.243,.239))
    delay=rng.randf_range(.0,.258)
