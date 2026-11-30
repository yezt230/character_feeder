shader_type canvas_item;
// Faint glow with rings rippling outward from the centre, drawn on a square
// quad (e.g. a ColorRect). Used on the Gopher's staff while spellcasting.

uniform vec4 glow_color : source_color = vec4(0.4, 1.0, 0.5, 1.0);
// Overall opacity; keep low for a faint effect.
uniform float intensity : hint_range(0.0, 1.0) = 0.35;
// Rings emitted per second.
uniform float ring_speed = 0.7;
uniform float ring_width : hint_range(0.01, 0.3) = 0.07;
// Brightness of the steady glow at the centre.
uniform float core_strength : hint_range(0.0, 1.0) = 0.6;
uniform float core_size : hint_range(0.01, 1.0) = 0.25;

const int RING_COUNT = 3;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float d = length(p);

	float rings = 0.0;
	for (int i = 0; i < RING_COUNT; i++) {
		// Each ring grows from the centre to the edge, fading as it goes.
		float phase = fract(TIME * ring_speed + float(i) / float(RING_COUNT));
		float ring = 1.0 - smoothstep(0.0, ring_width, abs(d - phase));
		rings += ring * (1.0 - phase);
	}

	float core = (1.0 - smoothstep(0.0, core_size, d)) * core_strength;
	float edge_fade = 1.0 - smoothstep(0.85, 1.0, d);

	COLOR = vec4(glow_color.rgb, glow_color.a * intensity * clamp(rings + core, 0.0, 1.0) * edge_fade);
}
