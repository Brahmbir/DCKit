shader_type canvas_item;

uniform sampler2D screen_texture : hint_screen_texture, filter_linear;
uniform float effect_strength : hint_range(0.0, 1.0) = 0.65;
uniform float scanline_size = 4.0;
uniform float scanline_strength : hint_range(0.0, 1.0) = 0.16;
uniform float phosphor_size = 12.0;
uniform float phosphor_strength : hint_range(0.0, 1.0) = 0.055;
uniform float chromatic_shift = 0.45;
uniform float noise_strength : hint_range(0.0, 0.1) = 0.008;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 pixel = 1.0 / vec2(textureSize(screen_texture, 0));
	vec3 screen = vec3(
		texture(screen_texture, uv + vec2(-chromatic_shift * pixel.x, 0.0)).r,
		texture(screen_texture, uv).g,
		texture(screen_texture, uv + vec2(chromatic_shift * pixel.x, 0.0)).b
	);
	vec2 p = uv / pixel;

	// Horizontal scanlines
	float scan = smoothstep(scanline_size * 0.15, scanline_size * 0.5, mod(p.y, scanline_size));
	vec3 result = screen * (1.0 - scanline_strength * (1.0 - scan));

	// Vertical RGB phosphor structure
	float x = mod(p.x, phosphor_size);
	float s = phosphor_size;
	vec3 phosphor = vec3(
		smoothstep(0.0, s * 0.33, x) * (1.0 - smoothstep(s * 0.33, s * 0.40, x)),
		smoothstep(s * 0.33, s * 0.40, x) * (1.0 - smoothstep(s * 0.66, s * 0.73, x)),
		smoothstep(s * 0.66, s * 0.73, x)
	);
	vec3 grid = phosphor * phosphor_strength - smoothstep(s * 0.9, s, x) * phosphor_strength * 0.45;
	result += grid * result;

	// Fine noise
	result += (hash(floor(p)) - 0.5) * noise_strength;

	COLOR = vec4(mix(screen, result, effect_strength), 1.0);
}
