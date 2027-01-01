// Текучее на острове: реки, водопады, озёра, лава, лёд. Каналы сетки описаны в tools/art/flow.py.
shader_type spatial;
render_mode world_vertex_coords, specular_disabled, ambient_light_disabled, cull_disabled, shadows_disabled;
#include "tide_common.gdshaderinc"

uniform vec3 deep_color : source_color = vec3(0.37, 0.72, 0.79);
uniform vec3 light_color : source_color = vec3(0.58, 0.86, 0.88);
uniform vec3 foam_color : source_color = vec3(0.95, 0.98, 0.98);
uniform vec3 shade_color : source_color = vec3(0.60, 0.62, 0.78);
uniform float speed = 1.0;   // 0: лёд
uniform float glow = 0.0;    // 1: лава, светится сама
uniform float front = 1000.0; // докуда по руслу дошла вода, метры
varying vec3 wpos;
varying float cloud;

void vertex() {
	wpos = VERTEX;
	cloud = cloud_shade(VERTEX.xz);
}

void fragment() {
	float falling = COLOR.g;
	float still = COLOR.b;
	float across = COLOR.r;
	float run = UV.y;
	if (still < 0.5 && run + sin(across * 9.0 + TIME * 3.0) * 0.15 > front) {
		discard;
	}
	float t = TIME * speed;
	float side = 1.0 - abs(across * 2.0 - 1.0);                 // 0 у берега, 1 посередине
	vec2 q = mix(vec2(across * 0.35, run * 0.16 - t * 0.13), vec2(across * 0.62, run * 0.05 - t * 0.32), falling);
	q = mix(q, wpos.xz * 0.09 + vec2(t * 0.012, -t * 0.009), still);
	float a = texture(tide_noise, q).r;
	float b = texture(tide_noise, q * 2.3 + vec2(0.31, 0.17)).b;
	float n = a * 0.65 + b * 0.35;
	vec3 c = mix(deep_color, light_color, smoothstep(0.42, 0.56, n));
	float foam = smoothstep(0.6, 0.66, n + falling * 0.09 + (1.0 - side) * mix(0.16, 0.05, still) * step(0.001, speed) + (1.0 - smoothstep(0.0, 1.6, front - run)) * 0.3);
	// подо льдом видны трещины
	float crack = (1.0 - step(0.001, speed)) * (1.0 - smoothstep(0.0, 0.03, abs(texture(tide_noise, wpos.xz * 0.05).r - 0.5)));
	c = mix(c, foam_color, max(foam, crack * 0.8));
	c *= mix(1.0, 0.84, tide_wet * (1.0 - glow));
	vec3 n3 = vec3(0.0, 1.0, 0.0);
	NORMAL = normalize((VIEW_MATRIX * vec4(mix(n3, normalize(INV_VIEW_MATRIX[2].xyz * vec3(1.0, 0.0, 1.0)), falling * 0.6), 0.0)).xyz);
	ALBEDO = c * (1.0 - glow * 0.75);
	EMISSION = mix(c * shade_color * 0.84, c * 1.05, glow);
	// падающая вода рассыпается и тает в тумане бездны
	float gone = smoothstep(-4.0, -15.0, wpos.y) * falling;
	vec3 ray = INV_VIEW_MATRIX[2].xyz;
	vec3 under = abyss_color(wpos.xz + ray.xz * ((ABYSS_Y - wpos.y) / max(ray.y, 0.05)));
	ALBEDO *= 1.0 - gone;
	EMISSION = mix(EMISSION, under, gone);
	float torn = smoothstep(0.0, 0.3, side) + (b - 0.5) * 1.4 - gone * 0.9;
	if (falling > 0.5 && torn < 0.12) {
		discard;
	}
	FOG = vec4(tide_haze.rgb, haze_amount(wpos) * (1.0 - gone));
}

void light() {
	float d = smoothstep(-0.12, 0.85, dot(NORMAL, LIGHT));
	DIFFUSE_LIGHT += d * ATTENUATION * LIGHT_COLOR * cloud / PI;
}
