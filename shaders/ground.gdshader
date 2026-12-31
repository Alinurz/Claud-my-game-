// Рельеф: цвет вершин + карта земли (R тень, G тропа, B песок, A тон травы).
shader_type spatial;
render_mode world_vertex_coords, specular_disabled, ambient_light_disabled, cull_back;
#include "tide_common.gdshaderinc"

uniform sampler2D ground_map : filter_linear_mipmap, repeat_disable;
uniform vec2 map_origin;
uniform vec2 map_size;
uniform float abyss = 0.0;   // 1: остров парит, берег не мокрый, низ тает в тумане
uniform vec3 shade_color : source_color = vec3(0.60, 0.62, 0.78);
uniform vec3 path_color : source_color = vec3(0.85, 0.76, 0.6);
uniform vec3 path_edge : source_color = vec3(0.73, 0.68, 0.48);
uniform vec3 sand_color : source_color = vec3(0.93, 0.86, 0.71);
uniform vec3 wet_sand : source_color = vec3(0.79, 0.72, 0.6);
uniform sampler2D worn_map : filter_linear, repeat_disable, hint_default_black;   // R вытоптано, G выжжено, см. wear.gd
uniform vec3 soil_color : source_color = vec3(0.55, 0.45, 0.33);
varying vec3 wpos;
varying float cloud;

void vertex() {
	wpos = VERTEX;
	cloud = cloud_shade(VERTEX.xz);
}

void fragment() {
	vec4 g = texture(ground_map, (wpos.xz - map_origin) / map_size);
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 c = COLOR.rgb;
	float flat_ = smoothstep(0.72, 0.86, n.y);
	float fine = texture(tide_noise, wpos.xz * 0.21).b;
	// крупные мазки на траве
	c *= 1.0 + flat_ * (smoothstep(0.44, 0.5, g.a + (fine - 0.5) * 0.14) - 0.5) * 0.09;
	c = mix(c, sand_color, flat_ * smoothstep(0.42, 0.58, g.b + (fine - 0.5) * 0.25));
	float p = g.g + (fine - 0.5) * 0.16;
	c = mix(c, path_edge, flat_ * smoothstep(0.38, 0.44, p) * 0.75);
	c = mix(c, path_color * (0.95 + 0.1 * fine), flat_ * smoothstep(0.5, 0.56, p));
	vec2 worn = texture(worn_map, (wpos.xz - map_origin) / map_size).rg * flat_;
	float crumb = texture(tide_noise, wpos.xz * 0.9).b;
	c = mix(c, soil_color * (0.86 + 0.3 * crumb), smoothstep(0.34, 0.52, worn.r + (fine - 0.5) * 0.22 + (crumb - 0.5) * 0.42) * smoothstep(0.1, 0.3, worn.r));
	c *= mix(vec3(1.0), vec3(0.3, 0.27, 0.3), smoothstep(0.25, 0.7, worn.g + (crumb - 0.5) * 0.4) * step(0.02, worn.g));
	float shore = smoothstep(0.2, 0.06, wpos.y + abyss * 50.0 + sin(TIME * 0.7) * 0.03 + (fine - 0.5) * 0.08);
	c = mix(c, wet_sand, shore * smoothstep(0.3, 0.6, n.y));
	c *= mix(vec3(1.0), vec3(0.46, 0.44, 0.58), g.r * flat_);
	c *= mix(vec3(0.44, 0.41, 0.55), vec3(1.0), smoothstep(0.0, 0.72, UV.x));
	c *= mix(1.0, 0.72, tide_wet);
	ALBEDO = c;
	EMISSION = c * shade_color * (0.62 + 0.22 * n.y);
	float hidden = 0.0;
	if (abyss > 0.5) {
		float deep = smoothstep(-5.0, -17.0, wpos.y);
		ALBEDO *= 1.0 - deep;
		// цвет берётся с того места дна, которое закрыто этой точкой: низ исчезает без видимого контура
		vec3 ray = INV_VIEW_MATRIX[2].xyz;
		EMISSION = mix(EMISSION, abyss_color(wpos.xz + ray.xz * ((ABYSS_Y - wpos.y) / ray.y)), deep);
		hidden = deep;
	}
	FOG = vec4(tide_haze.rgb, haze_amount(wpos) * (1.0 - hidden));
}

void light() {
	float d = smoothstep(-0.12, 0.85, dot(NORMAL, LIGHT));
	DIFFUSE_LIGHT += d * ATTENUATION * LIGHT_COLOR * cloud / PI;
}
