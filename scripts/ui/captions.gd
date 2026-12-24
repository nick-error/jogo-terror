class_name Captions
extends VBoxContainer
## Legendas de sons ("[Passos arrastados] >"), para quem não ouve bem ou joga sem fone.
## Regra: só escreve o que um jogador de fone ouviria (mesmo alcance do som) e nunca explica
## um puzzle. A seta diz o lado; altura e distância não aparecem, porque o som também não diz.

## Som → texto. O que não está aqui (passos do jogador, cliques) não ganha legenda.
const TEXTS := {
	"visto_0": "Ele grita", "visto_1": "Ele grita", "visto_2": "Ele grita",
	"latido": "Cachorro latindo", "ganido": "Cachorro ganindo",
	"avo_grito_0": "Velha gritando", "avo_grito_1": "Velha gritando", "avo_grito_2": "Velha gritando",
	"avo_murmurio_0": "Velha murmurando",
	"radio_liga_0": "Rádio zumbindo",
	"radio_chiado_0": "Estática de rádio",
	"radio_musica_0": "Sanfona no rádio",
	"porco_grito_0": "Porcos gritando",
	"porco_grito_1": "Porcos gritando",
	"porco_ronco_0": "Porco fuçando",
	"porco_ronco_1": "Porco fuçando",
	"golpe": "Pancada", "badalo": "Badalada de relógio", "arbusto": "Mato se mexendo",
	"mastigar": "Algo mastigando", "vidro_quebra": "Vidro quebrando", "disjuntor": "Estalo de disjuntor",
	"madeira": "Madeira estalando", "metal": "Metal batendo", "baque": "Baque",
	"passo_forte": "Passos pesados", "pneu": "O pneu estoura", "susto": "Som agudo", "jumpscare": "Estrondo",
	"ev_galho": "Galho quebrando", "ev_rangido_0": "Rangido", "ev_rangido_1": "Rangido",
	"ev_estalo": "Estalo na madeira", "ev_baque_longe": "Baque distante", "ev_coruja": "Coruja",
	"ev_cachorro": "Cachorro ao longe",
	"gaveta_abre": "Gaveta abrindo", "gaveta_fecha": "Gaveta fechando", "armario": "Armário rangendo",
	"porta_abre": "Porta abrindo", "porta_fecha": "Porta fechando", "porta_bate": "Porta batendo",
	"soco_porta": "Socos na porta", "corrente": "Corrente arrastando", "tabua": "Tábua quebrando",
	"farejar": "Algo farejando", "arrastar": "Algo se arrastando",
}
## Sons usados também para gestos do próprio jogador: só viram legenda com posição no mundo.
const ONLY_3D := ["madeira", "metal", "baque", "passo_forte", "disjuntor", "ev_rangido_0", "ev_rangido_1",
	"gaveta_abre", "gaveta_fecha", "armario", "porta_abre", "porta_fecha", "corrente", "tabua"]
const REPEAT_MS := 5000   ## o mesmo texto não volta antes disso
const MAX_LINES := 3

var _last := {}  # texto → msec


func _ready() -> void:
	alignment = BoxContainer.ALIGNMENT_END
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 4)
	Sfx.played.connect(_on_played)


func clear() -> void:
	_last.clear()
	for c in get_children():
		c.queue_free()


func _on_played(snd: String, pos: Vector3, max_dist: float) -> void:
	var base := snd
	if not TEXTS.has(base):
		base = snd.rstrip("0123456789").trim_suffix("_")  # variações: passo_forte_2 → passo_forte
	if not TEXTS.has(base) or (base in ONLY_3D and not pos.is_finite()):
		return
	add(TEXTS[base], pos, max_dist)


## Mostra uma legenda. pos infinito = som sem direção.
func add(text: String, pos := Vector3.INF, max_dist := 0.0) -> void:
	if not Game.settings.captions:
		return
	var side := ""
	if pos.is_finite():
		var cam := _camera()
		if cam == null or cam.global_position.distance_to(pos) > max_dist * 0.75:
			return
		var local := cam.global_transform.affine_inverse() * pos
		var ang := atan2(local.x, -local.z)  # 0 = na frente, positivo = direita
		if absf(sin(ang)) > 0.35:
			side = ">" if ang > 0.0 else "<"
	var now := Time.get_ticks_msec()
	if now - int(_last.get(text, -REPEAT_MS)) < REPEAT_MS:
		return
	_last[text] = now
	var line := UiTheme.label("%s[%s]%s" % ["< " if side == "<" else "", text, " >" if side == ">" else ""],
		Game.sub_font_size() - 4, Color(0.93, 0.86, 0.66))
	line.size_flags_horizontal = Control.SIZE_SHRINK_END
	line.add_theme_stylebox_override("normal", Game.sub_box())
	add_child(line)
	while get_child_count() > MAX_LINES:
		var old := get_child(0)
		remove_child(old)
		old.queue_free()
	var tw := line.create_tween()
	tw.tween_interval(2.6)
	tw.tween_property(line, "modulate:a", 0.0, 0.5)
	tw.tween_callback(line.queue_free)


func _camera() -> Camera3D:
	if Sfx.world_root == null or not Sfx.world_root.is_inside_tree():
		return null
	return Sfx.world_root.get_viewport().get_camera_3d()


## Sons contínuos ou presos a um nó (a voz e os passos dele, exaustor, caixinha de música).
func watch(p: AudioStreamPlayer3D, text: String) -> void:
	if p != null and is_instance_valid(p) and p.playing and p.is_inside_tree():
		add(text, p.global_position, p.max_distance)
