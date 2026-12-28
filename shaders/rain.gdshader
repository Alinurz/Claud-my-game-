// Дождь: капли зациклены в шейдере, процессор не участвует.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform;
uniform float amount = 0.0;
varying float fade;

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	float y = mod(o.y - TIME * (19.0 + INSTANCE_CUSTOM.x * 6.0), 16.0);
	vec3 slant = vec3(0.16, -1.0, 0.07);
	vec3 base = vec3(o.x, y, o.z) + slant * (8.0 - y);
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	vec3 w = base + right * VERTEX.x + slant * VERTEX.y;
	fade = step(INSTANCE_CUSTOM.y, amount) * (0.5 + 0.5 * UV.y);
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	ALBEDO = vec3(0.93, 0.96, 1.0);
	ALPHA = fade * 0.42;
}
