extends "res://combat/breach.gd"
## Movable panels and their own fracture threshold replace the straight
## gallery's single breakaway wall in this chapter.
func _ready() -> void:
    enabled_here=false
    set_physics_process(false)

