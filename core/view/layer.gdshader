// Shows one layer: RG8 pixels (R = palette index, G = coverage) through the
// palette, with the layer's colour cycling and the palette blend applied. The
// pixel data never changes while cycling; only the uniforms do, and CycleClock
// (M3) computes them on the CPU from the document time, so pause, scrub and export
// match. Never uses TIME.
//
// Blending is done in whole numbers, exactly as FrameCompositor does it on the
// CPU: colours as 0-255 and weights as 0-256 (computed on the CPU), mixed as
// (a * (256 - w) + b * w + 128) >> 8. The result is a whole 0-255 value, so the
// conversion to the 8-bit screen cannot round it differently from the export.
shader_type canvas_item;
render_mode unshaded;

const int MAX_RANGES = 8;

uniform sampler2D palette_a : filter_nearest, repeat_disable; // current palette, 256x1
uniform sampler2D palette_b : filter_nearest, repeat_disable; // next palette (time of day)
uniform int palette_weight = 0;            // 0 = palette_a only, 256 = palette_b only
uniform int range_count = 0;
uniform int range_start[MAX_RANGES];
uniform int range_end[MAX_RANGES];
uniform int range_offset[MAX_RANGES];      // 0..len-1
uniform int range_next_offset[MAX_RANGES]; // offset of the next step (Smooth)
uniform int range_weight[MAX_RANGES];      // 0-256 towards the next step; 0 for Step ranges
// How many times the picture repeats across and down (3 in tile mode).
uniform int tiles = 1;

ivec3 mix_whole(ivec3 a, ivec3 b, int w) {
	return (a * (256 - w) + b * w + ivec3(128)) >> 8;
}

ivec3 entry(sampler2D palette, int idx) {
	return ivec3(round(texelFetch(palette, ivec2(idx, 0), 0).rgb * 255.0));
}

ivec3 lookup(int idx) {
	return mix_whole(entry(palette_a, idx), entry(palette_b, idx), palette_weight);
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
	ivec3 color = lookup(idx);
	for (int i = 0; i < MAX_RANGES; i++) {
		if (i >= range_count) {
			break;
		}
		if (idx >= range_start[i] && idx <= range_end[i]) {
			int len = range_end[i] - range_start[i] + 1;
			int cur = shift(idx, range_start[i], len, range_offset[i]);
			int nxt = shift(idx, range_start[i], len, range_next_offset[i]);
			color = mix_whole(lookup(cur), lookup(nxt), range_weight[i]);
			break;
		}
	}
	COLOR = vec4(vec3(color) / 255.0, 1.0);
}
