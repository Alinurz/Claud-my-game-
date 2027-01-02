// Общие функции всех материалов ПРИЛИВ: дымка, тени облаков, мягкий свет, ветер.
global uniform vec4 tide_haze : source_color;
global uniform vec2 tide_haze_range;
global uniform float tide_mist;
global uniform float tide_cloud;
global uniform float tide_wind;
global uniform float tide_wet;
global uniform float tide_glow;
global uniform sampler2D tide_noise : repeat_enable, filter_linear_mipmap;

global uniform vec4 tide_sea_deep : source_color;
global uniform vec4 tide_sea_shallow : source_color;

// Простой рендер (старые телефоны и ПК без Vulkan) ждёт от шейдера цвета для экрана, обычный - линейные.
// Картина считается в линейных, поэтому краски на входе проходят через paint(), а итог через shown().
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
vec3 paint(vec3 c) {
	return mix(pow((c + vec3(0.055)) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

vec3 shown(vec3 c) {
	c = max(c, vec3(0.0));
	return mix(1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, c * 12.92, lessThan(c, vec3(0.0031308)));
}
#else
#define paint(c) (c)
#define shown(c) (c)
#endif

const float ABYSS_Y = -20.0;   // то же число в island_view.gd

// Туманная бездна под парящими осколками: крупные клубы, медленно текущие навстречу друг другу.
vec3 abyss_color(vec2 p) {
	float a = texture(tide_noise, p * 0.011 + vec2(TIME * 0.0022, TIME * 0.0013)).r;
	float b = texture(tide_noise, p * 0.027 - vec2(TIME * 0.0031, -TIME * 0.001)).g;
	float n = a * 0.65 + b * 0.35;
	vec3 low = mix(tide_sea_deep.rgb, tide_haze.rgb, 0.25);
	vec3 top = mix(tide_sea_shallow.rgb, tide_haze.rgb, 0.7);
	vec3 c = mix(low, mix(low, top, 0.55), smoothstep(0.34, 0.5, n));
	c = mix(c, top, smoothstep(0.5, 0.68, n));
	return mix(c, tide_haze.rgb, smoothstep(30.0, 90.0, length(p)) * 0.7);
}

float cloud_shade(vec2 xz) {
	float n = texture(tide_noise, xz * 0.013 + vec2(TIME * 0.0045, TIME * 0.0021)).r;
	return 1.0 - tide_cloud * smoothstep(0.5, 0.66, n);
}

// Дымка: растворяет дальнее море, а в туман стелется по низинам.
float haze_amount(vec3 w) {
	float far = smoothstep(tide_haze_range.x, tide_haze_range.y, length(w.xz));
	float n = texture(tide_noise, w.xz * 0.02 + vec2(TIME * 0.006, -TIME * 0.004)).g;
	float low = clamp(1.15 - w.y * 0.24, 0.0, 1.0) * (0.35 + 1.1 * n);
	return clamp(max(far, tide_mist * low), 0.0, 1.0);
}

vec3 sway(vec3 w, float k) {
	float gust = texture(tide_noise, w.xz * 0.02 - vec2(TIME * 0.035, TIME * 0.02)).r;
	float a = sin(TIME * 1.7 + w.x * 0.7 + w.z * 0.5) * 0.5 + sin(TIME * 3.9 + w.x * 1.9 - w.z * 1.3) * 0.18;
	float s = k * tide_wind * (0.05 + 0.15 * gust);
	return vec3(s * (0.8 + a), -s * 0.12, s * (0.35 + a * 0.6));
}
