shader_type spatial;
render_mode diffuse_burley, specular_disabled;
uniform float age;
uniform float load;
uniform float floor_below;

void vertex() {
    // The tiny oxide and lime flakes lose speed to drag. Larger chunks
    // are separate rigid bodies and use the real collision and splash code.
    vec4 seed=INSTANCE_CUSTOM;
    float t=max(.0,age-.109*seed.y);
    float drop=(1.61+3.06*seed.x)*t*t+t*(.26+.54*seed.y);
    float focus=smoothstep(.04,.31,seed.x);
    float growth=smoothstep(.0,.043,age-.109*seed.y);
    float sink=1.-smoothstep(.72,1.,drop/floor_below);
    float end=1.-smoothstep(.73,1.14,age);
    float scale=(.26+.71*seed.z)*growth*sink*end;
    float r=t*(9.42+25.8*seed.x);
    mat2 twist=mat2(vec2(cos(r),sin(r)),vec2(-sin(r),cos(r)));
    VERTEX.xy=twist*VERTEX.xy;
    VERTEX.xz=twist*VERTEX.xz;
    NORMAL.xy=twist*NORMAL.xy;
    NORMAL.xz=twist*NORMAL.xz;
    VERTEX*=vec3(1.,.51,.91)*scale;
    float travel=(1.-exp(-2.51*t))*.397;
    VERTEX.x+=(seed.w-.5)*(.21+.352*load+travel*.63);
    VERTEX.y-=drop;
    VERTEX.z+=(seed.z-.5)*(.086+travel*(.53+.47*load))+.032*sin(7.*t+seed.y*TAU);
    COLOR.rgb*=mix(vec3(.163,.063,.017),vec3(.39,.336,.252),focus)*(.53+.63*seed.w);
}

void fragment() {
    ALBEDO=COLOR.rgb;
    ROUGHNESS=.89;
}
