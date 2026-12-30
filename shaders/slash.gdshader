// Росчерк удара: серп, повёрнутый по направлению удара и всегда обращённый к камере. COLOR.a - сколько осталось жить.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

void vertex() {
	vec4 mid = VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0);
	vec2 to = (VIEW_MATRIX * vec4(MODEL_MATRIX[2].xyz, 0.0)).xy;
	float size = length(MODEL_MATRIX[0].xyz);
	to = length(to) > 0.001 ? normalize(to) : vec2(1.0, 0.0);
	vec2 q = UV * 2.0 - 1.0;
	mid.xy += (to * q.x + vec2(-to.y, to.x) * q.y) * size * 0.5;
	mid.z += 0.5;
	POSITION = PROJECTION_MATRIX * mid;
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float age = 1.0 - COLOR.a;
	// серп между двумя окружностями; с возрастом тает с хвоста
	float a = length(q - vec2(-0.25, 0.0)) - 0.95;
	float b = length(q - vec2(-0.55, 0.0)) - 1.02;
	float w = fwidth(a) + 0.02;
	float moon = smoothstep(w, -w, a) * smoothstep(-w, w, b);
	float tail = smoothstep(-1.0 + age * 1.6, -0.5 + age * 1.6, q.y);
	ALBEDO = COLOR.rgb;
	ALPHA = moon * tail * min(1.0, COLOR.a * 2.0);
}
