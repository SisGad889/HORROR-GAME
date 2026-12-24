// Linear reflectance. The film absorbs green and blue early, then red as
// the optical path grows. Specular reflection belongs to the free surface.
vec3 blood_pigment(float thickness) {
    float h = clamp(thickness,0.,1.);
    return vec3(.00964,.000221,.000447)
        + vec3(.105,.00452,.00496)*exp2(-h*vec3(4.14,9.01,7.36));
}
