extends RefCounted
## Coordinates in metres. +Z is south, +X is east. Widths are masonry
## openings, before adding the steel door frames. A lintel high enough
## for the player is not necessarily a route for the creature.

const SPAWN:=Vector3(-12.98,.017,8.05)
const SPAWN_YAW:=-.27
const NEST:=Vector3(-.14,.005,-10.51)
const HALL:=Vector3(10.61,.0,-1.92)
const GATE:=Vector3(-1.96,0.,2.52)
const CRAWL:=Vector3(-1.96,0.,7.53)
const LIFT:=Vector3(22.1,0.,7.5)
const BOOTH:=Vector3(12.05,.0,-12.1)
const BREAKER:=Vector3(21.996,.0,-1.77)
const LIFT_WIDTH:=1.97
const GATE_WIDTH:=2.46
const CRAWL_WIDTH:=1.32
const HALL_HEIGHT:=4.84
const ACCESS_HEIGHT:=2.42
const NORMAL_HEIGHT:=2.19
const CRAWL_HEIGHT:=1.31
const PLAYER_MAX_HEALTH:=100
const PATROL:=[
    Vector3(.0,.0,-2.62), Vector3(3.86,.0,-6.76),
    Vector3(10.6,.0,-6.85), Vector3(18.64,.0,-6.03),
    Vector3(19.51,.0,2.95), Vector3(18.94,.0,7.53),
    Vector3(10.66,.0,3.54), Vector3(3.89,.0,3.48),
    Vector3(.11,.0,7.36), Vector3(-5.45,.0,2.52),
    Vector3(-13.67,.0,2.46), Vector3(.08,.0,-10.15)]
const PUMPS:=[Vector3(7.11,.0,-4.88),Vector3(14.13,.0,1.14)]
const TANKS:=[Vector3(7.11,.0,1.14),Vector3(14.13,.0,-4.88)]
const ROOMS:=[
    [Rect2(-16.,4.1,5.45,5.31), "01   Раздевалка"],
    [Rect2(-16.,-5.3,6.5,6.24), "02   Пост дежурного"],
    [Rect2(-10.55,4.1,8.6,5.31), "03   Кладовая"],
    [Rect2(-9.5,-5.3,7.55,6.24), "04   Медпункт"],
    [Rect2(-16.,.94,14.05,3.16), "Б-2   Бытовой блок"],
    [Rect2(-1.95,-5.96,3.91,11.50), "05   Переход"],
    [Rect2(-1.95,-14.5,3.91,8.54), "07   Коллектор"],
    [Rect2(1.96,-9.46,20.18,15.), "06   Насосный зал"],
    [Rect2(1.96,-14.5,7.44,5.04), "07   Коллектор"],
    [Rect2(9.4,-14.5,5.7,5.04), "08   Диспетчерская"],
    [Rect2(15.10,-14.5,7.,5.04), "09   Электроцех"],
    [Rect2(-1.95,5.54,16.75,3.94), "05   Сливная галерея"],
    [Rect2(14.80,5.54,7.30,3.94), "10   Грузовая площадка"],
    [Rect2(22.1,5.54,4.,3.94), "10   Грузовой лифт"]]

static func room(at:Vector3) -> String:
    for zone:Array in ROOMS:
        if zone[0].has_point(Vector2(at.x,at.z)):return zone[1]
    return "Б-2   Водоотлив"

static func facing(degrees:float) -> Basis:
    return Basis(Vector3.UP,deg_to_rad(degrees))

static func point(x:float,z:float,y:=.0) -> Vector3:
    return Vector3(x,y,z)


## Every loose item is on a solid top surface. The last field rotates it
## to face the approach, with a little variation for disturbed objects.
const SUPPLIES:=[
    [&"pistol_ammo", 7, Vector3(-11.104,.815,6.12),-107.],
    [&"pistol",12,Vector3(-12.844,.815,-2.083),2.],
    [&"keycard",1,Vector3(-12.376,.815,-2.186),-16.],
    [&"pistol_ammo",10,Vector3(-15.409,.915,-.623),113.],
    [&"pistol_ammo",6,Vector3(-10.052,.815,-1.47),-64.],
    [&"medkit",1,Vector3(-5.641,.915,-2.677),26.],
    [&"medkit",1,Vector3(-3.578,.815,-4.788),-19.],
    [&"pistol_ammo",9,Vector3(-8.537,.815,8.817),157.],
    [&"revolver_ammo",4,Vector3(-8.216,.815,8.734),183.],
    [&"pistol_ammo",6,Vector3(-3.914,.915,4.622),-20.],
    [&"revolver_ammo",4,Vector3(7.668,.815,-13.859),11.],
    [&"medkit",1,Vector3(4.213,.915,-13.962),7.],
    [&"pistol_ammo",9,Vector3(2.612,.915,.341),67.],
    [&"revolver",6,Vector3(11.62,.815,-13.702),-11.],
    [&"revolver_ammo",5,Vector3(12.014,.815,-13.839),18.],
    [&"medkit",1,Vector3(14.513,.915,-10.972),-97.],
    [&"fuse",1,Vector3(18.868,.815,-13.71),6.],
    [&"pistol_ammo",7,Vector3(16.394,.915,-10.103),175.],
    [&"revolver_ammo",4,Vector3(21.398,.815,-11.273),-108.],
    [&"pistol_ammo",9,Vector3(21.498,.915,3.717),-89.],
    [&"medkit",1,Vector3(16.27,.915,8.813),162.],
    [&"revolver_ammo",4,Vector3(16.643,.915,8.901),166.]]

