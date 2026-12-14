// Shows one layer: RG8 pixels (R = palette index, G = coverage) through the
// palette, with the layer's colour cycling applied. The pixel data never changes
// while cycling; only the uniforms do, and CycleClock (M3) computes them on the
// CPU from the document time, so pause, scrub and export match. Never uses TIME.
shader_type canvas_item;
render_mode unshaded;

const int MAX_RANGES = 8;

uniform sampler2D palette_a : filter_nearest, repeat_disable; // current palette, 256x1
uniform sampler2D palette_b : filter_nearest, repeat_disable; // next palette (time of day)
uniform float palette_blend : hint_range(0.0, 1.0) = 0.0;
uniform int range_count = 0;
uniform int range_start[MAX_RANGES];
uniform int range_end[MAX_RANGES];
uniform int range_offset[MAX_RANGES];      // 0..len-1
uniform int range_next_offset[MAX_RANGES]; // offset of the next step (Smooth)
uniform float range_frac[MAX_RANGES];      // 0 for Step ranges
// How many times the picture repeats across and down (3 in tile mode).
uniform int tiles = 1;

vec4 lookup(int idx) {
	vec4 a = texelFetch(palette_a, ivec2(idx, 0), 0);
	vec4 b = texelFetch(palette_b, ivec2(idx, 0), 0);
	return mix(a, b, palette_blend);
}

int shift(int idx, int start, int len, int offset) {
	return start + (idx - start + offset) % len;
}

void fragment() {
	ivec2 size = textureSize(TEXTURE, 0);
	vec2 uv = fract(UV * float(tiles));
	ivec2 px = min(ivec2(uv * vec2(size)), size - ivec2(1));
	vec2 s = texelFetch(TEXTURE, px, 0).rg;
	if (s.g < 0.5) {
		discard;
	}
	int idx = int(round(s.r * 255.0));
	vec4 color = lookup(idx);
	for (int i = 0; i < MAX_RANGES; i++) {
		if (i >= range_count) {
			break;
		}
		if (idx >= range_start[i] && idx <= range_end[i]) {
			int len = range_end[i] - range_start[i] + 1;
			int cur = shift(idx, range_start[i], len, range_offset[i]);
			int nxt = shift(idx, range_start[i], len, range_next_offset[i]);
			color = mix(lookup(cur), lookup(nxt), range_frac[i]);
			break;
		}
	}
	COLOR = vec4(color.rgb, 1.0);
}
