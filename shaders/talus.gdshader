shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "sediment.gdshaderinc"

varying vec3 world;

void vertex() {
    world = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
}

void fragment() {
    vec3 base=vec3(.0);
    float rough=.82;
    float spec=.27;
    vec3 detail=vec3(.5,.5,1.);
    float bump=1.;
    damp_edge(world.xz,0.,.0,base,rough,spec,detail,bump);
    ALBEDO=base;
    ROUGHNESS=rough;
    SPECULAR=spec;
    NORMAL_MAP=detail;
    NORMAL_MAP_DEPTH=bump;
    AO=.851;
}
