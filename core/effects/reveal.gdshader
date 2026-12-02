shader_type canvas_item;
// Hides everything below a horizontal line, so a sprite can rise up through
// it (e.g. a gopher emerging from his hole). The line is measured in pixels
// from the owner's origin (e.g. the Gopher root, i.e. the hole), so it stays
// put while the sprite moves. Works with sprite sheets: the cut is based on
// screen position, not texture UVs.
//
// Animate reveal_enabled / reveal_line from an AnimationPlayer with tracks
// like "Sprite2D:material:shader_parameter/reveal_line".

// Off = draw normally.
uniform bool reveal_enabled = false;
// Y of the cut line, relative to the owner's origin. Pixels below it are hidden.
uniform float reveal_line = -15.0;
// The owner's global Y. Set by script every frame (see Gopher._process).
uniform float reveal_origin_y = 0.0;
// Soften the cut over this many pixels each side of the line.
uniform float reveal_edge_softness : hint_range(0.0, 20.0) = 1.0;

varying float world_y;

void vertex() {
	world_y = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).y;
}

void fragment() {
	if (reveal_enabled) {
		float line_y = reveal_origin_y + reveal_line;
		float shown = 1.0 - smoothstep(line_y - reveal_edge_softness, line_y + reveal_edge_softness, world_y);
		COLOR.a *= shown;
	}
}
