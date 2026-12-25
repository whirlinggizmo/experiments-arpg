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
    float roughness = clamp(surface.g, 0.05, 1.0);
    float metallic = surface.b * metal;

    /* The normal map, in a frame worked out from the pixel's neighbours, so the mesh needs no tangents. */
    vec3 n = normalize(wgf_normal) * (gl_FrontFacing ? 1.0 : -1.0);
    vec3 dp1 = dFdx(wgf_world_pos), dp2 = dFdy(wgf_world_pos);
    vec2 duv1 = dFdx(wgf_uv0), duv2 = dFdy(wgf_uv0);
    vec3 dp2perp = cross(dp2, n), dp1perp = cross(n, dp1);
    vec3 t = dp2perp * duv1.x + dp1perp * duv2.x;
    vec3 b = dp2perp * duv1.y + dp1perp * duv2.y;
    float scale = inversesqrt(max(max(dot(t, t), dot(b, b)), 1e-12));
    vec3 mapped = texture(sampler2D(normal_tex, normal_smp), wgf_uv0).xyz * 2.0 - 1.0;
    n = normalize(t * scale * mapped.x + b * scale * mapped.y + n * mapped.z);

    vec3 v = normalize(eye - wgf_world_pos);
    vec3 f0 = mix(vec3(0.04), albedo, metallic);
    vec3 diffuse = albedo * (1.0 - metallic);
    float a = roughness * roughness, a2 = a * a;
    float n_v = max(dot(n, v), 1e-4);
    vec3 lit = diffuse * wgf_ambient();
    for (int i = 0; i < 8; i++) {
        if (i >= wgf_light_count()) {
            break;
        }
        vec3 l;
        vec3 radiance = wgf_light(i, wgf_world_pos, l);
        float n_l = dot(n, l);
        if (n_l <= 0.0) {
            continue;
        }
        float shows = wgf_light_specular(i);
        vec3 arriving = radiance * (n_l * wgf_shadow(i, wgf_world_pos, n));
        if (shows <= 0.0) {
            // A light without a highlight: the diffuse term alone, as libwgf's own materials have it.
            lit += arriving * diffuse / 3.14159265;
            continue;
        }
        vec3 h = normalize(v + l);
        float n_h = max(dot(n, h), 0.0), v_h = max(dot(v, h), 0.0);
        float d = n_h * n_h * (a2 - 1.0) + 1.0;
        float ggx = a2 / (3.14159265 * d * d);
        float vis = 0.5 / max(n_l * sqrt(n_v * n_v * (1.0 - a2) + a2) + n_v * sqrt(n_l * n_l * (1.0 - a2) + a2), 1e-4);
        vec3 fresnel = f0 + (1.0 - f0) * pow(1.0 - v_h, 5.0);
        lit += arriving * (diffuse * (1.0 - fresnel) / 3.14159265 + shows * fresnel * (ggx * vis));
    }
    wgf_output(lit, 1.0);
}
@end
