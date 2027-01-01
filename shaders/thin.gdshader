// Предмет между камерой и бойцом: тот же вид, что у surface.gdshader, но сквозь него видно воинов.
shader_type spatial;
render_mode world_vertex_coords, specular_disabled, ambient_light_disabled, cull_back;
#include "tide_common.gdshaderinc"

uniform vec3 shade_color : source_color = vec3(0.60, 0.62, 0.78);
uniform int dots = 4;   // сколько точек из 16 закрашено, меньше одной
varying vec3 wpos;
varying float cloud;

void vertex() {
	if (UV.y > 0.001) {
		VERTEX += sway(MODEL_MATRIX[3].xyz + VERTEX * 0.15, UV.y);
	}
	wpos = VERTEX;
	cloud = cloud_shade(VERTEX.xz);
}

void fragment() {
	// решётка из точек вместо настоящей прозрачности: не нужна сортировка
	ivec2 q = ivec2(FRAGCOORD.xy) % ivec2(4);
	const int B[16] = int[16](0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5);
	if (B[q.y * 4 + q.x] > dots) {
		discard;
	}
	vec3 c = COLOR.rgb * mix(1.0, 0.72, tide_wet);
	c *= mix(vec3(0.44, 0.41, 0.55), vec3(1.0), smoothstep(0.0, 0.72, UV.x));
	ALBEDO = c;
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	EMISSION = c * shade_color * (0.62 + 0.22 * n.y);
	if (COLOR.a < 0.5) {
		EMISSION = mix(COLOR.rgb * 0.45, COLOR.rgb * 1.5, tide_glow);
	}
	FOG = vec4(tide_haze.rgb, haze_amount(wpos));
}

void light() {
	float d = smoothstep(-0.12, 0.85, dot(NORMAL, LIGHT));
	DIFFUSE_LIGHT += d * ATTENUATION * LIGHT_COLOR * cloud / PI;
}
