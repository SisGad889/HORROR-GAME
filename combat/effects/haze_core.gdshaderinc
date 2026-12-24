uniform sampler2D distance_buffer : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D atlas : filter_linear_mipmap,repeat_disable;
uniform sampler2D gas : filter_linear_mipmap,repeat_enable;
varying flat vec4 cloud;
varying flat vec2 twist;
varying flat float radius;
varying flat vec4 tint;
varying flat vec4 optical;

void vertex() {
    cloud=INSTANCE_CUSTOM;
    radius=length(MODEL_MATRIX[0].xyz);
    twist=vec2(cos(cloud.z),sin(cloud.z));
    MODELVIEW_MATRIX=mat4(
        vec4(vec3(twist,0.)*radius,0.),
        vec4(vec3(-twist.y,twist.x,0.)*radius,0.),
        vec4(0.,0.,1.,0.),
        MODELVIEW_MATRIX[3]);
    tint=COLOR;
    // A view-facing quad is at a single view depth. Keep the simulation
    // and draw order intact, culling only texels the fragment stage discards.
    float t=cloud.x;
    float fade=smoothstep(.115,.357,-MODELVIEW_MATRIX[3].z);
    float mass=cloud.y*fade*(1.-smoothstep(.41,1.,t));
    float phase=min(46.99,(.167*t+.833*sqrt(t))*47.);
    optical=vec4(phase,mass,step(.24,tint.a),2.63+.41*t);
    if (mass<((tint.a>=.24) ? .0077 : .00188)) {
        // The soft depth factor and red channel are both at most one.
        VERTEX.xy=vec2(0.);
    } else if (tint.a>=.24 && cloud.y<.97) {
        // Aerosol 8x6. Bound adjacent frames including the bilinear footprint,
        // mirrored UVs and the full turbulence offset. Mips 0..3 through phase
        // 42, then 0..4. Red <= 2/255 contributes < .0019 at this density.
        // Plaster uses implicit LOD, so it retains the entire original quad.
        vec4 bounds=phase<8. ? vec4(.14,.30,.86,.92)
                : phase<18. ? vec4(.14,.27,.86,.87)
                : phase<25. ? vec4(.10,.23,.90,.87)
                : phase<34. ? vec4(.09,.19,.91,.84)
                : phase<43. ? vec4(.05,.12,.95,.84)
                : vec4(.04,.10,.96,.84);
        UV=mix(bounds.xy,bounds.zw,UV);
        VERTEX.xy=(UV-.5)*vec2(1.,-1.);
    }
}

vec3 column(float phase, vec2 st, float fog_lod) {
    vec2 cell=vec2(mod(phase,8.),floor(phase/8.));
    vec2 uv=st*.967+.0165;
    if (fog_lod>0.) {
        // 256 px per frame. The powder is already diffusing on release.
        // Leave the sharp erosion in the same atlas for grit and plaster.
        uv=clamp(uv,vec2(.064),vec2(.936));
        vec2 pos=(uv+cell)/vec2(8.,6.);
        return mix(textureLod(atlas,pos,fog_lod),textureLod(atlas,pos,fog_lod-1.37),.456).rgb;
    }
    return texture(atlas,(uv+cell)/vec2(8.,6.)).rgb;
}

void fragment() {
    float t=cloud.x;
    float phase=optical.x;
    vec2 uv=UV;
    if (cloud.w>.5) uv.x=1.-uv.x;
    float smoke=optical.z;
    float lod=smoke*optical.w;
    vec3 n=texture(gas,uv*mix(1.52,.938,smoke)+vec2(cloud.w,.65*t),lod).rgb;
    uv+=mix(.068,.053,smoke)*(n.rg-.5)*t;
    vec3 puff=mix(column(floor(phase),uv,lod),column(floor(phase)+1.,uv,lod),fract(phase));
    float raw=textureLod(distance_buffer,SCREEN_UV,0.).x;
    vec4 projected=INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.-1.,raw,1.);
    float gap=-projected.z/max(.000001,projected.w)+VERTEX.z;
    float soft=smoothstep(.0,.004+.148*radius,gap);
    float opacity=optical.y*puff.r*soft;
    float edge=1.-smoothstep(.271,.497,length(UV-.5));
    // Optical depth adds as the plumes overlap; keep silhouettes readable.
    opacity=mix(opacity,edge*(1.-exp(-.243*opacity)),smoke);
    if (opacity<.0019) discard;
    vec2 shape=vec2(puff.g-.5,.5-puff.b)*(1.-.67*smoke);
    if (cloud.w>.5) shape.x=-shape.x;
    vec2 normal=mat2(twist,vec2(-twist.y,twist.x))*shape;
    NORMAL=normalize(vec3(normal*2.7,.74));
    float near_fire=tint.a*(1.-smoothstep(.0,.142,t));
    ALBEDO=tint.rgb*mix(.745+.57*n.r,.676+.166*n.r,smoke)*(1.-.596*near_fire);
    ROUGHNESS=1.;
    ALPHA=clamp(opacity*mix(.674+.686*n.g,.847+.309*n.g,smoke),.0,.95);
    // Warm particulate afterglow, visible for a fraction of a flash.
    EMISSION=vec3(1.,.437,.143)*tint.a*(1.-smoothstep(.0,.073,t))*.123;
}

void light() {
    // All lights contribute through the renderer's distance falloff,
    // cone, projector and shadow. Wisps scatter even against the light.
    float mu=dot(LIGHT,VIEW);
    float phase=.136+.134*mu*mu+.061*max(.0,dot(NORMAL,LIGHT));
    DIFFUSE_LIGHT+=ATTENUATION*LIGHT_COLOR*phase;
}
