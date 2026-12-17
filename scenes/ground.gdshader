shader_type spatial;
render_mode cull_disabled;
varying vec3 world;
uniform vec3 colour : source_color = vec3(0.0, 0.54, 0.25);
void vertex() { world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	// Studs every 0.25 m on baseplates 8 m across, drawn flat and faded out far away.
	vec2 at = fract(world.xz / 0.25) - 0.5;
	float near = 1.0 - smoothstep(12.0, 35.0, length(VERTEX));
	float top = 1.0 - smoothstep(0.28, 0.32, length(at));
	float shade = smoothstep(0.28, 0.32, length(at)) * (1.0 - smoothstep(0.34, 0.46, length(at - vec2(0.06, 0.08))));
	vec2 plate = abs(fract(world.xz / 8.0) - 0.5);
	float seam = step(0.4985, max(plate.x, plate.y)) * near;
	vec2 tile = floor(world.xz / 8.0);
	float odd = mod(tile.x + tile.y, 2.0);
	ALBEDO = colour * (1.0 + 0.1 * odd + near * (0.25 * top - 0.35 * shade) - 0.4 * seam);
	ROUGHNESS = 0.45;
	SPECULAR = 0.2;
}
