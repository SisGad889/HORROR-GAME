extends "res://scene/debris.gd"
## All of these can be nudged, carried by a palm or crushed into the path.
func _layout() -> void:
    _plank("Footboard",Vector3(-48.82,.60,37.18),-.31,Vector3(.699,.026,.13))
    _stone("Chip",Vector3(-43.26,0.,30.44))
    _drum("Wash",Vector3(-36.386,0.,25.86),Color("46564a"),-.9)
    _plank("Stringer",Vector3(-31.71,.0,18.48),-.16,Vector3(1.38,.034,.162))
    _plank("BrokenSlat",Vector3(-4.81,.0,6.65),-.52,Vector3(.804,.047,.123))
    _drum("Riser",Vector3(23.686,.0,-10.60),Color("633b29"),.41)
    _plank("Backing",Vector3(35.81,0.,-15.31),-.28,Vector3(1.093,.037,.119))
    _stone("Brick",Vector3(38.56,.0,-10.51))
    _plank("Plinth",Vector3(49.21,.0,-5.84),.11,Vector3(1.162,.036,.159))
    _pallet("Freight",Vector3(52.474,.0,11.86),1.498)
    _drum("Oxide",Vector3(51.37,.0,14.064),Color("704331"),.29)
    _plank("Cleft",Vector3(47.42,.0,18.44),.183,Vector3(.917,.034,.141))
    _drum("Tar",Vector3(40.386,.0,30.31),Color("413f38"),1.53)
    _pallet("Dock",Vector3(46.765,.0,32.46),-.07)
    _plank("Sheared",Vector3(52.08,.0,39.405),1.009,Vector3(.812,.033,.131))
    _stone("Spall",Vector3(43.286,.0,44.844))
    _drum("Rot",Vector3(21.54,.0,44.396),Color("5c4832"),-1.42)
    _plank("Scrap",Vector3(-6.962,.0,35.36),-.294,Vector3(.923,.032,.136))
    _plank("Loose",Vector3(2.506,.0,21.896),-1.613,Vector3(1.314,.033,.127))
    _drum("Last",Vector3(-3.04,.0,18.58),Color("514632"),.931)

