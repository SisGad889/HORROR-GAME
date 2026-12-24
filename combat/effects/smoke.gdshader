shader_type fog;
uniform sampler3D field : filter_linear,repeat_enable;
uniform vec3 phase;
uniform float time;
uniform float weight;

void fog() {
    // The carrier is stretched in the direction of initial gas velocity.
    // Curl turbulence and the density solve stay in world metres as it grows.
    vec3 local=(UVW-.5)*2.;
    // At most .126 in normalized space can be added by the curl.
    // Fog injection already ignores densities of .001 and below.
    if (dot(local,local)>1.127*1.127 || weight<.00099) {
        DENSITY=0.;
    } else {
        vec3 relative=WORLD_POSITION-OBJECT_POSITION;
        vec3 uv=relative*(1.46/(1.+.742*sqrt(time+.01)))+phase;
        vec3 up=vec3(.026,-.09,.014)*time;
        vec4 curl=textureLod(field,uv*.72+up,.0);
        vec3 warp=(curl.xyz-.5)*(.216+.196*smoothstep(.0,.8,time));
        float envelope=1.-smoothstep(.124,1.,length(local+warp*.351));
        envelope*=1.-smoothstep(.848,1.,max(max(abs(local.x),abs(local.y)),abs(local.z)));
        if (weight*envelope>=.00099) {
            vec4 mist=textureLod(field,uv+warp+up*.44,.0);
            float eddies=textureLod(field,uv*1.78+warp*.59+up*.691,.0).a;
            float haze=smoothstep(.07,.914,.297*curl.a+.538*mist.a+.165*eddies);
            DENSITY=weight*envelope*(.248+.759*haze);
            ALBEDO=mix(vec3(.512,.542,.634),vec3(.829,.821,.784),haze);
        } else {
            DENSITY=0.;
        }
    }
}

