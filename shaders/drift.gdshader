shader_type fog;
// A cold layer lying over the floor drain. All positions are in world
// metres so adjoining slabs and moving cameras sample the same flow.
uniform sampler3D field : filter_linear, repeat_enable;
uniform vec3 hull;
uniform vec3 velocity;

void fog() {
    vec3 p=WORLD_POSITION;
    vec3 r=p-hull;
    vec2 v=velocity.xz;
    float speed=length(v);
    vec2 forward=v/max(speed,.01);
    float along=dot(r.xz,forward);
    float across=dot(r.xz,vec2(-forward.y,forward.x));
    float sweep=exp(-.51*along*along-1.47*across*across)*smoothstep(.2,2.4,speed);
    vec3 advect=vec3(.039,.015,-.021)*TIME;
    vec3 q=p*vec3(.166,.384,.151)-advect*.28;
    vec4 curls=textureLod(field,q,.0);
    q+=.132*(curls.rgb-.5);
    q.xz-=sweep*v*.046;
    q.y-=sweep*.244;
    float humidity=textureLod(field,q*1.72+advect*.167,.0).a;
    float high=.32+.713*curls.a+.43*humidity+.214*sweep;
    float veil=1.-smoothstep(.014,high,p.y);
    float shape=smoothstep(.19,.727,mix(curls.a,humidity,.64));
    DENSITY=smoothstep(-.01,.087,p.y)*veil*(.009+.046*shape)*(1.-sweep*.44);
    ALBEDO=vec3(.68,.69,.721);
}
