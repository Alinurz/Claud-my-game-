// Подсветка выбранной позиции: мягкая рамка, лежащая на рельефе.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec4 tint : source_color = vec4(1.0, 0.98, 0.9, 1.0);
uniform float appear = 0.0;

void fragment() {
	vec2 q = abs(UV * 2.0 - 1.0);
	float r = 0.42;
	vec2 e = q - vec2(0.86 - r) + 0.06 * (1.0 - appear);
	float d = length(max(e, 0.0)) + min(max(e.x, e.y), 0.0) - r;
	float line = smoothstep(0.075, 0.035, abs(d));
	float fill = smoothstep(0.0, -0.05, d) * (0.16 + 0.05 * sin(TIME * 3.0));
	ALBEDO = tint.rgb;
	ALPHA = clamp(line * 0.9 + fill, 0.0, 1.0) * appear;
}
