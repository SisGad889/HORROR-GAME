shader_type spatial;
render_mode cull_disabled, depth_draw_never, specular_schlick_ggx;

// Small droplets need a broader highlight than a flat water surface.
// Correct normals on the back of a film make the far rim catch light too.
varying flat float airborne;
void vertex() {
    airborne=INSTANCE_CUSTOM.r;
}

void fragment() {
    if (!FRONT_FACING) NORMAL=-NORMAL;
    float incidence=clamp(abs(dot(NORMAL,VIEW)),0.,1.);
    float edge=pow(1.-incidence,1.58);
    ALBEDO=vec3(.241,.267,.283)+edge*vec3(.187,.212,.211);
    BACKLIGHT=vec3(.116,.144,.163)*(.393+.607*edge);
    SPECULAR=.674;
    ROUGHNESS=.243;
    CLEARCOAT=.62;
    CLEARCOAT_ROUGHNESS=.148;
    // Reflections fall away from the equator. Fade large out-of-focus
    // beads near the eye before they clip through the camera's near plane.
    float close=smoothstep(.081,.45,-VERTEX.z);
    ALPHA=mix(.427+.505*edge,.172+.583*edge,airborne)*close;
}
