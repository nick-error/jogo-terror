// Rodada 24: brilho de "item aqui" (pedido do Nick: todo item pegável brilha, inclusive o
// que foi largado no chão). Estrelinha em billboard, aditiva, que pisca devagar; cada item
// pisca num tempo diferente (fase vem da posição no mundo). Sem luz de verdade: não pesa
// no limite de luzes por objeto.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec4 cor : source_color = vec4(1.0, 0.85, 0.55, 1.0);
uniform float forca = 0.9;

void vertex() {
	// Billboard: o quad sempre de frente para a câmera.
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	// Miolo redondo + 4 raios finos (cruz) que somem nas pontas.
	float core = exp(-r * r * 18.0);
	float rays = (exp(-abs(p.x) * 40.0) + exp(-abs(p.y) * 40.0)) * max(1.0 - r, 0.0);
	vec3 w = NODE_POSITION_WORLD;
	float fase = fract(sin(dot(w.xz, vec2(12.9898, 78.233))) * 43758.5453) * 6.283;
	float pisca = 0.35 + 0.65 * pow(0.5 + 0.5 * sin(TIME * 2.2 + fase), 3.0);
	ALBEDO = cor.rgb * (core * 1.2 + rays * 0.8) * pisca * forca;
}
