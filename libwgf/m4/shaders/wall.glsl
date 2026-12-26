/* M4's walls inside the hall: lit as libwgf's own materials are, by the layer's lights and their shadows, with a hole where a wall
 * stands between the camera and the hero. The hole is a tube around the straight line from the camera to the hero, and its edge is
 * dithered, so nothing is blended. A wall still casts its whole shadow. */
@fs fs
@include_block wgf_surface
layout(binding=2) uniform params {
    vec3 hero;     /* the hero's middle, world space */
    float inner;   /* the hole's radius in meters where it is whole, and where it ends */
    float outer;
    float shown;   /* how open the hole is: 0 where no wall hides the hero, 1 where one does */
    vec2 across;   /* the wall's facing, horizontal: x and z */
    float metal;   /* 1: the surface texture's blue is metallic (a torch's holder), 0: it isn't (stone) */
};
layout(binding=0) uniform texture2D color_tex;
layout(binding=0) uniform sampler color_smp;
layout(binding=1) uniform texture2D normal_tex;
layout(binding=1) uniform sampler normal_smp;
layout(binding=2) uniform texture2D surface_tex;
layout(binding=2) uniform sampler surface_smp;

const float BAYER[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);

void main() {
    /* How open the wall is here: whole within `inner` of the line, and only where the wall is on the camera's side of the hero. That is measured
     * across the wall, as the top of a wall behind the hero is nearer the camera than the hero is. */
    vec3 eye = wgf_camera_position();
    vec3 way = hero - eye;
    float far = length(way);
    float along = dot(wgf_world_pos - eye, way) / far;
    float off = length(wgf_world_pos - (eye + way * (along / far)));
    float side = dot(wgf_world_pos.xz - hero.xz, across) * sign(dot(eye.xz - hero.xz, across));
    float open = shown * (1.0 - smoothstep(inner, outer, off)) * smoothstep(0.0, 0.15, side);
    ivec2 cell = ivec2(gl_FragCoord.xy) & 3;
    if (open > (BAYER[cell.y * 4 + cell.x] + 0.5) / 16.0) {
        discard;
    }

    vec3 albedo = wgf_srgb_to_linear(texture(sampler2D(color_tex, color_smp), wgf_uv0).rgb) * wgf_color.rgb;
    vec3 surface = texture(sampler2D(surface_tex, surface_smp), wgf_uv0).rgb;
    vec3 normal = wgf_normal_mapped(texture(sampler2D(normal_tex, normal_smp), wgf_uv0).xyz);
    wgf_output(wgf_lit(albedo, surface.b * metal, surface.g, normal), 1.0);
}
@end
