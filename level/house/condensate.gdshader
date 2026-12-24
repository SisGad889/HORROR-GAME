shader_type fog;
// The cooled plume slows down and lifts off the high-pressure core.
// Its small local volume scatters the same lights as the basement haze.
uniform sampler3D field : filter_linear, repeat_enable;
uniform vec3 source;
uniform vec3 travel;
uniform float lift;
uniform float concentration;
uniform vec2 supply = vec2(1.);

void fog() {
    vec3 p=WORLD_POSITION-source;
    float t=p.x/travel.x;
    float along=clamp(t,.0,1.);
    float size=.083+.236*along;
    float centre=travel.y*along+lift*along*along+.187*along+.34*(1.-supply.y);
    vec3 wind=travel*.19+vec3(.0,.31,.0);
    vec4 eddy=textureLod(field,(p-.58*wind*TIME)*.916,.0);
    vec4 curl=textureLod(field,(p-.38*wind*TIME)*1.69+.175*eddy.xyz,.0);
    vec2 offset=vec2(p.y-centre,p.z)+.37*size*(eddy.xy-.5);
    offset.y*=1.33;
    offset.x*=mix(1.03,.664,smoothstep(-.07,.23,offset.x));
    float spread=exp2(-dot(offset,offset)/(size*size));
    float envelope=smoothstep(.0,.269,t)*(1.-smoothstep(.76,1.187,t));
    DENSITY=supply.y*concentration*envelope*spread*(.17+.81*eddy.a+.795*curl.a);
    ALBEDO=vec3(.747,.791,.827);
}
