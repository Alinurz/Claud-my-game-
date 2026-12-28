// Флаги: UV.y - расстояние от древка. Полотнище поворачивается по ветру.
shader_type spatial;
render_mode world_vertex_coords, specular_disabled, ambient_light_disabled, cull_disabled;
#include "tide_common.gdshaderinc"
uniform vec3 shade_color : source_color = vec3(0.60, 0.62, 0.78);
varying vec3 wpos;

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	float s = length(MODEL_MATRIX[0].xyz);
	float len = length(VERTEX.xz - o.xz);
	float u = UV.y;
	float t = TIME * (3.2 + tide_wind * 1.6) + o.x;
	float a = -0.45 + 0.12 * sin(TIME * 0.6 + o.z);
	vec3 dir = vec3(cos(a), 0.0, -sin(a));
	vec3 side = vec3(-dir.z, 0.0, dir.x);
	float wave = sin(u * 7.5 - t) * 0.13 * u + sin(u * 13.0 - t * 1.7) * 0.03 * u;
	float droop = (0.28 / (0.6 + tide_wind)) * u * u;
	VERTEX = vec3(o.x, VERTEX.y - droop * s, o.z) + dir * len * (1.0 - 0.1 * u) + side * wave * s;
	float k = cos(u * 7.5 - t) * 0.9 * u;
	NORMAL = normalize(side - dir * k + vec3(0.0, 0.25, 0.0));
	wpos = VERTEX;
}

void fragment() {
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	ALBEDO = COLOR.rgb;
	EMISSION = COLOR.rgb * shade_color * (0.75 + 0.35 * n.x);
	FOG = vec4(tide_haze.rgb, haze_amount(wpos));
}

void light() {
	DIFFUSE_LIGHT += (0.35 + 0.65 * abs(dot(NORMAL, LIGHT))) * ATTENUATION * LIGHT_COLOR / PI;
}
