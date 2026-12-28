// Воины: походка, удар, стойка, падение считаются здесь, процессор передаёт четыре числа на бойца.
// INSTANCE_CUSTOM: x фаза шага, y размах шага (+2 = боевая стойка, +4 за номер цвета отряда), z удар 0..1, w гибель 0..1.
// Цвет экземпляра больше 1 - вспышка от попадания.
shader_type spatial;
render_mode specular_disabled, ambient_light_disabled, cull_back;
#include "tide_common.gdshaderinc"

uniform vec3 shade_color : source_color = vec3(0.73, 0.75, 0.84);
// 0 рубящий, 1 колющий, 2 лук, 3 двуручный, 4 арбалет, 5 два клинка
uniform int style = 0;
uniform float lift = 0.0;   // всадник сидит выше
uniform vec3 team[9] : source_color;   // цвета знамён, 0 - без отряда
varying vec3 cloth;
varying vec3 wpos;
varying float cloud;

void rx(inout vec3 v, inout vec3 n, vec3 p, float a) {
	float c = cos(a);
	float s = sin(a);
	v -= p;
	v = vec3(v.x, v.y * c - v.z * s, v.y * s + v.z * c) + p;
	n = vec3(n.x, n.y * c - n.z * s, n.y * s + n.z * c);
}

void vertex() {
	int part = int(UV.y * 8.0 + 0.5);
	float ph = INSTANCE_CUSTOM.x;
	int squad = int(floor(INSTANCE_CUSTOM.y * 0.25 + 0.001));
	float gait = INSTANCE_CUSTOM.y - float(squad) * 4.0;
	cloth = COLOR.a < 0.5 ? team[clamp(squad, 0, 8)] : vec3(1.0);
	float st = step(1.5, gait);
	float amp = gait - 2.0 * st;
	float at = INSTANCE_CUSTOM.z;
	float dead = INSTANCE_CUSTOM.w;
	vec3 v = VERTEX;
	vec3 n = NORMAL;
	float sw = sin(ph) * amp;
	float hit = smoothstep(0.28, 0.46, at) * (1.0 - smoothstep(0.6, 1.0, at));
	float wind = smoothstep(0.0, 0.26, at) * (1.0 - smoothstep(0.28, 0.44, at));
	vec3 sh_r = vec3(-0.12, 0.355 + lift, 0.0);
	vec3 sh_l = vec3(0.12, 0.355 + lift, 0.0);
	if (part == 1) {
		rx(v, n, vec3(0.0, 0.17, 0.0), sw * 0.85 - st * 0.22);
	} else if (part == 2) {
		rx(v, n, vec3(0.0, 0.17, 0.0), -sw * 0.85 + st * 0.28);
	} else if (part == 6) {
		rx(v, n, vec3(0.0, 0.28, 0.17), (sin(ph + v.x * 9.0)) * amp * 0.75);
	} else if (part == 7) {
		rx(v, n, vec3(0.0, 0.28, -0.19), (sin(ph + 2.4 + v.x * 9.0)) * amp * 0.75);
	} else if (part == 3) {
		if (style == 0 || style == 3 || style == 5) {
			rx(v, n, sh_r, sw * 0.5 - st * 0.5 - wind * 2.1 - hit * 0.35);
			v.z += hit * 0.12;
		} else if (style == 1) {
			rx(v, n, sh_r, sw * 0.12 + st * 1.38);
			v.z += -wind * 0.16 + hit * 0.34;
			v.y += st * 0.06;
		} else if (style == 2) {
			rx(v, n, sh_r, sw * 0.5 - st * 1.45);
			v.z -= smoothstep(0.05, 0.4, at) * (1.0 - smoothstep(0.44, 0.5, at)) * 0.13;
			v.x += st * 0.1;
		} else {
			rx(v, n, sh_r, -st * 0.2);
			v.y += st * 0.13;
			v.z += st * 0.04 - hit * 0.05;
		}
	} else if (part == 4) {
		if (style == 2) {
			rx(v, n, sh_l, -sw * 0.5 - st * 1.5);
		} else if (style == 5) {
			rx(v, n, sh_l, -sw * 0.5 - st * 0.5 - smoothstep(0.3, 0.5, at) * (1.0 - smoothstep(0.52, 0.66, at)) * 2.0);
		} else if (style == 3) {
			rx(v, n, sh_l, -sw * 0.5 - st * 0.7 - wind * 1.6);
		} else {
			rx(v, n, sh_l, -sw * 0.35 - st * 0.75);
			v.y += st * 0.03;
		}
	}
	if (part != 1 && part != 2 && part != 6 && part != 7) {
		v.y += abs(cos(ph)) * amp * 0.028 + sin(TIME * 2.0 + INSTANCE_CUSTOM.x) * 0.003;
		rx(v, n, vec3(0.0, 0.17 + lift, 0.0), amp * 0.1 + hit * 0.28 - wind * 0.12);
	}
	if (dead > 0.0) {
		float f = smoothstep(0.0, 0.22, dead);
		rx(v, n, vec3(0.0, 0.02, 0.0), -1.5 * f * f);
		v.y += 0.06 * f - smoothstep(0.7, 1.0, dead) * 0.4;
	}
	VERTEX = v;
	NORMAL = n;
	wpos = (MODEL_MATRIX * vec4(v, 1.0)).xyz;
	cloud = cloud_shade(wpos.xz);
}

void fragment() {
	vec3 c = COLOR.rgb * cloth * mix(1.0, 0.8, tide_wet);
	c *= mix(vec3(0.5, 0.47, 0.6), vec3(1.0), smoothstep(0.0, 0.72, UV.x));
	ALBEDO = min(c, vec3(1.3));
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	EMISSION = min(c, vec3(1.6)) * shade_color * (0.66 + 0.22 * n.y);
	FOG = vec4(tide_haze.rgb, haze_amount(wpos) * 0.7);
}

void light() {
	float d = smoothstep(-0.12, 0.85, dot(NORMAL, LIGHT));
	DIFFUSE_LIGHT += d * ATTENUATION * LIGHT_COLOR * cloud / PI;
}
