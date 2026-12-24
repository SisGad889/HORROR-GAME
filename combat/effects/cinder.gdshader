shader_type spatial;
render_mode blend_add,depth_draw_never,cull_disabled,unshaded,shadows_disabled;
varying flat vec4 heat;
varying float head;
void vertex() {
    // Keep fast, millimetre-wide metal fragments from falling between pixels.
    // Only expand across the velocity vector. Dim the expanded footprint.
    float pixel=2.*max(.0,-MODELVIEW_MATRIX[3].z)/(VIEWPORT_SIZE.y*abs(PROJECTION_MATRIX[1][1]));
    float radius=length(MODELVIEW_MATRIX[0].xyz);
    float gain=max(1.,min(.0056,pixel*.941)/max(.0001,radius));
    VERTEX.xy*=gain;
    heat=COLOR;
    heat.a/=sqrt(gain);
    head=.5+.5*VERTEX.z;
}
void fragment() {
    ALBEDO=heat.rgb*(3.+heat.a*4.);
    ALPHA=heat.a*(.22+.78*smoothstep(.0,.79,head));
}
