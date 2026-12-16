shader_type canvas_item;

uniform vec4 outer_color : source_color = vec4(0.0, 0.898, 0.937, 1.0);
uniform vec4 core_color : source_color = vec4(1.0, 0.22, 0.65, 1.0);
uniform float time_sec = 0.0;
uniform float hit_flash : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float ang = atan(p.y, p.x);

	float outer_ring = smoothstep(0.95, 0.90, r) * smoothstep(0.76, 0.82, r);
	float seg_mask = step(-0.2, sin(ang * 4.0 + time_sec * 2.0));
	float mid_ring = smoothstep(0.66, 0.62, r) * smoothstep(0.50, 0.54, r);
	float core_disc = smoothstep(0.36, 0.28, r);
	float scan = 0.85 + 0.15 * sin(UV.y * 90.0 - time_sec * 6.0);

	vec3 col = outer_color.rgb * (outer_ring * (0.55 + 0.45 * seg_mask))
	         + mix(outer_color.rgb, core_color.rgb, 0.65) * mid_ring * 0.95
	         + core_color.rgb * core_disc * 0.85;
	col = mix(col, vec3(1.0, 1.0, 1.0), hit_flash * 0.75);
	float alpha = clamp((outer_ring * 0.9 + mid_ring * 0.85 + core_disc * 0.55) * scan, 0.0, 0.95);
	COLOR = vec4(col, alpha);
}
