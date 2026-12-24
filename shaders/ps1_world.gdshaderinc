// Núcleo do visual PS1, compartilhado pelos shaders opaco e recortado (alpha).
// Dois truques clássicos do PlayStation 1:
//  1) "Vertex snapping": a posição dos vértices na tela é arredondada para uma grade
//     de baixa resolução. Isso faz a geometria "tremer" quando a câmera se move.
//  2) "Mapeamento afim": a textura é interpolada linearmente na tela, sem correção
//     de perspectiva, o que entorta a textura em polígonos grandes vistos de lado.
// Os dois são controlados por uniforms globais (ver [shader_globals] no project.godot),
// para o menu de pausa ligar/desligar tudo de uma vez em tempo real.

#ifdef CUTOUT
render_mode diffuse_lambert, specular_disabled, cull_disabled;
#elif !defined(DECAL)
render_mode diffuse_lambert, specular_disabled, cull_back;
#endif

global uniform float ps1_snap_res; // linhas da grade de snap; 0 = desligado
global uniform float ps1_affine;   // quanto da textura afim usar: 0 = correta, 1 = afim total

uniform sampler2D albedo_tex : source_color, filter_nearest, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform vec2 uv_scale = vec2(1.0);
uniform float emission = 0.0;

// Guardamos (uv * w, w). A GPU interpola varyings com correção de perspectiva,
// ou seja, divide por w. Multiplicando por w antes, e dividindo depois no fragment,
// cancelamos essa correção e obtemos a interpolação afim (linear na tela).
varying vec3 affine_uv;

void vertex() {
	vec4 view = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
#ifdef DECAL
	view.xyz *= 0.992;
#endif
	vec4 clip = PROJECTION_MATRIX * view;
	if (ps1_snap_res > 0.0) {
		vec2 grid = vec2(ps1_snap_res * (VIEWPORT_SIZE.x / VIEWPORT_SIZE.y), ps1_snap_res);
		// clip.xy / clip.w = coordenada normalizada na tela; arredonda e volta para clip space.
		clip.xy = round(clip.xy / clip.w * grid) / grid * clip.w;
	}
	POSITION = clip;
	affine_uv = vec3(UV * uv_scale * clip.w, clip.w);
}

void fragment() {
	// Mistura afim/correta: afim total entorta demais paredes grandes ("nadam" quando a
	// câmera mexe), então usamos só uma parte do efeito.
	vec2 uv = mix(UV * uv_scale, affine_uv.xy / affine_uv.z, ps1_affine);
	// COLOR = sombra "assada" nos vértices (cantos, rodapé, vão das costelas), como no PS1.
	vec4 c = texture(albedo_tex, uv) * tint;
	c.rgb *= COLOR.rgb;
	ALBEDO = c.rgb;
	EMISSION = c.rgb * emission;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
#ifdef CUTOUT
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
#endif
#ifdef DECAL
	ALPHA = c.a;
#endif
}
