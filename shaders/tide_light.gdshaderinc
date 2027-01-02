// Солнце и дымка для всего освещённого. Шейдер в конце fragment() зовёт TIDE_SHOW(цвет, свечение, дымка), а в light() TIDE_SUN(сила света).
#include "tide_common.gdshaderinc"

#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
// С тенями простой рендер рисует солнце вторым проходом и складывает уже готовые цвета экрана.
// Поэтому солнце добавляет разницу между тем, что должно выйти, и тем, что уже нарисовано.
global uniform float tide_split;   // 1: солнце идёт вторым проходом, см. Weather.shade
varying vec3 t_color;
varying vec3 t_glow;
varying float t_haze;

vec3 sunlit(vec3 sun, float split) {
	vec3 was = mix(t_glow, tide_haze.rgb, t_haze);
	vec3 now = mix(t_color * sun + t_glow, tide_haze.rgb, t_haze);
	return split > 0.5 ? paint(max(min(shown(now), vec3(1.0)) - shown(was), vec3(0.0))) : now - was;
}
#define TIDE_SHOW(c, glow, haze) t_color = (c); t_glow = (glow); t_haze = (haze); ALBEDO = vec3(1.0); EMISSION = shown(mix(t_glow, tide_haze.rgb, t_haze))
#define TIDE_SUN_IN(k, split) DIFFUSE_LIGHT += sunlit((k) * ATTENUATION * LIGHT_COLOR / PI, LIGHT_IS_DIRECTIONAL ? split : 0.0)
#define TIDE_SUN(k) TIDE_SUN_IN(k, tide_split)
#else
#define TIDE_SHOW(c, glow, haze) ALBEDO = (c); EMISSION = (glow); FOG = vec4(tide_haze.rgb, haze)
#define TIDE_SUN_IN(k, split) DIFFUSE_LIGHT += (k) * ATTENUATION * LIGHT_COLOR / PI
#define TIDE_SUN(k) TIDE_SUN_IN(k, 0.0)
#endif
