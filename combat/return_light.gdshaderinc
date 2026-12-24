// Only the muzzle transient is evaluated here. The scene and its measured
// secondary lights use the renderer's spatial lighting and BRDF.
uniform vec3 key_aim=vec3(0.,1.,0.);
uniform vec4 flash_at=vec4(0.);

vec3 bounce(vec3 pixel,vec3 n,vec3 look,vec3 color,float rough,float metal,float polish) {
    if (flash_at.w<=0.) return vec3(0.);
    vec3 ray=reflect(-look,n);
    float fresnel=pow(1.-clamp(dot(n,look),.0,1.),3.);
    vec3 f0=mix(vec3(.041),color,metal);
    vec3 coat=f0+(.83-f0)*fresnel;
    vec3 emitter=flash_at.xyz-pixel;
    float power=flash_at.w*.027/(.037+dot(emitter,emitter));
    vec3 beam=normalize(emitter+vec3(.00001));
    float lobe=pow(max(.0,dot(beam,ray)),mix(29.,4.,rough));
    vec3 flare=vec3(1.,.452,.161)*power*(color*(.213+.787*max(0.,dot(beam,n)))+coat*(.147+2.146*lobe*(1.+polish)));
    return flare;
}
