// Pós-processamento na resolução da janela: fita VHS e tubo CRT, independentes.
shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform bool vhs_on = true;
uniform bool crt_on = false;
uniform float flash = 0.0;        // flash vermelho (captura / dano)

float rand(vec2 co) {
	return fract(sin(dot(co, vec2(12.9898, 78.233))) * 43758.5453);
}

// Curvatura de tubo: empurra as bordas para fora (distorção de barril simples).
vec2 curve(vec2 uv) {
	uv = uv * 2.0 - 1.0;
	vec2 off = abs(uv.yx) / vec2(5.0, 4.0);
	uv = uv + uv * off * off;
	return uv * 0.5 + 0.5;
}

void fragment() {
	vec2 uv = SCREEN_UV;
	if (crt_on) {
		uv = curve(uv);
	}
	vec3 col;
	if (vhs_on) {
		// Linhas tremem um pouquinho na horizontal (jitter por linha, troca 20x/s).
		float line = floor(uv.y * 240.0);
		float jitter = (rand(vec2(line, floor(TIME * 20.0))) - 0.5) * 0.0025;
		// Faixa de "tracking" que desce pela tela, distorcendo e com chiado.
		float band_pos = 1.0 - fract(TIME * 0.09);
		float in_band = 1.0 - smoothstep(0.0, 0.02, abs(uv.y - band_pos));
		uv.x += jitter + in_band * 0.005 * sin(uv.y * 300.0 + TIME * 40.0);
		// Aberração cromática: vermelho e azul deslocados.
		float ca = 0.0028;
		col.r = texture(screen_tex, uv + vec2(ca, 0.0)).r;
		col.g = texture(screen_tex, uv).g;
		col.b = texture(screen_tex, uv - vec2(ca, 0.0)).b;
		float n = rand(uv * vec2(fract(TIME) + 1.0, fract(TIME * 1.37) + 1.0));
		col += (n - 0.5) * 0.07;
		col += in_band * n * 0.22;
		// Leve dessaturação e tom quente de fita velha.
		float luma = dot(col, vec3(0.299, 0.587, 0.114));
		col = mix(col, vec3(luma), 0.3) * vec3(1.03, 1.0, 0.94);
	} else {
		col = texture(screen_tex, uv).rgb;
	}
	if (crt_on) {
		// Scanlines e máscara de abertura RGB, em pixels reais da janela.
		float scan = 0.78 + 0.22 * sin(FRAGCOORD.y * 3.14159 * 0.5);
		float m = mod(FRAGCOORD.x, 3.0);
		vec3 mask = vec3(m < 1.0 ? 1.0 : 0.82, (m >= 1.0 && m < 2.0) ? 1.0 : 0.82, m >= 2.0 ? 1.0 : 0.82);
		col *= scan * mask * 1.25;
		vec2 v = uv * (1.0 - uv.yx);
		col *= pow(clamp(v.x * v.y * 18.0, 0.0, 1.0), 0.3); // vinheta
		if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {
			col = vec3(0.0);
		}
	}
	col = mix(col, vec3(0.6, 0.0, 0.0), flash);
	COLOR = vec4(col, 1.0);
}
