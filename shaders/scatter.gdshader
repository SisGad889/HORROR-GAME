shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add, fog_disabled;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform float scattering : hint_range(0.,2.) = .54;
varying vec3 origin;
varying vec3 axis;

void vertex() {
    // Render a patch in clip space. The actual cone stays in view space.
    vec3 o = MODELVIEW_MATRIX[3].xyz;
    vec4 clip = PROJECTION_MATRIX*vec4(o,1.);
    vec2 center = clip.xy/max(clip.w,.01);
    POSITION = vec4(center + VERTEX.xy*vec2(.694,1.04),1.,1.);
    origin=o;
    axis=normalize(-MODELVIEW_MATRIX[2].xyz);
}
void fragment() {
    vec4 p = INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.-1.,textureLod(depth_tex,SCREEN_UV,0.).x,1.);
    vec3 ray = normalize(p.xyz);
    float depth = length(p.xyz)/max(p.w,.00001);
    float cos_a = dot(axis,ray);
    float begin = dot(origin,axis)/max(.21,cos_a);
    float size = max(.095,-origin.z);
    float span = min(max(.0,depth-begin),size*2.7);
    float sum = 0.;
    float dust=fract(52.982 * fract(dot(FRAGCOORD.xy,vec2(.06711056,.00583715))));
    for (int i=0;i<16;i++) {
        float t = (float(i)+.33+dust*.34)/16.;
        float s = t*t*span;
        vec3 q = ray*(begin+s)-origin;
        float z = dot(axis,q);
        float radius = size*.078+.279*z;
        vec3 v = q-z*axis;
        float beam = exp(-1.85*dot(v,v)/max(.0001,radius*radius));
        sum += beam*exp(-5.3*z/size)*t;
    }
    float d = sum*(2.*span/size)/16.;
    // Nearby solids leave very little air between lens and surface.
    float falloff=mix(.49,1.,smoothstep(.35,3.8,depth-begin));
    ALBEDO = vec3(1.,.974,.922)*d*scattering*falloff;
    ALPHA = 1.;
}
