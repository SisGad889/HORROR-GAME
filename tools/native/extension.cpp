#include "drum.hpp"
#include "echo.hpp"
#include "contact.hpp"
#include "fluid.hpp"
#include "tissue.hpp"
#include "wounds.hpp"
#include "saliva.hpp"
#include "digits.hpp"
#include "reach.hpp"
#include "hinges.hpp"
#include "shadows.hpp"
#include "screed.hpp"
#include <godot_cpp/godot.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/classes/ref_counted.hpp>
using namespace godot;

static void register_types(ModuleInitializationLevel level) {
    if (level != MODULE_INITIALIZATION_LEVEL_SCENE) return;
    GDREGISTER_CLASS(viscera::DrumShell);
    GDREGISTER_CLASS(viscera::BloodField);
    GDREGISTER_CLASS(viscera::TissueLattice);
    GDREGISTER_CLASS(viscera::WoundMesh);
    GDREGISTER_CLASS(viscera::SalivaDrop);
    GDREGISTER_CLASS(viscera::SalivaFilaments);
    GDREGISTER_CLASS(viscera::MotionQueries);
    GDREGISTER_CLASS(viscera::RigTransforms);
    GDREGISTER_CLASS(viscera::ArmKinematics);
    GDREGISTER_CLASS(viscera::DigitChains);
    GDREGISTER_CLASS(viscera::LampReach);
    GDREGISTER_CLASS(viscera::ScreedBed);
    GDREGISTER_CLASS(viscera::ContactSkin);
    GDREGISTER_CLASS(viscera::CorridorProcessor);
    GDREGISTER_CLASS(viscera::CorridorEcho);
}

static void unregister_types(ModuleInitializationLevel level) {}

extern "C" GDExtensionBool GDE_EXPORT viscera_initialize(
        GDExtensionInterfaceGetProcAddress get_proc_address,
        const GDExtensionClassLibraryPtr library,
        GDExtensionInitialization *initialization) {
    GDExtensionBinding::InitObject init(get_proc_address, library, initialization);
    init.register_initializer(register_types);
    init.register_terminator(unregister_types);
    init.set_minimum_library_initialization_level(MODULE_INITIALIZATION_LEVEL_SCENE);
    return init.init();
}
