// Свежая рана земли: борозда от клинка, вмятина от падения, глубокий след. Глубину рисует свет, сама земля не меняется.
// INSTANCE_CUSTOM: x вид (0 борозда, 1 вмятина, 2 след), y зерно, z номер по порядку. Старые метки тают по номеру.
shader_type spatial;
render_mode blend_mix, depth_draw_never, specular_disabled, ambient_light_disabled, cull_back;
#include "tide_common.gdshaderinc"

uniform vec3 shade_color : source_color = vec3(0.60, 0.62, 0.78);
uniform vec3 soil_color : source_color = vec3(0.5, 0.4, 0.3);
uniform float latest = 0.0;
uniform float keep = 100.0;
varying flat vec4 how;
varying flat vec3 ax;
varying flat vec3 up;
varying flat vec3 az;
varying vec3 wpos;
varying float cloud;

void vertex() {
	how = INSTANCE_CUSTOM;
	ax = normalize(MODELVIEW_MATRIX[0].xyz);
	up = normalize(MODELVIEW_MATRIX[1].xyz);
	az = normalize(MODELVIEW_MATRIX[2].xyz);
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	cloud = cloud_shade(wpos.xz);
	vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	v.z += 0.1;
	POSITION = PROJECTION_MATRIX * v;
}

// Глубина: меньше нуля яма, больше нуля вывороченный край. w: насколько далеко от середины, 1 край метки.
vec2 relief(vec2 q, float crumb) {
	float w = abs(q.x) + crumb * 0.5;
	if (how.x > 0.5) {
		float a = atan(q.y, q.x);
		w = length(q) * 1.3 * (1.0 + 0.12 * sin(a * 3.0 + how.y * 50.0) + 0.09 * sin(a * 7.0 + how.y * 31.0)) + crumb * 0.4;
	}
	float rim = how.x > 1.5 ? 0.1 : 0.45;
	return vec2(-smoothstep(0.6, 0.1, w) + rim * smoothstep(0.42, 0.62, w) * smoothstep(0.95, 0.66, w), w);
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float crumb = texture(tide_noise, wpos.xz * 0.9).b - 0.5;
	vec2 r = relief(q, crumb);
	vec2 slope = vec2(relief(q + vec2(0.08, 0.0), crumb).x - r.x, relief(q + vec2(0.0, 0.08), crumb).x - r.x) / 0.08;
	NORMAL = normalize(up - (ax * slope.x + az * slope.y) * 0.24);
	vec3 c = soil_color * (1.12 + 0.3 * r.x + 0.3 * crumb) * mix(1.0, 0.72, tide_wet);
	ALBEDO = c;
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	EMISSION = c * shade_color * (0.62 + 0.22 * n.y);
	float end = how.x < 0.5 ? smoothstep(1.0, 0.66, abs(q.y)) : 1.0;   // куски борозды перетекают один в другой
	ALPHA = end * smoothstep(1.0, 0.7, r.y) * smoothstep(keep, keep * 0.75, latest - how.z) * (how.x > 1.5 ? 0.5 : 0.92);
	FOG = vec4(tide_haze.rgb, haze_amount(wpos));
}

void light() {
	float d = smoothstep(-0.12, 0.85, dot(NORMAL, LIGHT));
	DIFFUSE_LIGHT += d * ATTENUATION * LIGHT_COLOR * cloud / PI;
}
