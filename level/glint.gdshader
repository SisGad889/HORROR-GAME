shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled;
instance uniform float focus = 0.0;
instance uniform float mark_phase = 0.0;
varying vec3 object_pos;

void vertex() {
    object_pos=VERTEX;
}

void fragment() {
    float edge=pow(1.0-max(0.0,dot(VIEW,NORMAL)),3.1);
    float sweep=fract(TIME*.277+mark_phase)-.5;
    float band=1.-smoothstep(.0,.038,abs(dot(object_pos,vec3(.48,.71,-.18))-sweep));
    float brass=band*band*(.017+.043*edge);
    float opacity=1.-smoothstep(2.5,6.45,length(VERTEX));
    ALBEDO=vec3(1.,.844,.616)*(brass+focus*(.009+.046*edge)+.0035*edge)*opacity;
    ALPHA=1.;
}
