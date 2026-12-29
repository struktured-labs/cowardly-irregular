shader_type canvas_item;
// The dungeon's way into a battle: square cells go dark from the walls in, or open from the middle out.
// One picture read and one hash a pixel, so a TV draws it at full rate.

uniform float dark : hint_range(0.0, 1.0) = 0.0;
// 1: draw the frozen field where it is still lit. 0: leave lit cells clear, so the battle shows.
uniform float keep_picture = 1.0;
uniform vec4 rim : source_color = vec4(1.0);
uniform vec2 cells = vec2(40.0, 22.5);

float hash(vec2 c) {
	return fract(sin(dot(c, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec2 cell = floor(UV * cells);
	vec2 from_middle = ((cell + 0.5) / cells - 0.5) * vec2(1.0, 0.5625);
	// 0 at the walls, 1 in the middle, roughened so the edge is ragged like the game's dithering.
	float turn = clamp(1.0 - length(from_middle) / 0.574, 0.0, 1.0) * 0.72 + hash(cell) * 0.2;
	float past = dark - turn;
	vec4 lit = keep_picture > 0.5 ? texture(TEXTURE, UV) : vec4(0.0);
	vec4 edge = vec4(rim.rgb * 0.5, 1.0);
	COLOR = past < 0.0 ? lit : (past < 0.035 && dark < 1.0 ? edge : vec4(0.03, 0.02, 0.06, 1.0));
}
