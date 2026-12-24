// A zombie's skin in its own color: the base color's alpha is 1 on skin and 0 on clothes.
instance uniform vec3 skin;

void surface(inout Surface s) {
	s.albedo *= mix(vec3(1.0), skin, s.alpha);
	s.alpha = 1.0;
}
