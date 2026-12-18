shader_type canvas_item;
// "Ele te viu": a imagem falha como sinal de TV com interferência (jammer).
// amount 0..1 vem do main.gd (sobe de repente quando ele te vê, com picos aleatórios).
// Efeitos: faixas horizontais deslocadas (rasgo), blocos que "pulam", separação de cor,
// chuvisco, uma barra que rola e quadros em que a imagem salta para cima.

uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
uniform float amount = 0.0;
uniform float seed = 0.0;

float h1(float n) { return fract(sin(n * 91.345 + seed * 17.13) * 47453.5453); }
float h2(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233)) + seed * 3.7) * 43758.5453); }

void fragment() {
	vec2 uv = SCREEN_UV;
	float a = clamp(amount, 0.0, 1.0);
	float t = TIME;
	// Salto vertical (perde o sincronismo) em alguns quadros.
	float hop = step(0.82, h1(floor(t * 12.0))) * a;
	uv.y = fract(uv.y + hop * (h1(floor(t * 12.0) + 3.0) - 0.5) * 0.25);
	// Faixas horizontais rasgadas: cada faixa tem um deslocamento próprio que muda rápido.
	float band = floor(uv.y * mix(18.0, 60.0, h1(floor(t * 9.0))));
	float tear = (h1(band + floor(t * 20.0)) - 0.5) * 2.0;
	float on = step(1.0 - a * 0.65, h1(band * 1.7 + floor(t * 15.0)));
	uv.x += tear * on * a * 0.12;
	// Blocos que pulam (macroblocos).
	vec2 blk = floor(uv * vec2(24.0, 14.0));
	float bj = step(1.0 - a * 0.25, h2(blk + floor(t * 10.0)));
	uv += (vec2(h2(blk + 1.3), h2(blk + 7.1)) - 0.5) * 0.08 * bj;
	// Separação de cor.
	float ca = a * 0.018 * (1.0 + on * 2.0);
	vec3 col;
	col.r = texture(screen_tex, vec2(uv.x + ca, uv.y)).r;
	col.g = texture(screen_tex, uv).g;
	col.b = texture(screen_tex, vec2(uv.x - ca, uv.y)).b;
	// Chuvisco + barra que rola.
	float n = h2(floor(FRAGCOORD.xy / 2.0) + floor(t * 60.0));
	float roll = smoothstep(0.0, 0.06, abs(fract(SCREEN_UV.y - t * 0.7) - 0.5) - 0.44);
	col = mix(col, vec3(n), a * (0.25 + 0.35 * on));
	col *= 1.0 - a * 0.35 * (1.0 - roll);
	// Linhas brancas finas de interferência.
	float line = step(0.995 - a * 0.01, h1(floor(SCREEN_UV.y * 400.0) + floor(t * 30.0)));
	col = mix(col, vec3(0.9), line * a);
	COLOR = vec4(col, 1.0);
}
