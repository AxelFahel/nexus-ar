shader_type canvas_item;

uniform float desat_amount : hint_range(0.0, 1.0) = 0.0;
uniform float darken_amount : hint_range(0.0, 0.85) = 0.0;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;

void fragment() {
	vec4 src = texture(screen_tex, SCREEN_UV);
	float luma = dot(src.rgb, vec3(0.299, 0.587, 0.114));
	vec3 gray = vec3(luma) * vec3(0.92, 0.96, 1.0);
	vec3 mixed = mix(src.rgb, gray, desat_amount);
	// Soft vignette keeping environment silhouette clearly legible
	float d = length((UV - 0.5) * vec2(1.5, 1.6));
	float vig = smoothstep(0.35, 1.25, d) * 0.35;
	mixed *= (1.0 - darken_amount - vig * desat_amount);
	COLOR = vec4(mixed, clamp(desat_amount * 1.15, 0.0, 1.0));
}
