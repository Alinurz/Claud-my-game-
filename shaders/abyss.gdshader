// Дно туманной бездны под парящим осколком.
shader_type spatial;
render_mode unshaded, shadows_disabled, world_vertex_coords;
#include "tide_common.gdshaderinc"
varying vec3 wpos;

void vertex() {
	wpos = VERTEX;
}

void fragment() {
	ALBEDO = shown(abyss_color(wpos.xz));
	FOG = vec4(0.0);
}
