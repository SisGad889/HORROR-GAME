shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

#include "res://shaders/ocular.gdshaderinc"
void vertex() {
    vec4 projected=socket_space(CUSTOM0.xyz,false);
    globe_direction=projected.xyz;
    socket_side=projected.w;
}

// Uneven vessels approach the cornea from the limbus. Each bends
// and splits at its own radius and thins towards both endings.
float capillaries(float angle, float radius, float count, float shift) {
    float sector = fract(angle/TAU+shift)*count;
    float lane = floor(sector)+shift;
    vec3 seed = fract(vec3(.6271,.3237,.8191)*lane);
    float tip = .14+.295*seed.x;
    float part = .42+.21*seed.y;
    float w = radius*(TAU/count);
    float path = fract(sector)-.39-.217*seed.z;
    path += .119*sin(radius*(11.+9.*seed.x)+lane)+.027*sin(radius*63.+6.*seed.z);
    float split = max(.0,part-radius);
    float twig = path+(seed.z>.5?1.:-1.)*split*(1.16+.337*sin(radius*28.+lane));
    float fade = smoothstep(tip,tip+.209,radius);
    float fork = (1.-smoothstep(.0,.021,radius-part))*smoothstep(tip-.052,tip+.156,radius);
    float width = .0037+.0097*fade*seed.z;
    float line = 1.-smoothstep(.0,width,abs(path)*w);
    float side = 1.-smoothstep(.0,.0063,abs(twig)*w);
    return max(fade*line,fork*side*.769);
}

void fragment() {
    vec2 p = (UV-.5)*2.;
    float d = length(p);
    float a = atan(p.y,p.x+1.e-6);
    float haze = sin(p.x*11.+sin(p.y*8.))*sin(p.y*13.+1.78*sin(p.x*15.));
    float rim = smoothstep(.156,.791,d+.047*haze);
    vec3 base = mix(vec3(.207,.217,.254),vec3(.128,.022,.023),rim);
    float vessel = capillaries(a,d,12.,.037);
    float branch = capillaries(a,d,19.,.594);
    base = mix(base,vec3(.116,.011,.018),min(1.,vessel*.867+branch*.537));

    // The cloudy iris sits below the moving corneal reflection. Only
    // the structures beneath the surface shift with the view direction.
    vec2 sight = vec2(dot(VIEW,TANGENT),-dot(VIEW,BINORMAL));
    vec2 inner = p-.073*sight*(1.-smoothstep(.197,.476,d));
    float radius = length(inner);
    float phase = atan(inner.y,inner.x+1.e-6);
    float lines = phase*16.+sin(13.*phase)+1.98*sin(phase*6.+radius*4.);
    float spoke = sin(lines+1.23*sin(14.*radius))*sin(8.*phase+radius*8.6);
    float iris = 1.-smoothstep(.152,.414,radius+.051*spoke+.038*haze);
    float limbus = smoothstep(.113,.292,radius)*(1.-smoothstep(.291,.398,radius));
    vec3 milk = vec3(.213,.228,.269)+spoke*.021*smoothstep(.034,.12,radius);
    base = mix(base,milk,iris)*(1.-.219*limbus+.092*haze);
    float pupil = 1.-smoothstep(.031,.091,radius+.006*spoke);
    base = mix(base,vec3(.024,.033,.052),pupil);
    float socket = 1.-.659*smoothstep(.068,.576,abs(p.y));
    ALBEDO = base*socket;
    ROUGHNESS = .182+.054*d;
    float coat = ocular_layer(ALBEDO,ROUGHNESS,NORMAL);
    SPECULAR = mix(.454,.556,coat);
    CLEARCOAT = mix(.326,.467,coat);
    CLEARCOAT_ROUGHNESS = mix(.302,.249,coat);
}
