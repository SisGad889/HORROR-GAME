shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, diffuse_burley, specular_schlick_ggx;

// The separate saline meniscus and the bottle carrier remain visible through
// the bottle. No screen read or full-screen refraction pass is needed.
void fragment() {
    float edge = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
    float rim = edge * edge;
    float film = .4 + .6*COLOR.a;
    ALBEDO = vec3(.128,.199,.184)*film;
    METALLIC = .041;
    ROUGHNESS = .147 + .053*(1.-film);
    SPECULAR = .634;
    ALPHA = .237 + .548*rim;
}
