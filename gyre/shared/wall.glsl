// A piece of a wall inside the hall, with a hole where a wall hides the hero from the camera: a tube around the straight line from the
// camera to the hero's middle, on the camera's side of the hero, its edge dithered. The wall casts its whole shadow.
uniform vec3 hero;
// How open the hole is, 0 to 1, and its radius where it is whole and where it ends, in meters.
uniform float opened;
uniform float inner;
uniform float outer;
// The way the piece faces, on x and z.
uniform float facingX;
uniform float facingZ;

void surface(inout Surface s) {
	if (gyre_in_shadow_pass() || opened <= 0.0)
		return;
	vec3 way = hero - s.cameraPosition;
	float far = length(way);
	float along = dot(s.worldPosition - s.cameraPosition, way) / far;
	float off = length(s.worldPosition - (s.cameraPosition + way * (along / far)));
	// Measured across the wall, as the top of a wall behind the hero is nearer the camera than the hero is.
	vec2 facing = vec2(facingX, facingZ);
	float side = dot(s.worldPosition.xz - hero.xz, facing) * sign(dot(s.cameraPosition.xz - hero.xz, facing));
	float open = opened * (1.0 - smoothstep(inner, outer, off)) * smoothstep(0.0, 0.15, side);
	// A 4 by 4 ordered dither.
	ivec2 cell = ivec2(gl_FragCoord.xy) & 3;
	int crossed = cell.x ^ cell.y;
	int order = ((crossed & 1) << 3) | ((cell.y & 1) << 2) | (crossed & 2) | ((cell.y & 2) >> 1);
	if (open > (float(order) + 0.5) / 16.0)
		discard;
}
