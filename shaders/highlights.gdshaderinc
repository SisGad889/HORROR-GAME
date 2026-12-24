// Broaden only highlights whose normals change appreciably across one pixel.
// This leaves the normal map and its diffuse relief intact.
float filtered_roughness(float base,vec3 n,vec2 slopes) {
    vec3 nx=dFdx(n), ny=dFdy(n);
    vec2 sx=dFdx(slopes), sy=dFdy(slopes);
    float variance=dot(nx,nx)+dot(ny,ny)+dot(sx,sx)+dot(sy,sy);
    return min(1.,sqrt(base*base+min(.057,variance*.154)));
}
