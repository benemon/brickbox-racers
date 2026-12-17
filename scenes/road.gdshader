shader_type spatial;
uniform float half_width = 7.5;
// UV is metres to the left of the middle, then metres past the start line.
// COLOR is black where the road crosses itself, and the edge lines are bold dashes.
// The road falls a hair's breadth, so that the stretch driven first lies on top there.
void vertex() { VERTEX.y += 0.02 - UV.y * 0.00001; }
void fragment() {
	float near = 1.0 - smoothstep(12.0, 35.0, length(VERTEX));
	vec2 seam = abs(fract(UV) - 0.5);
	vec3 base = vec3(0.13, 0.13, 0.14) * (1.0 - 0.35 * near * step(0.488, max(seam.x, seam.y)));
	if (UV.y < 1.0) {
		vec2 square = floor(UV / 0.5);
		base = vec3(mod(square.x + square.y, 2.0) * 0.85 + 0.02);
	} else if (abs(UV.x) < half_width - 0.3 && (COLOR.r > 0.5 ? abs(UV.x) > half_width - 0.45 : abs(UV.x) > half_width - 0.8 && fract(UV.y / 3.0) < 0.6)) {
		base = vec3(0.8);
	}
	ALBEDO = base;
	ROUGHNESS = 0.5;
	SPECULAR = 0.25;
}
