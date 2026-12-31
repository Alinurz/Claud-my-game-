// Воины: походка, удар, стойка, падение считаются здесь, процессор передаёт четыре числа на бойца.
// INSTANCE_CUSTOM: x фаза шага, y размах шага (+2 = боевая стойка, +4 за номер цвета отряда), z вид удара (целая часть) и его ход 0..1, w гибель 0..1.
// Целая часть w - вид падения (0-4).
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

void ry(inout vec3 v, inout vec3 n, vec3 p, float a) {
	float c = cos(a);
	float s = sin(a);
	v -= p;
	v = vec3(v.x * c + v.z * s, v.y, -v.x * s + v.z * c) + p;
	n = vec3(n.x * c + n.z * s, n.y, -n.x * s + n.z * c);
}

void rz(inout vec3 v, inout vec3 n, vec3 p, float a) {
	float c = cos(a);
	float s = sin(a);
	v -= p;
	v = vec3(v.x * c - v.y * s, v.x * s + v.y * c, v.z) + p;
	n = vec3(n.x * c - n.y * s, n.x * s + n.y * c, n.z);
}

// Позы руки: x плечо, y локоть, z наклон оружия (0 как вылеплено, меньше нуля назад и вверх), w разворот руки вбок.
// Рубящий удар: замах отводит локоть назад, удар распрямляет руку и доворачивает кисть.
vec4 cut_arm(float swing, float amp, float st, float wind, float hit, float side, float over, float guard) {
	vec4 a = mix(vec4(swing * 0.5, 0.25 + amp * 0.45, -0.1, 0.0), vec4(-0.25, 1.0, -0.35, 0.0), st);
	vec4 w = mix(vec4(-1.35 - over * 0.8, 1.55, -2.2 - over * 0.7, 0.0), vec4(-1.0, 1.35, -0.7, -1.25), side);
	vec4 h = mix(vec4(-1.05 + over * 0.35, 0.08, 0.5 + over * 0.3, 0.12), vec4(-1.3, 0.1, 0.6, 1.0), side);
	a = mix(mix(a, w, wind), h, hit);
	return mix(a, vec4(-1.15, 1.0, -0.6, 0.55), guard);
}

void vertex() {
	int part = int(UV.y * 8.0 + 0.5);
	float link = fract(UV.y * 8.0 + 0.5);
	bool fore_part = link > 0.58;   // предплечье или голень
	bool held = link > 0.72;        // оружие и щит в кисти
	float ph = INSTANCE_CUSTOM.x;
	int squad = int(floor(INSTANCE_CUSTOM.y * 0.25 + 0.001));
	float gait = INSTANCE_CUSTOM.y - float(squad) * 4.0;
	cloth = COLOR.a < 0.5 ? team[clamp(squad, 0, 8)] : vec3(1.0);
	float st = step(1.5, gait);
	float amp = gait - 2.0 * st;
	int kind = int(floor(INSTANCE_CUSTOM.z));  // 0 обычный, 1 сбоку, 2 щитом, 3 закрылся, 4 сверху двумя руками, 5 пинок
	float at = INSTANCE_CUSTOM.z - float(kind);
	int way = int(floor(INSTANCE_CUSTOM.w));
	float dead = INSTANCE_CUSTOM.w - float(way);
	vec3 v = VERTEX;
	vec3 n = NORMAL;
	float sw = sin(ph) * amp;
	float hit = smoothstep(0.28, 0.46, at) * (1.0 - smoothstep(0.6, 1.0, at));
	float wind = smoothstep(0.0, 0.26, at) * (1.0 - smoothstep(0.28, 0.44, at));
	float guard = 0.0;
	float bash = 0.0;
	float kick = 0.0;
	float side = 0.0;
	if (kind == 3) {
		guard = smoothstep(0.0, 0.18, at) * (1.0 - smoothstep(0.65, 1.0, at));
	} else if (kind == 2) {
		bash = hit;
	} else if (kind == 5) {
		kick = smoothstep(0.1, 0.46, at) * (1.0 - smoothstep(0.6, 1.0, at));
	} else if (kind == 1) {
		side = 1.0;
	}
	if (kind == 2 || kind == 3 || kind == 5) {
		hit = 0.0;
		wind = 0.0;
	}
	vec3 sh_r = vec3(-0.12, 0.355 + lift, 0.0);
	vec3 sh_l = vec3(0.12, 0.355 + lift, 0.0);
	float over = kind == 4 ? 1.0 : 0.0;
	float slack = smoothstep(0.0, 0.07, dead);   // погибший обмякает: колени и локти сгибаются сами
	float drop = clamp((dead - 0.02) / 0.19, 0.0, 1.0);
	st *= 1.0 - slack;
	vec3 hip_p = vec3(0.0, 0.17, 0.0);
	if (part == 1 || part == 2) {
		// бедро и голень: на шаге колено сгибается, в ударе левая нога шагает вперёд, правая толкает
		bool left = part == 1;
		float fold = clamp(max(0.0, left ? -cos(ph) : cos(ph)) * amp * 1.15, 0.0, 1.5) + st * 0.3;
		float thigh = left ? sw * 0.85 - st * 0.34 - hit * 0.42 - bash * 0.4 : -sw * 0.85 + st * 0.2 + hit * 0.3 + bash * 0.3;
		if (left) {
			fold += hit * 0.35 + bash * 0.35 + kick * 0.25;
		} else {
			float cock = kind == 5 ? smoothstep(0.04, 0.24, at) * (1.0 - smoothstep(0.28, 0.44, at)) : 0.0;
			fold = mix(fold, 0.08, kick) + cock * 1.5;
			thigh -= max(kick * 1.6, cock * 1.2);
		}
		fold += slack * mix(1.1, 0.3, drop);
		if (fore_part) {
			rx(v, n, vec3(0.0, 0.098, 0.0), fold);
		}
		rx(v, n, hip_p, thigh);
	} else if (part == 6) {
		rx(v, n, vec3(0.0, 0.28, 0.17), (sin(ph + v.x * 9.0)) * amp * 0.75);
	} else if (part == 7) {
		rx(v, n, vec3(0.0, 0.28, -0.19), (sin(ph + 2.4 + v.x * 9.0)) * amp * 0.75);
	} else if (part == 3 || part == 4) {
		bool right = part == 3;
		vec4 arm = vec4(0.0);
		float open = 0.0;     // локоть вбок, у лучника
		float roll = 0.0;
		vec3 slide = vec3(0.0);
		if (right) {
			if (style == 0 || style == 3 || style == 5) {
				arm = cut_arm(sw, amp, st, wind, hit, side, over, guard);
				roll = guard * 0.45;
			} else if (style == 1) {
				// копьё смотрит вперёд и ходит вдоль себя: локоть назад, потом рука распрямляется
				arm = mix(vec4(sw * 0.15, 0.5, 0.0, 0.0), vec4(0.35, 1.25, 1.38, 0.0), st);
				arm = mix(arm, vec4(0.95, 1.75, 1.36, 0.0), wind);
				arm = mix(arm, vec4(-1.05, 0.12, 1.42, 0.12), hit);
				slide.z = hit * 0.2;
			} else if (style == 2) {
				float draw = smoothstep(0.05, 0.4, at) * (1.0 - smoothstep(0.44, 0.5, at));
				arm = mix(vec4(sw * 0.5, 0.3, -0.2, 0.0), vec4(-1.4, 0.1, -1.4, 0.35 - draw * 1.25), st);
				open = draw * 2.0 * st;
			} else {
				arm = mix(vec4(sw * 0.1, 0.9, 0.12, 0.0), vec4(-1.05, 0.8, -0.03, 0.15), st);
				slide.z = -hit * 0.05;
			}
		} else if (style == 5) {
			// второй клинок бьёт следом за первым
			float late = max(at - 0.16, 0.0);
			float h2 = smoothstep(0.28, 0.46, late) * (1.0 - smoothstep(0.62, 0.84, late));
			float w2 = smoothstep(0.0, 0.26, late) * (1.0 - smoothstep(0.28, 0.44, late));
			float on = kind == 2 || kind == 3 || kind == 5 ? 0.0 : 1.0;
			arm = cut_arm(-sw, amp, st, w2 * on, h2 * on, 1.0 - side, 0.0, guard);
			arm.w = -arm.w;
		} else if (style == 2) {
			arm = mix(vec4(-sw * 0.5, 0.25, -0.25, 0.0), vec4(-1.5, 0.05, -1.5, -0.1), st);
		} else if (style == 3) {
			arm = mix(vec4(-sw * 0.5, 0.3 + amp * 0.4, 0.0, 0.0), vec4(-0.55, 1.0, 0.0, -0.45), st);
			arm = mix(arm, vec4(-1.5 - over * 0.7, 1.35, 0.0, -0.4), wind);
			arm = mix(arm, vec4(-1.0, 0.25, 0.0, -0.55), hit);
			arm = mix(arm, vec4(-1.1, 1.1, 0.0, -0.4), guard);
		} else if (style == 4) {
			arm = mix(vec4(-sw * 0.4, 0.4, 0.0, 0.0), vec4(-1.0, 0.55, 0.0, -0.55), st);
		} else {
			arm = mix(vec4(-sw * 0.35, 0.45, -0.1, 0.0), vec4(-0.4, 0.95, -0.25, 0.0), st);
			arm = mix(arm, vec4(-1.2, 0.15, -0.15, -0.35), bash);
			arm = mix(arm, vec4(-1.0, 1.0, -0.1, -0.35), guard);
		}
		arm.y += slack * 0.5;
		vec3 up = vec3(0.0, lift, 0.0);
		if (held) {
			rx(v, n, vec3(0.0, 0.208, 0.054) + up, arm.z - arm.x + arm.y);
			v += slide;
		}
		if (fore_part) {
			vec3 elbow = vec3(right ? -0.128 : 0.128, 0.29, 0.0225) + up;
			rx(v, n, elbow, -arm.y);
			rz(v, n, elbow, open);
		}
		vec3 sh = right ? sh_r : sh_l;
		rx(v, n, sh, arm.x);
		ry(v, n, sh, arm.w);
		rz(v, n, sh, roll);
	}
	if (part != 1 && part != 2 && part != 6 && part != 7) {
		// корпус только помогает: чуть наклон и доворот плеч, бьют руки и ноги, голова смотрит на врага
		v.y += abs(cos(ph)) * amp * 0.028 + sin(TIME * 2.0 + INSTANCE_CUSTOM.x) * 0.003;
		rx(v, n, vec3(0.0, 0.17 + lift, 0.0), amp * 0.1 + hit * (0.09 + over * 0.12) - wind * 0.06 + bash * 0.14 - guard * 0.08 - kick * 0.16);
		if (part != 5) {
			ry(v, n, vec3(0.0), hit * 0.2 - wind * 0.2 - bash * 0.22);
		}
	}
	v.y -= st * 0.008 + (hit + bash) * 0.012;
	if (dead > 0.0) {
		// сначала подгибаются колени и обмякают руки, потом тело валится с разгоном и чуть отскакивает
		float k = smoothstep(0.0, 0.07, dead);
		float t = clamp((dead - 0.02) / 0.19, 0.0, 1.0);
		// падает с разгоном, у земли мягко гасит и чуть покачивается
		float f = 1.0 - pow(1.0 - t * t, 1.6);
		f -= 0.05 * sin(clamp((dead - 0.17) / 0.07, 0.0, 1.0) * 3.1416);
		float fore = way == 1 || way == 4 ? 1.0 : way == 0 ? -1.0 : 0.25;
		vec3 hip = vec3(0.0, 0.17 + lift, 0.0);
		if (part == 1) {
			rx(v, n, hip, k * 0.75 - f * 0.45);
			rz(v, n, hip, -f * 0.28);
		} else if (part == 2) {
			rx(v, n, hip, k * 0.35 - f * 0.6);
			rz(v, n, hip, f * 0.2);
		} else if (part == 3) {
			rx(v, n, sh_r, -k * 0.7 - f * 0.5);
			rz(v, n, sh_r, -f * (way == 2 ? 1.5 : 0.9));
		} else if (part == 4) {
			rx(v, n, sh_l, -k * 0.4 - f * 0.9);
			rz(v, n, sh_l, f * (way == 3 ? 1.5 : 0.7));
		}
		if (part != 1 && part != 2 && part != 6 && part != 7) {
			rx(v, n, hip, fore * (k * (1.0 - f) * 0.75 + f * 0.12));
			rz(v, n, hip, (way == 2 ? 1.0 : way == 3 ? -1.0 : 0.3) * k * (1.0 - f * 0.6) * 0.35);
		}
		v.y -= (way == 4 ? 0.12 : 0.06) * k * (1.0 - f);
		if (way == 2) {
			rz(v, n, vec3(0.0, 0.03, 0.0), 1.45 * f);
		} else if (way == 3) {
			rz(v, n, vec3(0.0, 0.03, 0.0), -1.45 * f);
		} else {
			rx(v, n, vec3(0.0, 0.03, 0.0), (way == 0 ? -1.48 : 1.42) * f);
		}
		float gone = smoothstep(0.7, 1.0, dead);  // лежит, потом медленно уходит в землю
		v.y += 0.07 * f - gone * 0.42;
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
