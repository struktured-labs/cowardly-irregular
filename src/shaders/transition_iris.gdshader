shader_type canvas_item;
// A round hole in black, for leaving a battle and for one that starts with no field behind it.

uniform float radius : hint_range(0.0, 1.5) = 0.0;
uniform vec2 center = vec2(0.5, 0.5);

void fragment() {
	vec2 uv = UV - center;
	uv.x *= SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	float dist = length(uv);
	COLOR = vec4(0.0, 0.0, 0.0, smoothstep(radius - 0.02, radius + 0.02, dist));
}
