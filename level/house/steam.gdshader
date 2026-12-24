shader_type spatial;
render_mode cull_disabled, depth_draw_never, specular_disabled;
// The depth attachment and the vorticity texture are already shared by the
// existing spray and smoke. No screen colour capture or extra viewport.
uniform sampler2D distance_buffer : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler3D field : filter_linear, repeat_enable;
uniform vec3 travel;
uniform float lift;
uniform float width;
uniform float frequency;
uniform float opacity;
uniform float parcels;
uniform bool kettle = false;
uniform vec2 supply = vec2(1.);
varying vec3 world;
varying flat vec2 axis;
varying flat float radius;
varying flat float thickness;

void vertex() {
    // All parcels of one jet live on one MultiMesh. Each segment sweeps
    // tangent to the rising path, continuous even head-on down the barrel.
    vec4 seed=INSTANCE_CUSTOM;
    float t=fract(TIME*frequency+seed.x);
    float phase=TIME*frequency*TAU;
    float plume=sqrt(supply.x);
    float span=mix(.16,1.,plume);
    float life=mix(supply.x,supply.y,smoothstep(.04,.84,t));
    float s=t*(1.59-.59*t);
    float advance=1.59-1.18*t;
    vec3 stream=travel*span;
    float rise=lift*(1.+.41*(1.-plume));
    vec3 delta=stream*s;
    delta.y+=rise*t*t;
    vec3 tangent=stream*advance+vec3(.0,2.*rise*t,.0);
    float pulse=sin(phase*.83-6.1*t+seed.z*1.37);
    float twist=sin(phase*.73-5.8*t+seed.y*3.47);
    float radial=width*(.76+.32*seed.w+.074*pulse);
    radius=radial*(.102+.84*s*s+.32*t)*(.68+.32*sqrt(life));
    delta.z+=radius*(.37*twist+.36*(seed.y-.5));
    delta.y+=radius*(.19*pulse+.26*(seed.z-.5))+.14*t*(1.-plume);
    if (kettle) delta.x+=radius*(.57*pulse+.32*(seed.z-.5));
    // Keep an unbroken narrow core near the fitting. Peak optical mass
    // falls with the width of the widening spray.
    vec2 projected=(mat3(VIEW_MATRIX)*tangent).xy;
    axis=length(projected)>.00001 ? normalize(projected) : vec2(.0,1.);
    float step_size=length(projected)/parcels;
    float along=sqrt(radius*radius+step_size*step_size*2.35);
    float release=smoothstep(.0,.037,s)*(1.-smoothstep(.43,1.,t));
    float sheet=mix(.36,1.,.04+smoothstep(.0,.17,s));
    float density=opacity*life*release*sheet*(.86+.25*seed.z);
    thickness=density*min(1.,(.064+1.89*step_size)/max(along,.0001));
    vec4 centre=VIEW_MATRIX*vec4(MODEL_MATRIX[3].xyz+delta,1.);
    MODELVIEW_MATRIX=mat4(
        vec4(vec2(axis.y,-axis.x)*radius,.0,.0),
        vec4(axis*along,.0,.0),
        vec4(.0,.0,1.,.0),centre);
    world=(INV_VIEW_MATRIX*MODELVIEW_MATRIX*vec4(VERTEX,1.)).xyz;
}

void fragment() {
    vec2 st=(UV-.5)*vec2(2.,-2.);
    float outer=dot(st,st);
    if (outer>=1.) discard;
    vec3 p=world-MODEL_MATRIX[3].xyz;
    float detail=kettle ? 4.1 : 1.24;
    vec3 wind=(travel+vec3(.0,.46*lift,.0))*frequency;
    vec4 curl=textureLod(field,(p-.49*wind*TIME)*detail,.0);
    vec4 roll=textureLod(field,(p-.29*wind*TIME)*detail*2.29+.126*(curl.xyz-.5),.0);
    vec2 swirl=(mat3(VIEW_MATRIX)*(curl.xyz+.53*roll.xyz-.765)).xy;
    st+=vec2(dot(swirl,vec2(axis.y,-axis.x)),dot(swirl,axis))*.69;
    float core=exp(-4.84*dot(st,st))*(1.-smoothstep(.49,1.,outer));
    float optical=thickness*core*(.227+.832*curl.a+.694*roll.a);
    // The moving grille, lamp cages and gun all cut the steam in place.
    float raw=textureLod(distance_buffer,SCREEN_UV,.0).x;
    vec4 projected=INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.-1.,raw,1.);
    float gap=-projected.z/max(.000001,projected.w)+VERTEX.z;
    optical*=smoothstep(.0,.63*radius,gap)*smoothstep(.056,.189,-VERTEX.z);
    if (optical<.001) discard;
    ALBEDO=vec3(.706,.758,.787)*(.78+.36*roll.a);
    ROUGHNESS=1.;
    ALPHA=1.-exp(-optical);
}

void light() {
    float cosine=dot(LIGHT,VIEW);
    float phase=.887+.539*cosine*cosine-.24*cosine;
    float peak=max(max(LIGHT_COLOR.r,LIGHT_COLOR.g),LIGHT_COLOR.b);
    float flux=ATTENUATION*peak;
    DIFFUSE_LIGHT+=ATTENUATION*LIGHT_COLOR*phase*inversesqrt(1.+1.78*flux*flux);
}
