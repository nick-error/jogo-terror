// Passo de pós-processamento aplicado DENTRO do viewport de baixa resolução:
// reduz a quantidade de cores e aplica dithering ordenado (matriz de Bayer 4x4),
// como o PS1 fazia para disfarçar o banding da cor de 15 bits.
shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
uniform bool dither_on = true;
uniform float color_levels = 24.0;
uniform float brightness = 1.0;

float bayer4(vec2 p) {
	// Valores da matriz de Bayer 4x4 normalizados para [0, 1).
	int x = int(mod(p.x, 4.0));
	int y = int(mod(p.y, 4.0));
	int i = x + y * 4;
	const float m[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0,
								  3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return m[i] / 16.0;
}

void fragment() {
	vec3 c = texture(screen_tex, SCREEN_UV).rgb * brightness;
	if (dither_on) {
		c += (bayer4(FRAGCOORD.xy) - 0.5) / color_levels;
		c = floor(c * color_levels + 0.5) / color_levels;
	}
	COLOR = vec4(clamp(c, 0.0, 1.0), 1.0);
}
