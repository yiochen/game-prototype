shader_type canvas_item;
// Rounds a picture's corners (a sheet's header picture, a plot thumbnail): `size` is the
// control's size and `radius` the corner radius, both in its pixels.
uniform vec2 size = vec2(100.0);
uniform float radius = 10.0;

void fragment() {
	vec2 p = UV * size;
	vec2 q = abs(p - size * 0.5) - (size * 0.5 - vec2(radius));
	float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
	COLOR = texture(TEXTURE, UV) * COLOR;
	COLOR.a *= clamp(0.5 - d, 0.0, 1.0);
}
