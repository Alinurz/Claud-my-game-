// Пятно под человеком вместо тени. Сдвиг к камере не даёт утонуть в неровностях.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled;

void vertex() {
	vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	v.z += 0.1;
	POSITION = PROJECTION_MATRIX * v;
}

void fragment() {
	ALBEDO = vec3(0.0);
	ALPHA = COLOR.a * smoothstep(1.0, 0.25, length(UV * 2.0 - 1.0));
}
