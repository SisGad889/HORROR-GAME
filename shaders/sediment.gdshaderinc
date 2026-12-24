// Unfold the last few centimetres of plaster onto the slab. The material
// coordinate at the foot of the wall is identical on all three surfaces.
uniform sampler2D sediment : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D aggregate : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grain : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;

void damp_edge(vec2 p, float d, float on_wall, inout vec3 base, inout float rough,
        inout float spec, inout vec3 detail, inout float bump) {
    vec2 uv = vec2(p.x*.8-p.y*.6,p.x*.6+p.y*.8);
    vec3 runoff = texture(sediment,uv*.426).rgb;
    vec3 flecks = texture(sediment,uv*2.15+.49).rgb;
    vec3 dust = texture(sediment,uv*6.37+.73).rgb;
    float height = .014 + .232*pow(smoothstep(.23,.734,runoff.b*.72+flecks.r*.28),1.27);
    float band = d*(1.-.33*on_wall) + (flecks.b-.49)*.095 + (dust.b-.52)*.038;
    float crumble = 1.-smoothstep(height*.15,height*.83+.03,band);
    float leach = 1.-smoothstep(.0,.13+height*1.14,band);
    float wash = smoothstep(.239,.69,runoff.r-.37*(flecks.b-.5))*leach;
    float core = 1.-smoothstep(.001,.036,d);
    float w = max(core,clamp(crumble+.074*leach,0.,1.));
    float stone = smoothstep(.549,.727,flecks.b*.53+.47*dust.b);
    vec3 mill = texture(aggregate,uv*1.32+.41).rgb;
    vec3 drift = mix(vec3(.32,.259,.206),vec3(.831,.781,.677),stone);
    drift *= mix(vec3(.968,.928,.865),vec3(.366,.428,.395),wash);
    base = mix(base*(1.-leach*.27),mill*drift*(.606+.915*dust.r),w);
    rough = mix(rough,.864-.498*wash-.133*stone,w);
    spec = mix(spec,.275+.21*wash,w);
    detail = mix(detail,texture(grain,uv*1.53+.47).rgb,.549*w);
    bump = mix(bump,1.26+.54*stone,w);
}
