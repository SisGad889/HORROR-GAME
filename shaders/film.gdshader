shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://shaders/blood_color.gdshaderinc"
uniform float drain_end=20.;
uniform sampler2DArray depth_map : filter_linear, repeat_disable;
uniform sampler2D grit : filter_linear_mipmap, repeat_enable;
varying vec3 where;
varying flat float layer;
varying flat vec3 up;

void vertex() {
    layer=float(INSTANCE_ID);
    up=normalize(MODEL_MATRIX[2].xyz);
    where=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}

// Blood on the slab must not bridge the open cells and reveal an
// invisible floor under the bars.
vec4 read_stain(vec2 at) {
    return texture(depth_map,vec3(at,layer));
}

bool above_drain(vec2 at) {
    if (abs(at.x)<.09 && at.y<7.616) return true;
    if (abs(at.y-7.5)<.09 && at.x>=.121 && at.x<drain_end) return true;
    vec2 d0=abs(at-vec2(-.69,-12.1));
    vec2 d1=abs(at-vec2(.65,5.3));
    vec2 d2=abs(at-vec2(15.,8.18));
    return min(min(max(d0.x,d0.y),max(d1.x,d1.y)),max(d2.x,d2.y))<.376;
}

void fragment() {
    if (abs(where.y)<.024 && abs(up.y)>.9 && above_drain(where.xz)) discard;
    vec2 unit=1./vec2(textureSize(depth_map,0).xy);
    vec2 p=unit+vec2(UV.x,1.-UV.y)*(1.-2.*unit);
    float wall=1.-smoothstep(.17,.76,abs(up.y));
    vec2 sample_point=mix(where.xz,vec2(dot(where,cross(vec3(0.,1.,0.),up)),where.y),wall);
    vec3 breakup=texture(grit,sample_point*2.52).rgb;
    vec3 rivet=texture(grit,sample_point*vec2(4.69,.783)).rgb;
    vec3 pores=texture(grit,sample_point*.639).rgb;
    vec2 waviness=vec2(sin(sample_point.y*38.+pores.g*3.),0.);
    p+=wall*unit*clamp((rivet.bg-.5)*.81+(pores.gb-.5)*1.12+.32*waviness,-.79,.79);
    vec2 amount=read_stain(p).rg;
    float edge=.036+.099*breakup.r+wall*(.018+.086*rivet.r);
    if (amount.x<edge) discard;
    float wet=amount.g;
    float crust=1.-smoothstep(edge,.71,amount.r);
    vec2 slope=vec2(read_stain(p-vec2(unit.x,.0)).g-read_stain(p+vec2(unit.x,.0)).g,
                    read_stain(p+vec2(.0,unit.y)).g-read_stain(p-vec2(.0,unit.y)).g);
    vec3 clotted=vec3(.013,.00072,.00081);
    vec3 fresh=blood_pigment(.083+.693*amount.r+.214*wet);
    vec3 pigment=mix(clotted,fresh,.285+.715*smoothstep(.03,.46,wet));
    // Pigment gets darker where mobile blood collects in a deep pool.
    float pool=smoothstep(.366,.981,wet);
    ALBEDO=pigment*(.774+.31*breakup.b)*(1.-.143*crust-.232*pool);
    vec2 g=texture(grit,sample_point*.811).gb-.5;
    ALBEDO=mix(ALBEDO,ALBEDO*(.53+.79*rivet.g+.43*pores.r)+vec3(.0056,.00016,.00012)*crust,wall);
    ROUGHNESS=mix(.493,.163,wet)+.105*breakup.g+wall*(.051+.095*rivet.g);
    vec2 irregular=(.092*(breakup.gb-.5)+.19*g)*(1.-wet*.81);
    irregular+=wall*(.17*(rivet.rg-.5)+.143*(pores.gb-.5))*(1.-wet*.45);
    NORMAL_MAP=vec3(.5+(.253-.135*wall)*slope+irregular,1.);
    SPECULAR=(.393+.139*wet)*(1.-wall*.303);
    CLEARCOAT=wet*(.418-wall*.241);
    CLEARCOAT_ROUGHNESS=.244;
}
