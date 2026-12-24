shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "sediment.gdshaderinc"
uniform vec4 footings[15];
uniform vec4 bank_atlas = vec4(0.);
uniform sampler2D bank_field : filter_linear, repeat_disable;
uniform sampler2D finish : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D erosion : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float water_level : hint_range(0,1) = .452;
uniform vec3 grips[16];
uniform vec3 hull;
uniform bool ceiling = false;
uniform float elbow_z = 7.5;
#include "water.gdshaderinc"
varying vec2 position;

void vertex() {
    position = (MODEL_MATRIX * vec4(VERTEX,1.)).xz;
}

void fragment() {
    vec2 uv = position / 3.38;
    vec3 macro = texture(erosion,uv*.483+vec2(.63,.98)).rgb;
    vec3 scab = texture(erosion,uv).rgb;
    vec3 paint = texture(finish,uv).rgb;
    vec3 fine = texture(finish,uv*2.383+vec2(.317,.16)).rgb;
    paint = mix(paint,fine,.34);
    vec3 chips = texture(erosion,uv*4.73+vec2(.91,.18)).rgb;
    float depth = .0;
    float shoulder = .0;
    float wet = .16;
    float gap = smoothstep(.002,.005,abs(fract((position.y+.22)/2.5)-.5));
    float seam = .72+.28*gap;
    if (ceiling) {
        seam *= .55+.45*smoothstep(.001,.006,abs(fract((position.x+.2)/1.24)-.5));
    } else {
        float drain=drain_distance(position);
        shoulder = 1.-smoothstep(.39,1.83,drain);
        depth = water_level+settlement(position,drain)-(.42*basin(position)+.23*macro.r+.137*scab.r+.142*scab.g+.071*chips.r+.061-.191*shoulder);
        wet = smoothstep(-.119,.012,depth);
    }
    vec3 n = texture(relief,uv).rgb;
    vec2 grit = texture(relief,uv*4.13+vec2(.012,.417)).rg-.5;
    n.xy += grit*.48;
    float contact = .0;
    vec2 claw = vec2(.0);
    float proximity = distance(hull.xz,position);
    if (!ceiling && proximity<3.39) {
        contact = (1.-smoothstep(.48,1.34,proximity))*.79;
        for(int i=0;i<16;i++){
            vec3 tip = grips[i];
            float height = max(tip.y-.005,0.);
            float width = i%8==0 ? .401 : .093;
            vec2 off = (position-tip.xz)/(width+height*.56);
            float strength = (1.-smoothstep(.0,width*.91,height))*.832;
            contact = max(contact,exp(-dot(off,off)*1.5)*strength);
            if (i%8!=0 && height<.018 && dot(off,off)<.38) {
                float radius=length(off);
                float curl=smoothstep(.094,.214,radius)*(1.-smoothstep(.215,.442,radius));
                claw+=off/max(radius,.001)*curl*(1.-smoothstep(.001,.018,height));
            }
        }
    }
    vec3 damp = ceiling ? vec3(.326,.361,.388) : vec3(.312,.386,.421);
    vec3 dark = mix(vec3(.553,.663,.704),damp,wet);
    float broken = smoothstep(.47,.80,chips.g*.44+scab.g*.56);
    ALBEDO = paint*dark*seam*(macro.b*.34+.822)*(1.-shoulder*.178)*(1.-contact)*(.78+.36*chips.r+.51*broken);
    SPECULAR = mix(.319,ceiling ? .597 : .552,wet)*(1.-contact);
    ROUGHNESS = .783-(ceiling ? .411 : .347)*wet;
    NORMAL_MAP = n;
    NORMAL_MAP_DEPTH = 1.59;
    AO = (.632+.365*scab.g)*(1.-contact*.72);
    AO_LIGHT_AFFECT = .59;
    if (!ceiling) {
        float distance_to_wall;
        if (bank_atlas.z>0.) {
            distance_to_wall=.72*texture(bank_field,(position-bank_atlas.xy)*bank_atlas.zw).r;
        } else {
            float nearest=100.;
            for(int i=0;i<15;i++) {
                vec2 along=footings[i].zw-footings[i].xy;
                vec2 offset=position-footings[i].xy;
                vec2 delta=offset-along*clamp(dot(offset,along)/max(.0001,dot(along,along)),0.,1.);
                nearest=min(nearest,dot(delta,delta));
            }
            distance_to_wall=sqrt(nearest);
        }
        if (distance_to_wall<.6) {
            damp_edge(position,distance_to_wall,.0,ALBEDO,ROUGHNESS,SPECULAR,NORMAL_MAP,NORMAL_MAP_DEPTH);
        }
        // Water settles in low spots. The meniscus rolls the surface
        // normal towards the dry bank in the last few millimetres.
        vec2 dx=dFdx(position);
        vec2 dy=dFdy(position);
        float footprint=max(length(dx),length(dy));
        float det=dx.x*dy.y-dx.y*dy.x;
        vec2 bank=vec2(dy.y,-dy.x)*dFdx(depth)+vec2(-dx.y,dx.x)*dFdy(depth);
        bank*=sign(det)/max(1e-8,abs(det));
        float softness=clamp(.54*fwidth(depth),.003,.022);
        vec3 pulse=vec3(.0);
        if (depth>-.016 && wave_count>0) pulse=disturbance(position,depth,footprint);
        // A passing crest floods the grit just beyond the resting waterline.
        float level=depth+clamp(pulse.z*.036,-.013,.013);
        float pond=smoothstep(.003-softness,.003+softness,level);
        if (pond>.0) {
            float pool=smoothstep(.002,.121,level);
            pulse*=smoothstep(.0,.027,level);
            vec2 rim=bank*inversesqrt(.14+dot(bank,bank))*(1.-smoothstep(.0,.029,level))*.225;
            vec2 drift=capillary(position,footprint,pool,TIME);
            drift*=vec2(1.53,2.19)+vec2(.73,3.37)*(1.-smoothstep(1.72,3.42,proximity));
            vec2 normal=rim+pulse.xy+claw*.962+drift+(n.xy-.5)*mix(.129,.027,pool)+.019*(macro.gb-.5);
            normal=crest_normal(normal,drift,n.xy-.5,pulse);
            // BoxMesh top tangent is -X, binormal is +Z.
            vec3 water_normal=vec3(.5+normal*vec2(-.5,.5),1.);
            NORMAL_MAP=mix(NORMAL_MAP,water_normal,pond);
            NORMAL_MAP_DEPTH=mix(NORMAL_MAP_DEPTH,1.,pond);
            ROUGHNESS=mix(ROUGHNESS,.081+.101*(1.-pool)+.044*chips.g,pond);
            SPECULAR=mix(SPECULAR,.718*(1.-contact*.59),pond);
            // Refract the view ray at the air/water boundary. Compare where
            // each ray meets the submerged screed, up to 14 mm below the film.
            vec3 eye=(INV_VIEW_MATRIX*vec4(VIEW,.0)).xyz;
            vec3 bend=refract(-eye,vec3(normal.x,sqrt(max(.0,1.-dot(normal,normal))),normal.y),.7502);
            vec2 shift=(bend.xz/max(-bend.y,.36)+eye.xz/max(eye.y,.29))*(.014*pool);
            vec3 submerged=textureGrad(finish,uv+shift/3.38,dx/3.38,dy/3.38).rgb;
            vec3 refraction=clamp(submerged/max(paint,vec3(.009)),vec3(.52),vec3(1.68));
            vec3 bed=mix(vec3(.515,.526,.537),vec3(.322,.341,.358),pool);
            // Focusing through a crest modulates incident light only.
            bed*=mix(vec3(1.),refraction,.64*pool)*clamp(1.+pulse.z*1.82,.48,1.78);
            ALBEDO*=mix(vec3(1.),bed,pond);
            // Fine bubbles catch the flashlight on newly displaced crests
            // and along the raised collar of water against a planted claw.
            float collar=smoothstep(.53,.96,dot(claw,claw));
            float apex=pulse.z*inversesqrt(dot(pulse,pulse)+.0001);
            float crest=smoothstep(.861,.995,apex)*smoothstep(.035,.156,pulse.z);
            float flecks=smoothstep(.424,.604,chips.r*.55+scab.r*.45);
            float foam=pond*max(collar*.79,crest)*(.11+.89*flecks);
            ALBEDO+=vec3(.161,.174,.181)*foam*(1.-contact*.34);
            ROUGHNESS=mix(ROUGHNESS,.182,foam);
        }
        if (level<.046 && footprint<.012) {
            float pocket=.57*macro.b+.43*scab.b;
            shoreline(position,level,footprint,pocket,paint*(1.-contact),NORMAL_MAP,ALBEDO,ROUGHNESS);
        }
    }
}
