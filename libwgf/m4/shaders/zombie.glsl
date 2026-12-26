/* M4's zombies: lit as libwgf's own materials are, with the skin's shade where the atlas's alpha says, and blood where a blow landed. The blood is
 * placed by the body as it was modeled, before its bones move it, so it stays on the skin, the clothes and the armor, and goes on from one part to the next.
 *
 * A model's instance value has its wound (Gore.hx): 8 * the side it was struck from, of 8, + 64 * its number, of 16, + how bloody it is, 0 to 7, with the hit's
 * flash, less than a half, added to it. */
@block vertex
layout(location=8) out vec3 body_pos;
void wgf_vertex(inout vec3 position, inout vec3 normal) { body_pos = position; }
@end

@fs fs
@include_block wgf_surface
layout(location=8) in vec3 body_pos;
layout(binding=2) uniform params {
    vec4 blood;       /* the blood's color */
    float roughness;
    float height;     /* the wound's middle, in meters over the feet, and how far out toward the blow */
    float depth;
    float reach;      /* how far the blood goes from there on the bloodiest */
    float spots;      /* the noise's width, in meters */
};
layout(binding=0) uniform texture2D color_tex;
layout(binding=0) uniform sampler color_smp;
layout(binding=1) uniform texture2D normal_tex;
layout(binding=1) uniform sampler normal_smp;
layout(binding=2) uniform texture2D surface_tex;
layout(binding=2) uniform sampler surface_smp;
layout(binding=3) uniform texture2D noise_tex;
layout(binding=3) uniform sampler noise_smp;

void main() {
    /* The value is the same all over the model, but for what the interpolation loses. */
    float whole = floor(wgf_instance_value + 0.01);
    float flash = clamp(wgf_instance_value - whole, 0.0, 0.5);
    float number = floor(whole / 64.0);
    float side = floor((whole - number * 64.0) / 8.0);
    float level = whole - number * 64.0 - side * 8.0;

    vec4 base = texture(sampler2D(color_tex, color_smp), wgf_uv0);
    vec3 albedo = wgf_srgb_to_linear(base.rgb) * wgf_color.rgb * mix(vec3(1.0), wgf_tint.rgb, base.a);
    vec3 surface = texture(sampler2D(surface_tex, surface_smp), wgf_uv0).rgb;
    float metallic = surface.b;
    float rough = surface.g;
    if (level > 0.5) {
        float turn = side * 0.78539816;
        vec3 off = body_pos - vec3(sin(turn) * depth, height, cos(turn) * depth);
        /* It runs down farther than it goes up or around. */
        off.y *= off.y < 0.0 ? 0.6 : 1.1;
        vec2 at = vec2(body_pos.x + body_pos.z * 0.8, (body_pos.y + body_pos.z * 0.3) * 0.6) / spots + number * vec2(0.37, 0.61);
        float noise = textureLod(sampler2D(noise_tex, noise_smp), at, 0.0).r;
        float deep = 0.55 - length(off) / (reach * level / 7.0) + (noise - 0.5) * 1.1;
        float cover = smoothstep(0.0, 0.06, deep);
        albedo = mix(albedo, blood.rgb * mix(1.0, 0.55, clamp(deep * 1.5, 0.0, 1.0)), cover);
        metallic *= 1.0 - cover;
        rough = mix(rough, roughness, cover);
    }
    vec3 normal = wgf_normal_mapped(texture(sampler2D(normal_tex, normal_smp), wgf_uv0).xyz);
    vec3 color = wgf_lit(albedo, metallic, rough, normal);
    /* The atlas's shade holds back the ambient light alone. */
    color -= wgf_ambient() * (1.0 - surface.r) * (albedo * (1.0 - metallic) + mix(vec3(0.04), albedo, metallic));
    wgf_output_untinted(mix(color, vec3(1.0), flash), 1.0);
}
@end
