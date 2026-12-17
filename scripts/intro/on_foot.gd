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


# --- cenário ------------------------------------------------------------------------------

## Atalho: caixa na âncora da borracharia.
func _b(pos: Vector3, size: Vector3, kind: String, collide := true, tint := Color.WHITE) -> MeshInstance3D:
	return intro.box(pos, size, kind, collide, 1, tint, _borr)


func _borracharia() -> void:
	# Coordenadas locais: x = distância lateral à direita da pista, -z = sentido da chácara.
	# Galpão aberto para a estrada (x de 7 a 15), escritório no canto (z de -5 a -1,5).
	_borr = intro._anchor(S_BORR)
	var gray := Color(0.75, 0.73, 0.7)
	_b(Vector3(11, 0.03, 0), Vector3(8.2, 0.06, 10.2), "pedra", false, gray)            # piso de cimento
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
	# Bancada com painel de ferramentas no fundo, compressor e um carro de mão.
	_b(Vector3(14.4, 0.45, 1.4), Vector3(0.9, 0.9, 2.4), "madeira")
	_b(Vector3(14.87, 1.7, 1.4), Vector3(0.04, 1.1, 2.4), "tabua_escura", false)
	for z in [0.6, 1.1, 1.9, 2.3]:  # silhuetas pintadas das ferramentas que sumiram
		_b(Vector3(14.84, 1.75, z), Vector3(0.01, 0.45, 0.07), "liso", false, Color(0.7, 0.7, 0.65))
	_b(Vector3(14.84, 1.55, 1.5), Vector3(0.01, 0.12, 0.5), "liso", false, Color(0.7, 0.7, 0.65))
	_b(Vector3(13.6, 0.45, -0.7), Vector3(0.8, 0.9, 0.5), "metal", true, Color(0.6, 0.15, 0.1))  # compressor
	# Chave de roda (cruz) em cima da bancada.
	var wrench := Node3D.new()
	_borr.add_child(wrench)
	wrench.position = Vector3(14.3, 0.93, 0.9)
	intro.box(Vector3.ZERO, Vector3(0.5, 0.03, 0.03), "metal", false, 1, Color(0.5, 0.5, 0.5), wrench)
	intro.box(Vector3.ZERO, Vector3(0.03, 0.03, 0.5), "metal", false, 1, Color(0.5, 0.5, 0.5), wrench)
	_item(wrench, Vector3(0.7, 0.4, 0.7), "Pegar chave de roda", "chave_roda",
		"Chave de roda. Uma já foi.\nO lugar do macaco no painel tá vazio... deve tá no escritório.")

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
			Sfx.play("metal", -10.0)
			Game.say("Trancada. Cadeado novo... numa borracharia largada?\nA chave deve tá por aqui.")
			return
		Sfx.play("clique", -4.0)
		Sfx.play("madeira", -14.0)
		var tw := create_tween().set_trans(Tween.TRANS_SINE)
		tw.tween_property(office_door, "rotation:y", 1.5, 1.2)
		door_it.queue_free())

	# Dentro do escritório: mesa, calendário, recorte de jornal e o macaco.
	_b(Vector3(13.6, 0.4, -3.9), Vector3(1.4, 0.8, 0.7), "madeira")
	_b(Vector3(13.6, 0.82, -3.9), Vector3(0.4, 0.04, 0.3), "liso", false, Color(0.8, 0.78, 0.7))  # papéis
	var cal := _b(Vector3(14.88, 1.7, -3.2), Vector3(0.02, 0.5, 0.35), "liso", false, Color(0.85, 0.82, 0.75))
	_note(cal, "Calendário", "Calendário de dezembro de 1987.\nNinguém arrancou uma folha em onze anos.")
	var paper := _b(Vector3(9.12, 1.55, -3.4), Vector3(0.02, 0.4, 0.3), "liso", false, Color(0.8, 0.77, 0.65))
	_note(paper, "Recorte de jornal", "\"TERCEIRO DESAPARECIDO NA ESTRADA DO SÃO BENTO.\nCaminhonete foi achada com o vidro do motorista quebrado.\"")
	var jack := Node3D.new()
	_borr.add_child(jack)
	jack.position = Vector3(12.2, 0, -4.3)
	intro.box(Vector3(0, 0.1, 0), Vector3(0.25, 0.2, 0.5), "metal", false, 1, Color(0.7, 0.2, 0.1), jack)
	intro.box(Vector3(0, 0.28, -0.1), Vector3(0.12, 0.18, 0.12), "metal", false, 1, Color(0.6, 0.6, 0.6), jack)
	_item(jack, Vector3(0.6, 0.6, 0.8), "Pegar macaco", "macaco", "Achei o macaco. Bora embora daqui.")

	# Fundos: casinha de cachorro com a corrente arrebentada; a chave num prego da parede.
	_b(Vector3(17.5, 0.45, 1.8), Vector3(1.0, 0.9, 1.2), "madeira")
	var roof := MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.size = Vector3(1.2, 0.5, 1.4)
	roof.mesh = pm
	roof.material_override = Tex.mat("madeira")
	_borr.add_child(roof)
	roof.position = Vector3(17.5, 1.15, 1.8)
	_b(Vector3(16.9, 0.45, 1.8), Vector3(0.05, 0.5, 0.4), "liso", false, Color(0.02, 0.02, 0.02))  # entrada escura
	for i in 6:  # corrente caída no chão
		_b(Vector3(16.6 - i * 0.12, 0.03, 2.4 + sin(i) * 0.08), Vector3(0.08, 0.03, 0.05), "metal", false)
	_b(Vector3(15.6, 0.05, 2.0), Vector3(0.5, 0.1, 0.3), "metal", false, Color(0.5, 0.5, 0.45))  # vasilha
	var key := Node3D.new()
	_borr.add_child(key)
	key.position = Vector3(15.14, 1.45, 2.7)
	intro.box(Vector3(0, 0, 0), Vector3(0.02, 0.1, 0.04), "metal", false, 1, Color(0.85, 0.7, 0.3), key)
	intro.box(Vector3(0, 0.07, 0), Vector3(0.02, 0.05, 0.06), "metal", false, 1, Color(0.85, 0.7, 0.3), key)
	_item(key, Vector3(0.3, 0.4, 0.4), "Pegar chave", "chave_cadeado", "Uma chave pendurada no prego...\nE cadê o cachorro?")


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
		Sfx.play("baque", -10.0)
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
	intro._amb.volume_db = move_toward(intro._amb.volume_db, -18.0 if inside_shed() else -6.0, delta * 20.0)
	var p := player.global_position
	# Barulho no mato quando ele já está longe do carro e ainda não chegou na borracharia.
	if events.has("objetivo") and not events.has("mato") and _s < _car_s - 45.0:
		events["mato"] = true
		var from := intro.road_point(_s - 6.0) + intro.road_right(_s - 6.0) * -12.0
		Sfx.play_at("madeira", from, -4.0, 30.0)
		await get_tree().create_timer(0.5).timeout
		for i in 4:
			Sfx.play_at("passo_forte", from + Vector3(i * 0.6, 0, 0), -6.0, 30.0)
			await get_tree().create_timer(0.35).timeout
		Game.say("...tem alguém aí?")
	# Volta com o macaco: um veado cruza a estrada na frente dele.
	if has.has("macaco") and not events.has("veado") and _s > S_BORR + 35.0:
		events["veado"] = true
		_deer_jump(_s + 6.5)
	_update_glimpse(delta, p)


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
	var lat_max := 23.0 if absf(_s - S_BORR) < 12.0 else 11.0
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
			# O Corpo-Seco parado na beira do mato, atrás da borracharia. Some quando
			# o jogador olha bem para ele (ou depois de alguns segundos).
			var c := intro.creature
			c.visible = true
			c.global_position = _borr.to_global(Vector3(25.0, 0, -2.0))
			var to_p := player.global_position - c.global_position
			c.rotation.y = atan2(-to_p.x, -to_p.z)
			_glimpse_t = 0.0
			_glimpse_seen = 0.0
		"macaco":
			# Pneus despencam no galpão, do outro lado da parede.
			Sfx.play_at("baque", _borr.to_global(Vector3(13.5, 1.0, 3.8)), 2.0, 25.0)
			Sfx.play_at("madeira", _borr.to_global(Vector3(13.5, 1.0, 3.8)), -6.0, 25.0)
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
	var to_c := (c.global_position + Vector3(0, 1.4, 0) - player.cam.global_position).normalized()
	var fwd := -player.cam.global_basis.z
	if fwd.dot(to_c) > 0.93:
		_glimpse_seen += delta
		if _glimpse_seen > 0.05 and not events.has("viu"):
			events["viu"] = true
			Sfx.play("susto", -10.0, 0.0)
	if _glimpse_seen > 0.6 or _glimpse_t > 6.0:
		c.visible = false
		c.global_position = Vector3(0, -100, 0)
		_glimpse_t = -1.0
		if events.has("viu"):
			Game.say("...tinha alguém ali. Tinha alguém ali!")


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
func _deer_jump(s: float) -> void:
	_deer_from = intro.road_point(s) + intro.road_right(s) * -9.0
	_deer_to = intro.road_point(s + 2.0) + intro.road_right(s + 2.0) * 11.0
	deer.visible = true
	deer.global_position = _deer_from
	var d := _deer_to - _deer_from
	deer.rotation.y = atan2(-d.x, -d.z)
	_deer_t = 0.0
	Sfx.play_at("madeira", _deer_from, 4.0, 30.0)
	Sfx.play("susto", -4.0, 0.0)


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
	if k >= 1.0:
		_deer_t = -1.0
		deer.visible = false
		Game.say("PORRA!\n...Um veado. Era só um veado.")


# --- troca do pneu ---------------------------------------------------------------------------

func _change_tire() -> void:
	player.input_enabled = false
	intro.tension = true
	var steps := [
		["Afrouxando os parafusos...", "metal"],
		["Levantando com o macaco...", "metal"],
		["", "passos"],
		["Tirando a roda...", "metal"],
		["Colocando o estepe...", "baque"],
		["Apertando...", "metal"],
	]
	for st in steps:
		if st[1] == "passos":
			# Passos no asfalto, atrás dele. Para quando ele para.
			var behind := player.global_position + player.global_basis.z * 6.0
			for i in 3:
				Sfx.play_at("passo", behind, 0.0, 20.0)
				await get_tree().create_timer(0.55).timeout
			Game.say("...")
			await get_tree().create_timer(1.5).timeout
			Game.say("Não olha. Termina isso.")
			await get_tree().create_timer(1.2).timeout
			continue
		Game.say(st[0])
		for i in 3:
			Sfx.play(st[1], -8.0)
			await get_tree().create_timer(0.45).timeout
		await get_tree().create_timer(0.4).timeout
	tire_done = true
	intro.fix_tire()
	intro.tension = false
	player.input_enabled = true
	Game.say("Pronto. Bora sair daqui.")
	_flat_wheel_it.queue_free()
