// Столб света при призыве.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec4 tint : source_color = vec4(1.0);
uniform float power = 0.0;

void fragment() {
	float edge = pow(abs(dot(normalize(NORMAL), VIEW)), 1.6);
	float up = 1.0 - UV.y * 2.0;
	float wave = 0.75 + 0.25 * sin(UV.x * 40.0 + TIME * 3.0) * sin(UV.x * 17.0 - TIME * 2.0);
	ALBEDO = tint.rgb;
	ALPHA = edge * wave * power * 0.6 * smoothstep(1.0, 0.2, UV.y * 2.0 < 1.0 ? 1.0 - UV.y * 2.0 : 0.0);
}
