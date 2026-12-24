shader_type spatial;
render_mode cull_disabled, depth_draw_never, specular_schlick_ggx;
varying float phase;
void vertex() {
    phase = INSTANCE_CUSTOM.r;
}
void fragment() {
    vec2 p = (UV-.5)*2.;
    float d = length(p);
    float wave = d - mix(.02,.865, phase*(1.71-.71*phase));
    float crest = sin(wave*67.)*exp(-abs(wave)*16.);
    float a = abs(crest)*smoothstep(.0,.09,phase)*(1.-smoothstep(.31,1.,phase));
    ALBEDO = vec3(.16,.15,.13);
    NORMAL_MAP = vec3(.5+normalize(p)*.27*crest,1.);
    SPECULAR = .95;
    ROUGHNESS = .157;
    ALPHA = a*.57;
}
