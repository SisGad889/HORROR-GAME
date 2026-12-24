shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://shaders/blood_color.gdshaderinc"

uniform bool continuous = false;
uniform vec3 anchor;
uniform float flow_time;
uniform sampler2D marbling : filter_linear_mipmap,repeat_enable;
varying vec3 travel;
varying vec3 pigment;
varying float bridge;

void vertex() {
    travel=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz-anchor;
    if (continuous) {
        bridge = .17;
        pigment = blood_pigment(.929);
    } else {
        float q = INSTANCE_CUSTOM.r;
        bridge = INSTANCE_CUSTOM.g;
        // A filament is thinner halfway between two cohesive masses.
        float neck = 1.0 - .196*bridge*(1.0-VERTEX.y*VERTEX.y);
        float skew = (.063+.318*q)*(1.0-bridge);
        float taper = 1.0+skew*VERTEX.y;
        float y=VERTEX.y;
        float scale=neck*taper;
        float slope=.392*bridge*y*taper+skew*neck;
        NORMAL=normalize(vec3(VERTEX.x,y*scale-(1.-y*y)*slope,VERTEX.z));
        VERTEX.xz *= scale;
        float path = smoothstep(.001,.006,INSTANCE_CUSTOM.b);
        pigment = blood_pigment(.414+.28*path-.213*q+.17*bridge);
    }
}

void fragment() {
    float rim = pow(1.-clamp(dot(NORMAL,VIEW),0.,1.),2.3);
    ALBEDO = pigment*(.94+.28*rim);
    SPECULAR = .423;
    float thin = clamp(length(fwidth(NORMAL)) * 2.8, .0, 1.);
    ROUGHNESS = .169+.023*bridge+(continuous?.088:.142)*thin;
    if (continuous) {
        // Trace the falling film back to its time of discharge. Transport
        // small surface ripples and the darker body of the clot together.
        float y=max(.0,-travel.y);
        float flight=(sqrt(1.23+19.62*y)-1.109)/9.81;
        float age=flow_time-flight+.55*max(travel.y,.0);
        vec2 wet=vec2(4.8*travel.x+3.1*travel.z,.79*age+.46*travel.x-1.11*travel.z);
        vec3 veins=texture(marbling,wet*.626+.71).rgb;
        vec3 cells=texture(marbling,wet*vec2(2.277,3.988)).rgb;
        float clots=smoothstep(.294,.695,veins.b*.673+.327*cells.r);
        ALBEDO*=.736+.62*clots+.156*(cells.b-.449);
        ROUGHNESS+=.096*veins.r-.041*clots;
        NORMAL=normalize(NORMAL+vec3(veins.b-.5,cells.b-.51,veins.r-.45)*.49);
    }
    BACKLIGHT = pigment * (.22+.46*rim);
    CLEARCOAT = .391;
    CLEARCOAT_ROUGHNESS = continuous ? .198 : .203+.084*thin;
}
