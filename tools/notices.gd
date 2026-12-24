extends SceneTree
## Collect notices from the exact version of the installed engine.
func _initialize() -> void:
    var platforms:=OS.get_cmdline_user_args()
    if platforms.is_empty():platforms.append("combat")
    for folder in platforms:
        if folder not in ["linux","combat","windows","house"]:
            quit(2)
            return
        var out:=FileAccess.open("res://build/%s/GODOT-LICENSES.txt"%folder,FileAccess.WRITE)
        if not out:
            quit(1)
            return
        out.store_line("Godot Engine "+Engine.get_version_info().string+"\n")
        out.store_line(Engine.get_license_text())
        for component in Engine.get_copyright_info():
            out.store_line("\n"+component.name)
            for section in component.parts:
                for line in section.copyright:
                    out.store_line("Copyright "+line)
                out.store_line(section.license)
        var licenses:=Engine.get_license_info()
        for key in licenses:
            out.store_line("\n"+key+"\n\n"+licenses[key])
        out.close()
    quit()
