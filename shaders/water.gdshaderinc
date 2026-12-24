uniform int wave_count = 0;
uniform vec4 waves[20]; // source xz, elapsed seconds, impact size
uniform float drain_end = 20.;

float drain_distance(vec2 p) {
    return min(length(vec2(p.x,max(p.y-elbow_z,.0))),
               length(vec2(p.x-clamp(p.x,.0,drain_end),p.y-elbow_z)));
}

float basin(vec2 p) {
    vec2 uv=mat2(vec2(.63,.36),vec2(-.36,.63))*(p/3.38);
    return textureLod(erosion,uv+vec2(.90,.85),1.).r;
}

// Broad settlement leaves isolated depressions higher up the drain banks.
float settlement(vec2 p, float drain) {
    float worn=textureLod(erosion,p*.155,1.).r;
    return .141*smoothstep(.43,1.28,drain)*smoothstep(.49,.738,worn);
}

// Two weak oblique wave trains shear the reflected light into short lengths.
// The low band comes from the signed relief mip, never the exposed grit.
vec2 capillary(vec2 p, float footprint, float pool, float seconds) {
    float mip=max(3.35,log2(max(.001,footprint)*512.));
    vec2 a=textureLod(relief,p*vec2(.073,.191)+vec2(.002,-.006)*seconds,mip).rg-.5;
    vec2 b=textureLod(relief,mat2(vec2(.115,.055),vec2(-.037,.214))*p
                     +vec2(.833,.519)+vec2(-.004,.003)*seconds,mip+.58).rg-.5;
    return (a+vec2(b.x*.87,b.y*.72))*vec2(1.02,1.94)*(.43+.57*pool);
}

// Short, steep facets on the fronts break up the reflection of the real
// lamps and torch. Their slope saturates when several impacts overlap.
vec2 crest_normal(vec2 normal, vec2 drift, vec2 grit, vec3 pulse) {
    float energy=dot(pulse,pulse);
    float wake=smoothstep(.0,.115,sqrt(energy));
    vec2 front=pulse.xy*inversesqrt(.015+energy);
    normal+=front*.61;
    normal.x+=drift.x*1.9*(.25+.75*wake);
    vec2 slope=.32*grit+.11*drift+.25*pulse.xy;
    float steep=smoothstep(.029,.054,length(slope));
    vec2 facet=slope*inversesqrt(max(.00001,dot(slope,slope)))*.922;
    normal=mix(normal,facet,steep);
    return normal*inversesqrt(max(1.,dot(normal,normal)*1.04));
}

// Embedded aggregate catches on the edge of a pool. Fade its normal and
// shadow together before a stone becomes smaller than the pixel footprint.
void shoreline(vec2 p, float depth, float footprint, float pocket, vec3 tint,
               inout vec3 detail, inout vec3 base, inout float rough) {
    vec2 grid=p*27.;
    vec3 hash=fract(floor(grid).xyx*vec3(.1031,.1030,.0973));
    hash+=dot(hash,hash.yzx+33.33);
    hash=fract((hash.xxy+hash.yzz)*hash.zyx);
    float exposed=1.-smoothstep(.0,.046,depth);
    float strand=1.-smoothstep(.023,.132,abs(depth));
    float spread=smoothstep(.706,.941,hash.z*.60+pocket*.40+.137*strand)*exposed;
    if(spread<.006) return;
    vec2 offset=fract(grid)-.5-(hash.xy-.5)*.49;
    float radius=.079+.133*fract(hash.x*6.37);
    vec2 facet=offset/radius;
    facet.y+=facet.x*(hash.y-.5);
    facet.x*=.91+.41*hash.z;
    float distance2=dot(facet,facet);
    float filter_size=27.*footprint/radius;
    float coverage=spread*(1.-smoothstep(.54,1.53,filter_size));
    float stone=coverage*(1.-smoothstep(.58,1.08+filter_size*.41,distance2));
    base*=1.-coverage*.68*(1.-smoothstep(.53,2.4,distance2));
    base=mix(base,tint*(.36+1.24*hash.y),stone);
    detail=mix(detail,vec3(.5+facet*vec2(-.26,.26),1.),stone);
    rough=mix(rough,.412+.286*hash.x,stone);
}

bool grate(vec2 p) {
    vec2 a=abs(p-vec2(-.69,-12.1));
    vec2 b=abs(p-vec2(.65,5.3));
    vec2 c=abs(p-vec2(15.,elbow_z+.68));
    return (p.x<=drain_end && drain_distance(p)<.124) || min(min(max(a.x,a.y),max(b.x,b.y)),max(c.x,c.y))<.41;
}

// The radial slope and curvature are a single dispersing packet. Larger
// contacts displace a broader column with a lower-frequency trailing wave.
vec3 disturbance(vec2 p, float depth, float footprint) {
    vec3 surface=vec3(.0);
    for(int i=0;i<wave_count;i++) {
        vec4 wave=waves[i];
        vec2 delta=p-wave.xy;
        float age=wave.z;
        float strength=wave.w;
        float reach=age*(.477+.237*strength)+.049*strength;
        float length_scale=.032+.052*strength+.022*age;
        float bound=reach+1.12*length_scale;
        if(dot(delta,delta)>bound*bound) continue;
        float radius=length(delta);
        // The shallow part of a front lags behind the deeper water.
        float shoal=1.-smoothstep(.0,.118,depth);
        float offset=(radius*(1.+shoal*.063)-reach)/length_scale;
        if(offset< -2.63) continue;
        float time=age/(.42+.59*strength);
        float cover=smoothstep(.0,.029,age)*(1.-smoothstep(.29,1.,time));
        float amp=cover/(1.+time*1.67)*smoothstep(.0,.016,radius);
        amp*=1.-smoothstep(.21,.62,footprint/length_scale);
        // Attenuate the leading wave near shore. Sample the bed along
        // longer paths so ripples don't jump from one pool to the next.
        if(radius>.114) {
            vec2 mid=p-delta*.5;
            if(grate(mid) || (p.x*wave.x<.0 && mid.y<elbow_z)
                          || ((p.y-elbow_z)*(wave.y-elbow_z)<.0 && mid.x>.0 && mid.x<=drain_end)) continue;
            vec2 uv=mid/3.38;
            vec2 grit=textureLod(erosion,uv,2.).rg;
            float drain=drain_distance(mid);
            float shoulder=1.-smoothstep(.39,1.83,drain);
            float height=.42*basin(mid)+.23*textureLod(erosion,uv*.483+vec2(.63,.98),2.).r
                +dot(grit,vec2(.137,.142))+.094-.191*shoulder;
            amp*=mix(1.,smoothstep(-.02,.023,water_level+settlement(mid,drain)-height),smoothstep(.114,.23,radius));
        }
        float phase=6.283185*(offset-.094*offset*offset)+.37;
        float envelope=exp2(-offset*offset*(offset>.0?3.4:.557));
        amp*=envelope*min(.428,.196+.242*strength);
        surface.xy+=delta/max(.001,radius)*sin(phase)*amp;
        surface.z+=cos(phase)*amp;
    }
    return surface;
}
