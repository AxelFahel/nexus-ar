shader_type canvas_item;

// NEXUS AR Bodycam — Authentic body-worn tactical camera post-processing shader.
// Lightweight single-pass Mobile shader: wide-angle barrel distortion, subtle CMOS micro-grain,
// optical edge vignette, filmic tactical tone curve, peripheral chromatic aberration,
// and organic damage shock/desaturation keeping center clear and readable.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float distortion : hint_range(0.0, 0.25) = 0.085;
uniform float grain_amount : hint_range(0.0, 0.08) = 0.024;
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.42;
uniform float chroma_strength : hint_range(0.0, 0.025) = 0.0022;
uniform float damage_intensity : hint_range(0.0, 1.0) = 0.0;
uniform float low_hp_desat : hint_range(0.0, 0.9) = 0.0;
uniform float time_sec = 0.0;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

vec2 barrel_uv(vec2 uv, float k) {
	vec2 p = uv * 2.0 - 1.0;
	float r2 = dot(p, p);
	// Scale slightly inward so distorted corners never sample outside [0..1]
	vec2 d = p * (1.0 + k * r2) / (1.0 + k * 1.15);
	return d * 0.5 + 0.5;
}

void fragment() {
	vec2 uv = barrel_uv(SCREEN_UV, distortion);
	vec2 centered = uv - 0.5;
	float dist = length(centered * vec2(1.15, 1.0));

	// Peripheral optical chromatic aberration (amplified briefly on virtual damage)
	float ca = (chroma_strength + damage_intensity * 0.011) * smoothstep(0.18, 0.78, dist);
	vec2 dir = normalize(centered + vec2(0.0001));
	float r = texture(screen_tex, clamp(uv + dir * ca, vec2(0.001), vec2(0.999))).r;
	float g = texture(screen_tex, clamp(uv, vec2(0.001), vec2(0.999))).g;
	float b = texture(screen_tex, clamp(uv - dir * ca, vec2(0.001), vec2(0.999))).b;
	vec3 col = vec3(r, g, b);

	// Subtle peripheral blur on impact (4-tap radial average outside center)
	if (damage_intensity > 0.02) {
		float blur_r = damage_intensity * 0.0075 * smoothstep(0.22, 0.72, dist);
		vec3 blur_col = (
			texture(screen_tex, clamp(uv + vec2(blur_r, blur_r), vec2(0.001), vec2(0.999))).rgb +
			texture(screen_tex, clamp(uv + vec2(-blur_r, blur_r), vec2(0.001), vec2(0.999))).rgb +
			texture(screen_tex, clamp(uv + vec2(blur_r, -blur_r), vec2(0.001), vec2(0.999))).rgb +
			texture(screen_tex, clamp(uv + vec2(-blur_r, -blur_r), vec2(0.001), vec2(0.999))).rgb
		) * 0.25;
		col = mix(col, blur_col, clamp(damage_intensity * 0.75, 0.0, 0.75));
	}

	// Tactical bodycam filmic contrast & subtle bleach-bypass tone (natural, less cartoon-neon)
	float luma = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(col, vec3(luma), 0.16 + low_hp_desat * 0.72);
	// Slight cool shadow tint + crisp micro-contrast
	col = clamp((col - 0.5) * 1.12 + 0.5, 0.0, 1.0);
	col *= vec3(0.97, 0.99, 1.02);

	// Subtle animated CMOS sensor grain
	float n = hash12(floor(uv * vec2(640.0, 360.0)) + fract(time_sec * 17.3) * 100.0) - 0.5;
	col += n * (grain_amount + damage_intensity * 0.025);

	// Wide-angle bodycam optical vignette + visceral dark crimson peripheral impact / low-HP stress pulse
	float vig = smoothstep(0.46, 0.96, dist);
	col *= (1.0 - vig * vignette_strength);
	float stress_pulse = low_hp_desat * (0.28 + 0.14 * sin(time_sec * 5.2));
	float red_fx = clamp(max(damage_intensity, stress_pulse), 0.0, 1.0);
	if (red_fx > 0.01) {
		float dmg_edge = smoothstep(0.24, 0.86, dist) * red_fx;
		col = mix(col, vec3(0.54, 0.035, 0.03), clamp(dmg_edge * 0.86, 0.0, 0.88));
	}

	COLOR = vec4(clamp(col, 0.0, 1.0), 1.0);
}
