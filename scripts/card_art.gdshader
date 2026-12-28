shader_type canvas_item;
// Rounds the picture's top corners to match the card. The bottom edge stays
// square because it meets the text strip.

uniform vec2 size = vec2(260.0, 124.0);
uniform float radius = 12.0;

varying vec2 local;

void vertex() {
	local = VERTEX;
}

void fragment() {
	COLOR = texture(TEXTURE, UV);
	float r = local.y < size.y * 0.5 ? radius : 0.0;
	vec2 d = abs(local - size * 0.5) - size * 0.5 + r;
	float edge = min(max(d.x, d.y), 0.0) + length(max(d, 0.0)) - r;
	COLOR.a *= 1.0 - smoothstep(-0.7, 0.7, edge);
}
