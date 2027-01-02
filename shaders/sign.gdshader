// Сплошной знак без освещения: стрелка с неба.
shader_type spatial;
render_mode unshaded, cull_disabled;
#include "tide_common.gdshaderinc"

void fragment() {
	ALBEDO = shown(COLOR.rgb);
}
