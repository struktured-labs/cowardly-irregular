shader_type canvas_item;
// Ghosts and glitches: the frozen field loses its detail, block by block, until nothing is left of it. One picture read a pixel.

uniform float gone : hint_range(0.0, 1.0) = 0.0;
uniform vec4 tint : source_color = vec4(1.0);

void fragment() {
	// 256 blocks across at first and 16 at the end, halving, so every step is a clean jump and not a crawl.
	vec2 blocks = vec2(16.0, 9.0) * exp2(4.0 - floor(gone * 4.99));
	vec2 at = (floor(UV * blocks) + 0.5) / blocks;
	vec3 field = texture(TEXTURE, at).rgb;
	vec3 seen = mix(field, tint.rgb * dot(field, vec3(0.33)), gone * 0.8);
	COLOR = vec4(mix(seen, vec3(0.03, 0.02, 0.06), smoothstep(0.55, 1.0, gone)), 1.0);
}
