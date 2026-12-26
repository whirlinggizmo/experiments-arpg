// A zombie's skin in its own color, as shared/skin.glsl, and blood where a blow landed (docs/SPEC.md, `decals.bodies`). The blood is placed by the
// body as it is modeled, before its bones move it, so it goes on from one part to the next.
instance uniform vec3 skin;
// How bloody it is, 0 to 7, plus 8 times the side it was struck on, 0 to 7, plus 64 times its number, 0 to 15 (Gore).
instance uniform float wound;

uniform vec4 blood;
uniform float bloodRoughness;
// The wound's middle over the feet and out toward its side, how far it goes at its bloodiest, and the noise's width, in meters.
uniform float height;
uniform float depth;
uniform float reach;
uniform float spots;
uniform sampler2D noise;

void surface(inout Surface s) {
	s.albedo *= mix(vec3(1.0), skin, s.alpha);
	s.alpha = 1.0;
	int code = int(wound + 0.5), level = code & 7;
	if (level == 0)
		return;
	float turn = float((code >> 3) & 7) * 0.78539816, number = float(code >> 6);
	vec3 p = s.modelPosition, off = p - vec3(sin(turn) * depth, height, cos(turn) * depth);
	// It runs down farther than it goes up or around.
	off.y *= off.y < 0.0 ? 0.6 : 1.1;
	vec2 at = vec2(p.x + 0.8 * p.z, 0.6 * (p.y + 0.3 * p.z)) / spots + number * vec2(0.37, 0.61);
	float n = textureLod(noise, at, 0.0).r;
	float deep = 0.55 - length(off) / (reach * float(level) / 7.0) + 1.1 * (n - 0.5);
	float cover = smoothstep(0.0, 0.06, deep);
	s.albedo = mix(s.albedo, blood.rgb * mix(1.0, 0.55, clamp(1.5 * deep, 0.0, 1.0)), cover);
	s.metallic *= 1.0 - cover;
	s.roughness = mix(s.roughness, bloodRoughness, cover);
}
