// Чайка: взмахи крыльев в шейдере, INSTANCE_CUSTOM.x - фаза, .y - сила взмаха.
shader_type spatial;
render_mode specular_disabled, ambient_light_disabled, cull_disabled, shadows_disabled;
#include "tide_light.gdshaderinc"
varying vec3 wpos;

void vertex() {
	float f = sin(TIME * 7.5 + INSTANCE_CUSTOM.x) * INSTANCE_CUSTOM.y + 0.22;
	VERTEX.y += UV.y * UV.y * f * 0.42 + UV.y * f * 0.12;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	TIDE_SHOW(COLOR.rgb, COLOR.rgb * 0.5, haze_amount(wpos) * 0.6);
}

void light() {
	TIDE_SUN(0.5 + 0.5 * dot(NORMAL, LIGHT));
}
