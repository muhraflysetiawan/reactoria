shader_type canvas_item;

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform int mode = 0; // 0 = vignette fade, 1 = diagonal wipe, 2 = radial alchemy iris
uniform float aspect = 1.7778;
uniform vec4 bg_color : source_color = vec4(0.078, 0.078, 0.11, 1.0);
uniform vec4 edge_color : source_color = vec4(0.40, 0.72, 0.65, 1.0);

void fragment() {
	float p = clamp(progress, 0.0, 1.0);
	float field = 0.0;
	if (mode == 1) {
		field = clamp(UV.x * 0.65 + UV.y * 0.35, 0.0, 1.0);
	} else if (mode == 2) {
		float safe_aspect = max(aspect, 0.5);
		vec2 delta = (UV - vec2(0.5)) * vec2(safe_aspect, 1.0);
		float max_r = 0.5 * length(vec2(safe_aspect, 1.0));
		field = 1.0 - clamp(length(delta) / max(max_r, 0.001), 0.0, 1.0);
	} else {
		float dist = length(UV - vec2(0.5)) * 1.4142;
		field = 1.0 - clamp(dist * 0.45, 0.0, 0.45);
	}

	float feather = 0.085;
	float cutoff = mix(-feather, 1.0 + feather, p);
	float mask = 1.0 - smoothstep(cutoff - feather, cutoff, field);

	float band = smoothstep(cutoff - feather * 1.35, cutoff - feather * 0.45, field)
	           * (1.0 - smoothstep(cutoff - feather * 0.45, cutoff + feather * 0.25, field));
	float edge_vis = smoothstep(0.0, 0.12, p) * (1.0 - smoothstep(0.88, 1.0, p));

	vec3 col = mix(bg_color.rgb, edge_color.rgb, clamp(band * edge_vis * 0.85, 0.0, 1.0));
	float alpha = clamp(mask + band * edge_vis * 0.45, 0.0, 1.0) * bg_color.a;
	COLOR = vec4(col, alpha);
}

