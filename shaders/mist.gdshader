// Клочья тумана: мягкие горизонтальные пятна, медленно плывущие над водой.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
#include "tide_common.gdshaderinc"
uniform float amount = 0.3;
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float n = texture(tide_noise, wpos.xz * 0.028 + vec2(TIME * 0.007, 0.0)).r;
	float n2 = texture(tide_noise, wpos.xz * 0.07 - vec2(0.0, TIME * 0.009)).g;
	float a = smoothstep(1.0, 0.15, length(q)) * smoothstep(0.38, 0.72, n * 0.65 + n2 * 0.35);
	ALBEDO = shown(mix(tide_haze.rgb, vec3(1.0), 0.25));
	ALPHA = a * amount;
}
