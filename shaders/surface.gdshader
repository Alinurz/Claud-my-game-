// Материал всех моделей: цвет вершин + запечённое затенение + ветер.
shader_type spatial;
render_mode world_vertex_coords, specular_disabled, ambient_light_disabled, cull_back;
#include "tide_common.gdshaderinc"

uniform vec3 shade_color : source_color = vec3(0.60, 0.62, 0.78);
uniform float soft = 0.0;        // 1: трава и кусты, их приминают ногами
uniform sampler2D worn_map : filter_linear, repeat_disable, hint_default_black;
uniform vec2 map_origin;
uniform vec2 map_size = vec2(1.0);
varying vec3 wpos;
varying float cloud;

void vertex() {
	if (UV.y > 0.001) {
		VERTEX += sway(MODEL_MATRIX[3].xyz + VERTEX * 0.15, UV.y);
	}
	if (soft > 0.5) {   // примятое ложится от середины куста в стороны
		vec3 root = MODEL_MATRIX[3].xyz;
		vec2 worn = textureLod(worn_map, (root.xz - map_origin) / map_size, 0.0).rg;
		float k = smoothstep(0.08, 0.75, max(worn.r, worn.g));
		vec3 d = VERTEX - root;
		VERTEX = root + vec3(d.x * (1.0 + 0.45 * k), d.y * (1.0 - 0.86 * k), d.z * (1.0 + 0.45 * k));
	}
	wpos = VERTEX;
	cloud = cloud_shade(VERTEX.xz);
}

void fragment() {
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
