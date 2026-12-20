shader_type canvas_item;

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float particle_size : hint_range(1.0, 12.0) = 2.0;
uniform float randomness : hint_range(0.0, 1.0) = 0.6;
uniform float fade_width : hint_range(0.01, 1.0) = 0.15;

float hash(vec2 position) {
	return fract(sin(dot(position, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec2 pixel_position = UV / TEXTURE_PIXEL_SIZE;
	vec2 cell = floor(pixel_position / particle_size);

	float noise = hash(cell);
	float threshold = mix(UV.x, noise, randomness);

	float dissolve = smoothstep(
		threshold - fade_width,
		threshold + fade_width,
		progress
	);

	vec4 pixel_color = texture(TEXTURE, UV);

	pixel_color.a *= 1.0 - dissolve;

	COLOR = pixel_color;
}