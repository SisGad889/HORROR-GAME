shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://shaders/coating.gdshaderinc"
uniform sampler2D finish : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D arm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grime : filter_linear_mipmap, repeat_enable;
uniform vec3 tint : source_color = vec3(.71,.61,.52);
uniform vec2 variation;
#include "res://shaders/folds.gdshaderinc"
uniform float waterline = 0.;
varying vec3 world;

void vertex() {
    local_point=VERTEX;
    local_normal=NORMAL;
    if (cylinder && (fold_count>0 || compression.w>0.))
        buckle(VERTEX,NORMAL,TANGENT,BINORMAL);
    world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}

float crate_number(vec2 p) {
    // Brush-stencilled lot number on the old coat of paint.
    if (abs(p.y)>.081 || abs(p.x)>.12) return 0.;
    float one=step(abs(p.x+.059),.017);
    one=max(one,step(abs(p.x+.079),.031)*step(abs(p.y-.047+.41*(p.x+.083)),.013));
    float seven=step(abs(p.x-.053),.051)*step(abs(p.y-.065),.016);
    seven=max(seven,step(abs(p.x-.059-p.y*.5),.016)*step(p.y,.056));
    return max(one,seven)*(1.-step(abs(p.y-.004),.003));
}

void fragment() {
    vec3 n=normalize(local_normal);
    vec2 uv=UV+variation;
    vec3 mask=texture(arm,uv).rgb;
    vec3 rgb=texture(finish,uv).rgb;
    vec3 grit=texture(grime,uv*.681+.17).rgb;
    vec3 dirt=texture(grime,uv*3.23-.13).rgb;
    vec3 painted=rgb;
    float metal=.0;
    float rough=.64;
    float ao=mask.r;
    float polish=.0;
    float scale=.8;
    if (cylinder) {
        float steel=COLOR.b;
        float y=local_point.y;
        float u=-atan(local_point.z,local_point.x)*half_size.x;
        float seam=abs(u+.327);
        float rib=abs(abs(y)-.142);
        float rim=abs(y)-half_size.y+.027;
        float rust=mix(grit.b,dirt.r,.319)*.62+(.5-mask.b*.418)*.83+grit.r*.31;
        rust+=.114*smoothstep(-.032,.0,rim)+.114*(1.-smoothstep(.011,.026,rib));
        rust+=.154*(1.-smoothstep(.0012,.004,seam));
        rust+=.189*(1.-smoothstep(-half_size.y,-half_size.y+.153,y));
        rust=smoothstep(.691,.822,rust);
        float w=abs(y-.248);
        vec3 enamel=tint*(.62+grit.b*.621);
        vec3 faded=vec3(.454,.383,.252);
        float stripe=(1.-smoothstep(.031,.035,w))+smoothstep(.044,.045,w)*(1.-smoothstep(.048,.05,w));
        float stamp=crate_number(vec2(u,y+.013));
        enamel=mix(enamel,faded,clamp(stripe*.72+stamp*.819,.0,1.)*smoothstep(.19,.62,dirt.g));
        enamel=mix(enamel,vec3(.215,.195,.162),steel);
        vec3 oxide=rgb*vec3(1.,.693,.53)*1.116;
        painted=mix(enamel,oxide,rust);
        rough=mix(.356+grit.g*.185,max(.412,mask.g),rust);
        metal=mix(.255+.526*steel,mask.b*.62,rust);
        scale=.51+rust*.85;
        polish=.24*(1.-rust);
        ao=mix(.95,mask.r,rust);
    } else {
        float nail=COLOR.b;
        float wear=COLOR.r;
        float cracks=smoothstep(.615,.882,grit.g*.67+dirt.b*.33);
        vec3 wood=rgb*tint*mix(1.14,1.68,wear)*mix(1.,.65,cracks);
        wood*=.426+.621*grit.b;
        float tip=smoothstep(.0,.076,half_size.x-abs(local_point.x));
        wood*=.717+.283*tip;
        vec3 iron=vec3(.112,.084,.052)*(.36+.92*dirt.b);
        painted=mix(wood,iron,nail)*COLOR.g;
        rough=mix(.427+mask.g*.359,.376,nail);
        metal=nail*.736;
        scale=mix(1.18,.27,nail);
    }
    float damp=waterline*(1.-smoothstep(-.002,.066,world.y))*(.584+.392*grit.b);
    painted*=1.-.56*damp;
    rough=mix(rough,.186,damp);
    polish+=.36*damp;
    if (stained) {
        vec2 wet=film_at(local_point,n);
        float level=smoothstep(.037+.086*dirt.r,.421,wet.r);
        painted=mix(painted,coating_tint(wet,dirt.b),level);
        metal*=1.-level;
        rough=mix(rough,.399-.309*wet.g,level);
        polish=mix(polish,.751*wet.g,level);
        scale*=1.-.814*level*wet.g;
    }
    ALBEDO=painted;
    AO=ao;
    ROUGHNESS=clamp(.065+rough,.245,.97);
    METALLIC=metal;
    SPECULAR=.391+.091*polish;
    CLEARCOAT=.66*polish;
    CLEARCOAT_ROUGHNESS=.428;
    NORMAL_MAP=texture(relief,uv).rgb;
    NORMAL_MAP_DEPTH=scale;
}
