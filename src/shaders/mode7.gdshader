shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
// The 16:9 picture inside the rendered screen (x, y, width, height). Whole, unless a phone's buttons stand in the bars.
uniform vec4 picture = vec4(0.0, 0.0, 1.0, 1.0);
uniform float horizon : hint_range(0.0, 0.5) = 0.0;
uniform float near_scale : hint_range(0.05, 0.8) = 0.45;
uniform float ground_y : hint_range(0.3, 0.95) = 0.48;
uniform float curvature : hint_range(0.0, 0.2) = 0.01;
// Camera rotation now driven by Camera2D.rotation instead of UV-space rotation.
// This eliminates texture sampling degradation past ~180 degrees.
// Kept as uniform for optional effects (wobble, shake) but not used for main yaw.
uniform float world_rotation = 0.0;
uniform vec4 sky_top : source_color = vec4(0.25, 0.35, 0.65, 1.0);
uniform vec4 sky_bottom : source_color = vec4(0.55, 0.65, 0.85, 1.0);
uniform vec4 fog_color : source_color = vec4(0.50, 0.60, 0.78, 1.0);
// heavy-handed at the default 0.7 — playtest 2026-07-03; per-world override for dense worlds
uniform float fog_strength : hint_range(0.0, 1.0) = 0.45;
// Sky-side horizon band height, decoupled from near_scale (which owns ground
// perspective). Was implicitly near_scale (~0.55 → top ~55% of screen, an opaque
// slab); now a slim atmospheric strip. Playtest 2026-07-05 — per-world overridable.
uniform float horizon_band : hint_range(0.02, 0.6) = 0.18;
// Day/night tint (multiplied with final color)
uniform vec4 time_tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
// Per-world effects (default 0.0 = inactive)
uniform float scanline_intensity : hint_range(0.0, 1.0) = 0.0;
uniform float dissolve_progress : hint_range(0.0, 1.0) = 0.0;
// Parallax sky clouds
uniform float cloud_density : hint_range(0.0, 1.0) = 0.0;
uniform vec4 cloud_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float cloud_scroll : hint_range(0.0, 1000.0) = 0.0;

// Simple value noise for clouds
float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash(i);
	float b = hash(i + vec2(1.0, 0.0));
	float c = hash(i + vec2(0.0, 1.0));
	float d = hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float cloud_fbm(vec2 p) {
	float v = 0.0;
	v += 0.5 * vnoise(p); p *= 2.01;
	v += 0.25 * vnoise(p); p *= 2.02;
	v += 0.125 * vnoise(p);
	return v;
}

// Screen fraction below the horizon where the ground's first texel lands (sy == 0); every row above it has no world to sample.
float ground_seam() {
	return exp(-ground_y / max(near_scale, 0.001));
}

// What a row with no ground behind it shows: the preset's sky and clouds, hazing into fog only as it nears the seam.
vec4 sky_behind(vec2 uv, float h_raw) {
	float sky_t = clamp(uv.y / max(horizon + ground_seam(), 0.001), 0.0, 1.0);
	vec4 c = mix(sky_top, sky_bottom, sky_t);
	// At and below the seam the cloud mask is zero. Skip all three
	// noise octaves there, including during a fade along the ground edge.
	if (cloud_density > 0.0 && sky_t < 1.0) {
		vec2 cloud_uv = vec2(uv.x * 4.0 + cloud_scroll * 0.1, sky_t * 2.0 + cloud_scroll * 0.02);
		float clouds = cloud_fbm(cloud_uv);
		float cloud_mask = smoothstep(0.4, 0.7, clouds) * cloud_density;
		cloud_mask *= smoothstep(0.0, 0.3, sky_t) * (1.0 - smoothstep(0.7, 1.0, sky_t));
		c = mix(c, cloud_color, cloud_mask * 0.6);
	}
	float seam = ground_seam();
	float fog_t = smoothstep(seam - horizon_band, seam, h_raw) * fog_strength;
	return mix(c, fog_color, fog_t);
}

void fragment() {
	vec2 uv = (SCREEN_UV - picture.xy) / picture.zw;
	vec4 result;

	float h_raw = uv.y - horizon;

	// Above the seam sy <= 0, so the ground mix would have zero weight.
	if (h_raw < horizon_band || h_raw <= ground_seam()) {
		result = sky_behind(uv, h_raw);
	} else {
		float h = max(h_raw, 0.001);

		float x_width = near_scale / h;
		float depth = 1.0 - h;
		float planet = 1.0 - curvature * depth * depth;
		float sx = (uv.x - 0.5) * x_width * planet + 0.5;

		float sy = ground_y + near_scale * log(max(h, 0.001));

		// Camera yaw is now driven by Camera2D.rotation — no UV rotation needed.
		// This fixes texture sampling degradation past ~180 degrees.

		// Wider edge softness to prevent harsh lines during camera rotation
		float edge_margin = 0.06;
		float edge_x = smoothstep(0.0, edge_margin, sx) * (1.0 - smoothstep(1.0 - edge_margin, 1.0, sx));
		float edge_y = smoothstep(0.0, edge_margin, sy) * (1.0 - smoothstep(1.0 - edge_margin, 1.0, sy));

		vec2 sample_uv = clamp(vec2(sx, sy), vec2(0.0), vec2(1.0));
		vec4 tex = texture(screen_tex, picture.xy + sample_uv * picture.zw);

		result = tex;

		// Distance fog: far ground (small h, near horizon) fades toward fog_color
		// h ranges from near_scale (horizon) to ~1.0 (camera feet)
		float ground_range = 1.0 - near_scale;
		float dist_t = 1.0 - clamp((h - near_scale) / ground_range, 0.0, 1.0);
		float fog_amount = dist_t * dist_t * fog_strength;
		result = mix(result, fog_color, fog_amount);

		// Horizon fade zone: dissolve the thin haze strip into the ground over a
		// generous gradient above the seam (densest fog at the horizon line,
		// thinning toward the player). Anchored to horizon_band, not near_scale,
		// so the seam tracks the new thinner band.
		float fade_zone = horizon_band * 1.5;
		if (h_raw < horizon_band + fade_zone) {
			float t = (h_raw - horizon_band) / fade_zone;
			// scale the horizon-band mix by fog_strength so the two fog sources tune as one
			float band = smoothstep(0.0, 1.0, t) + (1.0 - smoothstep(0.0, 1.0, t)) * (1.0 - fog_strength);
			result = mix(fog_color, result, band);
		}
		// Past the sides the far ground still fades to fog, as before; only rows above the seam had no world and show the sky.
		result = mix(fog_color, result, edge_x);
		if (edge_y < 1.0) {
			result = mix(sky_behind(uv, h_raw), result, edge_y);
		}
	}

	// Scanline effect (W5 Digital: CRT/terminal aesthetic)
	if (scanline_intensity > 0.0) {
		float scanline = mod(FRAGCOORD.y, 2.0) < 1.0 ? 1.0 : 1.0 - scanline_intensity;
		result.rgb *= scanline;
	}

	// Dissolve effect (W5→W6 transition: perspective fragmenting)
	if (dissolve_progress > 0.0) {
		float noise = fract(sin(dot(uv * 43.0, vec2(12.9898, 78.233))) * 43758.5453);
		if (noise < dissolve_progress) {
			result = fog_color;
		}
		// Flatten perspective as dissolve progresses
		result = mix(result, fog_color, dissolve_progress * 0.5);
	}

	// Day/night tint
	result.rgb *= time_tint.rgb;

	COLOR = result;
}
