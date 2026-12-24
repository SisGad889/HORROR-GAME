shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://shaders/highlights.gdshaderinc"

// Remain in the normal opaque pass. Direct lighting, shadows, fog, SSR
// and reflection captures all see the same displaced surface.
uniform sampler2D bed : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D sediment : filter_linear_mipmap, repeat_enable;
uniform float depth = .105;
uniform vec4 fronts[2]; // xz, heading times strength
uniform vec4 hulls[2];  // xz, long axis
uniform int wave_count = 0;
uniform vec4 rings[20]; // xz, seconds, load

varying vec2 world_xz;
varying vec4 field;
varying float contact;

// xy is the negative height gradient, z is displacement in metres.
vec3 train(vec2 p, vec2 k, float phase, float scale) {
    float a=dot(p,k)+phase;
    return vec3(k*sin(a),cos(a))*scale;
}

vec3 pulse(vec2 p) {
    vec3 result=vec3(0.);
    for (int i=0;i<wave_count;i++) {
        vec4 hit=rings[i];
        vec2 d=p-hit.xy;
        float age=hit.z;
        float radius=.039*hit.w+age*(.751+.224*hit.w);
        float wavelength=.142+.061*hit.w+.019*age;
        float bound=radius+.988*wavelength;
        if (dot(d,d)>bound*bound) continue;
        float r=length(d);
        float u=(r-radius)/wavelength;
        if (u < -2.57) continue;
        float t=age/(.42+.59*hit.w);
        float amplitude=(.128+.187*hit.w)*smoothstep(.0,.037,age);
        amplitude*=smoothstep(.0,.056,r)*(1.-smoothstep(.243,1.,t))/(1.+1.4*t);
        amplitude*=exp2(-u*u*(u>.0 ? 6.4 : .718));
        float a=TAU*(u-.063*u*u);
        result+=amplitude*vec3(sin(a)*d/max(.001,r),cos(a)*wavelength/TAU);
    }
    return result;
}

// Rounded tip and two diverging, successively weaker crests. The source
// position and heading come from travel in world space, never from camera yaw.
vec3 bow(vec2 p,vec4 wake,float heavy) {
    float speed2=dot(wake.zw,wake.zw);
    if (speed2<.00005) return vec3(.0);
    float strength=sqrt(speed2);
    vec2 dir=wake.zw/strength;
    vec2 side=vec2(-dir.y,dir.x);
    vec2 rel=p-wake.xy;
    float lead=.22+.79*heavy+.39*strength;
    float behind=lead-dot(rel,dir);
    float extent=1.77+1.23*heavy+.52*strength;
    if (behind<-.197 || behind>extent) return vec3(.0);
    float y=dot(rel,side);
    float half_width=.057+.191*heavy;
    float across=sqrt(y*y+half_width*half_width);
    float slope=.785-.247*strength;
    float spacing=.217+.079*heavy;
    float u=(across-half_width-behind*slope)/spacing;
    if (u>1.17 || u< -2.86) return vec3(.0);
    float amplitude=strength*(.243+.133*heavy);
    amplitude*=(1.-smoothstep(.231,extent,behind))*exp2(-u*u*(u>.0 ? 8.3 : .582));
    float a=TAU*(u-.068*u*u);
    vec2 gradient=dir*slope+side*(y/across);
    return amplitude*vec3(gradient*sin(a),cos(a)*spacing/TAU);
}

void vertex() {
    vec2 p=(MODEL_MATRIX*vec4(VERTEX,1.)).xz;
    bool scrap=UV.x<.0;
    if (scrap) {
        vec2 drift=vec2(sin(TIME*.71+UV.x),cos(TIME*.51+UV.y*TAU))*.029;
        VERTEX.xz+=drift;
        p+=drift;
    }
    vec3 small=train(p,vec2(8.7,3.8),-TIME*1.72,.00284)
              +train(p,vec2(-3.9,12.41),TIME*1.25+.83,.00184)
              +train(p,vec2(16.1,-7.2),TIME*2.11-.72,.00094);
    vec3 moving=pulse(p)+bow(p,fronts[0],.0)+bow(p,fronts[1],1.);
    float shade=.0;
    for (int i=0;i<2;i++) {
        vec2 d=p-hulls[i].xy;
        float axis2=dot(hulls[i].zw,hulls[i].zw);
        if (axis2<.001 || dot(d,d)>.269) continue;
        vec2 axis=hulls[i].zw*inversesqrt(axis2);
        vec2 perp=vec2(-axis.y,axis.x);
        vec2 size=i==0 ? vec2(.271,.167) : vec2(.058,.046);
        vec2 local=vec2(dot(d,axis),dot(d,perp))/size;
        float radius=length(local);
        float border=(radius-1.)*size.y;
        shade=max(shade,1.-smoothstep(-.012,.084,border));
        vec2 outward=axis*local.x+perp*local.y;
        float rim=exp2(-1144.*border*border);
        moving+=vec3(outward/max(.1,radius)*.174,.0039)*rim;
    }
    // Hold shared tile edges on the waterline even at T junctions. Their
    // slopes are still evaluated from exactly the same world coordinates.
    vec2 edge=min(UV,vec2(1.)-UV);
    float weight=scrap ? 1. : smoothstep(.0,.012,min(edge.x,edge.y));
    float height=small.z+clamp(moving.z,-.016,.021);
    VERTEX.y+=height*weight;
    if (scrap) {
        VERTEX.xz+=moving.xy*.029;
        VERTEX.y+=.0016;
    }
    field=vec4(small.xy+moving.xy,moving.z,scrap ? 1. : .0);
    world_xz=p;
    contact=shade;
}

void fragment() {
    vec2 p=world_xz;
    float footprint=max(length(dFdx(p)),length(dFdy(p)));
    float mip=max(3.24,log2(max(.001,footprint)*512.));
    vec2 a=textureLod(relief,p*vec2(.078,.173)+vec2(.009,-.007)*TIME,mip).rg-.5;
    vec2 b=textureLod(relief,mat2(vec2(.142,.063),vec2(-.049,.239))*p
                      +vec2(.392,.781)+vec2(-.005,.004)*TIME,mip+.67).rg-.5;
    vec3 mud=texture(sediment,p*.413+.156+a*.087).rgb;
    float stirring=smoothstep(.024,.218,length(field.xy));
    vec2 capillary=(a+.72*b)*(.69+.72*mud.b+.21*stirring);
    vec2 slope=field.xy*(1.-.56*smoothstep(.036,.16,footprint))+capillary;
    slope*=inversesqrt(1.+1.82*dot(slope,slope));
    vec3 normal_world=normalize(vec3(slope.x,1.,slope.y));
    // Refract into the same slab texture as the dry corridor. The murky
    // bottom becomes less legible at grazing angles, retaining direct light.
    vec3 eye=(INV_VIEW_MATRIX*vec4(VIEW,.0)).xyz;
    vec3 refracted=refract(-eye,normal_world,.7502);
    vec2 bottom=p+refracted.xz*(depth/max(.42,-refracted.y));
    vec3 grit=texture(bed,bottom/3.38).rgb;
    float column=clamp(dot(eye,normal_world),.0,1.);
    vec3 base=vec3(.0046,.0051,.0048)+grit*vec3(.124,.114,.089)*(.38+.62*column);
    base*=.61+.62*mud.r+.19*mud.b;
    vec2 advected=p+vec2(.013,-.009)*TIME+.14*slope;
    vec3 bubbles=texture(sediment,advected*3.93+mud.rb*.117).rgb;
    float crest=smoothstep(.0012,.0066,field.z)*stirring;
    float foam=smoothstep(.54,.78,bubbles.b*.64+bubbles.r*.36)*(.52*crest+.138*contact);
    foam+=smoothstep(.789,.922,bubbles.r)*smoothstep(.41,.718,mud.b)*.17;
    base=mix(base,vec3(.351,.303,.211),foam);
    base*=1.-.62*contact;
    float rough=.168+.049*mud.g+.072*foam+.03*stirring;
    vec3 view_normal=normalize(mat3(VIEW_MATRIX)*normal_world);
    rough=filtered_roughness(rough,view_normal,capillary);
    if (field.w>.5) {
        base=COLOR.rgb*(.56+.77*bubbles.g);
        rough=.58-.173*bubbles.r;
        view_normal=normalize(mat3(VIEW_MATRIX)*vec3(.57*slope.x,1.,.57*slope.y));
    }
    ALBEDO=base;
    AO=1.-.73*contact;
    AO_LIGHT_AFFECT=.7;
    ROUGHNESS=rough;
    SPECULAR=.407-.126*contact;
    NORMAL=view_normal;
}
