// Плоские метки на земле: доступные клетки, точки маршрута. Сдвиг к камере не даёт утонуть в неровностях.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
#include "tide_common.gdshaderinc"
uniform float round_ = 0.4;
uniform float ring = 1.0;   // 1 - рамка с заливкой, 0 - сплошная точка
uniform float bias = 0.45;

void vertex() {
	vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	v.z += bias;
	POSITION = PROJECTION_MATRIX * v;
}

void fragment() {
	vec2 q = abs(UV * 2.0 - 1.0);
	vec2 e = q - vec2(0.92 - round_);
	float d = length(max(e, 0.0)) + min(max(e.x, e.y), 0.0) - round_;
	float w = fwidth(d) * 1.2;
	float fill = smoothstep(w, -w, d);
	float line = smoothstep(0.09 + w, 0.09 - w, abs(d + 0.06));
	ALBEDO = shown(COLOR.rgb);
	ALPHA = COLOR.a * mix(fill, line * 0.9 + fill * 0.22, ring);
}
