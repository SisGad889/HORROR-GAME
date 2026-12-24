shader_type spatial;
render_mode cull_disabled, depth_draw_never, specular_disabled;
uniform sampler2D distance_buffer : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler3D field : filter_linear, repeat_enable;
uniform float time;
varying flat vec2 axis;
varying flat float radius;
varying flat float density;
varying vec3 world;

void vertex() {
    // Project the parcel along its trajectory, conserving its optical mass
    // even when the wrist pulls the source across the line of sight.
    vec2 delta=(mat3(VIEW_MATRIX)*INSTANCE_CUSTOM.xyz).xy;
    radius=length(MODEL_MATRIX[0].xyz);
    axis=length(delta)>.00001 ? normalize(delta) : vec2(0.,1.);
    float span=sqrt(radius*radius+dot(delta,delta));
    density=INSTANCE_CUSTOM.w*radius/span;
    MODELVIEW_MATRIX=mat4(
        vec4(vec2(axis.y,-axis.x)*radius,0.,0.),
        vec4(axis*span,0.,0.),
        vec4(0.,0.,1.,0.),
        MODELVIEW_MATRIX[3]);
    world=(INV_VIEW_MATRIX*MODELVIEW_MATRIX*vec4(VERTEX,1.)).xyz;
}

void fragment() {
    vec2 st=vec2(2.,-2.)*(UV-.5);
    float edge=1.-smoothstep(.72,1.,dot(st,st));
    float diffuse=smoothstep(.0084,.028,radius);
    // Sample one continuous 3D flow across neighbouring parcels.
    vec3 advected=world-vec3(.014,.229,-.009)*time;
    vec4 curl=textureLod(field,advected*3.23,.0);
    vec4 eddy=textureLod(field,advected*6.86+.119*(curl.xyz-.5),.0);
    vec2 shift=(mat3(VIEW_MATRIX)*(curl.xyz+.53*eddy.xyz-.765)).xy;
    st+=vec2(dot(shift,vec2(axis.y,-axis.x)),dot(shift,axis))*(.49+.85*diffuse);
    float optical=exp(-6.43*dot(st,st))*density*edge;
    optical*=.16+.88*curl.a+.84*eddy.a;
    float raw=textureLod(distance_buffer,SCREEN_UV,0.).x;
    vec4 projected=INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.-1.,raw,1.);
    float gap=-projected.z/max(.000001,projected.w)+VERTEX.z;
    optical*=smoothstep(.0,.42*radius,gap)*smoothstep(.083,.24,-VERTEX.z);
    if (optical<.00087) discard;
    ALBEDO=vec3(.57,.74,.915)*(.818+.347*eddy.a);
    ROUGHNESS=1.;
    ALPHA=1.-exp(-optical);
}

void light() {
    float mu=dot(LIGHT,VIEW);
    float phase=1.58+1.28*mu*mu-.56*mu;
    float peak=max(max(LIGHT_COLOR.r,LIGHT_COLOR.g),LIGHT_COLOR.b);
    vec3 scatter=mix(LIGHT_COLOR,vec3(peak),.224);
    // Compress the near-field peak when a flash or the reflector points
    // directly into the column. Overlap must still read as thin vapour.
    float flux=ATTENUATION*peak;
    DIFFUSE_LIGHT+=ATTENUATION*scatter*phase*inversesqrt(1.+8.*ATTENUATION+2.36*flux*flux);
}
