//!HOOK OUTPUT
//!BIND HOOKED
//!DESC HDR highlight chroma
vec4 hook() {
    vec4 c = HOOKED_tex(HOOKED_pos);
    float peak = max(max(c.r, c.g), c.b);
    float low = min(min(c.r, c.g), c.b);
    float chroma = peak - low;
    float weight = smoothstep(0.82, 1.0, peak) *
                   smoothstep(0.35, 0.68, chroma);
    c.rgb += (c.rgb - vec3(peak)) * (0.82 * weight * low / max(chroma, 0.001));
    return c;
}
