class_name CasaraoDutos
extends Props
## Rodada 16: as três partes novas dos dutos que o Nick pediu.
##
##  1) QUARTO LACRADO (só pelo duto): quarto em cima da ala de serviço, sem porta (a porta
##     foi emparedada) e com a janela tapada de tijolo. A única entrada é a boca lateral
##     do duto S (2º andar, leste). Lá dentro: a chave da caminhonete.
##  2) EXAUSTOR: grade no chão da lavanderia → escada de ferro até um duto no nível do
##     porão → exaustor girando (não passa; só para com a energia desligada no quadro de
##     luz, aí dá para empurrar e ele cai, com barulho) → GALERIA de terra embaixo do
##     escritório (um dos números do cofre + balas).
##  3) GRADE PARAFUSADA: no duto U (2º andar, fundos), uma grade parafusada fecha o trecho
##     sem saída do oeste. Atrás dela, a mochila do sobrevivente (bandagem + balas).
##
## O Corpo-Seco não entra em duto nenhum (rodada 16), então tudo isso é "seguro", mas
## mexer no exaustor e na grade do chão faz barulho na casa.

const F2 := Casarao.F2
const BF := CasaraoAla.BF
const VENT_H := Casarao.VENT_H
## Buraco no chão da lavanderia (poço com escada até o nível do porão).
const LAV_HOLE := Rect2(-4.3, -23.95, 1.2, 1.2)
const GAL_Z := -23.35                       ## linha do duto do exaustor
const GALERIA := Rect2(-11.6, -27.6, 4.1, 6.6)  ## x -11,6..-7,5; z -27,6..-21
const GAL_H := 2.4
const FAN_X := -5.9
const SCREW_X := -8.6                        ## grade parafusada no duto U
const LACRADO := Rect2(13.4, -28.0, 8.5, 7.0)
const LACRADO_NOTE := "Tem alguma coisa naquele armarinho de ferro. Vi brilhar lá dentro quando passei a luz.\n\nO cadeado é velho, mas é grosso. Arame não abre, puxar não adianta, já machuquei a mão tentando. Se eu tivesse uma arma, um tiro só arrebentava ele. Mas tiro faz barulho, e ele ouve tudo nesta casa.\n\nE a grade está podre de ferrugem, emperrada. Mesmo sem o cadeado, ia precisar de alguma coisa pra fazer força.\n\n— R."
const LAC_H := 2.6
const UPPER_ROOMS := [[Rect2(13.4, -28.0, 8.5, 7.0), "tabua_escura"]]
const BASEMENT_ROOMS := [[Rect2(-11.6, -27.6, 4.1, 6.6), "terra"]]
## Número do cofre que veio do quarto da empregada (CasaraoAla._code_marks).
const GALERIA_MARK := [Vector3(-11.46, BF + 1.5, -24.6), PI / 2.0]

var casa: Casarao
var lacrado_spot := Vector3.ZERO    ## chave da caminhonete (dentro do armarinho de grade)
## Rodada 18: puzzle do quarto lacrado. A chave fica num armarinho de grade de ferro na
## parede, trancado com cadeado: TIRO no cadeado (barulho: ele vem) e depois o PÉ DE
## CABRA para soltar a portinha enferrujada.
var padlock_broken := false
var _padlock: StaticBody3D
var cabinet_open := false
var galeria_ammo := Vector3.ZERO
var mochila_spots: Array[Vector3] = []
var screw_open := false
var lav_open := false
var fan_knocked := false
var fan_speed := 18.0
var _rotor: Node3D
var _fan: Node3D
var _fan_col: CollisionShape3D
var _fan_snd: AudioStreamPlayer3D
var _fan_it: Interactable


func build(c: Casarao) -> void:
	casa = c
	stashes = c.stashes
	rng.seed = c.rng.randi()
	_screw_grate()
	_mochila()
	_lacrado()
	_lav_shaft()
	_fan_duct()
	_galeria()


func _duct_z() -> float:
	return Casarao.Z0 - 0.125 - 0.6


# --- 3) grade parafusada no duto U ----------------------------------------------------------

func _screw_grate() -> void:
	var zc := _duct_z()
	var n := _node(Vector3(SCREW_X, F2, zc), 0.0)
	var iron := _iron_mat(Color(0.22, 0.22, 0.22))
	var dark := Color(0.2, 0.2, 0.2)
	# Moldura (quadro de cantoneira) e grade de barras verticais.
	for sz in [-1.0, 1.0]:
		box(Vector3(0, 0.6, sz * 0.57), Vector3(0.05, 1.2, 0.06), "metal", false, 1, dark, n)
	for y in [0.03, 1.17, 0.6]:
		box(Vector3(0, y, 0), Vector3(0.05, 0.05, 1.2), "metal", false, 1, dark, n)
	for i in 7:
		var z := -0.48 + i * 0.16
		_bar(n, Vector3(0, 0.05, z), Vector3(0, 1.15, z), 0.011, iron)
	# 4 parafusos do lado de cá (leste), um meio enferrujado.
	for sy in [0.1, 1.1]:
		for sz in [-0.5, 0.5]:
			cyl(n, Vector3(0.035, sy, sz), 0.022, 0.022, 0.02, "metal", Color(0.6, 0.55, 0.4) if sy > 0.5 or sz > 0.0 else Color(0.45, 0.25, 0.12), 8).rotation.z = PI / 2.0
	var col := _solid(n, Vector3(0, 0.6, 0), Vector3(0.06, 1.2, 1.2))
	var it := Interactable.create(self, Vector3(SCREW_X + 0.12, F2 + 0.6, zc), Vector3(0.2, 1.1, 1.1), "Grade parafusada")
	it.set_meta("passo", "grade_duto")
	it.prompt_func = func() -> String:
		return "Desparafusar a grade (chave de fenda)" if Game.holding("chave_fenda") else "Grade parafusada"
	it.used.connect(func(pl):
		if not Game.holding("chave_fenda"):
			Sfx.play("metal", -16.0, 0.2)
			return
		var p := pl as Player
		p.input_enabled = false
		p.zoom_to(n.global_position + Vector3(0, 0.6, 0), 35.0, 0.4)
		await get_tree().create_timer(0.4).timeout
		await p.tool_anim(n.global_position + Vector3(0, 0.6, 0), 4)
		it.queue_free()
		col.set_deferred("disabled", true)
		screw_open = true
		# A grade tomba para o lado de lá (oeste) e fica deitada no chão do duto.
		var tw := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_property(n, "rotation:z", 1.52, 0.45)
		tw.tween_callback(func(): Sfx.play_at("metal", n.global_position, -4.0, 14.0))
		await tw.finished
		p.zoom_reset(0.4)
		p.input_enabled = true)


## Esconderijo do sobrevivente no fim do duto: mochila, cobertor, latas vazias, toco de vela.
func _mochila() -> void:
	var zc := _duct_z()
	var n := _node(Vector3(-11.25, F2, zc + 0.25), -0.5)
	var olive := Color(0.32, 0.33, 0.22)
	box(Vector3(0, 0.22, 0), Vector3(0.34, 0.44, 0.2), "pano", false, 1, olive, n)          # corpo
	box(Vector3(0, 0.43, 0.04), Vector3(0.35, 0.06, 0.26), "pano", false, 1, olive.darkened(0.15), n)  # aba
	box(Vector3(0, 0.15, 0.13), Vector3(0.24, 0.18, 0.07), "pano", false, 1, olive.darkened(0.1), n)  # bolso
	for sx in [-1.0, 1.0]:
		box(Vector3(sx * 0.19, 0.18, 0), Vector3(0.05, 0.16, 0.14), "pano", false, 1, olive.darkened(0.2), n)
		box(Vector3(sx * 0.1, 0.25, -0.11), Vector3(0.05, 0.4, 0.02), "pano", false, 1, Color(0.15, 0.15, 0.12), n)  # alças
	box(Vector3(0.0, 0.33, 0.135), Vector3(0.03, 0.12, 0.01), "metal", false, 1, Color(0.5, 0.45, 0.3), n)  # fivela
	# Cobertor embolado, latas abertas e vazias, toco de vela.
	box(Vector3(-10.4, F2 + 0.06, zc + 0.1), Vector3(0.9, 0.12, 0.7), "pano", false, 1, Color(0.4, 0.22, 0.18)).rotation.y = 0.3
	for k in 3:
		var cn := cyl(self, Vector3(-11.6 + k * 0.17, F2 + 0.06, zc - 0.35 + (k % 2) * 0.1), 0.04, 0.04, 0.11, "metal", Color(0.55, 0.5, 0.45), 8)
		if k == 2:
			cn.rotation.z = PI / 2.0
			cn.position.y = F2 + 0.04
	cyl(self, Vector3(-9.3, F2 + 0.03, zc - 0.4), 0.025, 0.025, 0.06, "liso", Color(0.85, 0.82, 0.7), 8)
	mochila_spots = [Vector3(-10.9, F2, zc - 0.3), Vector3(-9.6, F2, zc + 0.15)]


# --- 1) quarto lacrado ----------------------------------------------------------------------

func _lacrado() -> void:
	var L := Node3D.new()
	add_child(L)
	L.position.y = F2
	var r := LACRADO
	var cc := r.get_center()
	box(Vector3(cc.x, F2 - 0.03, cc.y), Vector3(r.size.x, 0.06, r.size.y), "tabua_escura")
	box(Vector3(cc.x, F2 + LAC_H + 0.05, cc.y), Vector3(r.size.x + 0.3, 0.1, r.size.y + 0.3), "tabua_escura", false)
	var k := "papel_parede"
	var t := 0.2
	wall_z(13.5, -28.0, -21.0, LAC_H + 0.1, k, [[Casarao.LACRADO_GRATE_Z, Casarao.VENT_W, 0.0, VENT_H]], t, L)
	wall_x(-28.0, 13.4, 22.0, LAC_H + 0.1, k, [], 0.25, L)
	wall_x(-21.0, 13.4, 22.0, LAC_H + 0.1, k, [], 0.25, L)
	wall_z(21.9, -28.0, -21.0, LAC_H + 0.1, k, [], t, L)
	roof(Vector3(cc.x + 0.05, F2 + LAC_H + 0.1, cc.y), r.size.x + 0.8, r.size.y + 0.8, 1.4)
	casa._grate_frame(Vector3(13.5, F2, Casarao.LACRADO_GRATE_Z), false, -1.0)
	var y := F2
	# Caminha de criança, mesinha com cadeira (a chave fica em cima), balde, prato.
	_single_bed(Vector3(21.3, y, -26.9), 0.0, Color(0.5, 0.35, 0.4))
	_table(Vector3(17.2, y, -27.45), 0.0, 1.0, 0.6, 0.65)
	_chair(Vector3(17.2, y, -26.85), PI)
	_iron_cabinet(Vector3(19.6, y, -27.875))
	# Dica do cadeado (pedido do Nick, 22/12): bilhete do R. em cima da mesinha.
	casa.extras._note(Vector3(16.95, y + 0.655, -27.4), 0.3, LACRADO_NOTE)
	cyl(self, Vector3(14.0, y + 0.17, -21.6), 0.17, 0.14, 0.34, "metal", Color(0.45, 0.45, 0.42), 10)
	cyl(self, Vector3(20.4, y + 0.01, -22.0), 0.13, 0.11, 0.02, "liso", Color(0.75, 0.72, 0.65), 10)
	box(Vector3(20.4, y + 0.03, -22.0), Vector3(0.12, 0.02, 0.09), "liso", false, 1, Color(0.18, 0.2, 0.08))  # comida podre
	# Brinquedos: bola murcha e blocos de madeira.
	_ball_mesh(self, Vector3(18.8, y + 0.09, -23.0), Vector3(0.2, 0.16, 0.2)).material_override = Tex.mat("liso", Vector2.ONE, Color(0.55, 0.15, 0.12))
	for i in 5:
		var b := box(Vector3(15.5 + rng.randf_range(-0.4, 0.4), y + 0.04, -24.5 + rng.randf_range(-0.4, 0.4)), Vector3(0.08, 0.08, 0.08), "madeira", false, 1,
			[Color(0.7, 0.3, 0.2), Color(0.3, 0.4, 0.7), Color(0.8, 0.7, 0.3)][i % 3])
		b.rotation.y = rng.randf() * TAU
	# Porta emparedada (parede sul) e janela tapada de tijolo (parede leste).
	box(Vector3(16.5, y + 1.05, -21.14), Vector3(1.0, 2.1, 0.03), "tijolo", false)
	for sx in [-1.0, 1.0]:
		box(Vector3(16.5 + sx * 0.54, y + 1.08, -21.15), Vector3(0.08, 2.16, 0.04), "madeira", false, 1, Color(0.5, 0.4, 0.3))
	box(Vector3(16.5, y + 2.16, -21.15), Vector3(1.16, 0.08, 0.04), "madeira", false, 1, Color(0.5, 0.4, 0.3))
	box(Vector3(16.5, y + 1.05, -21.13), Vector3(0.05, 0.05, 0.02), "metal", false, 1, Color(0.4, 0.35, 0.25))  # maçaneta que sobrou
	box(Vector3(21.785, y + 1.5, -24.5), Vector3(0.03, 1.0, 1.0), "tijolo", false)
	box(Vector3(21.78, y + 1.5, -24.5), Vector3(0.04, 1.12, 1.12), "madeira", false, 1, Color(0.4, 0.32, 0.25))
	# Desenhos de criança presos na parede e riscos contando os dias.
	for i in 5:
		var px := 14.6 + i * 0.75
		var py := y + 1.2 + rng.randf_range(-0.15, 0.25)
		var sheet := box(Vector3(px, py, -27.86), Vector3(0.3, 0.4, 0.005), "liso", false, 1, Color(0.8, 0.78, 0.7))
		sheet.rotation.z = rng.randf_range(-0.15, 0.15)
		for j in 3:
			box(Vector3(px + rng.randf_range(-0.09, 0.09), py + rng.randf_range(-0.12, 0.12), -27.855), Vector3(rng.randf_range(0.05, 0.14), 0.015, 0.004), "liso", false, 1,
				[Color(0.2, 0.2, 0.6), Color(0.6, 0.1, 0.1), Color(0.1, 0.4, 0.1), Color(0.1, 0.1, 0.1)][(i + j) % 4]).rotation.z = rng.randf_range(-1.2, 1.2)
	for g in 9:
		for s in 5:
			var mx := 21.79
			var mz := -21.6 - g * 0.16 - s * 0.022
			if s == 4:
				var d := box(Vector3(mx, y + 1.3, mz + 0.045), Vector3(0.004, 0.13, 0.012), "liso", false, 1, Color(0.2, 0.18, 0.16))
				d.rotation.x = 1.0
			else:
				box(Vector3(mx, y + 1.3, mz), Vector3(0.004, 0.12, 0.01), "liso", false, 1, Color(0.2, 0.18, 0.16))
	# Escrito na parede, letra de criança.
	var l := Label3D.new()
	l.text = "ME DEIXA SAIR"
	l.font_size = 64
	l.outline_size = 0
	l.pixel_size = 0.004
	l.modulate = Color(0.25, 0.22, 0.2)
	l.shaded = true
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	add_child(l)
	l.position = Vector3(19.2, y + 0.55, -21.14)
	l.rotation.y = PI
	l.rotation.z = 0.06


# --- 2) grade da lavanderia, poço, exaustor e galeria ---------------------------------------

func _solid_layer(parent: Node3D, center: Vector3, size: Vector3, layer: int) -> CollisionShape3D:
	var cs := _solid(parent, center, size)
	(cs.get_parent() as StaticBody3D).collision_layer = layer
	return cs


func _lav_shaft() -> void:
	var h := LAV_HOLE
	var hc := h.get_center()
	var wall := "reboco_sujo"
	var t := 0.1
	var depth := -BF  # 3,6 m
	# Paredes do poço (por fora do buraco). A oeste fica aberta embaixo (boca do duto).
	box(Vector3(h.end.x + t / 2.0, BF / 2.0, hc.y), Vector3(t, depth, h.size.y + 2 * t), wall)
	box(Vector3(hc.x, BF / 2.0, h.position.y - t / 2.0), Vector3(h.size.x, depth, t), wall)
	box(Vector3(hc.x, BF / 2.0, h.end.y + t / 2.0), Vector3(h.size.x, depth, t), wall)
	var top_w := depth - VENT_H - 0.06
	box(Vector3(h.position.x - t / 2.0, -top_w / 2.0, hc.y), Vector3(t, top_w, h.size.y + 2 * t), wall)
	box(Vector3(hc.x, BF - 0.03, hc.y), Vector3(h.size.x + 2 * t, 0.06, h.size.y + 2 * t), "chao_porao")
	# Escada de ferro chumbada na parede leste.
	var iron := _iron_mat(Color(0.3, 0.27, 0.24))
	for i in 11:
		var yy := BF + 0.3 + i * 0.32
		_bar(self, Vector3(h.end.x - 0.1, yy, hc.y - 0.22), Vector3(h.end.x - 0.1, yy, hc.y + 0.22), 0.014, iron)
		for sz in [-1.0, 1.0]:
			_bar(self, Vector3(h.end.x - 0.1, yy, hc.y + sz * 0.22), Vector3(h.end.x, yy, hc.y + sz * 0.22), 0.012, iron)
	# Grade do chão (dobradiça no lado leste). Colisão na camada das portas: o jogador
	# pisa nela, o navmesh não a vê (o Corpo-Seco desvia do buraco).
	var g := Node3D.new()
	add_child(g)
	g.position = Vector3(h.end.x, 0.065, hc.y)
	var dark := Color(0.18, 0.18, 0.18)
	for sz in [-1.0, 1.0]:
		box(Vector3(-h.size.x / 2.0, 0.0, sz * (h.size.y / 2.0 - 0.03)), Vector3(h.size.x, 0.03, 0.06), "metal", false, 1, dark, g)
		box(Vector3(-h.size.x / 2.0 + sz * (h.size.x / 2.0 - 0.03), 0.0, 0), Vector3(0.06, 0.03, h.size.y), "metal", false, 1, dark, g)
	var gm := _iron_mat(dark)
	for i in 9:
		var xx := -0.12 - i * 0.12
		_bar(g, Vector3(xx, 0.0, -h.size.y / 2.0 + 0.04), Vector3(xx, 0.0, h.size.y / 2.0 - 0.04), 0.012, gm)
	for i in 3:
		var zz := -0.3 + i * 0.3
		_bar(g, Vector3(-0.04, 0.005, zz), Vector3(-h.size.x + 0.04, 0.005, zz), 0.01, gm)
	var gcol := _solid_layer(g, Vector3(-h.size.x / 2.0, -0.02, 0), Vector3(h.size.x, 0.06, h.size.y), Door.LAYER)
	var it := Interactable.create(self, Vector3(hc.x, 0.15, hc.y), Vector3(h.size.x, 0.25, h.size.y), "Grade no chão")
	it.set_meta("passo", "grade_lavanderia")
	it.prompt_func = func() -> String: return "Levantar a grade"
	it.used.connect(func(_pl):
		it.queue_free()
		lav_open = true
		gcol.set_deferred("disabled", true)
		Sfx.play_at("metal", g.global_position, -6.0, 16.0)
		Game.emit_noise(g.global_position, 9.0)
		var tw := create_tween().set_trans(Tween.TRANS_SINE)
		tw.tween_property(g, "rotation:z", -1.45, 0.6)
		await tw.finished
		var down := Interactable.create(self, Vector3(hc.x, 0.2, hc.y), Vector3(h.size.x, 0.4, h.size.y), "Descer pela escada")
		down.used.connect(func(pl): _ladder(pl as Player, false)))
	var upi := Interactable.create(self, Vector3(hc.x, BF + 1.2, hc.y), Vector3(h.size.x, 1.6, h.size.y), "Subir pela escada")
	upi.used.connect(func(pl): _ladder(pl as Player, true))


## Sobe/desce a escada do poço da lavanderia (cena curta, física parada).
func _ladder(p: Player, going_up: bool) -> void:
	if not p.input_enabled:
		return
	var hc := LAV_HOLE.get_center()
	p.input_enabled = false
	p.set_physics_process(false)
	var top := Vector3(hc.x, 0.08, hc.y)
	var bottom := Vector3(hc.x, BF + 0.05, hc.y)
	var path: Array[Vector3] = []
	if going_up:
		path.assign([bottom, top, Vector3(LAV_HOLE.position.x - 0.6, 0.08, hc.y)])
	else:
		path.assign([top, bottom, bottom + Vector3(-0.15, 0, 0)])
	var tw := create_tween().set_trans(Tween.TRANS_SINE)
	tw.tween_property(p, "global_position", path[0], 0.35)
	for k in 4:
		tw.tween_callback(func(): Sfx.play("metal", -24.0, 0.3))
		tw.tween_property(p, "global_position", path[0].lerp(path[1], (k + 1) / 4.0), 0.45)
	tw.tween_property(p, "global_position", path[2], 0.35)
	await tw.finished
	p.velocity = Vector3.ZERO
	p.set_physics_process(true)
	p.input_enabled = true


func _fan_duct() -> void:
	var x0 := GALERIA.end.x
	var x1 := LAV_HOLE.position.x - 0.1
	casa._duct(Vector3(x0, BF, GAL_Z), Vector3(x1, BF, GAL_Z), true, 1.2, Vector3.INF, Vector3.INF, false,
		{"ext_a": 0.0, "ext_b": 0.0, "cap_a": false, "cap_b": false, "out": -1.0})
	# O outro lado (no subsolo não tem parede de casa encostada).
	box(Vector3((x0 + x1) / 2.0, BF + VENT_H / 2.0, GAL_Z + 0.63), Vector3(x1 - x0, VENT_H, 0.06), "metal", true, 1, Color(0.55, 0.56, 0.55))
	# Exaustor: moldura quadrada com anel, rotor de 4 pás, motor atrás (lado oeste).
	_fan = _node(Vector3(FAN_X, BF + 0.6, GAL_Z), 0.0)
	var frame := Color(0.3, 0.3, 0.3)
	for s in [-1.0, 1.0]:
		box(Vector3(0, s * 0.57, 0), Vector3(0.12, 0.06, 1.2), "metal", false, 1, frame, _fan)
		box(Vector3(0, 0, s * 0.57), Vector3(0.12, 1.2, 0.06), "metal", false, 1, frame, _fan)
		for s2 in [-1.0, 1.0]:
			box(Vector3(0, s * 0.5, s2 * 0.5), Vector3(0.1, 0.16, 0.16), "metal", false, 1, frame, _fan)  # cantos
	torus(_fan, Vector3.ZERO, 0.5, 0.56, "metal", frame).rotation.z = PI / 2.0
	cyl(_fan, Vector3(-0.22, 0, 0), 0.14, 0.14, 0.28, "metal", Color(0.22, 0.25, 0.22), 10).rotation.z = PI / 2.0  # motor
	for s in [-1.0, 1.0]:
		_bar(_fan, Vector3(-0.2, 0, 0), Vector3(-0.05, s * 0.53, 0), 0.015, _iron_mat(frame))  # braços do motor
	_rotor = Node3D.new()
	_fan.add_child(_rotor)
	_rotor.position.x = 0.04
	cyl(_rotor, Vector3.ZERO, 0.07, 0.07, 0.08, "metal", Color(0.5, 0.5, 0.45), 8).rotation.z = PI / 2.0
	for k in 4:
		var arm := Node3D.new()
		_rotor.add_child(arm)
		arm.rotation.x = k * PI / 2.0
		var blade := box(Vector3(0, 0.27, 0), Vector3(0.015, 0.42, 0.17), "metal", false, 1, Color(0.6, 0.58, 0.5), arm)
		blade.rotation.y = 0.45
	_fan_col = _solid(_fan, Vector3.ZERO, Vector3(0.3, 1.2, 1.2))
	_fan_snd = AudioStreamPlayer3D.new()
	_fan_snd.stream = Sfx.streams["exaustor"]
	_fan_snd.bus = &"Efeitos"
	_fan_snd.unit_size = 2.0
	_fan_snd.max_distance = 10.0
	_fan_snd.volume_db = -6.0
	_fan.add_child(_fan_snd)
	_fan_it = Interactable.create(self, Vector3(FAN_X + 0.25, BF + 0.6, GAL_Z), Vector3(0.3, 1.1, 1.1), "Exaustor")
	_fan_it.prompt_func = func() -> String:
		return "Exaustor girando" if fan_speed > 1.0 else "Empurrar o exaustor"
	_fan_it.used.connect(func(_pl):
		if fan_speed > 1.0:
			Sfx.play("metal", -18.0, 0.3)
			return
		_knock_fan())


func _knock_fan() -> void:
	if fan_knocked:
		return
	fan_knocked = true
	_fan_it.queue_free()
	_fan_col.set_deferred("disabled", true)
	# Tomba para o lado da galeria e cai deitado no chão do duto.
	var tw := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(_fan, "rotation:z", PI / 2.0, 0.5)
	tw.parallel().tween_property(_fan, "position", _fan.position + Vector3(-0.55, -0.5, 0), 0.5)
	await tw.finished
	Sfx.play_at("metal", _fan.global_position, 0.0, 25.0)
	Sfx.play_at("baque", _fan.global_position, -4.0, 20.0)
	# Faz barulho lá em cima também (a lavanderia fica em cima): ele vem ver.
	Game.emit_noise(Vector3(LAV_HOLE.get_center().x, 0.1, LAV_HOLE.get_center().y), 24.0)


func _process(delta: float) -> void:
	if _rotor == null:
		return
	var on := casa.extras != null and casa.extras.power and not fan_knocked
	fan_speed = move_toward(fan_speed, 18.0 if on else 0.0, delta * (6.0 if on else 3.0))
	_rotor.rotation.x = fmod(_rotor.rotation.x + fan_speed * delta, TAU)
	if fan_speed > 0.5:
		if not _fan_snd.playing:
			_fan_snd.play()
		_fan_snd.pitch_scale = 0.45 + 0.55 * fan_speed / 18.0
		_fan_snd.volume_db = -6.0 + linear_to_db(maxf(fan_speed / 18.0, 0.05))
	elif _fan_snd.playing:
		_fan_snd.stop()


func _galeria() -> void:
	var G := Node3D.new()
	add_child(G)
	G.position.y = BF
	var r := GALERIA
	var cc := r.get_center()
	box(Vector3(cc.x, BF - 0.03, cc.y), Vector3(r.size.x, 0.06, r.size.y), "terra")
	box(Vector3(cc.x, BF + GAL_H + 0.05, cc.y), Vector3(r.size.x + 0.5, 0.1, r.size.y + 0.5), "terra", false)
	var k := "tijolo"
	var t := 0.25
	wall_x(r.position.y, r.position.x - t / 2.0, r.end.x + t / 2.0, GAL_H + 0.1, k, [], t, G)
	wall_x(r.end.y, r.position.x - t / 2.0, r.end.x + t / 2.0, GAL_H + 0.1, k, [], t, G)
	wall_z(r.position.x, r.position.y, r.end.y, GAL_H + 0.1, k, [], t, G)
	wall_z(r.end.x, r.position.y, r.end.y, GAL_H + 0.1, k, [[GAL_Z, 1.2, 0.0, VENT_H]], t, G)
	# Vigas velhas segurando o teto de terra.
	for z in [-26.5, -24.2, -22.0]:
		box(Vector3(cc.x, BF + GAL_H - 0.08, z), Vector3(r.size.x, 0.16, 0.16), "madeira", false, 1, Color(0.4, 0.32, 0.25))
	var y := BF
	# Altar de pedras com velas acesas (alguém vem aqui...), em frente à parede oeste.
	box(Vector3(-10.9, y + 0.35, -24.6), Vector3(0.6, 0.7, 1.4), "pedra")
	for i in 5:
		cyl(self, Vector3(-10.85 + rng.randf_range(-0.15, 0.15), y + 0.7 + 0.05, -25.1 + i * 0.25), 0.025, 0.03, 0.08 + rng.randf() * 0.1, "liso", Color(0.85, 0.8, 0.65), 8)
	glow_light(Vector3(-10.6, y + 1.0, -24.6), 0.35, Color(1.0, 0.55, 0.25), 4.0)
	galeria_ammo = Vector3(-10.75, y + 0.7, -24.0)
	# Covas: montes de terra com cruz de galho, e ossos espalhados.
	for gz in [-26.6, -22.0]:
		var mound := _ball_mesh(self, Vector3(-9.2, y, gz), Vector3(1.6, 0.5, 0.8))
		mound.material_override = Tex.mat("terra", Vector2.ONE)
		box(Vector3(-9.2, y + 0.45, gz - 0.45), Vector3(0.05, 0.6, 0.05), "madeira", false, 1, Color(0.35, 0.28, 0.2))
		box(Vector3(-9.2, y + 0.6, gz - 0.45), Vector3(0.35, 0.05, 0.05), "madeira", false, 1, Color(0.35, 0.28, 0.2))
	var bone := Tex.mat("liso", Vector2.ONE, Color(0.75, 0.7, 0.58))
	for i in 3:
		var sp := Vector3(-8.2 + rng.randf_range(-0.3, 0.3), y + 0.08, -25.8 + i * 1.6)
		_ball_mesh(self, sp + Vector3(0, 0.02, 0), Vector3(0.17, 0.15, 0.2)).material_override = bone  # crânio
		box(sp + Vector3(0.0, -0.03, 0.06), Vector3(0.025, 0.025, 0.02), "liso", false, 1, Color(0.05, 0.04, 0.03)).position.x -= 0.04
		for j in 4:
			var a := sp + Vector3(rng.randf_range(-0.4, 0.4), -0.06, rng.randf_range(-0.4, 0.4))
			_bar(self, a, a + Vector3(rng.randf_range(-0.35, 0.35), 0.0, rng.randf_range(-0.35, 0.35)), 0.022, bone)
	# Roupas velhas e sapatos amontoados (de quem passou por aqui).
	for i in 4:
		box(Vector3(-8.1 + rng.randf_range(-0.2, 0.2), y + 0.05 + i * 0.06, -27.1), Vector3(0.6, 0.06, 0.45), "pano", false, 1,
			[Color(0.3, 0.3, 0.35), Color(0.4, 0.2, 0.15), Color(0.25, 0.3, 0.22), Color(0.5, 0.45, 0.4)][i]).rotation.y = rng.randf_range(-0.5, 0.5)
	for i in 3:
		box(Vector3(-8.8 + i * 0.3, y + 0.05, -26.9), Vector3(0.11, 0.09, 0.27), "pano", false, 1, Color(0.12, 0.09, 0.07)).rotation.y = rng.randf_range(-0.8, 0.8)
	# Correntes chumbadas na parede sul.
	for i in 2:
		var top := Vector3(-10.0 + i * 1.2, y + 1.7, -21.14)
		for j in 8:
			torus(self, top + Vector3(0, -j * 0.075, 0), 0.015, 0.035, "metal", Color(0.3, 0.27, 0.24)).rotation.x = PI / 2.0 if j % 2 == 0 else 0.0


## Armarinho de grade de ferro preso na parede norte do quarto lacrado (`back` = ponto da
## parede, no chão). Portinha de grade com dobradiça à esquerda, cadeado na frente.
func _iron_cabinet(back: Vector3) -> void:
	var W := 0.8
	var H := 1.0
	var D := 0.4
	var y0 := 0.6
	var iron := Color(0.2, 0.19, 0.18)
	var im := _iron_mat(iron)
	var n := _node(back + Vector3(0, y0, 0), 0.0)
	# Caixa (fundo, laterais, teto e piso de chapa).
	box(Vector3(0, H / 2.0, 0.02), Vector3(W, H, 0.04), "metal", false, 1, iron.lightened(0.1), n)
	for sx in [-1.0, 1.0]:
		box(Vector3(sx * (W / 2.0 - 0.02), H / 2.0, D / 2.0), Vector3(0.04, H, D), "metal", false, 1, iron, n)
	box(Vector3(0, H - 0.02, D / 2.0), Vector3(W, 0.04, D), "metal", false, 1, iron, n)
	box(Vector3(0, 0.02, D / 2.0), Vector3(W, 0.04, D), "metal", false, 1, iron, n)
	_solid(n, Vector3(0, H / 2.0, D / 2.0 - 0.02), Vector3(W, H, D - 0.04))
	# Prego com a chave da caminhonete pendurada (o SitioBuilder põe o item no piso dela).
	_bar(n, Vector3(0, 0.55, 0.04), Vector3(0, 0.55, 0.12), 0.008, im)
	lacrado_spot = n.to_global(Vector3(0, 0.045, 0.22))
	# Portinha de grade (dobradiça à esquerda).
	var door := Node3D.new()
	n.add_child(door)
	door.position = Vector3(-W / 2.0, 0, D + 0.01)
	for y in [0.03, H - 0.03, H / 2.0]:
		box(Vector3(W / 2.0, y, 0), Vector3(W, 0.04, 0.025), "metal", false, 1, iron, door)
	for sx in [0.02, W - 0.02]:
		box(Vector3(sx, H / 2.0, 0), Vector3(0.04, H, 0.025), "metal", false, 1, iron, door)
	for i in 7:
		var x := 0.1 + i * 0.1
		_bar(door, Vector3(x, 0.04, 0), Vector3(x, H - 0.04, 0), 0.008, im)
	var dcol := _solid(door, Vector3(W / 2.0, H / 2.0, 0), Vector3(W, H, 0.03))
	# Ferrugem.
	for k in 5:
		box(Vector3(rng.randf_range(0.05, W - 0.05), rng.randf_range(0.05, H - 0.05), 0.014), Vector3(0.05, 0.03, 0.003), "liso", false, 1, Color(0.4, 0.2, 0.08), door)
	# Argola + cadeado na frente (do lado direito da portinha). O cadeado é alvo de tiro.
	var hasp := Vector3(W - 0.05, H / 2.0, 0.03)
	torus(door, hasp + Vector3(0.03, 0, 0), 0.015, 0.03, "metal", Color(0.4, 0.38, 0.35)).rotation.x = PI / 2.0
	var lock := Node3D.new()
	door.add_child(lock)
	lock.position = hasp + Vector3(0.03, -0.07, 0.03)
	lock.scale = Vector3.ONE * 1.6  # cadeado grande e dourado: tem que dar para ver e mirar
	box(Vector3.ZERO, Vector3(0.07, 0.08, 0.03), "metal", false, 1, Color(0.55, 0.45, 0.2), lock)
	torus(lock, Vector3(0, 0.05, 0), 0.012, 0.03, "metal", Color(0.6, 0.6, 0.6)).rotation.x = PI / 2.0
	box(Vector3(0, -0.01, 0.016), Vector3(0.01, 0.025, 0.002), "liso", false, 1, Color(0.05, 0.05, 0.05), lock)
	var lsb := StaticBody3D.new()
	lsb.collision_layer = 1
	lsb.collision_mask = 0
	var lcs := CollisionShape3D.new()
	var lsh := BoxShape3D.new()
	lsh.size = Vector3(0.16, 0.2, 0.08)  # um pouco maior que o cadeado: dá para acertar
	lcs.shape = lsh
	lsb.add_child(lcs)
	lock.add_child(lsb)
	_padlock = lsb
	lsb.set_meta("on_shot", func():
		if padlock_broken:
			return
		padlock_broken = true
		lcs.set_deferred("disabled", true)
		Sfx.play_at("metal", lock.global_position, 0.0, 16.0)
		var spark := OmniLight3D.new()
		spark.light_color = Color(1.0, 0.75, 0.4)
		spark.light_energy = 3.0
		spark.omni_range = 1.5
		add_child(spark)
		spark.global_position = lock.global_position + Vector3(0, 0, 0.1)
		var tw := create_tween()
		tw.tween_property(spark, "light_energy", 0.0, 0.25)
		tw.tween_callback(spark.queue_free)
		# O cadeado estoura e cai no chão.
		var to := lock.global_position
		lock.top_level = true
		lock.global_position = to
		var fall := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		fall.tween_property(lock, "global_position", Vector3(to.x + 0.1, Casarao.F2 + 0.03, to.z + 0.25), 0.4)
		fall.parallel().tween_property(lock, "rotation", Vector3(PI / 2.0, 0.8, 0.0), 0.4)
		fall.tween_callback(func(): Sfx.play_at("metal", lock.global_position, -10.0, 10.0)))
	var it := Interactable.create(self, n.to_global(Vector3(0, H / 2.0, D + 0.08)), Vector3(W, H, 0.12), "Armarinho de grade")
	it.set_meta("passo", "armarinho")
	it.prompt_func = func() -> String:
		if not padlock_broken:
			return "Trancado com cadeado"
		return "Forçar a grade (pé de cabra)" if Game.holding("pe_de_cabra") else "Grade emperrada"
	it.used.connect(func(pl):
		if not padlock_broken:
			Sfx.play_at("corrente", lock.global_position, -8.0, 8.0)
			return
		if not Game.holding("pe_de_cabra"):
			# Sacode, mas a ferrugem segura.
			Sfx.play_at("metal", door.global_position, -10.0, 10.0)
			var sh := create_tween()
			sh.tween_property(door, "rotation:y", -0.03, 0.06)
			sh.tween_property(door, "rotation:y", 0.0, 0.08)
			return
		var p := pl as Player
		p.input_enabled = false
		p.zoom_to(door.global_position + Vector3(W / 2.0, H / 2.0, 0), 40.0, 0.4)
		await get_tree().create_timer(0.4).timeout
		await p.tool_anim(door.global_position + Vector3(W / 2.0, H / 2.0, 0), 2)
		Sfx.play_at("grade_abre", door.global_position, -2.0, 14.0)
		Game.emit_noise(door.global_position, 12.0)
		var op := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		op.tween_property(door, "rotation:y", -1.9, 0.7)
		await op.finished
		dcol.set_deferred("disabled", true)
		it.queue_free()
		cabinet_open = true
		p.zoom_reset(0.4)
		p.input_enabled = true)
