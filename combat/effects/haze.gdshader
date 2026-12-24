shader_type spatial;
render_mode cull_disabled, depth_draw_never, diffuse_lambert_wrap, specular_disabled;
// Opt into coarse shading on hardware with per-pipeline VRS.
group_uniforms SoftParticles2x2;
#include "haze_core.gdshaderinc"
