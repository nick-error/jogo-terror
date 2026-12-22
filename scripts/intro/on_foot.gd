class_name OnFootSection
extends Node3D
## Parte a pé da introdução (~5 min): o pneu fura numa tábua de pregos e Caio precisa
## voltar a pé até uma borracharia abandonada para achar o macaco e a chave de roda.
##
## Roteiro:
##   1. Desce do carro. Caçamba: o estepe está lá, o macaco e a chave de roda não.
##   2. Anda de volta pela estrada (barulho no mato no meio do caminho).
##   3. Borracharia: chave de roda na bancada; escritório trancado com cadeado.
##   4. Chave do cadeado pendurada atrás do galpão, na casinha do cachorro.
##      → ao pegar, o Corpo-Seco aparece na beira do mato e some.
##   5. Escritório: recorte de jornal, calendário parado e o macaco.
##      → pneus despencam no galpão.
##   6. Volta: um veado sai do mato e cruza a estrada na frente dele.
##   7. Troca o pneu (passos atrás dele no meio da troca) e volta para o carro.
## O Corpo-Seco NÃO ataca aqui: é só presença. O susto de verdade é na frente da chácara.

signal finished                      ## pneu trocado e Caio de volta ao carro
signal prompt_changed(text: String)

const S_BORR := 545.0                ## borracharia (lado direito da estrada)

var intro: RoadIntro
var player: Player
var active := false
var has := {}                        ## itens desta parte: estepe, chave_roda, chave_cadeado, macaco
var tire_done := false
var events := {}                     ## sustos que já aconteceram (cada um só uma vez)
var deer: Node3D
var office_door: Node3D

var _s := 0.0                        ## posição do jogador ao longo da estrada (para os limites)
var _car_s := 0.0
var _warn_cd := 0.0
var _deer_t := -1.0
var _deer_from := Vector3.ZERO
var _deer_to := Vector3.ZERO
var _glimpse_t := -1.0
var _glimpse_seen := 0.0
var _glimpse_hiding := false
var _glimpse_hide_to := Vector3.ZERO
var _glimpse_tree: Node3D             ## árvore atrás da borracharia onde ele aparece
var _deer_bush: Node3D                ## arbusto de onde o veado sai
var _far_bushes: Array[Node3D] = []   ## arbustos do outro lado, onde ele some
const S_DEER := 586.5                 ## onde o veado cruza (S_BORR + 41,5)
var _borr: Node3D                    ## âncora da borracharia (coordenadas locais da pista)
var _tires_fall: Array[MeshInstance3D] = []
var _flat_wheel_it: Interactable
var _door_it: Interactable


func build(p_intro: RoadIntro) -> void:
	intro = p_intro
	# Chão com colisão infinita em y = 0 (a estrada é só visual; o carro não usa física).
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 1
	floor_body.collision_mask = 0
	var cs := CollisionShape3D.new()
	cs.shape = WorldBoundaryShape3D.new()
	floor_body.add_child(cs)
	add_child(floor_body)
	_borracharia()
	_deer_build()
	_roof_figure_build()
	_deer_bushes()
	_glimpse_tree_build()


# --- cenário ------------------------------------------------------------------------------

## Atalho: caixa na âncora da borracharia.
func _b(pos: Vector3, size: Vector3, kind: String, collide := true, tint := Color.WHITE) -> MeshInstance3D:
	return intro.box(pos, size, kind, collide, 1, tint, _borr)


func _borracharia() -> void:
	# Coordenadas locais: x = distância lateral à direita da pista, -z = sentido da chácara.
	# Galpão aberto para a estrada (x de 7 a 15), escritório no canto (z de -5 a -1,5).
	_borr = intro._anchor(S_BORR)
	var gray := Color(0.75, 0.73, 0.7)
	_b(Vector3(11, 0.03, 0), Vector3(8.2, 0.06, 10.2), "chao_porao", false, gray)            # piso de cimento
	_b(Vector3(15, 1.6, 0), Vector3(0.2, 3.2, 10.2), "reboco_sujo")                      # fundo
	_b(Vector3(11, 1.6, 5), Vector3(8.2, 3.2, 0.2), "reboco_sujo")                       # lateral
	_b(Vector3(12, 1.6, -5), Vector3(6.2, 3.2, 0.2), "reboco_sujo")                      # lateral do escritório
	_b(Vector3(9, 1.6, -3.25), Vector3(0.2, 3.2, 3.7), "reboco_sujo")                    # frente do escritório
	# Parede entre galpão e escritório, com vão de porta em x 11..12.
	_b(Vector3(10, 1.6, -1.5), Vector3(2.0, 3.2, 0.2), "reboco_sujo")
	_b(Vector3(13.5, 1.6, -1.5), Vector3(3.0, 3.2, 0.2), "reboco_sujo")
	_b(Vector3(11.5, 2.6, -1.5), Vector3(1.0, 1.2, 0.2), "reboco_sujo")
	_b(Vector3(11, 3.28, 0), Vector3(8.8, 0.1, 10.8), "ferrugem", false)                 # telhado de zinco
	for z in [4.85, -1.35]:
		_b(Vector3(7.1, 1.6, z), Vector3(0.2, 3.2, 0.2), "madeira")                       # colunas da frente
	# Letreiro pintado acima da frente, virado para a estrada (-X local).
	var board := _b(Vector3(6.98, 3.75, 1.75), Vector3(0.05, 0.8, 6.0), "liso", false, Color(0.55, 0.5, 0.35))
	var lbl := Label3D.new()
	lbl.text = "BORRACHARIA DO ZÉ"
	lbl.font_size = 64
	lbl.pixel_size = 0.0075
	lbl.modulate = Color(0.25, 0.08, 0.05)
	lbl.outline_size = 0
	lbl.double_sided = false
	lbl.shaded = true
	lbl.rotation.y = -PI / 2.0   # a frente do Label3D (+Z) passa a olhar para -X (a estrada)
	lbl.position = Vector3(-0.03, 0, 0)
	board.add_child(lbl)
	# Pneu velho pendurado num poste na beira da estrada (placa típica de borracharia).
	_b(Vector3(5.0, 1.1, 3.5), Vector3(0.12, 2.2, 0.12), "madeira")
	var sign_tire := _tire_mesh(Vector3(5.0, 1.9, 3.5), Vector3(0, 0, PI / 2.0))
	sign_tire.rotation = Vector3(0, PI / 2.0, PI / 2.0)

	# Pilhas de pneus no galpão (as de cima despencam depois).
	for stack in [[Vector3(13.8, 0, 3.8), 5], [Vector3(12.9, 0, 4.1), 4], [Vector3(8.3, 0, 4.2), 3]]:
		var base: Vector3 = stack[0]
		var n: int = stack[1]
		for i in n:
			var t := _tire_mesh(base + Vector3(0, 0.12 + i * 0.23, 0), Vector3.ZERO)
			if i >= n - 2 and base.x > 12.5:
				_tires_fall.append(t)
		_b(base + Vector3(0, n * 0.115, 0), Vector3(0.7, n * 0.23, 0.7), "liso", true).visible = false  # colisão
	# Bancada com painel de ferramentas (pegboard), morsa, lata de óleo e compressor.
	_b(Vector3(14.4, 0.45, 1.4), Vector3(0.9, 0.9, 2.4), "madeira")
	_b(Vector3(14.87, 1.7, 1.4), Vector3(0.04, 1.1, 2.4), "liso", false, Color(0.42, 0.3, 0.2))
	_pegboard_tools()
	_bench_stuff()
	_compressor(Vector3(13.6, 0, -0.7))
	# Chave de roda em cruz em cima da bancada: 2 barras + 4 soquetes nas pontas.
	var wrench := _cross_wrench(_borr)
	wrench.position = Vector3(14.25, 0.925, 0.75)
	wrench.rotation.y = 0.4
	_item(wrench, Vector3(0.7, 0.4, 0.7), "Pegar chave de roda", "chave_roda",
		"Chave de roda. Uma já foi.\nNo painel tem o desenho do macaco... e nada pendurado. Deve tá no escritório.")

	# Escritório: porta trancada com cadeado.
	office_door = Node3D.new()
	_borr.add_child(office_door)
	office_door.position = Vector3(11.0, 0, -1.5)
	intro.box(Vector3(0.5, 1.0, 0), Vector3(1.0, 2.0, 0.06), "madeira", true, 1, Color(0.55, 0.45, 0.4), office_door)
	intro.box(Vector3(0.85, 1.0, 0.08), Vector3(0.08, 0.12, 0.05), "metal", false, 1, Color(0.7, 0.6, 0.3), office_door)  # cadeado
	var door_it := Interactable.create(_borr, _borr.to_global(Vector3(11.5, 1.0, -1.35)), Vector3(1.0, 2.0, 0.3), "Porta do escritório")
	door_it.prompt_func = func() -> String:
		return "Abrir o cadeado" if has.has("chave_cadeado") else "Porta do escritório"
	door_it.used.connect(func(_p):
		if not has.has("chave_cadeado"):
			Sfx.play("corrente", -6.0)
			Game.say("Trancada. Cadeado novo... numa borracharia largada?\nA chave deve tá por aqui.")
			return
		Sfx.play("clique", -4.0)
		Sfx.play("porta_abre", -4.0)
		var tw := create_tween().set_trans(Tween.TRANS_SINE)
		tw.tween_property(office_door, "rotation:y", 1.5, 1.2)
		door_it.queue_free())

	# Dentro do escritório: mesa com tralha, cadeira, calendário, recorte de jornal e o macaco.
	_desk(Vector3(13.6, 0, -3.9))
	var cal := _calendar(Vector3(14.86, 1.65, -3.2))
	_note(cal, "Calendário", "Calendário de dezembro de 1987.\nNinguém arrancou uma folha em onze anos.")
	var paper := _newspaper(Vector3(9.12, 1.5, -3.4))
	_note(paper, "Recorte de jornal", "\"TERCEIRO DESAPARECIDO NA ESTRADA DO SÃO BENTO.\nCaminhonete foi achada com o vidro do motorista quebrado.\"")
	var jack := _jack(Vector3(12.2, 0, -4.3))
	_item(jack, Vector3(0.6, 0.6, 0.8), "Pegar macaco", "macaco", "Achei o macaco. Bora embora daqui.")

	# Fundos: casinha de cachorro com a corrente arrebentada; a chave num prego da parede.
	_doghouse(Vector3(17.5, 0, 1.8))
	var key := _key(Vector3(15.12, 1.45, 2.7))
	_item(key, Vector3(0.3, 0.4, 0.4), "Pegar chave", "chave_cadeado", "Uma chave pendurada no prego, escrito \"ESCRITÓRIO\".\nE cadê o cachorro?")


# --- peças detalhadas -------------------------------------------------------------------
# Tudo continua low-poly (cara de PS1), mas cada objeto tem as partes que o identificam,
# em vez de ser uma caixa só.

func _mi(parent: Node3D, mesh: Mesh, pos: Vector3, col: Color, rot := Vector3.ZERO, kind := "liso", glow := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = Tex.mat(kind, Vector2.ONE, col, glow)
	parent.add_child(mi)
	mi.position = pos
	mi.rotation = rot
	return mi


func _cyl(parent: Node3D, pos: Vector3, r: float, h: float, col: Color, rot := Vector3.ZERO, kind := "liso", sides := 8) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = h
	cm.radial_segments = sides
	cm.rings = 1
	return _mi(parent, cm, pos, col, rot, kind)


func _tor(parent: Node3D, pos: Vector3, r_in: float, r_out: float, col: Color, rot := Vector3.ZERO) -> MeshInstance3D:
	var tm := TorusMesh.new()
	tm.inner_radius = r_in
	tm.outer_radius = r_out
	tm.rings = 10
	tm.ring_segments = 5
	return _mi(parent, tm, pos, col, rot)


func _bx(parent: Node3D, pos: Vector3, size: Vector3, col: Color, rot := Vector3.ZERO, kind := "liso") -> MeshInstance3D:
	var bm := Loft.box_mesh(size, kind)
	return _mi(parent, bm, pos, col, rot, kind)


## Texto 3D. Com `max_w` > 0, diminui o tamanho até caber nessa largura (em metros),
## para não vazar do papel/placa.
func _text(parent: Node3D, pos: Vector3, text: String, px: float, col: Color, yaw: float, font_size := 32, max_w := 0.0) -> Label3D:
	if max_w > 0.0:
		var w := ThemeDB.fallback_font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, font_size).x
		px = minf(px, max_w / w)
	var l := Label3D.new()
	l.text = text
	l.font_size = font_size
	l.pixel_size = px
	l.modulate = col
	l.outline_size = 0
	l.double_sided = false
	l.shaded = true
	l.position = pos
	l.rotation.y = yaw
	parent.add_child(l)
	return l


func _pegboard_tools() -> void:
	# Painel na parede do fundo (virado para -X). Ferramentas penduradas + o contorno
	# pintado do macaco, vazio (a pista de onde ele está).
	var n := Node3D.new()
	_borr.add_child(n)
	n.position = Vector3(14.84, 0, 0)
	var steel := Color(0.65, 0.65, 0.63)
	var wood := Color(0.55, 0.38, 0.22)
	# Martelo.
	_cyl(n, Vector3(0, 1.65, 0.45), 0.015, 0.32, wood)
	_bx(n, Vector3(0, 1.82, 0.45), Vector3(0.04, 0.045, 0.14), Color(0.25, 0.25, 0.27))
	# Três chaves de boca (tamanhos diferentes): haste + anel embaixo + boca em cima.
	for k in 3:
		var z := 0.78 + k * 0.1
		var ln := 0.2 + k * 0.04
		_bx(n, Vector3(0, 1.7, z), Vector3(0.012, ln, 0.022), steel)
		_tor(n, Vector3(0, 1.7 - ln / 2.0 - 0.02, z), 0.01, 0.024, steel, Vector3(0, 0, PI / 2.0))
		for dz in [-0.016, 0.016]:
			_bx(n, Vector3(0, 1.7 + ln / 2.0 + 0.02, z + dz), Vector3(0.012, 0.04, 0.012), steel)
	# Chaves de fenda: cabo colorido + haste fina.
	for k in 3:
		var z := 1.22 + k * 0.08
		var cols := [Color(0.7, 0.1, 0.08), Color(0.8, 0.65, 0.1), Color(0.1, 0.25, 0.6)]
		_cyl(n, Vector3(0, 1.85, z), 0.016, 0.1, cols[k])
		_cyl(n, Vector3(0, 1.72, z), 0.004, 0.16, steel)
	# Alicate: dois cabos em V com punho vermelho + cabeça.
	for side in [-1.0, 1.0]:
		_bx(n, Vector3(0, 1.62, 1.6 + side * 0.03), Vector3(0.012, 0.18, 0.018), Color(0.7, 0.12, 0.1), Vector3(side * 0.18, 0, 0))
	_bx(n, Vector3(0, 1.75, 1.6), Vector3(0.014, 0.08, 0.03), steel)
	# Contorno pintado do macaco, sem nada pendurado, e o nome pintado em cima.
	var white := Color(0.85, 0.85, 0.8)
	var c := Vector3(0, 1.62, 2.15)
	_bx(n, c + Vector3(0, -0.13, 0), Vector3(0.006, 0.015, 0.32), white)   # base
	_bx(n, c + Vector3(0, 0.0, -0.06), Vector3(0.006, 0.26, 0.015), white)  # corpo (lado)
	_bx(n, c + Vector3(0, 0.0, 0.06), Vector3(0.006, 0.26, 0.015), white)
	_bx(n, c + Vector3(0, 0.13, 0), Vector3(0.006, 0.015, 0.135), white)    # topo
	_text(n, c + Vector3(-0.004, 0.22, 0), "MACACO", 0.004, white, -PI / 2.0, 32, 0.3)


func _bench_stuff() -> void:
	var n := Node3D.new()
	_borr.add_child(n)
	# Morsa na ponta da bancada.
	_bx(n, Vector3(14.3, 0.94, 2.4), Vector3(0.18, 0.06, 0.14), Color(0.2, 0.3, 0.45))
	_bx(n, Vector3(14.3, 1.0, 2.35), Vector3(0.16, 0.08, 0.03), Color(0.2, 0.3, 0.45))
	_bx(n, Vector3(14.3, 1.0, 2.45), Vector3(0.16, 0.08, 0.03), Color(0.2, 0.3, 0.45))
	_cyl(n, Vector3(14.3, 1.0, 2.55), 0.008, 0.18, Color(0.6, 0.6, 0.6), Vector3(PI / 2.0, 0, 0))
	# Lata de óleo com bico, porcas e um pano sujo.
	_cyl(n, Vector3(14.5, 0.98, 1.95), 0.05, 0.12, Color(0.75, 0.6, 0.1))
	_cyl(n, Vector3(14.5, 1.08, 1.92), 0.006, 0.12, Color(0.4, 0.4, 0.4), Vector3(0.6, 0, 0))
	for k in 5:
		_cyl(n, Vector3(14.1 + k * 0.05, 0.91, 1.55 + sin(k * 2.0) * 0.06), 0.012, 0.012, Color(0.5, 0.5, 0.5), Vector3.ZERO, "liso", 6)
	_bx(n, Vector3(14.45, 0.905, 1.3), Vector3(0.25, 0.01, 0.2), Color(0.45, 0.35, 0.25), Vector3(0, 0.3, 0), "pano")


func _compressor(at: Vector3) -> void:
	# Compressor de ar: tanque deitado, motor em cima, rodinhas, relógio de pressão e
	# a mangueira enrolada no chão. Uma caixa invisível dá a colisão.
	var n := Node3D.new()
	_borr.add_child(n)
	n.position = at
	var red := Color(0.6, 0.12, 0.08)
	_cyl(n, Vector3(0, 0.3, 0), 0.22, 0.8, red, Vector3(PI / 2.0, 0, 0), "metal", 10)
	_bx(n, Vector3(0, 0.6, 0.05), Vector3(0.25, 0.18, 0.3), Color(0.25, 0.25, 0.27), Vector3.ZERO, "metal")
	_cyl(n, Vector3(0, 0.66, -0.2), 0.07, 0.08, Color(0.3, 0.3, 0.3), Vector3(PI / 2.0, 0, 0))  # polia
	var gauge := _cyl(n, Vector3(-0.17, 0.5, -0.25), 0.04, 0.02, Color(0.9, 0.9, 0.85), Vector3(0, 0, PI / 2.0))
	gauge.material_override = Tex.mat("liso", Vector2.ONE, Color(0.9, 0.9, 0.85), 0.3)
	for z in [-0.3, 0.3]:
		_cyl(n, Vector3(0.2, 0.07, z), 0.07, 0.04, Color(0.08, 0.08, 0.08), Vector3(0, 0, PI / 2.0))
		_bx(n, Vector3(-0.15, 0.06, z), Vector3(0.05, 0.12, 0.05), Color(0.2, 0.2, 0.2))
	for k in 3:  # mangueira enrolada
		_tor(n, Vector3(-0.55, 0.02 + k * 0.025, 0.1), 0.16 - k * 0.01, 0.18 - k * 0.01, Color(0.1, 0.1, 0.1))
	_b(at + Vector3(0, 0.4, 0), Vector3(0.5, 0.8, 0.9), "liso", true).visible = false


func _desk(at: Vector3) -> void:
	var n := Node3D.new()
	_borr.add_child(n)
	n.position = at
	var wood := Color(0.5, 0.36, 0.24)
	_bx(n, Vector3(0, 0.78, 0), Vector3(1.4, 0.05, 0.7), wood, Vector3.ZERO, "madeira")
	for p in [Vector3(-0.65, 0.38, -0.3), Vector3(-0.65, 0.38, 0.3)]:
		_bx(n, p, Vector3(0.05, 0.76, 0.05), wood.darkened(0.2), Vector3.ZERO, "madeira")
	# Gaveteiro com 3 gavetas (frentes e puxadores).
	_bx(n, Vector3(0.45, 0.38, 0), Vector3(0.45, 0.76, 0.66), wood.darkened(0.1), Vector3.ZERO, "madeira")
	for k in 3:
		_bx(n, Vector3(0.45, 0.15 + k * 0.24, -0.335), Vector3(0.4, 0.2, 0.01), wood.lightened(0.1), Vector3.ZERO, "madeira")
		_bx(n, Vector3(0.45, 0.15 + k * 0.24, -0.345), Vector3(0.1, 0.02, 0.015), Color(0.6, 0.55, 0.4))
	# Papéis espalhados, caneca, cinzeiro e um rádio velho com antena.
	var paper := Color(0.85, 0.83, 0.75)
	_bx(n, Vector3(-0.2, 0.81, 0.05), Vector3(0.21, 0.005, 0.3), paper, Vector3(0, 0.25, 0))
	_bx(n, Vector3(-0.05, 0.815, -0.05), Vector3(0.21, 0.005, 0.3), paper.darkened(0.1), Vector3(0, -0.3, 0))
	_cyl(n, Vector3(0.3, 0.85, -0.15), 0.04, 0.09, Color(0.85, 0.85, 0.8))
	_tor(n, Vector3(0.34, 0.85, -0.15), 0.012, 0.025, Color(0.85, 0.85, 0.8), Vector3(PI / 2.0, 0, 0))
	_cyl(n, Vector3(-0.45, 0.815, -0.15), 0.06, 0.02, Color(0.2, 0.2, 0.22))
	var radio := Node3D.new()
	n.add_child(radio)
	radio.position = Vector3(0.3, 0.88, 0.15)
	_bx(radio, Vector3.ZERO, Vector3(0.3, 0.16, 0.1), Color(0.35, 0.22, 0.14), Vector3.ZERO, "madeira")
	_bx(radio, Vector3(-0.06, 0, -0.051), Vector3(0.13, 0.11, 0.005), Color(0.15, 0.12, 0.1), Vector3.ZERO, "pano")  # alto-falante
	for k in 2:
		_cyl(radio, Vector3(0.07 + k * 0.05, 0, -0.06), 0.015, 0.02, Color(0.8, 0.78, 0.7), Vector3(PI / 2.0, 0, 0))
	_cyl(radio, Vector3(0.1, 0.22, 0), 0.003, 0.35, Color(0.7, 0.7, 0.7), Vector3(0, 0, -0.5))
	# Cadeira empurrada para trás.
	var chair := Node3D.new()
	n.add_child(chair)
	chair.position = Vector3(-0.2, 0, 0.75)
	chair.rotation.y = 0.5
	_bx(chair, Vector3(0, 0.45, 0), Vector3(0.42, 0.04, 0.42), wood, Vector3.ZERO, "madeira")
	_bx(chair, Vector3(0, 0.7, 0.19), Vector3(0.42, 0.45, 0.04), wood, Vector3.ZERO, "madeira")
	for p in [Vector3(-0.18, 0.22, -0.18), Vector3(0.18, 0.22, -0.18), Vector3(-0.18, 0.22, 0.18), Vector3(0.18, 0.22, 0.18)]:
		_bx(chair, p, Vector3(0.035, 0.44, 0.035), wood.darkened(0.2), Vector3.ZERO, "madeira")
	_b(at + Vector3(0, 0.4, 0), Vector3(1.4, 0.8, 0.7), "liso", true).visible = false  # colisão


func _calendar(at: Vector3) -> Node3D:
	# Calendário de parede (virado para -X): foto de paisagem, faixa com o mês e a grade.
	var n := Node3D.new()
	_borr.add_child(n)
	n.position = at
	_bx(n, Vector3(0, 0, 0), Vector3(0.01, 0.6, 0.4), Color(0.88, 0.86, 0.8))
	_bx(n, Vector3(-0.006, 0.17, 0), Vector3(0.005, 0.2, 0.34), Color(0.3, 0.5, 0.65))   # céu
	_bx(n, Vector3(-0.007, 0.11, 0), Vector3(0.005, 0.08, 0.34), Color(0.25, 0.45, 0.2))  # morro
	_bx(n, Vector3(-0.006, 0.02, 0), Vector3(0.005, 0.06, 0.4), Color(0.6, 0.1, 0.08))
	_text(n, Vector3(-0.01, 0.02, 0), "DEZEMBRO 1987", 0.0028, Color(0.95, 0.9, 0.85), -PI / 2.0, 32, 0.34)
	var grid := "D  S  T  Q  Q  S  S\n       1  2  3  4  5\n 6  7  8  9 10 11 12\n13 14 15 16 17 18 19\n20 21 22 23 24 25 26\n27 28 29 30 31"
	_text(n, Vector3(-0.01, -0.15, 0), grid, 0.0019, Color(0.15, 0.12, 0.1), -PI / 2.0, 24, 0.34)
	_cyl(n, Vector3(0.0, 0.3, 0), 0.006, 0.03, Color(0.4, 0.4, 0.4), Vector3(0, 0, PI / 2.0))  # prego
	return n


func _newspaper(at: Vector3) -> Node3D:
	# Recorte amarelado preso com um prego (virado para +X, para dentro do escritório).
	var n := Node3D.new()
	_borr.add_child(n)
	n.position = at
	_bx(n, Vector3.ZERO, Vector3(0.006, 0.42, 0.32), Color(0.82, 0.78, 0.62), Vector3(0.05, 0, 0))
	_text(n, Vector3(0.006, 0.15, 0), "GAZETA DO VALE", 0.0022, Color(0.1, 0.1, 0.1), PI / 2.0, 32, 0.27)
	_text(n, Vector3(0.006, 0.08, 0), "TERCEIRO DESAPARECIDO\nNA ESTRADA DO S. BENTO", 0.0019, Color(0.05, 0.05, 0.05), PI / 2.0, 32, 0.28)
	_bx(n, Vector3(0.005, -0.05, -0.07), Vector3(0.004, 0.13, 0.14), Color(0.35, 0.35, 0.33))  # foto
	for k in 6:  # colunas de texto
		_bx(n, Vector3(0.005, -0.0 - k * 0.025, 0.08), Vector3(0.004, 0.008, 0.12), Color(0.45, 0.43, 0.38))
	_cyl(n, Vector3(0.01, 0.19, 0), 0.005, 0.03, Color(0.4, 0.4, 0.4), Vector3(0, 0, PI / 2.0))
	return n


## Chave de roda em cruz: braços nos eixos X e Z, soquetes nas 4 pontas. O soquete da ponta
## -X é o que encaixa na porca; girar `rotation.x` gira a chave em torno desse braço.
func _cross_wrench(parent: Node3D, steel := Color(0.62, 0.62, 0.6)) -> Node3D:
	var wrench := Node3D.new()
	parent.add_child(wrench)
	_cyl(wrench, Vector3.ZERO, 0.012, 0.52, steel, Vector3(0, 0, PI / 2.0))
	_cyl(wrench, Vector3.ZERO, 0.012, 0.52, steel, Vector3(PI / 2.0, 0, 0))
	for d in [Vector3(0.26, 0, 0), Vector3(-0.26, 0, 0)]:
		_cyl(wrench, d, 0.022, 0.06, steel.darkened(0.2), Vector3(0, 0, PI / 2.0))
	for d in [Vector3(0, 0, 0.26), Vector3(0, 0, -0.26)]:
		_cyl(wrench, d, 0.022, 0.06, steel.darkened(0.2), Vector3(PI / 2.0, 0, 0))
	return wrench


func _jack(at: Vector3) -> Node3D:
	# Macaco hidráulico "garrafa": base, corpo, pistão prateado, sela e a alavanca no chão.
	var n := Node3D.new()
	_borr.add_child(n)
	n.position = at
	var red := Color(0.7, 0.15, 0.08)
	_bx(n, Vector3(0, 0.015, 0), Vector3(0.2, 0.03, 0.16), red.darkened(0.3), Vector3.ZERO, "metal")
	_cyl(n, Vector3(0, 0.13, 0), 0.06, 0.2, red, Vector3.ZERO, "metal", 10)
	_cyl(n, Vector3(0, 0.27, 0), 0.035, 0.08, Color(0.8, 0.8, 0.82), Vector3.ZERO, "metal")
	_cyl(n, Vector3(0, 0.315, 0), 0.045, 0.015, Color(0.5, 0.5, 0.5))
	_bx(n, Vector3(0.08, 0.08, 0), Vector3(0.05, 0.04, 0.04), Color(0.3, 0.3, 0.3))  # encaixe da alavanca
	_cyl(n, Vector3(0.1, 0.012, 0.18), 0.01, 0.5, Color(0.55, 0.55, 0.55), Vector3(PI / 2.0, 0.6, 0))
	return n


func _doghouse(at: Vector3) -> void:
	# Casinha de madeira com a porta em arco virada para o galpão (-X), telhado de duas
	# águas com beiral, nome pintado, vasilha e a corrente arrebentada no chão.
	var n := Node3D.new()
	_borr.add_child(n)
	n.position = at
	var wood := Color(0.55, 0.4, 0.28)
	_bx(n, Vector3(0.5, 0.45, 0), Vector3(0.05, 0.9, 1.2), wood, Vector3.ZERO, "madeira")    # fundo
	for z in [-0.6, 0.6]:
		_bx(n, Vector3(0, 0.45, z), Vector3(1.0, 0.9, 0.05), wood, Vector3.ZERO, "madeira")   # laterais
	_bx(n, Vector3(-0.5, 0.45, -0.42), Vector3(0.05, 0.9, 0.36), wood, Vector3.ZERO, "madeira")  # frente (esq.)
	_bx(n, Vector3(-0.5, 0.45, 0.42), Vector3(0.05, 0.9, 0.36), wood, Vector3.ZERO, "madeira")   # frente (dir.)
	_bx(n, Vector3(-0.5, 0.8, 0), Vector3(0.05, 0.2, 0.5), wood, Vector3.ZERO, "madeira")         # acima da porta
	_bx(n, Vector3(0, 0.03, 0), Vector3(0.95, 0.05, 1.15), Color(0.05, 0.04, 0.03))              # chão escuro
	_bx(n, Vector3(0.1, 0.4, 0), Vector3(0.7, 0.75, 1.1), Color(0.03, 0.03, 0.03))               # breu lá dentro
	for side in [-1.0, 1.0]:  # telhado com beiral
		_bx(n, Vector3(0, 1.08, side * 0.33), Vector3(1.2, 0.04, 0.78), Color(0.45, 0.2, 0.12), Vector3(side * 0.55, 0, 0), "telha")
	_b(at + Vector3(0, 0.45, 0), Vector3(1.0, 0.9, 1.2), "liso", true).visible = false  # colisão
	_text(n, Vector3(-0.53, 0.8, 0), "TOTÓ", 0.004, Color(0.85, 0.85, 0.8), -PI / 2.0, 32, 0.4)
	# Vasilha de inox vazia, virada de lado.
	var bowl := _cyl(n, Vector3(-1.3, 0.06, 0.3), 0.12, 0.06, Color(0.6, 0.6, 0.62), Vector3(0, 0, 1.2), "metal", 10)
	bowl.scale = Vector3(1, 1, 1)
	# Corrente: elos alternando a orientação, de uma estaca até a coleira arrebentada.
	var stake := Vector3(-1.0, 0, 0.75)
	_cyl(n, stake + Vector3(0, 0.12, 0), 0.025, 0.24, Color(0.35, 0.3, 0.25))
	for i in 11:
		var t := float(i)
		var p := stake + Vector3(-0.09 * t, 0.02, 0.05 * sin(t * 0.8))
		var rot := Vector3(0, 0.3, 0) if i % 2 == 0 else Vector3(PI / 2.0, 0.3, 0)
		var link := _tor(n, p, 0.018, 0.034, Color(0.5, 0.5, 0.5), rot)
		link.scale = Vector3(1.5, 1, 1)  # elo oval
	_tor(n, stake + Vector3(-1.12, 0.03, 0.1), 0.07, 0.095, Color(0.35, 0.18, 0.1), Vector3(0, 0, 0.15))  # coleira


func _key(at: Vector3) -> Node3D:
	# Chave de latão num prego da parede do fundo (virada para +X), com etiqueta de papel.
	# Brilha um pouco para dar para achar com a lanterna.
	var n := Node3D.new()
	_borr.add_child(n)
	n.position = at
	_cyl(n, Vector3(0.0, 0.05, 0), 0.004, 0.05, Color(0.35, 0.35, 0.35), Vector3(0, 0, PI / 2.0))  # prego
	var brass := Color(0.85, 0.68, 0.3)
	var bow := _tor(n, Vector3(0.012, 0.03, 0), 0.01, 0.022, brass, Vector3(0, 0, PI / 2.0))
	bow.material_override = Tex.mat("liso", Vector2.ONE, brass, 0.5)
	_cyl(n, Vector3(0.012, -0.03, 0), 0.005, 0.08, brass).material_override = Tex.mat("liso", Vector2.ONE, brass, 0.5)
	for k in 3:  # dentes
		_bx(n, Vector3(0.012, -0.05 + k * 0.015, 0.008), Vector3(0.005, 0.008, 0.01 + (k % 2) * 0.006), brass)
	# Etiqueta presa por um barbante.
	_bx(n, Vector3(0.013, -0.06, -0.06), Vector3(0.003, 0.05, 0.08), Color(0.9, 0.88, 0.8), Vector3(0.25, 0, 0))
	_text(n, Vector3(0.016, -0.06, -0.06), "ESCRIT.", 0.0012, Color(0.1, 0.1, 0.3), PI / 2.0, 24, 0.07)
	return n


func _tire_mesh(pos: Vector3, rot: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.18
	tm.outer_radius = 0.36
	tm.rings = 10
	tm.ring_segments = 5
	mi.mesh = tm
	mi.material_override = Tex.mat("liso", Vector2.ONE, Color(0.07, 0.07, 0.07))
	_borr.add_child(mi)
	mi.position = pos
	mi.rotation = rot
	mi.scale = Vector3(1, 0.7, 1)
	return mi


## Item que some ao ser pego.
func _item(node: Node3D, size: Vector3, prompt: String, id: String, line: String) -> void:
	var it := Interactable.create(_borr, node.global_position + Vector3(0, size.y * 0.3, 0), size, prompt)
	it.used.connect(func(_p):
		has[id] = true
		Sfx.play("pegar", -4.0)
		Game.say(line)
		node.queue_free()
		it.queue_free()
		_on_item(id))


## Objeto que só mostra um texto.
func _note(node: Node3D, prompt: String, line: String) -> void:
	var it := Interactable.create(_borr, node.global_position, Vector3(0.3, 0.6, 0.6), prompt)
	it.used.connect(func(_p): Game.say(line))


## Peças no carro: tábua de pregos, roda furada e as interações (caçamba, pneu, porta).
func setup_car(car_s: float) -> void:
	_car_s = car_s
	var car := intro.car
	_flat_wheel_it = Interactable.create(car, car.to_global(Vector3(1.12, 0.45, -1.75)), Vector3(0.4, 0.9, 1.0), "Pneu furado")
	_flat_wheel_it.prompt_func = func() -> String:
		return "Trocar o pneu" if _has_all() else "Pneu furado"
	_flat_wheel_it.used.connect(func(_p):
		if tire_done:
			return
		if _has_all():
			_change_tire()
		elif not has.has("estepe"):
			Game.say("Rasgou inteiro. O estepe fica na caçamba.")
		else:
			Game.say("Sem macaco e sem chave de roda não tem como.\nTinha uma borracharia lá atrás...")
	)
	var bed := Interactable.create(car, car.to_global(Vector3(0, 1.0, 3.25)), Vector3(1.6, 0.8, 0.3), "Caçamba")
	bed.used.connect(func(_p):
		if has.has("estepe"):
			Game.say("Só tranqueira do tio aqui.")
			return
		has["estepe"] = true
		Sfx.play("metal", -8.0)
		Game.say("O estepe tá aqui. O macaco e a chave de roda... não.\nValeu, tio. Tinha uma borracharia lá atrás, uns cem metros.")
		events["objetivo"] = true)
	_door_it = Interactable.create(car, car.to_global(Vector3(-1.05, 1.0, 0.0)), Vector3(0.3, 1.2, 1.2), "Entrar no carro")
	_door_it.prompt_func = func() -> String:
		return "Entrar no carro" if tire_done else "Porta do motorista"
	_door_it.used.connect(func(_p):
		if not tire_done:
			Game.say("Com o pneu assim não vou longe.")
			return
		Sfx.play("porta_carro", -4.0)
		_leave())
	# Corpo da caminhonete sólido para não atravessar.
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(1.9, 1.8, 6.0)
	cs.shape = sh
	cs.position = Vector3(0, 0.9, 0.2)
	body.add_child(cs)
	car.add_child(body)


## Jogador dentro do galpão/escritório da borracharia (o mato fica abafado).
func inside_shed() -> bool:
	if player == null:
		return false
	var lp := _borr.to_local(player.global_position)
	return lp.x > 7.0 and lp.x < 15.0 and lp.z > -5.0 and lp.z < 5.0


func _has_all() -> bool:
	return has.has("estepe") and has.has("chave_roda") and has.has("macaco")


# --- entrar / sair -------------------------------------------------------------------------

func start(spawn: Vector3, yaw: float) -> void:
	active = true
	player = Player.new()
	add_child(player)
	player.teleport(spawn, yaw)
	player.prompt_changed.connect(func(t): prompt_changed.emit(t))
	_s = _car_s


func _leave() -> void:
	active = false
	prompt_changed.emit("")
	player.queue_free()
	player = null
	Game.say("")
	finished.emit()


func handle_input(event: InputEvent) -> void:
	if player and active:
		player.handle_input(event)


# --- roteiro --------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	_update_deer(delta)
	if not active or player == null:
		return
	_warn_cd -= delta
	_keep_in_bounds()
	# Dentro da borracharia o mato fica abafado (ênfase no silêncio do lugar).
	# Trocando o pneu: o mato inteiro se cala (só fica o coração e os passos atrás dele).
	var amb_target := -45.0 if intro.tension else (-18.0 if inside_shed() else -6.0)
	intro._amb.volume_db = move_toward(intro._amb.volume_db, amb_target, delta * (12.0 if intro.tension else 20.0))
	var p := player.global_position
	# Barulho no mato quando ele já está longe do carro e ainda não chegou na borracharia.
	if events.has("objetivo") and not events.has("mato") and _s < _car_s - 45.0:
		events["mato"] = true
		var from := intro.road_point(_s - 6.0) + intro.road_right(_s - 6.0) * -12.0
		Sfx.play_at("ev_galho", from, 2.0, 30.0)
		await get_tree().create_timer(0.5).timeout
		for i in 4:
			Sfx.play_at("passo_forte", from + Vector3(i * 0.6, 0, 0), -6.0, 30.0)
			await get_tree().create_timer(0.35).timeout
		Game.say("...tem alguém aí?")
	# Volta com o macaco: um veado cruza a estrada na frente dele.
	if has.has("macaco") and not events.has("veado") and _s > S_DEER - 7.0 and _s < S_DEER:
		events["veado"] = true
		_deer_jump()
	_update_glimpse(delta, p)
	_check_glimpse_tree()
	_update_roof_figure()


## Mantém o jogador na área da cena: entre a borracharia e o carro, sem sumir no mato.
func _keep_in_bounds() -> void:
	var p := player.global_position
	# Acha a distância na estrada mais próxima do jogador (procura perto da última).
	var best := INF
	var t := _s - 6.0
	while t <= _s + 6.0:
		var d := p.distance_squared_to(intro.road_point(t))
		if d < best:
			best = d
			_s = t
		t += 0.5
	if best > 30.0 * 30.0:
		# Longe demais da última posição (teleporte): procura no trecho inteiro.
		t = S_BORR - 40.0
		while t <= _car_s + 40.0:
			var d := p.distance_squared_to(intro.road_point(t))
			if d < best:
				best = d
				_s = t
			t += 1.0
	var lat := (p - intro.road_point(_s)).dot(intro.road_right(_s))
	var s_min := S_BORR - 18.0
	var s_max := _car_s + 20.0
	var lat_max := 28.0 if absf(_s - S_BORR) < 12.0 else 11.0  # 28: dá para ir até a árvore
	var cs := clampf(_s, s_min, s_max)
	var cl := clampf(lat, -10.0, lat_max)
	if cs != _s or cl != lat:
		var q := intro.road_point(cs) + intro.road_right(cs) * cl
		player.global_position = Vector3(q.x, p.y, q.z)
		if _warn_cd <= 0.0:
			_warn_cd = 4.0
			if _s > s_max:
				Game.say("A pé até o sítio? Nem ferrando. Primeiro o pneu.")
			elif _s < s_min:
				Game.say("Já passei da borracharia.")
			else:
				Game.say("Melhor não me enfiar nesse mato.")
		_s = cs


func _on_item(id: String) -> void:
	match id:
		"chave_cadeado":
			# O Corpo-Seco encostado na árvore atrás da borracharia, meio escondido pelo tronco
			# (do lado que o jogador vê), inclinado para fora para espiar.
			var c := intro.creature
			c.visible = true
			var tree := _glimpse_tree.global_position
			var to_p := player.global_position - tree
			to_p.y = 0.0
			to_p = to_p.normalized()
			var side := Vector3(-to_p.z, 0, to_p.x)  # perpendicular (lado do tronco)
			c.global_position = tree + side * 0.42 - to_p * 0.12
			c.rotation = Vector3(0, atan2(-to_p.x, -to_p.z), 0.16)  # inclinado, de olho nele
			_glimpse_hide_to = tree - to_p * 0.7 + side * 0.1       # para trás do tronco
			_glimpse_t = 0.0
			_glimpse_seen = 0.0
		"macaco":
			# Pneus despencam no galpão, do outro lado da parede.
			Sfx.play_at("baque", _borr.to_global(Vector3(13.5, 1.0, 3.8)), 2.0, 25.0)
			Sfx.play_at("metal", _borr.to_global(Vector3(13.5, 1.0, 3.8)), -6.0, 25.0)
			for i in _tires_fall.size():
				var tr := _tires_fall[i]
				var tw := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
				tw.tween_property(tr, "position", tr.position + Vector3(-1.2 - i * 0.5, 0, -0.6 * i), 0.4)
				tw.parallel().tween_property(tr, "position:y", 0.1, 0.4)
				tw.parallel().tween_property(tr, "rotation", Vector3(1.4, 0, 0.3 * i), 0.4)
			await get_tree().create_timer(1.3).timeout
			Game.say("QUEM TÁ AÍ?!")


func _update_glimpse(delta: float, p: Vector3) -> void:
	if _glimpse_t < 0.0:
		return
	_glimpse_t += delta
	var c := intro.creature
	# Barulho de mato do lado dele para chamar a atenção (som 3D: dá para saber de onde vem).
	if _glimpse_t - delta < 0.7 and _glimpse_t >= 0.7:
		Sfx.play_at("arbusto", c.global_position + Vector3(0, 0.8, 0), 4.0, 40.0)
	if _glimpse_t - delta < 2.6 and _glimpse_t >= 2.6:
		Sfx.play_at("ev_galho", c.global_position + Vector3(0, 0.5, 0), 2.0, 40.0)
	# Só conta como "visto" se ele estiver no centro da tela E sem parede no meio.
	if not _glimpse_hiding and _looking_at(c.global_position + Vector3(0, 1.4, 0), 0.93, c):
		_glimpse_seen += delta
		if _glimpse_seen > 0.05 and not events.has("viu"):
			events["viu"] = true
			Sfx.play("susto", -10.0, 0.0)
	# Visto: ele se recolhe para trás da árvore (rapidinho) e some.
	if _glimpse_seen > 0.35 and not _glimpse_hiding:
		_glimpse_hiding = true
		Sfx.play_at("arbusto", c.global_position, 0.0, 30.0)
		var tw := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		tw.tween_property(c, "global_position", _glimpse_hide_to, 0.35)
		tw.parallel().tween_property(c, "rotation:z", 0.0, 0.35)
		tw.tween_callback(func() -> void:
			c.visible = false
			c.global_position = Vector3(0, -100, 0))
		_glimpse_t = -1.0
		Game.say("...tinha alguém ali. Tinha alguém ali!")
		return
	# Não viu: some em silêncio quando o tempo acaba ou quando ele entra no galpão.
	if _glimpse_t > 9.0 or (inside_shed() and not events.has("viu")):
		c.visible = false
		c.global_position = Vector3(0, -100, 0)
		_glimpse_t = -1.0


func _glimpse_tree_build() -> void:
	# Árvore grossa sozinha atrás da borracharia (com colisão: ele "some" atrás dela).
	_glimpse_tree = Node3D.new()
	_borr.add_child(_glimpse_tree)
	_glimpse_tree.position = Vector3(25.5, 0, -2.6)
	var bark := Color(0.32, 0.24, 0.17)
	_cyl(_glimpse_tree, Vector3(0, 2.2, 0), 0.32, 4.4, bark, Vector3.ZERO, "madeira", 7)
	_cyl(_glimpse_tree, Vector3(0.5, 3.0, 0.1), 0.1, 1.4, bark, Vector3(0, 0, -0.8), "madeira", 5)  # galho
	var crown := SphereMesh.new()
	crown.radius = 2.2
	crown.height = 3.0
	crown.radial_segments = 7
	crown.rings = 3
	_mi(_glimpse_tree, crown, Vector3(0, 5.2, 0), Color(0.05, 0.08, 0.035), Vector3.ZERO, "liso")
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.32
	cyl.height = 4.4
	cs.shape = cyl
	cs.position.y = 2.2
	sb.add_child(cs)
	_glimpse_tree.add_child(sb)


## Depois da aparição, se ele for até a árvore: não tem ninguém.
func _check_glimpse_tree() -> void:
	if not has.has("chave_cadeado") or _glimpse_t >= 0.0 or events.has("arvore_vazia"):
		return
	var d := player.global_position - _glimpse_tree.global_position
	d.y = 0.0
	if d.length() < 2.6:
		events["arvore_vazia"] = true
		Game.say("Ei... eu tinha certeza que vi alguém aqui.\nDevo estar vendo coisas.")


## O jogador está olhando para `target` (cosseno mínimo `min_dot`) e nada no meio?
## `ignore` = o próprio alvo (e filhos), que não conta como obstáculo.
func _looking_at(target: Vector3, min_dot: float, ignore: Node = null) -> bool:
	var eye := player.cam.global_position
	var to_t := (target - eye).normalized()
	if (-player.cam.global_basis.z).dot(to_t) < min_dot:
		return false
	var q := PhysicsRayQueryParameters3D.create(eye, target, 1)  # só o mundo (paredes, carro)
	q.exclude = [player.get_rid()]
	var hit := player.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return true
	var col: Node = hit.collider
	return ignore != null and (col == ignore or ignore.is_ancestor_of(col))


# --- vulto no telhado ------------------------------------------------------------------------
# Saindo da borracharia com tudo: uma figura preta agachada em cima do telhado. Só quem olha
# para trás e para cima vê. Ao ser encarada, some na hora, sem som e sem fala.

var _roof_fig: Node3D


func _roof_figure_build() -> void:
	# Poste velho atrás do escritório: única luz do lugar. Ilumina o telhado e as árvores do
	# fundo, então quem olha da estrada vê a figura recortada contra a claridade.
	_b(Vector3(13.6, 2.7, -6.4), Vector3(0.16, 5.4, 0.16), "madeira")
	_b(Vector3(13.2, 5.3, -6.0), Vector3(0.9, 0.08, 0.08), "metal", false, Color(0.4, 0.4, 0.4))
	intro.bulb(Vector3(12.8, 5.1, -5.7), 1.4, Color(1.0, 0.72, 0.4), 11.0, _borr)
	_roof_fig = Node3D.new()
	_borr.add_child(_roof_fig)
	_roof_fig.position = Vector3(8.2, 3.33, -3.6)  # em cima do escritório: fora de trás do letreiro
	_roof_fig.rotation.y = -PI / 2.0  # de frente para a estrada (-X)
	var black := StandardMaterial3D.new()
	black.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	black.albedo_color = Color(0.0, 0.0, 0.0)
	# Agachado: pernas dobradas, tronco curvado para a frente, braços compridos até o telhado.
	var parts := [
		[Vector3(-0.14, 0.3, 0.05), Vector3(0.1, 0.6, 0.12), Vector3(0.5, 0, 0)],
		[Vector3(0.14, 0.3, 0.05), Vector3(0.1, 0.6, 0.12), Vector3(0.5, 0, 0)],
		[Vector3(0, 0.75, -0.05), Vector3(0.34, 0.7, 0.2), Vector3(-0.45, 0, 0)],
		[Vector3(0, 1.15, -0.28), Vector3(0.2, 0.24, 0.22), Vector3(-0.2, 0, 0)],
		[Vector3(-0.24, 0.55, -0.25), Vector3(0.06, 0.95, 0.06), Vector3(-0.25, 0, 0.1)],
		[Vector3(0.24, 0.55, -0.25), Vector3(0.06, 0.95, 0.06), Vector3(-0.25, 0, -0.1)],
	]
	for pt in parts:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = pt[1]
		mi.mesh = bm
		mi.material_override = black
		mi.position = pt[0]
		mi.rotation = pt[2]
		_roof_fig.add_child(mi)
	# Dois pontinhos de olho: no breu, é o que denuncia a figura.
	for ex in [-0.05, 0.05]:
		var eye := MeshInstance3D.new()
		var eb := BoxMesh.new()
		eb.size = Vector3(0.045, 0.03, 0.02)
		eye.mesh = eb
		eye.material_override = Tex.mat("liso", Vector2.ONE, Color(0.9, 0.85, 0.7), 2.5)
		eye.position = Vector3(ex, 1.17, -0.4)
		_roof_fig.add_child(eye)
	_roof_fig.visible = false


func _update_roof_figure() -> void:
	# Dispara quando ele sai do galpão com tudo e pisa na estrada (lateral < 4 m).
	var lat := (player.global_position - intro.road_point(_s)).dot(intro.road_right(_s))
	if not events.has("vulto") and _has_all() and not inside_shed() and lat < 4.0 and _s > S_BORR - 6.0:
		events["vulto"] = true
		_roof_fig.visible = true
	if _roof_fig.visible:
		var head := _roof_fig.to_global(Vector3(0, 1.0, -0.2))
		# O telhado não tem colisão; a checagem de raio pega paredes/árvores no meio.
		if _looking_at(head, 0.985) or _changing:
			_roof_fig.visible = false


# --- veado ---------------------------------------------------------------------------------

func _deer_build() -> void:
	deer = Node3D.new()
	add_child(deer)
	var brown := Color(0.55, 0.38, 0.22)
	intro.box(Vector3(0, 1.0, 0), Vector3(0.42, 0.48, 1.15), "liso", false, 1, brown, deer)
	intro.box(Vector3(0, 1.35, -0.6), Vector3(0.2, 0.5, 0.22), "liso", false, 1, brown, deer)
	intro.box(Vector3(0, 1.62, -0.78), Vector3(0.18, 0.2, 0.38), "liso", false, 1, brown, deer)
	intro.box(Vector3(0, 1.2, 0.6), Vector3(0.12, 0.16, 0.06), "liso", false, 1, Color(0.85, 0.82, 0.78), deer)  # rabo
	for ex in [-0.09, 0.09]:
		var eye := intro.box(Vector3(ex, 1.68, -0.86), Vector3(0.03, 0.03, 0.03), "liso", false, 1, Color.WHITE, deer)
		eye.material_override = Tex.mat("liso", Vector2.ONE, Color(0.9, 1.0, 0.8), 3.0)  # olho brilhando na luz
		intro.box(Vector3(ex * 1.3, 1.85, -0.7), Vector3(0.03, 0.25, 0.03), "madeira", false, 1, Color(0.7, 0.6, 0.5), deer)
		intro.box(Vector3(ex * 1.8, 1.95, -0.75), Vector3(0.12, 0.03, 0.03), "madeira", false, 1, Color(0.7, 0.6, 0.5), deer)
	for lx in [-0.14, 0.14]:
		for lz in [-0.45, 0.45]:
			var leg := Node3D.new()
			leg.position = Vector3(lx, 0.85, lz)
			deer.add_child(leg)
			intro.box(Vector3(0, -0.42, 0), Vector3(0.07, 0.85, 0.07), "liso", false, 1, brown.darkened(0.2), leg)
			leg.set_meta("leg", true)
	deer.visible = false


## Faz o veado atravessar a estrada (da esquerda para a direita) na distância `s`.
## O veado está escondido no arbusto da esquerda: o arbusto chacoalha, ele pula para a
## pista, cruza e se enfia no meio dos arbustos da direita (que chacoalham também).
func _deer_jump() -> void:
	_deer_from = _deer_bush.global_position
	_deer_to = intro.road_point(S_DEER + 2.0) + intro.road_right(S_DEER + 2.0) * 9.0
	Sfx.play_at("arbusto", _deer_from, 6.0, 30.0)
	_shake_bush(_deer_bush, 0.7)
	await get_tree().create_timer(0.55, false).timeout
	deer.visible = true
	deer.global_position = _deer_from
	var d := _deer_to - _deer_from
	deer.rotation.y = atan2(-d.x, -d.z)
	_deer_t = 0.0
	Sfx.play_at("ev_galho", _deer_from, 4.0, 30.0)
	Sfx.play("susto", -4.0, 0.0)


## Arbusto: 3 bolotas achatadas verde-escuras. Guardado em `_shake` para balançar.
func _bush(at: Vector3, sc := 1.0) -> Node3D:
	var n := Node3D.new()
	add_child(n)
	n.global_position = at
	n.scale = Vector3.ONE * sc
	var green := Color(0.12, 0.2, 0.08)
	for k in 3:
		var sm := SphereMesh.new()
		sm.radius = 0.65 - k * 0.1
		sm.height = 1.0 - k * 0.15
		sm.radial_segments = 7
		sm.rings = 3
		_mi(n, sm, Vector3((k - 1) * 0.45, 0.42 + (k % 2) * 0.12, (k % 2) * 0.3 - 0.15), green.lightened(k * 0.05), Vector3.ZERO, "liso")
	return n


func _shake_bush(b: Node3D, dur: float) -> void:
	var tw := create_tween()
	var steps := int(dur / 0.08)
	for k in steps:
		var a := (0.18 if k % 2 == 0 else -0.18) * (1.0 - float(k) / steps)
		tw.tween_property(b, "rotation", Vector3(a * 0.5, 0, a), 0.08)
	tw.tween_property(b, "rotation", Vector3.ZERO, 0.1)


func _deer_bushes() -> void:
	_deer_bush = _bush(intro.road_point(S_DEER) + intro.road_right(S_DEER) * -7.2, 1.15)
	# Do outro lado, uma moita de arbustos onde ele some.
	for k in 5:
		var ds := S_DEER - 1.5 + k * 1.3
		var lat := 7.0 + (k % 3) * 1.1
		_far_bushes.append(_bush(intro.road_point(ds) + intro.road_right(ds) * lat, 0.9 + (k % 2) * 0.35))


func _update_deer(delta: float) -> void:
	if _deer_t < 0.0:
		return
	_deer_t += delta
	var k := _deer_t / 1.6
	deer.global_position = _deer_from.lerp(_deer_to, k) + Vector3(0, absf(sin(k * PI * 4.0)) * 0.45, 0)
	for leg in deer.get_children():
		if leg.has_meta("leg"):
			leg.rotation.x = sin(_deer_t * 22.0 + leg.position.z * 6.0) * 0.8
	if fmod(_deer_t, 0.33) < delta:
		Sfx.play_at("passo_forte", deer.global_position, 0.0, 25.0)
	if k >= 0.82 and not deer.has_meta("entrou"):
		deer.set_meta("entrou", true)
		for b in _far_bushes:
			_shake_bush(b, 0.6)
		Sfx.play_at("arbusto", _deer_to, 6.0, 30.0)
	if k >= 1.0:
		_deer_t = -1.0
		deer.visible = false
		Game.say("PORRA!\n...Um veado. Era só um veado.")


# --- troca do pneu ---------------------------------------------------------------------------

# --- troca do pneu (animada) ------------------------------------------------------------------
# Roteiro em corrotina (await): ajoelha, encaixa o macaco e bombeia (o carro sobe), tira as
# 4 porcas com a chave de roda (caem num montinho no chão), tira a roda furada, coloca o estepe, põe as
# porcas de volta e aperta, baixa o macaco. Tudo em coordenadas locais do carro, então quando
# o carro sobe (intro.lift) a roda, as porcas e a chave sobem junto. Só o macaco fica no chão.
# Enquanto isso, passos atrás dele chegando cada vez mais perto (_stalker).

var _changing := false
var _stalker_hold := false   ## pausa os passos aleatórios durante o susto roteirizado
const JACK_X := 0.88         ## onde o macaco encaixa (x local do carro, embaixo da longarina)
const JACK_SCALE := 0.75


func _wait(t: float) -> void:
	await get_tree().create_timer(t, false).timeout  # false: para junto com o pause


func _tw() -> Tween:
	return create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## Vira a câmera do jogador para um ponto do mundo (yaw no corpo, pitch na cabeça).
func _aim(target: Vector3, dur: float) -> void:
	var d := target - player.cam.global_position
	var yaw := atan2(-d.x, -d.z)
	var pitch := atan2(d.y, Vector2(d.x, d.z).length())
	var y0 := player.rotation.y
	var p0 := player.head.rotation.x
	var step := func(k: float) -> void:
		player.rotation.y = lerp_angle(y0, yaw, k)
		player.head.rotation.x = lerpf(p0, pitch, k)
	var tw := _tw()
	tw.tween_method(step, 0.0, 1.0, dur)
	await tw.finished


## Altura do carro + pistão do macaco acompanhando a longarina.
func _set_lift(v: float, jack: Node3D) -> void:
	intro.lift = v
	# No ponto do macaco a longarina sobe lift/2 (translação) + x·sen(lift/2) (inclinação).
	var rise := (v * 0.5 + JACK_X * sin(v * 0.5)) / JACK_SCALE
	var piston: Node3D = jack.get_node("pistao")
	piston.scale.y = 1.0 + rise / 0.08
	piston.position.y = 0.27 + rise * 0.5
	(jack.get_node("sela") as Node3D).position.y = 0.315 + rise


func _car_jack() -> Node3D:
	var n := Node3D.new()
	intro.add_child(n)
	n.scale = Vector3.ONE * JACK_SCALE
	var red := Color(0.7, 0.15, 0.08)
	_bx(n, Vector3(0, 0.015, 0), Vector3(0.2, 0.03, 0.16), red.darkened(0.3), Vector3.ZERO, "metal")
	_cyl(n, Vector3(0, 0.13, 0), 0.06, 0.2, red, Vector3.ZERO, "metal", 10)
	var piston := _cyl(n, Vector3(0, 0.27, 0), 0.035, 0.08, Color(0.8, 0.8, 0.82), Vector3.ZERO, "metal")
	piston.name = "pistao"
	var saddle := _cyl(n, Vector3(0, 0.315, 0), 0.045, 0.015, Color(0.5, 0.5, 0.5))
	saddle.name = "sela"
	_bx(n, Vector3(0.08, 0.08, 0), Vector3(0.05, 0.04, 0.04), Color(0.3, 0.3, 0.3))
	# Alavanca encaixada, apontando para o jogador (+X local = para fora do carro).
	var pivot := Node3D.new()
	pivot.name = "alavanca"
	n.add_child(pivot)
	pivot.position = Vector3(0.1, 0.08, 0)
	_cyl(pivot, Vector3(0.3, 0, 0), 0.012, 0.6, Color(0.55, 0.55, 0.55), Vector3(0, 0, PI / 2.0), "metal")
	return n


## Passos atrás dele em intervalos irregulares, chegando mais perto a cada vez.
func _stalker() -> void:
	var dist := 16.0
	while _changing:
		await _wait(randf_range(3.0, 5.0))
		if not _changing or not is_instance_valid(player):
			return
		if _stalker_hold:
			continue
		var side := randf_range(-2.0, 2.0)
		for k in randi_range(2, 3):
			if player == null:
				return
			var at := player.global_position + player.global_basis.z * dist + player.global_basis.x * side
			Sfx.play_at(Sfx.pick("passo"), at, 0.0, 25.0)
			await _wait(0.62)
		dist = maxf(dist - 2.5, 7.0)
		if randf() < 0.35 and player != null:
			Sfx.play_at("ev_galho", player.global_position + player.global_basis.z * (dist + 2.0), -4.0, 25.0)


## Gira a chave (e a porca) no lugar. dir = -1 solta, +1 aperta.
func _turn_nut(wrench: Node3D, nut: Node3D, dir: float, out_x: float) -> void:
	wrench.position = nut.position + Vector3(0.45, 0, 0)
	wrench.rotation = Vector3.ZERO
	wrench.visible = true
	var tw := _tw()
	tw.tween_property(wrench, "position:x", nut.position.x + 0.275, 0.22)  # encaixa o soquete
	await tw.finished
	Sfx.play("catraca_aperta" if dir > 0.0 else "catraca", -6.0, 0.05)
	tw = create_tween().set_parallel()
	tw.tween_property(wrench, "rotation:x", dir * TAU * 1.5, 0.9)
	tw.tween_property(nut, "rotation:x", nut.rotation.x + dir * TAU * 1.5, 0.9)
	tw.tween_property(nut, "position:x", out_x, 0.9)
	tw.tween_property(wrench, "position:x", out_x + 0.275, 0.9)
	await tw.finished
	tw = _tw()
	tw.tween_property(wrench, "position:x", out_x + 0.45, 0.15)
	await tw.finished


func _change_tire() -> void:
	var car := intro.car
	_changing = true
	_flat_wheel_it.queue_free()
	player.input_enabled = false
	player.force_crouch = true
	player.flashlight.visible = true
	intro.tension = true   # coração + ambiente some (pedido do Nick)
	_stalker()

	# 1) Ajoelha do lado da roda e encaixa o macaco embaixo da longarina.
	var kneel := car.to_global(Vector3(2.0, 0, -1.15))
	kneel.y = player.global_position.y
	var tw := _tw()
	tw.tween_property(player, "global_position", kneel, 0.8)
	await tw.finished
	var jack_spot := car.to_global(Vector3(JACK_X, 0, -1.3))
	jack_spot.y = 0.0
	await _aim(jack_spot + Vector3(0, 0.25, 0), 0.6)
	var jack := _car_jack()
	jack.global_position = car.to_global(Vector3(1.6, 0, -1.3)) * Vector3(1, 0, 1)
	jack.rotation.y = car.rotation.y
	Sfx.play("metal", -14.0)
	tw = _tw()
	tw.tween_property(jack, "global_position", jack_spot, 0.7)
	await tw.finished
	Sfx.play("porca", -8.0)
	Game.say("Encaixa... isso.")
	await _wait(0.4)
	var handle: Node3D = jack.get_node("alavanca")
	var lift := 0.0
	for i in 6:
		Sfx.play("macaco", -5.0, 0.06)
		tw = _tw()
		tw.tween_property(handle, "rotation:z", 0.55, 0.32)
		tw.tween_property(handle, "rotation:z", 0.0, 0.25)
		tw.parallel().tween_method(_set_lift.bind(jack), lift, lift + 0.035, 0.25)
		await tw.finished
		lift += 0.035
		if i == 2:
			# Sem peso em cima, o pneu murcho desamassa um pouco.
			var t2 := _tw()
			t2.tween_property(intro.flat_wheel, "scale:y", 0.9, 0.4)
			t2.parallel().tween_property(intro.flat_wheel, "position:y", 0.35, 0.4)
	await _wait(0.3)

	# 2) Tira as porcas com a chave de roda (elas vão para o chão).
	var wheel := intro.flat_wheel
	await _aim(wheel.to_global(Vector3(0.14, 0, 0)), 0.6)
	var wrench := _cross_wrench(wheel, Color(0.36, 0.36, 0.35))  # mais escura: a lanterna estoura de perto
	wrench.visible = false
	Game.say("Uma de cada vez.")
	var nuts: Array[Node3D] = []
	for i in 4:
		var nut: Node3D = wheel.get_node("porca%d" % i)
		await _turn_nut(wrench, nut, -1.0, 0.185)
		# A porca cai no chão, num montinho ao lado da roda (fica no mundo, não sobe com o carro).
		nut.reparent(intro)
		var spot := car.to_global(Vector3(1.25 + (i % 2) * 0.07, 0, -1.5 + floorf(i / 2.0) * 0.07))
		spot.y = 0.02
		tw = create_tween().set_parallel()
		tw.tween_property(nut, "global_position:x", spot.x, 0.35)
		tw.tween_property(nut, "global_position:z", spot.z, 0.35)
		tw.tween_property(nut, "global_position:y", spot.y, 0.35).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		tw.tween_property(nut, "rotation", Vector3(0, randf() * TAU, 0), 0.35)
		await get_tree().create_timer(0.2, false).timeout
		Sfx.play("porca", -9.0, 0.1)
		await tw.finished
		nuts.append(nut)
	wrench.visible = false
	await _wait(0.3)

	# 3) Tira a roda furada e larga no chão.
	Game.say("Sai, desgraça...")
	tw = _tw()
	tw.tween_property(wheel, "position:x", 1.45, 0.7)
	await tw.finished
	Sfx.play("metal", -10.0)
	wheel.reparent(intro)
	wrench.reparent(car)
	var ground := car.to_global(Vector3(1.55, 0, -2.75))
	ground.y = 0.12
	tw = _tw().set_parallel()
	tw.tween_property(wheel, "global_position", ground, 0.45)
	tw.tween_property(wheel, "rotation:z", wheel.rotation.z - PI / 2.0, 0.45)  # deita
	await tw.finished
	Sfx.play("baque", -6.0)

	# 4) Alguém andando atrás. Ele quase vira.
	_stalker_hold = true
	await _wait(0.8)
	var behind := player.global_position + player.global_basis.z * 8.0
	for k in 4:
		Sfx.play_at(Sfx.pick("passo"), behind, 2.0, 25.0)
		behind = behind.move_toward(player.global_position, 0.9)
		await _wait(0.7)
	await _wait(1.0)
	Game.say("...")
	# Começa a virar por cima do ombro direito (uns 110°)...
	var look_back := player.global_position + player.global_basis.x * 4.0 + player.global_basis.z * 1.5
	look_back.y = player.cam.global_position.y
	var face_wheel := car.to_global(Vector3(1.0, 0.4, -1.75))
	await _aim(look_back, 0.9)
	Game.say("Não olha. Termina isso.")
	await _aim(face_wheel, 0.35)  # ...e volta rápido para a roda
	_stalker_hold = false

	# 5) Estepe: vem do lado dele e entra no cubo.
	var spare := intro.make_wheel(Color(0.42, 0.42, 0.45), 1.0)
	car.add_child(spare)
	for i in 4:
		spare.get_node("porca%d" % i).free()  # as porcas são as do chão
	spare.position = Vector3(1.75, 0.2, -1.2)
	spare.rotation.z = -0.4
	tw = _tw().set_parallel()
	tw.tween_property(spare, "position", Vector3(1.4, 0.38, -1.75), 0.6)
	tw.tween_property(spare, "rotation:z", 0.0, 0.6)
	await tw.finished
	tw = _tw()
	tw.tween_property(spare, "position:x", 0.95, 0.6)
	await tw.finished
	Sfx.play("metal", -8.0)
	Sfx.play("baque", -14.0)
	await _wait(0.3)

	# 6) Porcas de volta, do chão para o cubo, e aperta.
	wrench.reparent(spare)
	for i in 4:
		var nut := nuts[i]
		var a := TAU * i / 4.0 + PI / 4.0
		nut.reparent(spare)
		nut.name = "porca%d" % i
		tw = _tw().set_parallel()
		tw.tween_property(nut, "position", Vector3(0.185, cos(a) * 0.08, sin(a) * 0.08), 0.45)
		tw.tween_property(nut, "rotation", Vector3(0, 0, PI / 2.0), 0.45)
		await tw.finished
		Sfx.play("porca", -10.0, 0.1)
		await _turn_nut(wrench, nut, 1.0, 0.145)
	wrench.queue_free()

	# 7) Abre a válvula do macaco: o carro desce e o macaco sai.
	await _aim(jack_spot + Vector3(0, 0.25, 0), 0.5)
	Sfx.play("macaco_desce", -4.0, 0.0)
	tw = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_method(_set_lift.bind(jack), lift, 0.0, 1.3)
	await tw.finished
	tw = _tw()
	tw.tween_property(jack, "global_position", car.to_global(Vector3(1.7, 0, -1.3)) * Vector3(1, 0, 1), 0.5)
	await tw.finished
	Sfx.play("pegar", -6.0)
	jack.queue_free()

	# Fim: o estepe vira a roda oficial do carro.
	intro.flat_wheel = spare
	_changing = false
	tire_done = true
	intro.fix_tire()
	intro.tension = false
	player.force_crouch = false
	player._pitch = player.head.rotation.x
	player.input_enabled = true
	Game.say("Pronto. Bora sair daqui.")
