// Засохшая кровь на земле. Освещается как земля, поэтому тень, ночь и туман ложатся на неё сами.
// Обычное смешивание: сколько пятен ни наложи, темнее цвета крови не станет. Край рваный, у каждого пятна свой.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, specular_disabled;
#include "tide_light.gdshaderinc"

varying flat vec2 seed;

void vertex() {
	seed = MODEL_MATRIX[3].xz;
	vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	v.z += 0.1;
	POSITION = PROJECTION_MATRIX * v;
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float a = atan(q.y, q.x);
	float s = dot(seed, vec2(12.7, 31.3));
	float edge = 0.7 + 0.1 * sin(a * 3.0 + s) + 0.07 * sin(a * 5.0 + s * 1.7) + 0.05 * sin(a * 9.0 + s * 2.3);
	float d = length(q) - edge;
	float fill = 1.0 - smoothstep(-0.06, 0.06, d);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	TIDE_SHOW(COLOR.rgb, COLOR.rgb * tide_haze.rgb * 0.5, 0.0);
#else
	ALBEDO = COLOR.rgb;
#endif
	ROUGHNESS = 1.0;
	ALPHA = fill * COLOR.a;
}

#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
void light() {
	TIDE_SUN(max(dot(NORMAL, LIGHT), 0.0));
}
#endif
