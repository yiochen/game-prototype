shader_type canvas_item;
// A CSS box, so the shared widgets (scripts/ui/) draw what design/ui-kit/ui-kit.css draws.
// mode 0 paints the box: background (flat, vertical gradient or a tiled texture), up to two
// inset box-shadows, then the border. mode 1 paints one outer box-shadow.
// Lengths are in the ColorRect's local pixels; box is the border box (x, y, w, h);
// radii are top-left, top-right, bottom-right, bottom-left; borders are left, top, right, bottom.
uniform int mode = 0;
uniform vec2 rect_size = vec2(100.0, 40.0);
uniform vec4 box = vec4(0.0, 0.0, 100.0, 40.0);
uniform vec4 radii = vec4(0.0);
uniform vec4 fill_top : source_color = vec4(1.0);
uniform vec4 fill_bottom : source_color = vec4(1.0);
uniform bool use_texture = false;
uniform sampler2D grain : source_color, repeat_enable, filter_linear_mipmap;
uniform vec2 texture_size = vec2(440.0, 27.0);
uniform vec2 texture_offset = vec2(0.0);
uniform vec4 borders = vec4(0.0);
uniform vec4 border_color : source_color = vec4(0.0);
// inset shadows: offset.xy, blur, spread
uniform vec4 inset_a = vec4(0.0);
uniform vec4 inset_a_color : source_color = vec4(0.0);
uniform vec4 inset_b = vec4(0.0);
uniform vec4 inset_b_color : source_color = vec4(0.0);
// outer shadow (mode 1): offset.xy, blur, spread
uniform vec4 shadow = vec4(0.0);
uniform vec4 shadow_color : source_color = vec4(0.0);

float rounded(vec2 p, vec2 origin, vec2 size, vec4 r) {
	vec2 h = size * 0.5;
	vec2 q = p - origin - h;
	float c = q.x < 0.0 ? (q.y < 0.0 ? r.x : r.w) : (q.y < 0.0 ? r.y : r.z);
	c = min(c, min(h.x, h.y));
	vec2 d = abs(q) - h + c;
	return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0) - c;
}

float erf_approx(float x) {
	float a = 0.147;
	float x2 = x * x;
	return sign(x) * sqrt(1.0 - exp(-x2 * (1.27323954 + a * x2) / (1.0 + a * x2)));
}

// Coverage of a shape with signed distance d, blurred like CSS (sigma = blur / 2).
float cover(float d, float blur) {
	if (blur < 0.01) return clamp(0.5 - d, 0.0, 1.0);
	return 0.5 * (1.0 - erf_approx(d / (blur * 0.5 * 1.41421356)));
}

vec4 over(vec4 top, vec4 under) {
	float a = top.a + under.a * (1.0 - top.a);
	if (a <= 0.0) return vec4(0.0);
	return vec4((top.rgb * top.a + under.rgb * under.a * (1.0 - top.a)) / a, a);
}

void fragment() {
	vec2 p = UV * rect_size;
	if (mode == 1) {
		vec2 spread = vec2(shadow.w);
		float d = rounded(p, box.xy + shadow.xy - spread, box.zw + spread * 2.0, max(radii + shadow.w, vec4(0.0)));
		COLOR = vec4(shadow_color.rgb, shadow_color.a * cover(d, shadow.z));
	} else {
		float outer = rounded(p, box.xy, box.zw, radii);
		float inside = clamp(0.5 - outer, 0.0, 1.0);
		vec2 pad_origin = box.xy + borders.xy;
		vec2 pad_size = box.zw - borders.xy - borders.zw;
		vec4 pad_radii = max(radii - vec4(max(borders.x, borders.y), max(borders.z, borders.y), max(borders.z, borders.w), max(borders.x, borders.w)), vec4(0.0));
		float padding = rounded(p, pad_origin, pad_size, pad_radii);
		float in_padding = clamp(0.5 - padding, 0.0, 1.0);
		vec4 color;
		if (use_texture) {
			color = texture(grain, (p - texture_offset) / texture_size);
			color = over(color, fill_top);
		} else {
			float t = clamp((p.y - box.y) / max(box.w, 1.0), 0.0, 1.0);
			color = mix(fill_top, fill_bottom, t);
		}
		for (int i = 0; i < 2; i++) {
			vec4 s = i == 0 ? inset_a : inset_b;
			vec4 c = i == 0 ? inset_a_color : inset_b_color;
			if (c.a <= 0.0) continue;
			vec2 o = pad_origin + s.xy + vec2(s.w);
			vec2 z = pad_size - vec2(s.w * 2.0);
			float d = rounded(p, o, z, max(pad_radii - s.w, vec4(0.0)));
			float shade = (1.0 - cover(d, s.z)) * in_padding;
			color = over(vec4(c.rgb, c.a * shade), color);
		}
		float in_border = inside * (1.0 - in_padding);
		if (border_color.a > 0.0 && max(max(borders.x, borders.y), max(borders.z, borders.w)) > 0.0)
			color = over(vec4(border_color.rgb, border_color.a * in_border), color);
		COLOR = vec4(color.rgb, color.a * inside);
	}
}
