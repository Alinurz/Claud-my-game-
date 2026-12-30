// Море: гранёные волны, мелководье и пена по карте расстояния до берега.
shader_type spatial;
render_mode world_vertex_coords, specular_disabled, ambient_light_disabled;
#include "tide_common.gdshaderinc"

global uniform vec4 tide_sea_deep : source_color;
global uniform vec4 tide_sea_shallow : source_color;
uniform sampler2D shore_map : filter_linear, repeat_disable;
uniform vec2 map_origin;
uniform vec2 map_size;
uniform vec3 foam_color : source_color = vec3(0.97, 0.98, 0.95);
varying vec3 wpos;
varying float cloud;
varying float haze;

float shore(vec2 p) {
	return (texture(shore_map, (p - map_origin) / map_size).r * 255.0 - 32.0) / 255.0 * 14.0;
}

void vertex() {
	vec2 p = VERTEX.xz;
	float d = textureLod(shore_map, (p - map_origin) / map_size, 0.0).r * 14.0 - 1.757;
	float calm = smoothstep(-0.2, 5.0, d);
	float t = TIME;
	float h = sin(p.x * 0.42 + t * 0.9) * 0.10 + sin(p.y * 0.55 - t * 0.75 + p.x * 0.2) * 0.09
		+ sin((p.x - p.y) * 0.93 + t * 1.3) * 0.05;
	VERTEX.y += h * calm * (0.7 + 0.5 * tide_wind) + sin(t * 0.7) * 0.03;
	wpos = VERTEX;
	cloud = cloud_shade(p);
	haze = haze_amount(wpos);  // море мелко разбито на треугольники, по вершинам разницы не видно, а видеоядру легче
}

void fragment() {
	vec2 p = wpos.xz;
	vec3 fn = normalize(cross(dFdy(wpos), dFdx(wpos)));
	if (fn.y < 0.0) {
		fn = -fn;
	}
	float d = shore(p);
	vec2 n = texture(tide_noise, p * 0.035 + vec2(TIME * 0.008, TIME * 0.005)).rg;
	float fine = texture(tide_noise, p * 0.14 - vec2(TIME * 0.012, 0.0)).b;
	float depth = d + (n.r - 0.5) * 2.4;
	vec3 c = mix(tide_sea_shallow.rgb, tide_sea_deep.rgb, smoothstep(0.2, 5.5, depth));
	c = mix(c, tide_sea_shallow.rgb * 1.1, smoothstep(1.3, 0.0, depth) * 0.6);
	// грани волн ловят свет
	c *= 1.0 + dot(fn.xz, vec2(-0.62, 0.45)) * 1.15;
	// светлые мазки на открытой воде
	float streak = texture(tide_noise, vec2(p.x * 0.05 + p.y * 0.02, p.y * 0.14) + vec2(TIME * 0.01, 0.0)).g;
	c = mix(c, tide_sea_shallow.rgb * 1.12, smoothstep(0.64, 0.68, streak) * 0.38 * smoothstep(1.5, 5.0, d));
	// пена: кромка и волны, бегущие к берегу
	float w = d + (fine - 0.5) * 0.55 + (n.g - 0.5) * 0.9;
	float edge = 1.0 - smoothstep(0.16, 0.3, w - 0.14 * sin(TIME * 0.7));
	float ph = fract(w * 0.52 + TIME * 0.085);
	float width = mix(0.2, 0.05, clamp(w / 3.4, 0.0, 1.0));
	float line = smoothstep(0.0, 0.03, ph) * (1.0 - smoothstep(width, width + 0.04, ph));
	line *= smoothstep(3.6, 1.2, w) * smoothstep(0.34, 0.52, fine + (1.0 - w / 3.6) * 0.3);
	float foam = clamp(edge + line * 0.85, 0.0, 1.0);
	c = mix(c, foam_color, foam);
	ALBEDO = c;
	NORMAL = normalize((VIEW_MATRIX * vec4(mix(vec3(0.0, 1.0, 0.0), fn, 0.5), 0.0)).xyz);
	EMISSION = c * vec3(0.34, 0.37, 0.42);
	FOG = vec4(tide_haze.rgb, haze);
}

void light() {
	float d = smoothstep(-0.12, 0.85, dot(NORMAL, LIGHT));
	DIFFUSE_LIGHT += d * ATTENUATION * LIGHT_COLOR * cloud / PI;
}
