// То же, что paint, но видно с обеих сторон: след клинка.
shader_type spatial;
render_mode unshaded, cull_disabled;
#include "tide_common.gdshaderinc"

void fragment() {
	ALBEDO = shown(COLOR.rgb);
	ALPHA = COLOR.a;
}
