shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;
// Absorption in the recessed tarred masonry. The damp upper lip catches
// a thin reflection, and practically no light returns from the bottom.
varying float height;

void vertex() {
    height=(MODEL_MATRIX*vec4(VERTEX,1.)).y;
}
void fragment() {
    float edge=smoothstep(-.043,.005,height);
    ALBEDO=mix(vec3(.000046,.000068,.000078),vec3(.0081,.0062,.0053),edge);
    ROUGHNESS=mix(.97,.416,edge);
    SPECULAR=.134*edge;
    AO=.039+.56*edge;
    AO_LIGHT_AFFECT=1.;
}
