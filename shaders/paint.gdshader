// Краска без освещения: цвет даёт каждая копия сама. Брызги, пыль, огонь, дым.
shader_type spatial;
render_mode unshaded;
#include "tide_common.gdshaderinc"

void fragment() {
	ALBEDO = shown(COLOR.rgb);
	ALPHA = COLOR.a;
}
