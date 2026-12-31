// Герой с именем: 16 костей приходят готовыми из hero_rig.gd (по три строки матрицы на кость).
// UV.x затенение, UV.y номер кости, COLOR.a = 0 светится само.
shader_type spatial;
render_mode specular_disabled, ambient_light_disabled, cull_back;
#include "tide_common.gdshaderinc"

uniform vec4 bones[48];
uniform vec3 shade_color : source_color = vec3(0.73, 0.75, 0.84);
uniform vec3 flash = vec3(0.0);     // вспышка от удара или лечения
uniform int gone = 0;               // отрубленные кости: их остаток красный
uniform vec3 stump : source_color = vec3(0.55, 0.05, 0.07);
uniform float pale = 0.0;           // раненый бледнеет
uniform float rim = 0.0;            // подсветка выбранного
uniform float studio = 0.0;         // 1: портрет без дымки и облаков
varying vec3 wpos;
varying float cloud;
varying float raw_flesh;

void vertex() {
	int b = clamp(int(UV.y + 0.5), 0, 15) * 3;
	raw_flesh = float((gone >> (b / 3)) & 1);
	vec4 v = vec4(VERTEX, 1.0);
	VERTEX = vec3(dot(bones[b], v), dot(bones[b + 1], v), dot(bones[b + 2], v));
	NORMAL = normalize(vec3(dot(bones[b].xyz, NORMAL), dot(bones[b + 1].xyz, NORMAL), dot(bones[b + 2].xyz, NORMAL)));
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	cloud = mix(cloud_shade(wpos.xz), 1.0, studio);
}

void fragment() {
	vec3 c = COLOR.rgb * mix(1.0, 0.85, tide_wet * (1.0 - studio));
	c = mix(c, stump, raw_flesh);
	float g = dot(c, vec3(0.3, 0.55, 0.15));
	c = mix(c, vec3(g) * vec3(0.9, 0.93, 1.05), pale * 0.55);
	c *= mix(vec3(0.5, 0.46, 0.58), vec3(1.0), smoothstep(0.0, 0.75, UV.x));
	float lamp = 1.0 - step(0.5, COLOR.a);
	ALBEDO = min(c, vec3(1.2)) * (1.0 - lamp);
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	EMISSION = min(c, vec3(1.4)) * shade_color * (0.68 + 0.24 * n.y) * (1.0 - lamp) + c * lamp * 2.2 + flash + c * edge * (0.25 + rim);
	FOG = vec4(tide_haze.rgb, haze_amount(wpos) * 0.7 * (1.0 - studio));
}

void light() {
	float d = smoothstep(-0.12, 0.85, dot(NORMAL, LIGHT));
	DIFFUSE_LIGHT += d * ATTENUATION * LIGHT_COLOR * cloud / PI;
}
