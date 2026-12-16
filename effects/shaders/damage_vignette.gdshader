shader_type canvas_item;

uniform float intensity : hint_range(0.0, 1.0) = 0.0;
uniform vec4 tint_color : source_color = vec4(1.0, 0.204, 0.204, 1.0);
uniform float time_sec = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec2 uv = UV;
	vec2 centered = (uv - 0.5) * 2.0;
	// Preserve clean visibility in the center; focus coral glow strictly at edges
	float dist = length(centered * vec2(0.92, 1.05));
	float edge = smoothstep(0.58, 1.25, dist);

	// Angular digital edge shards near left & right borders (matching Board 2 Panel 3)
	float side_mask = smoothstep(0.62, 0.96, abs(centered.x));
	vec2 shard_uv = vec2(floor(uv.x * 18.0), floor((uv.y + uv.x * 0.35) * 14.0));
	float n = hash(shard_uv + floor(time_sec * 8.0) * 0.13);
	float shard = step(0.84, n) * side_mask * 0.55;

	float alpha = clamp((edge * 0.72 + shard) * intensity, 0.0, 0.86);
	vec3 col = mix(tint_color.rgb, vec3(1.0, 0.45, 0.32), shard);
	COLOR = vec4(col, alpha);
}
