// Pós-processamento na resolução da janela, no modelo dos menus da Puppet Combo:
// um "modo de mídia" (nenhum / fita VHS / filme 16mm) + TV de tubo (CRT) por cima.
shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform int mode = 1;             // 0 = nenhum, 1 = VHS, 2 = filme 16mm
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
	if (mode == 2) {
		// Filme 16mm: a imagem "treme" no projetor (gate weave) 24 vezes por segundo.
		float frame = floor(TIME * 24.0);
		uv += (vec2(rand(vec2(frame, 1.0)), rand(vec2(frame, 2.0))) - 0.5) * vec2(0.002, 0.004);
	}
	if (mode == 1) {
		// Linhas tremem um pouquinho na horizontal (jitter por linha, troca 20x/s).
		float line = floor(uv.y * 240.0);
		float jitter = (rand(vec2(line, floor(TIME * 20.0))) - 0.5) * 0.0025;
		// Faixa de "tracking" que desce pela tela, distorcendo e com chiado.
		// Só passa de vez em quando (1 a cada ~3 ciclos): uma faixa o tempo todo na tela vira
		// enfeite e cansa; quando ela é rara, dá aquele susto de "tem algo errado na fita".
		float cyc = floor(TIME * 0.11);
		float band_pos = 1.1 - fract(TIME * 0.11) * 1.2;
		float band_on = step(0.66, rand(vec2(cyc, 5.0)));
		float in_band = band_on * (1.0 - smoothstep(0.0, 0.03, abs(uv.y - band_pos)));
		uv.x += jitter + in_band * 0.006 * sin(uv.y * 300.0 + TIME * 40.0);
		// Aberração cromática: vermelho e azul deslocados.
		float ca = 0.0028;
		col.r = texture(screen_tex, uv + vec2(ca, 0.0)).r;
		col.g = texture(screen_tex, uv).g;
		col.b = texture(screen_tex, uv - vec2(ca, 0.0)).b;
		float n = rand(uv * vec2(fract(TIME) + 1.0, fract(TIME * 1.37) + 1.0));
		col += (n - 0.5) * 0.07;
		col += in_band * step(0.55, rand(vec2(floor(uv.x * 160.0) + floor(TIME * 30.0), line))) * 0.14;
		// Chiado de troca de cabeça nas últimas linhas da imagem, como em toda fita.
		float foot = smoothstep(0.972, 0.99, uv.y);
		col += foot * step(0.5, rand(vec2(floor(uv.x * 90.0) + floor(TIME * 25.0), line))) * 0.045;
		// Leve dessaturação e tom quente de fita velha.
		float luma = dot(col, vec3(0.299, 0.587, 0.114));
		col = mix(col, vec3(luma), 0.26) * vec3(1.03, 1.0, 0.94);
		// Preto de fita: levemente esverdeado, nunca zero; e as bordas da lente mais escuras.
		col += vec3(0.008, 0.011, 0.010);
		vec2 vg = uv * (1.0 - uv.yx);
		col *= mix(0.62, 1.0, clamp(pow(vg.x * vg.y * 16.0, 0.35), 0.0, 1.0));
	} else if (mode == 2) {
		float frame = floor(TIME * 24.0);
		col = texture(screen_tex, uv).rgb;
		float luma = dot(col, vec3(0.299, 0.587, 0.114));
		col = mix(col, luma * vec3(1.1, 0.98, 0.8), 0.75);            // quase P&B, tom sépia
		col *= 0.94 + 0.08 * rand(vec2(frame, 7.0));                   // tremulação do projetor
		col += (rand(uv * 400.0 + frame) - 0.5) * 0.16;                // grão grosso
		// Riscos verticais que aparecem e somem.
		float sx = rand(vec2(frame, 3.0));
		if (rand(vec2(frame, 4.0)) > 0.6 && abs(uv.x - sx) < 0.0015) {
			col *= 0.4;
		}
		// Poeira: pontinhos escuros sorteados por quadro.
		vec2 cell = floor(uv * vec2(80.0, 45.0));
		if (rand(cell + frame) > 0.9993) {
			col *= 0.2;
		}
		vec2 v = uv * (1.0 - uv.yx);
		col *= pow(clamp(v.x * v.y * 12.0, 0.0, 1.0), 0.45);           // vinheta forte
	} else {
		col = texture(screen_tex, uv).rgb;
	}
	if (crt_on) {
		// Sangramento de cor do tubo: vermelho e azul "vazam" para os lados.
		col.r = mix(col.r, texture(screen_tex, uv + vec2(0.0018, 0.0)).r, 0.5);
		col.b = mix(col.b, texture(screen_tex, uv - vec2(0.0018, 0.0)).b, 0.5);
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
