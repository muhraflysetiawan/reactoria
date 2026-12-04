shader_type canvas_item;

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform int mode = 0; // 0 = vignette crossfade, 1 = diagonal bronze wipe, 2 = alchemy portal iris
uniform float aspect = 1.7778;
uniform vec4 bg_color : source_color = vec4(0.078, 0.078, 0.11, 1.0);
uniform vec4 edge_color : source_color = vec4(0.40, 0.72, 0.65, 1.0);

void fragment() {
	float p = clamp(progress, 0.0, 1.0);
	float safe_aspect = max(aspect, 0.5);
	vec2 centered = (UV - vec2(0.5)) * vec2(safe_aspect, 1.0);
	float max_r = 0.5 * length(vec2(safe_aspect, 1.0));
	float r_norm = clamp(length(centered) / max(max_r, 0.001), 0.0, 1.0);

	vec3 col = bg_color.rgb;
	float alpha = 0.0;

	if (mode == 0) {
		float outer_boost = r_norm * 0.28;
		float fade = smoothstep(0.0, 1.0, clamp(p * 1.28 - (0.28 - outer_boost), 0.0, 1.0));
		float shimmer = sin(p * 3.14159265) * 0.10;
		col = mix(bg_color.rgb, edge_color.rgb, shimmer * (0.35 + r_norm * 0.65));
		alpha = fade * bg_color.a;
	} else {
		float field = 0.0;
		float feather = 0.15;
		if (mode == 1) {
			field = clamp(UV.x * 0.65 + UV.y * 0.35, 0.0, 1.0);
		} else {
			field = 1.0 - r_norm;
			feather = 0.14;
		}

		float cutoff = mix(-feather, 1.0 + feather, p);
		float mask = 1.0 - smoothstep(cutoff - feather, cutoff, field);

		float band = smoothstep(cutoff - feather * 1.4, cutoff - feather * 0.45, field)
		           * (1.0 - smoothstep(cutoff - feather * 0.45, cutoff + feather * 0.30, field));
		float edge_vis = smoothstep(0.0, 0.14, p) * (1.0 - smoothstep(0.86, 1.0, p));

		col = mix(bg_color.rgb, edge_color.rgb, clamp(band * edge_vis * 0.85, 0.0, 1.0));
		alpha = clamp(mask + band * edge_vis * 0.40, 0.0, 1.0) * bg_color.a;

		if (mode == 2) {
			float angle = atan(centered.y, centered.x);
			float ring_a = smoothstep(0.012, 0.002, abs(length(centered) - 0.25));
			float ring_b = smoothstep(0.009, 0.002, abs(length(centered) - 0.31));
			float dash = 0.55 + 0.45 * sin(angle * 8.0 + TIME * 1.6);
			float dash_outer = 0.55 + 0.45 * sin(-angle * 12.0 + TIME * 1.1);
			float ring_glow = (ring_a * dash + ring_b * dash_outer * 0.7) * smoothstep(0.35, 0.85, p);
			col = mix(col, edge_color.rgb, clamp(ring_glow * 0.36, 0.0, 0.36));
		}
	}

	COLOR = vec4(col, alpha);
}
