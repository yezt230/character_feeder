shader_type canvas_item;
// Translucent shimmering bubble, drawn on a square quad (e.g. a ColorRect).
// Used on animals protected by a Gopher's aura.

uniform vec4 fill_color : source_color = vec4(0.3, 1.0, 0.45, 0.18);
uniform vec4 rim_color : source_color = vec4(0.5, 1.0, 0.6, 0.75);
// Thickness of the bright rim, as a fraction of the radius.
uniform float rim_width : hint_range(0.0, 0.5) = 0.07;
uniform float edge_softness : hint_range(0.001, 0.2) = 0.03;
uniform float shimmer_speed = 1.5;
uniform float shimmer_strength : hint_range(0.0, 1.0) = 0.35;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float d = length(p);

	float inside = 1.0 - smoothstep(1.0 - edge_softness, 1.0, d);
	float rim = smoothstep(1.0 - rim_width - edge_softness, 1.0 - rim_width, d);

	// Fill gets denser toward the edge, like looking through a sphere.
	vec4 col = fill_color;
	col.a *= mix(0.55, 1.0, d * d);
	col = mix(col, rim_color, rim);

	// Slow swirling shimmer.
	float angle = atan(p.y, p.x);
	float shimmer = 0.5 + 0.5 * sin(angle * 3.0 + TIME * shimmer_speed * 2.0) * sin(d * 7.0 - TIME * shimmer_speed);
	col.a *= (1.0 - shimmer_strength) + shimmer_strength * shimmer;

	col.a *= inside;
	COLOR = col;
}
