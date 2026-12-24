shader_type spatial;
render_mode depth_draw_never, specular_disabled;
uniform sampler2D distance_buffer : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler3D field : filter_linear, repeat_enable;
varying flat vec3 eye;
varying flat vec3 cloud;
varying vec3 entry;

void vertex() {
    // All rays intersect the unit sphere in the pocket's own frame.
    eye=inverse(mat3(MODELVIEW_MATRIX))*(-MODELVIEW_MATRIX[3].xyz);
    entry=VERTEX;
    cloud=INSTANCE_CUSTOM.xyz;
}

void fragment() {
    vec3 ray=entry-eye;
    vec3 dir=normalize(ray);
    float start=dot(entry,dir);
    vec3 mid=entry-dir*start;
    float d=1.-dot(mid,mid);
    if (d<=.0) discard;
    float span=sqrt(d);
    // Clip the analytic density integral against the floor, claws and props.
    float raw=textureLod(distance_buffer,SCREEN_UV,.0).x;
    vec4 projected=INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.-1.,raw,1.);
    float gap=-projected.z/max(.000001,projected.w)+VERTEX.z;
    float stop=min(span,start+gap*length(ray)/max(.00001,-VERTEX.z));
    if (stop<=-span) discard;
    float column=d*span*smoothstep(-span,span,stop);
    float along=.5*(stop-span)-start;
    LIGHT_VERTEX=VERTEX*(1.+along/length(ray));
    vec3 world=(INV_VIEW_MATRIX*vec4(LIGHT_VERTEX,1.)).xyz;
    vec3 wind=world-vec3(.063,.412,.092)*cloud.z;
    vec4 curl=textureLod(field,wind*1.27+cloud.y,0.);
    vec4 eddy=textureLod(field,wind*2.12+.083*curl.xyz,0.);
    float optical=cloud.x*column*(.265+.842*curl.a+.659*eddy.a);
    ALBEDO=vec3(.473,.405,.326)*(.79+.38*eddy.a);
    ROUGHNESS=1.;
    ALPHA=1.-exp(-optical);
}

void light() {
    float cosine=dot(LIGHT,VIEW);
    float phase=.783+.39*cosine*cosine-.24*cosine;
    float flux=ATTENUATION*max(max(LIGHT_COLOR.r,LIGHT_COLOR.g),LIGHT_COLOR.b);
    DIFFUSE_LIGHT+=ATTENUATION*LIGHT_COLOR*phase*inversesqrt(1.+.21*flux*flux);
}
