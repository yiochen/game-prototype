shader_type canvas_item;
// CSS filter: drop-shadow(offset blur colour) of a texture's alpha. The TextureRect is
// `pad` px larger than the art on every side so the blur can spill; sigma = blur / 2.
uniform vec2 rect_size = vec2(48.0);
uniform float pad = 8.0;
uniform float sigma = 1.5;
uniform vec4 shadow_color : source_color = vec4(0.0, 0.0, 0.0, 0.27);

void fragment() {
	vec2 p = UV * rect_size;
	float total = 0.0;
	float weight = 0.0;
	float step_px = max(sigma * 0.5, 0.5);
	for (int x = -6; x <= 6; x++) {
		for (int y = -6; y <= 6; y++) {
			vec2 o = vec2(float(x), float(y)) * step_px;
			float w = exp(-dot(o, o) / (2.0 * sigma * sigma + 0.0001));
			vec2 uv = (p + o - vec2(pad)) / (rect_size - vec2(pad * 2.0));
			float inside = step(0.0, uv.x) * step(0.0, uv.y) * step(uv.x, 1.0) * step(uv.y, 1.0);
			total += texture(TEXTURE, clamp(uv, 0.0, 1.0)).a * inside * w;
			weight += w;
		}
	}
	COLOR = vec4(shadow_color.rgb, shadow_color.a * total / weight);
}
