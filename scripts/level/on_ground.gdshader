shader_type canvas_item;
// For everything that lies on the ground: it ends where the ground does.

uniform sampler2D level_ground : filter_nearest, repeat_disable;

varying vec2 place;

void vertex() {
	place = VERTEX;
}

void fragment() {
	ivec2 at = ivec2(floor(place));
	ivec2 size = textureSize(level_ground, 0);
	if (at.x < 0 || at.y < 0 || at.x >= size.x || at.y >= size.y || texelFetch(level_ground, at, 0).r == 0.0) {
		discard;
	}
}
