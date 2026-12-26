shader_type canvas_item;
// Washes whatever the item draws toward one colour, keeping its shape: the
// Join as it would stand, cyan where it fits and red where it does not (#101).
uniform vec4 tint : source_color = vec4(0.44, 0.88, 1.0, 1.0);
uniform float amount = 0.32;

void fragment() {
	COLOR.rgb = mix(COLOR.rgb, tint.rgb, amount);
}
