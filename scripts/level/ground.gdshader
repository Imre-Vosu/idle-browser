shader_type canvas_item;
// Shows the ground of a level: for every pixel the surface that the level names.

uniform sampler2D level_ground : filter_nearest, repeat_disable;
uniform sampler2DArray surfaces : filter_nearest, repeat_enable;

varying vec2 place;

int surface_at(ivec2 at) {
	ivec2 size = textureSize(level_ground, 0);
	if (at.x < 0 || at.y < 0 || at.x >= size.x || at.y >= size.y) {
		return 0;
	}
	return int(texelFetch(level_ground, at, 0).r * 255.0 + 0.5);
}

void vertex() {
	place = VERTEX;
}

void fragment() {
	ivec2 at = ivec2(floor(place));
	int surface = surface_at(at);
	if (surface == 0) {
		discard;
	}
	COLOR = texelFetch(surfaces, ivec3(at.x % 256, at.y % 256, surface - 1), 0);
	// Where one lies on top of another, its lower edge is dark and its upper edge light.
	int below = surface_at(at + ivec2(0, 1));
	int above = surface_at(at - ivec2(0, 1));
	if (below > 0 && below < surface) {
		COLOR.rgb *= 0.72;
	} else if (above > 0 && above < surface) {
		COLOR.rgb *= 1.12;
	}
}
