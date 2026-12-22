class_name SelfTest
## Teste automático de fluxo, sem gráficos: `godot --headless -- --selftest`.
## Roda a partida de verdade (física, IA, sinais) e imprime PASS/FAIL de cada etapa.

static var fails := 0


static func check(label: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + label)
	if not ok:
		fails += 1


static func wait(main: Node, seconds: float) -> void:
	await main.get_tree().create_timer(seconds).timeout


static func _find_it(root: Node, prompt: String) -> Interactable:
	for n in root.find_children("*", "Interactable", true, false):
		if (n as Interactable).prompt == prompt:
			return n
	return null


static func _item_near(root: Node, at: Vector3) -> bool:
	for n in root.find_children("*", "Interactable", true, false):
		if (n as Node3D).global_position.distance_to(at) < 0.6:
			return true
	return false


static func run(main: Node) -> void:
	await play(main)
	print("SELFTEST %s (%d falhas)" % ["OK" if fails == 0 else "FALHOU", fails])
	main.get_tree().quit(1 if fails > 0 else 0)


static func play(main: Node) -> void:
	for i in 5:
		await main.get_tree().process_frame
	check("menu tem cena 3D ao fundo", main.title_world != null and main.title_world.enemy != null)

	# Intro no carro: dirige (W), o bicho aparece, freia, [E] pega a câmera, ataque.
	main._start_game()
	check("história em tela preta (sem mundo 3D)", main.world == null and main.st == main.St.INTRO)
	main._close_card()
	await wait(main, 0.3)
	var it: RoadIntro = main.intro
	check("começa dirigindo", it != null and main.st == main.St.DRIVE)
	check("pausa antes da estrada (carro ainda não responde)", not it.input_enabled and main.fade.color.a > 0.9)
	var t0 := 0.0
	while not it.input_enabled and t0 < 15.0:
		await wait(main, 0.25)
		t0 += 0.25
	check("depois da pausa a imagem aparece e o carro responde", it.input_enabled and main.fade.color.a < 0.05)
	Input.action_press("frente")
	await wait(main, 1.5)
	check("W acelera o carro", it.speed > 2.0)
	check("a estrada tem curvas e o carro acompanha", absf(it.road_heading(560.0) - it.road_heading(0.0)) > 0.3
		and absf(it.car.rotation.y - it.road_heading(it.dist)) < 0.2)
	# Parada na casa da senhora: o carro encosta sozinho e a conversa começa.
	it.place_car(RoadIntro.S_WOMAN - 60.0)
	var t := 0.0
	while it.phase != RoadIntro.Phase.TALK and t < 15.0:
		await wait(main, 0.25)
		t += 0.25
	check("encosta na casa da senhora e começa a conversa", it.phase == RoadIntro.Phase.TALK and it.speed < 0.1
		and absf(it.dist - RoadIntro.S_WOMAN_STOP) < 0.5 and it.talk_index == 0)
	await wait(main, 0.4)  # E só adianta depois de 0,3 s de fala (evita pular sem querer)
	var ke := InputEventKey.new()
	ke.physical_keycode = KEY_E
	for i in RoadIntro.TALK_LINES.size():
		ke.pressed = true
		Input.parse_input_event(ke.duplicate())
		await wait(main, 0.1)
		ke.pressed = false
		Input.parse_input_event(ke.duplicate())
		await wait(main, 0.35)
	check("[E] passa as falas da conversa", it.talk_index >= RoadIntro.TALK_LINES.size())
	t = 0.0
	while it.phase != RoadIntro.Phase.DRIVE and t < 10.0:
		await wait(main, 0.25)
		t += 0.25
	check("ela entra em casa e a viagem continua", it.phase == RoadIntro.Phase.DRIVE and it.talked and not it.woman.visible)
	# Pneu furado e parte a pé (resumida: os itens são pegos direto pelas funções).
	it.place_car(RoadIntro.S_NAILS - 25.0)
	t = 0.0
	while not (it.phase == RoadIntro.Phase.FLAT and it._exit_ready) and t < 15.0:
		await wait(main, 0.25)
		t += 0.25
	check("tábua de pregos fura o pneu e o carro para", it.phase == RoadIntro.Phase.FLAT and it.speed < 0.05)
	Input.action_release("frente")
	ke.pressed = true
	Input.parse_input_event(ke.duplicate())
	await wait(main, 0.1)
	ke.pressed = false
	Input.parse_input_event(ke.duplicate())
	await wait(main, 0.5)
	var of: OnFootSection = it.on_foot
	check("[E] desce do carro (a pé, com chão)", it.phase == RoadIntro.Phase.ON_FOOT and of.player != null
		and of.player.is_on_floor())
	var pp := of.player.global_position
	Input.action_press("frente")
	await wait(main, 1.0)
	Input.action_release("frente")
	check("anda a pé", of.player.global_position.distance_to(pp) > 1.0)
	# Tenta fugir para o mato: o limite segura.
	of.player.global_position = it.road_point(of._s) + it.road_right(of._s) * -40.0
	await wait(main, 0.2)
	check("não some no mato", (of.player.global_position - it.road_point(of._s)).length() < 13.0)
	of.has["estepe"] = true
	of.has["chave_roda"] = true
	of.has["macaco"] = true
	of._change_tire()
	t = 0.0
	while not of.tire_done and t < 70.0:
		await wait(main, 0.25)
		t += 0.25
	check("troca o pneu", of.tire_done and it.flat_wheel.scale.y > 0.99)
	of._leave()
	await wait(main, 0.2)
	check("volta para o carro e segue", it.phase == RoadIntro.Phase.DRIVE and of.player == null and it.cam.current)
	Input.action_press("frente")
	it.place_car(RoadIntro.S_REVEAL - 28.0)  # pula o resto da viagem
	t = 0.0
	while it.phase != RoadIntro.Phase.WAIT_CAMERA and t < 10.0:
		await wait(main, 0.25)
		t += 0.25
	Input.action_release("frente")
	check("o bicho aparece e o carro para sozinho", it.phase == RoadIntro.Phase.WAIT_CAMERA and it.speed < 0.1 and it.creature.visible)
	var ek := InputEventKey.new()
	ek.physical_keycode = KEY_E
	ek.pressed = true
	Input.parse_input_event(ek)
	await wait(main, 0.2)
	check("[E] pega a câmera", it.phase == RoadIntro.Phase.LOOK_DOWN)
	t = 0.0
	while not (main.st == main.St.PLAYING and main.player) and t < 20.0:
		await wait(main, 0.25)
		t += 0.25
	check("acorda sem a câmera (REC desligado até pegar no barril)", not Game.recording and Game.gear_lost)
	var p: Player = main.player
	var e: CorpoSeco = main.enemy
	check("ataque → acorda no porão, noite 1", p != null and Game.captures == 1 and p.global_position.distance_to(main.cativeiros.spawns[0]) < 1.0)
	await wait(main, 2.0)
	check("ambiência de cativeiro tocando", main._aud.amb_cativeiro.volume_db > -20.0 and main._aud.amb_externo.volume_db < -40.0)

	check("acorda deitado (câmera torta, sem andar)", p.scripted_head and not p.input_enabled and absf(p.cam.rotation.z) > 0.2)
	t = 0.0
	while not p.input_enabled and t < 12.0:
		await wait(main, 0.25)
		t += 0.25
	check("levanta e volta a andar", p.input_enabled and not p.scripted_head and absf(p.cam.rotation.z) < 0.01)

	# 0) Mouse: evento real de movimento gira a câmera; tecla F liga a lanterna.
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await main.get_tree().process_frame
	var yaw0 := p.rotation.y
	var mm := InputEventMouseMotion.new()
	mm.relative = Vector2(200, 50)
	mm.screen_relative = mm.relative
	Input.parse_input_event(mm)
	check("sem pegar no barril, F não acende a lanterna", Game.gear_lost and not Game.has_item("lanterna"))
	Game.give_item("lanterna")
	var fk := InputEventKey.new()
	fk.physical_keycode = KEY_F
	fk.pressed = true
	Input.parse_input_event(fk)
	await wait(main, 0.2)
	check("mouse gira a câmera (modo do mouse: %d)" % Input.mouse_mode, absf(p.rotation.y - yaw0) > 0.1 and p.head.rotation.x < -0.01)
	check("tecla F liga a lanterna", p.flashlight.visible)
	p.flashlight.visible = false

	# 0b) Jaula do porão: a grade segura; o trinco abre com o mouse para cima.
	var latch: CageLatch = main.cativeiros.cage_latch
	p.velocity = Vector3.ZERO
	var R: Node3D = main.cativeiros.porao_root
	p.global_position = R.to_global(Vector3(-0.9, 0.1, 1.4))
	p.rotation.y = -PI / 2.0 + R.rotation.y  # de frente para a porta da jaula

	Input.action_press("frente")
	await wait(main, 1.0)
	Input.action_release("frente")
	check("a jaula segura o jogador (x local < -0.5)", R.to_local(p.global_position).x < -0.5)
	Input.action_press("atirar")  # segurando o botão (o clique que abre o zoom)
	latch.begin(p)
	check("trinco: entra no minijogo", latch.player == p and not p.input_enabled and latch.holding)
	for k in 80:
		var up := InputEventMouseMotion.new()
		up.relative = Vector2(0, -40)
		up.screen_relative = Vector2(0, -40)
		Input.parse_input_event(up)
		await main.get_tree().process_frame
		if latch.done:
			break
	Input.action_release("atirar")
	check("trinco: mouse para cima abre a porta", latch.done and p.input_enabled)
	await wait(main, 1.0)
	Input.action_press("frente")
	await wait(main, 1.2)
	Input.action_release("frente")
	check("sai da jaula pela porta", R.to_local(p.global_position).x > -0.4)

	# 0c) Fechadura: só com o grampo não abre; com grampo + chave de fenda, minijogo de 3 pinos.
	var cb: CaptivityBuilder = main.cativeiros
	Game.give_item("grampo")
	cb.porao_lock.use(p)
	check("fechadura: só grampo não abre", p.input_enabled)
	Game.give_item("chave_fenda")
	cb.porao_lock.use(p)
	await wait(main, 0.4)
	var lp: LockPick = null
	for c in main.get_tree().root.get_children():
		if c is CanvasLayer and c.get_child_count() > 0 and c.get_child(0) is LockPick:
			lp = c.get_child(0)
	check("fechadura: abre o minijogo", lp != null and not p.input_enabled)
	if lp:
		for k in 60:
			var mv := InputEventMouseMotion.new()
			var to_c: Vector2 = (lp._center() - lp.tool_pos)
			mv.screen_relative = to_c.normalized() * 30.0 / (lp.size.x / float(DisplayServer.window_get_size().x))
			mv.relative = mv.screen_relative
			Input.parse_input_event(mv)
			await main.get_tree().process_frame
			if lp.st != LockPick.St.ALIGN:
				break
		await wait(main, 0.6)
		check("fechadura: ferramentas encaixam", lp.st == LockPick.St.RING)
		for k in 3:
			# Chama direto: com o FPS baixo do teste o ponteiro andava para fora do verde
			# entre o quadro em que o posicionamos e o quadro em que o ESPAÇO chegava.
			lp.needle = lp.green_at
			lp._try_pin()
			await main.get_tree().process_frame
		check("fechadura: 3 pinos", lp.round_i == 3)
	await wait(main, 2.0)
	check("porta do porão abre", cb.porao_opened)
	# A porta pode ser fechada e reaberta (Interactable filho da dobradiça).
	var door_it: Interactable = null
	for _i in 40:  # a porta só vira interativa depois de terminar de abrir
		for ch in cb.porao_door.get_children():
			if ch is Interactable:
				door_it = ch
		if door_it:
			break
		await wait(main, 0.1)
	if door_it:
		door_it.use(p)
		await wait(main, 0.9)
		var closed_ok := absf(cb.porao_door.rotation.y) < 0.05 and not cb._porao_door_col.disabled
		door_it.use(p)
		await wait(main, 0.9)
		check("porta do porão fecha e reabre", closed_ok and cb._porao_door_col.disabled)
	else:
		check("porta do porão fecha e reabre", false)
	# Anda do quarto da jaula até a costura pela porta (sem teletransporte).
	p.global_position = R.to_global(Vector3(0, 0.1, -1.8))
	var out_dir := R.global_basis * Vector3(0, 0, -1)  # direção da porta
	p.rotation.y = atan2(-out_dir.x, -out_dir.z)
	Input.action_press("frente")
	await wait(main, 1.6)
	Input.action_release("frente")
	check("passa pela porta e entra na costura (x > -5.8, 2º andar)", p.global_position.x > -5.8 and p.global_position.y > 3.0)
	check("na casa: ambiência interna, não a do cativeiro", not main._in_captivity(p.global_position))

	# 1) Barulho: ele investiga.
	p.teleport(Vector3(0, 0.1, 44))
	e.reset_to(Vector3(20, 0.1, 20))
	await wait(main, 0.3)
	Game.emit_noise(Vector3(12, 0, 20), 15.0)
	await wait(main, 0.1)
	check("ouve barulho e investiga", e.state == CorpoSeco.S.INVESTIGATE)
	await wait(main, 2.0)
	check("anda até o barulho (x < 17)", e.global_position.x < 17.0)

	# 2) Tiro atordoa e aumenta agressividade.
	var aggr := Game.aggression
	e.stun()
	check("tiro atordoa", e.state == CorpoSeco.S.STUNNED)
	await wait(main, CorpoSeco.STUN_TIME + 0.3)
	check("levanta mais agressivo", Game.aggression == aggr + 1 and e.state == CorpoSeco.S.CHASE)

	# 3) Visão: parado na frente dele, a 10 m, sem lanterna.
	Game.aggression = 0
	p.teleport(Vector3(0, 0.1, 44))
	e.reset_to(Vector3(0, 0.1, 34))
	e.rotation.y = PI  # olhando para +Z (para o jogador)
	e._target = e.global_position
	e._vision_cd = 0.0  # checa a visão no próximo frame, antes de ele girar para a patrulha
	await main.get_tree().physics_frame
	await main.get_tree().physics_frame
	check("de longe: percebe e encara antes de gritar", e.state != CorpoSeco.S.CHASE and e.notice > 0.0)
	t = 0.0
	while e.state != CorpoSeco.S.CHASE and t < 2.0:
		await main.get_tree().physics_frame
		t += 1.0 / 60.0
	check("vê o jogador e caça", e.state == CorpoSeco.S.CHASE)
	check("na caçada corre um pouco menos que o jogador (%.2f)" % e._speed(), is_equal_approx(e._speed(), Player.RUN * CorpoSeco.CHASE_K))
	t = 0.0
	while Game.hp == Game.MAX_HP and t < 10.0:
		await wait(main, 0.1)
		t += 0.1
	check("1º golpe machuca mas não derruba", Game.hp == Game.MAX_HP - 1 and Game.captures == 1 and main.st == main.St.PLAYING)

	# 4) Captura → cativeiro 2 (chiqueiro).
	t = 0.0
	while main.st != main.St.PLAYING or Game.captures == 1:
		await wait(main, 0.25)
		t += 0.25
		if t > 15.0:
			break
	check("é capturado (capturas = 2)", Game.captures == 2)
	check("a segunda noite é a NOITE 2 (antes pulava para a 3)", Game.night() == 2)
	check("acorda no chiqueiro", p.global_position.distance_to(main.cativeiros.spawns[1]) < 1.0)

	# 5) Fuga do chiqueiro com o pé de cabra.
	var tabuas: Interactable = null
	for c in main.cativeiros.get_children():
		if c is Interactable and c.prompt == "Tábuas pregadas":
			tabuas = c
	check("tábuas do chiqueiro existem", tabuas != null)
	tabuas.use(p)
	check("sem pé de cabra não abre", p.global_position.distance_to(main.cativeiros.spawns[1]) < 1.0)
	Game.give_item("pe_de_cabra")
	tabuas.use(p)
	check("pé de cabra só funciona na mão", p.global_position.distance_to(main.cativeiros.spawns[1]) < 1.0)
	Game.hold("pe_de_cabra")
	tabuas.use(p)
	await wait(main, 2.0)
	check("escapa do quartinho para o corredor de cima", p.global_position.distance_to(CaptivityBuilder.DATA[1].volta) < 1.5)
	p.teleport(Vector3(0, 0.1, 30))  # lá fora
	await wait(main, 2.5)
	check("ambiência externa tocando", main._aud.amb_externo.volume_db > -20.0)
	p.teleport(Vector3(4, 0.1, -15))  # sala de jantar
	# (O grito dele abaixa todo o resto em 18 dB, e investigando ele grita de novo a cada
	# ~5 s: congela e espera não ter grito tocando.)
	var was_frozen := e.frozen
	e.frozen = true
	if is_instance_valid(e._scream):
		e._scream.stop()
	await wait(main, 2.5)
	check("ambiência interna na casa", main._aud.amb_interno.volume_db > -20.0 and main._aud.amb_externo.volume_db < -30.0)
	e.frozen = was_frozen
	check("Corpo-Seco volta a patrulhar", e.state in [CorpoSeco.S.PATROL, CorpoSeco.S.INVESTIGATE, CorpoSeco.S.SEARCH, CorpoSeco.S.ROOM, CorpoSeco.S.TASK])

	# 6) Esconderijo: se ele não viu entrar, não acha.
	var spot: HideSpot = null
	for c in main.sitio.find_children("*", "HideSpot", true, false):
		if (c as HideSpot).prompt.contains("guarda"):
			spot = c
			break
	p.last_seen_by_enemy = -100000
	spot.use(p)
	check("entra no esconderijo", p.hidden_in == spot and not spot.seen_entering)
	e.reset_to(spot.global_position + Vector3(2, 0, 0))
	await wait(main, 1.0)
	check("escondido não é visto", e.state != CorpoSeco.S.CHASE and main.st == main.St.PLAYING)
	spot.exit(p)

	# 6a) Golpe não atravessa parede: jogador na sala, ele no hall, parede x = -3 no meio.
	e.frozen = true
	p.teleport(Vector3(-3.6, 0.1, -13.0))
	e.reset_to(Vector3(-2.4, 0.1, -13.0))
	await wait(main, 0.2)
	check("golpe não atravessa a parede", not e._reach_clear())
	e.global_position = Vector3(-4.6, 0.1, -13.0)
	await wait(main, 0.2)
	check("golpe acerta sem parede no meio", e._reach_clear())
	e.frozen = false
	# Visto há 1 s não conta como "viu entrar" no esconderijo.
	p.last_seen_by_enemy = Time.get_ticks_msec() - 1000
	spot.use(p)
	check("visto há 1 s: não viu entrar", not spot.seen_entering)
	spot.exit(p)

	# 6b) Navmesh: da sala (térreo) até o quarto do casal (2º andar), subindo a escada.
	p.teleport(Vector3(40, 0.1, 40))
	e.reset_to(Vector3(-7.5, 0.1, -15.0))
	var goal := Vector3(-7.5, Casarao.F2, -20.5)
	Game.emit_noise(goal, 40.0)
	t = 0.0
	while e.global_position.distance_to(goal) > 1.6 and t < 30.0:
		await wait(main, 0.25)
		t += 0.25
	check("sobe a escada até o quarto do casal (%.1f s)" % t, t < 30.0 and e.global_position.y > 3.0)
	# Preso na casa: sem caminho para fora até abrir uma saída.
	var map: RID = main.world.get_world_3d().navigation_map
	var outside := Vector3(0, 0, -6)
	var path: PackedVector3Array = NavigationServer3D.map_get_path(map, Vector3(0, 0.1, -15), outside, true)
	check("Corpo-Seco preso na casa (sem caminho para fora)", path.is_empty() or path[path.size() - 1].distance_to(outside) > 2.0)
	var front: Interactable = null
	for c in main.sitio.casa.get_children():
		if c is Interactable and c.prompt == "Porta da frente":
			front = c
	front.use(p)
	check("porta da frente trancada sem a chave", not Game.house_open)
	Game.give_item("chave_porta")
	Game.hold("chave_porta")
	front.use(p)
	await wait(main, 0.5)
	path = NavigationServer3D.map_get_path(map, Vector3(0, 0.1, -15), outside, true)
	check("com a chave abre e ele pode sair", Game.house_open and path.size() > 0 and path[path.size() - 1].distance_to(outside) < 1.0
		and main.sitio.patrol_points.size() > main.sitio.casa.patrol_points.size())

	# 6c) Dutos: entra agachado pela boca do quartinho debaixo da escada; ele nunca entra (rodada 16).
	var casa: Casarao = main.sitio.casa
	# A avó grita quando te vê e chama o Corpo-Seco: o teste usa o quarto dela como lugar
	# "fora do caminho". Ela tem teste próprio no --bugtest.
	casa.oeste.avo.set_physics_process(false)
	var vt: Dictionary = casa.vents[0]
	p.teleport(Vector3(-1.75, 0.1, -26.5), 0.0)  # quartinho, de frente para a boca (-Z)
	e.reset_to(Vector3(9.0, 0.1, -15.0))         # longe, na sala de jantar
	Input.action_press("agachar")
	await wait(main, 0.6)
	Input.action_press("frente")
	await wait(main, 2.2)
	Input.action_release("frente")
	check("entra no duto agachado", p.in_vent == vt)
	e.reset_to(Vector3(-4.5, 0.1, -22.0))  # lavanderia, atrás da parede do quartinho
	e.rotation.y = PI
	e._last_seen_t = -100.0
	e._last_seen_out_t = -100.0
	e._last_seen_pos = Vector3(0, 0.1, -15.0)  # perdeu você lá no hall
	e._set_state(CorpoSeco.S.CHASE)
	await wait(main, 3.0)
	check("não viu entrar: não entra no duto", e.state != CorpoSeco.S.VENT and not e._crawling)
	# Rodada 16: mesmo vendo entrar, bem de perto, ele NUNCA entra no duto.
	var hp0 := Game.hp
	p.teleport(Vector3(-1.75, 0.1, (vt.a as Vector3).z), PI)  # logo depois da boca
	await wait(main, 0.3)
	e.reset_to(Vector3(-1.75, 0.1, -26.6))
	e.rotation.y = 0.0
	e._last_seen_t = e._time
	e._last_seen_out_t = e._time  # "viu entrar"
	e._last_seen_pos = Vector3(-1.75, 0.1, -27.0)
	e._set_state(CorpoSeco.S.CHASE)
	t = 0.0
	while t < 6.0:
		await wait(main, 0.2)
		t += 0.2
	check("viu entrar e mesmo assim não entra no duto", not e._crawling and e.state != CorpoSeco.S.VENT and Game.hp == hp0 and e.global_position.z > Casarao.Z0 - 0.2)
	Input.action_release("agachar")
	e.reset_to(Vector3(9.0, 0.1, -15.0))
	Game.hp = Game.MAX_HP
	await wait(main, 0.5)

	# 6a) Casa nova: porão alcançável pela escada da ala; puzzles boneca → cristaleira,
	# cofre de 3 números e tampa do poço entre os dutos (só com a chave de fenda).
	path = NavigationServer3D.map_get_path(map, Vector3(0, 0.1, -15), Vector3(11.0, CasaraoAla.BF + 0.1, -25.0), true)
	check("porão alcançável pela escada da ala (navmesh)", path.size() > 0 and path[path.size() - 1].distance_to(Vector3(11.0, CasaraoAla.BF, -25.0)) < 1.0)
	# Quartinho debaixo da escada (porta baixa na lavanderia): dá para entrar andando
	# depois de abrir a porta (fechada ela bloqueia).
	var qdoor: Door = null
	for d in casa.doors:
		if d.global_position.distance_to(Vector3(Casarao.STAIR_X0, 0, -27)) < 0.3:
			qdoor = d
	if qdoor != null and qdoor.is_open:
		# (No teste do duto ele foi até a boca do quartinho e deixou a porta aberta.)
		qdoor.toggle(Vector3(-4.3, 0, -27.0), false)
		await wait(main, 1.0)
	check("quartinho tem porta (fechada)", qdoor != null and not qdoor.is_open)
	p.teleport(Vector3(-4.3, 0.1, -27.0))
	p.rotation.y = -PI / 2.0
	Input.action_press("frente")
	await wait(main, 1.0)
	Input.action_release("frente")
	check("porta fechada bloqueia o jogador", p.global_position.x < -3.2)
	qdoor.toggle(p.global_position, false)
	await wait(main, 1.0)
	p.teleport(Vector3(-4.3, 0.1, -27.0))
	p.rotation.y = -PI / 2.0
	Input.action_press("frente")
	await wait(main, 1.5)
	Input.action_release("frente")
	check("entra no quartinho debaixo da escada (x=%.2f)" % p.global_position.x, p.global_position.x > -2.3)
	var marks := casa.ala.find_children("*", "Label3D", true, false)
	var digits := marks.filter(func(l): return (l as Label3D).text.is_valid_int())
	check("4 números do cofre pintados nas paredes, 2 com a posição", digits.size() == 4 and marks.size() == 6 and casa.ala.code.size() == 4)
	Game.items.clear()
	var doll := _find_it(casa, "Boneca")
	doll.use(p)
	check("boneca sem tesoura: nada", not Game.has_item("chave_pequena"))
	Game.give_item("tesoura")
	doll.use(p)
	check("tesoura só no inventário não abre a boneca", not Game.has_item("chave_pequena"))
	Game.hold("tesoura")
	doll.use(p)
	check("tesoura abre a boneca: chave pequena", Game.has_item("chave_pequena") and not Game.has_item("tesoura"))
	Game.hold("chave_pequena")
	_find_it(casa, "Cristaleira trancada").use(p)
	await wait(main, 0.2)
	check("cristaleira abre e o pé de cabra aparece", not Game.has_item("chave_pequena") and _item_near(main.sitio, casa.cristaleira_spot))
	var safe_it := _find_it(casa.ala, "Cofre")
	safe_it.use(p)
	await wait(main, 0.1)
	var cls := main.get_tree().root.find_children("*", "CodeLock", true, false)
	check("cofre abre o segredo", cls.size() == 1)
	if cls.size() == 1:
		var cl: CodeLock = cls[0]
		cl.digits = casa.ala.code.duplicate()
		cl.digits[0] = posmod(casa.ala.code[0] + 1, 10)
		cl._check()
		check("número errado não abre", not casa.ala.safe_opened)
		cl.digits = casa.ala.code.duplicate()
		cl._check()
		await wait(main, 1.0)
	check("número certo abre o cofre: chave da porta dentro", casa.ala.safe_opened and p.input_enabled
		and main.sitio.find_children("*", "Interactable", true, false).any(func(n): return n.prompt == "Pegar chave da porta da frente"))
	var hatch := _find_it(casa, "Tampa parafusada")
	hatch.use(p)
	await wait(main, 0.3)
	check("tampa do poço não abre sem chave de fenda", not casa.hatch_open)
	Game.give_item("chave_fenda")
	Game.hold("chave_fenda")
	hatch.use(p)
	await wait(main, 6.0)  # rodada 20: animação da chave de fenda (4 parafusos)
	check("chave de fenda solta a tampa do poço", casa.hatch_open and p.input_enabled)
	# Quarto pregado sem boca de duto (rodada 13): só se entra arrancando as tábuas.
	var pregado_vent := false
	for v in casa.vents:
		for g in v.grates:
			if CorpoSeco.PREGADO.has_point(Vector2(g.room.x, g.room.z)) and g.room.y > 2.5:
				pregado_vent = true
	check("quarto pregado não tem mais boca de duto", not pregado_vent)
	# Corpo-Seco sobe e desce a escada do porão sem travar (cabeça batia na verga).
	for leg in [[Vector3(15.5, CasaraoAla.BF + 0.1, -25.0), Vector3(13.0, 0.1, -19.0)],
			[Vector3(13.0, 0.1, -19.0), Vector3(11.0, CasaraoAla.BF + 0.1, -25.0)]]:
		e.reset_to(leg[0])
		e._target = leg[1]
		e._set_state(CorpoSeco.S.INVESTIGATE)
		e._target = leg[1]
		var t2 := 0.0
		while e.state == CorpoSeco.S.INVESTIGATE and t2 < 15.0:
			await wait(main, 0.25)
			t2 += 0.25
		check("escada do porão: %s (%.1f s)" % ["sobe" if leg[1].y > -1.0 else "desce", t2],
			t2 < 15.0 and absf(e.global_position.y - leg[1].y) < 0.6)
	Game.items.clear()
	await _rodada12(main, p, e, casa)
	await _rodada13(main, p, e, casa)
	await _rodada16(main, p, e, casa)
	await _rodada19(main, p, e, casa)
	await rodada21(main, p, e, casa)

	# 6b) Inventário: 3 itens nas mãos; largar não faz barulho e dá para pegar de volta.
	Game.items.clear()
	Game.give_item("lanterna")  # equipamento não conta
	for id in ["corda", "pe_de_cabra", "chave_ferrugem"]:
		Game.give_item(id)
	check("4º item recusado (mãos cheias)", not Game.give_item("alicate") and Game.carried().size() == 3)
	var noises := [0]
	var cnt := func(_p, _r): noises[0] += 1
	Game.noise_emitted.connect(cnt)
	main._drop_item("corda")
	Game.noise_emitted.disconnect(cnt)
	var dropped: Interactable = null
	for c in main.world.get_children():
		if c is Interactable and c.prompt == "Pegar corda":
			dropped = c
	check("largar item: sem barulho e fica no chão", noises[0] == 0 and dropped != null and not Game.has_item("corda"))
	if dropped:
		dropped.use(p)
	check("pega o item largado de volta", Game.has_item("corda"))
	Game.items.clear()

	# 7) Porteira e fuga de caminhonete.
	e.stop()
	var truck: Interactable = null
	var chain: Interactable = null
	for c in main.sitio.get_children():
		if c is Interactable:
			if c.prompt == "Caminhonete": truck = c
			if c.prompt == "Corrente": chain = c
	truck.use(p)
	check("sem itens a caminhonete não liga", main.st == main.St.PLAYING)
	Game.give_item("alicate")
	Game.hold("alicate")
	chain.use(p)
	await wait(main, 2.0)  # animação do alicate
	check("alicate corta a corrente", Game.gate_open)
	Game.give_item("chave_caminhonete")
	Game.give_item("galao")
	Game.hold("galao")
	truck.use(p)
	check("galão na mão: enche o tanque", main.sitio.fueled and not Game.has_item("galao"))
	Game.hold("chave_caminhonete")
	truck.use(p)
	check("com tudo, foge (vitória)", main.st == main.St.WIN)

	# 8) Game over na 5ª captura.
	await wait(main, 3.0)
	Game.captures = 1
	main._begin_night()
	p = main.player
	e = main.enemy
	Game.captures = 4
	p.teleport(Vector3(0, 0.1, 44))
	e.reset_to(Vector3(0, 0.1, 42.8))
	e.rotation.y = PI
	await wait(main, 9.0)
	check("5ª captura = game over", main.st == main.St.INTRO and Game.captures == 5)

	await UiShots.check_ui(main)
	await SaveTest.check(main)


static func _pickup_near(root: Node, at: Vector3, r := 0.8) -> Interactable:
	for n in root.find_children("*", "Interactable", true, false):
		var it := n as Interactable
		if it.prompt.begins_with("Pegar") and it.global_position.distance_to(at) < r:
			return it
	return null


## Devolve `want` se algum esconderijo com esse prefixo guarda esse item (as outras gavetas
## podem ter munição ou bandagem).
static func _stash_model(casa: Casarao, prefix: String, want := "") -> String:
	for k in casa.stashes.keys():
		if String(k).begins_with(prefix) and casa.stashes[k].get("model", "") == want:
			return want
	return ""


## Rodada 12: cadeia de itens, gavetas, armário, geladeira, forno, corrente, cachorro,
## quadro de luz, fio da adega, sótão, frestas do duto, rotina do Corpo-Seco.
static func _rodada12(main: Node, p: Player, e: CorpoSeco, casa: Casarao) -> void:
	var ex := casa.extras
	e.frozen = true
	# Começo: só linha (gaveta da costura) e tesoura (gaveta da cômoda do casal).
	check("linha numa gaveta da costura", _stash_model(casa, "comoda_costura_", "linha") == "linha")
	check("tesoura numa gaveta da cômoda do casal", _stash_model(casa, "comoda_casal_", "tesoura") == "tesoura")
	check("chave do armário no ralo; chave de fenda no armário trancado",
		casa.stashes["ralo_cima"].model == "chave_armario" and casa.stashes["armario_casal"].model == "chave_fenda")
	check("alicate no sótão", _pickup_near(main.sitio, ex.attic_spot) != null)
	# Gaveta de verdade: clica, ela abre e a linha aparece dentro; pega.
	Game.items.clear()
	var drawer: Interactable = null
	for n in casa.find_children("*", "Interactable", true, false):
		var st_name := String(n.get_meta("stash", ""))
		if st_name.begins_with("comoda_costura_") and casa.stashes[st_name].model == "linha":
			drawer = n
	drawer.use(p)
	await wait(main, 0.6)
	var lp := _pickup_near(drawer.get_parent(), drawer.global_position, 0.8)
	check("gaveta abre e mostra a linha", lp != null)
	if lp:
		lp.use(p)
	check("pega a linha da gaveta", Game.has_item("linha"))
	drawer.use(p)
	# Armário trancado do casal: sem a chave nada; com a chave NA MÃO abre e mostra a chave de fenda.
	Game.items.clear()
	var cab := _find_it(casa, "Armário trancado")
	cab.use(p)
	check("armário trancado sem chave", is_instance_valid(cab) and not cab.is_queued_for_deletion())
	Game.give_item("chave_armario")
	Game.hold("chave_armario")
	cab.use(p)
	await wait(main, 0.8)
	var cf := _pickup_near(ex, Vector3(-5.0, Casarao.F2 + 0.2, -18.3), 0.8)
	check("chave do armário abre: chave de fenda lá dentro", cf != null and not Game.has_item("chave_armario"))
	if cf:
		cf.use(p)
	check("pega a chave de fenda", Game.has_item("chave_fenda"))
	# Geladeira: 2 pedaços de carne.
	Game.items.clear()
	var fridge: Interactable = null
	for n in ex.find_children("*", "Interactable", true, false):
		if n.get_meta("kind", "") == "geladeira":
			fridge = n
	fridge.use(p)
	await wait(main, 0.7)
	var meats := []
	for n in ex.find_children("*", "Interactable", true, false):
		if n.prompt == "Pegar pedaço de carne" and n.global_position.distance_to(Vector3(9.0, 0.6, -27.5)) < 1.0:
			meats.append(n)
	check("geladeira tem 2 pedaços de carne", meats.size() == 2)
	# Forno: o que estiver lá aparece na fornalha.
	if casa.stashes["forno"].get("model", "") == "":
		main.sitio._place("forno", "municao", "Caixa de balas", func(): Game.add_ammo(1))
	var oven: Interactable = null
	for n in casa.find_children("*", "Interactable", true, false):
		if n.get_meta("kind", "") == "forno":
			oven = n
	oven.use(p)
	await wait(main, 0.5)
	check("forno abre e mostra o item", _pickup_near(casa, oven.global_position, 0.7) != null)
	# Corrente da escada do porão: só o alicate na mão corta.
	var chain_it := _find_it(casa, "Corrente com cadeado")
	chain_it.use(p)
	check("corrente segura a porta do porão sem alicate", ex.chain_door.locked_by != "")
	Game.items.clear()
	Game.give_item("alicate")
	Game.hold("alicate")
	chain_it.use(p)
	await wait(main, 2.0)  # animação do alicate
	check("alicate corta a corrente do porão", ex.chain_door.locked_by == "" and Game.has_item("alicate"))
	# Cachorro: late quando vê o jogador (alto, chama o Corpo-Seco); com carne, come e fica quieto.
	e.reset_to(Vector3(5.0, CasaraoAla.BF + 0.1, -19.0))
	e.frozen = false
	p.teleport(Vector3(15.5, CasaraoAla.BF + 0.1, -23.0), 0.0)
	Game.alarm_until_ms = 0
	await wait(main, 2.0)
	check("cachorro late quando vê o jogador (música de perseguição)", Time.get_ticks_msec() < Game.alarm_until_ms)
	check("latido chama o Corpo-Seco", e.state in [CorpoSeco.S.INVESTIGATE, CorpoSeco.S.SEARCH, CorpoSeco.S.CHASE])
	e.frozen = true
	Game.items.clear()
	Game.give_item("carne")
	Game.hold("carne")
	_find_it(ex, "Cachorro").use(p)
	check("carne na mão: o cachorro come", ex.dog_eat_t > 100.0 and not Game.has_item("carne"))
	await wait(main, 3.5)
	check("comendo, ele não late", Time.get_ticks_msec() > Game.alarm_until_ms)
	ex.dog_eat_t = 0.0
	# Quadro de luz: tampa parafusada → chave de fenda; desligar apaga a casa, desarma o fio
	# da adega e chama o Corpo-Seco.
	check("porta da adega com fio (trancada com energia)", ex.adega_door.locked_by != "")
	var fuse := _find_it(ex, "Quadro de luz")
	Game.items.clear()
	fuse.use(p)
	await wait(main, 0.3)
	check("quadro de luz sem chave de fenda: tampa fica", ex.power and fuse.get_prompt().begins_with("Quadro"))
	Game.give_item("chave_fenda")
	Game.hold("chave_fenda")
	fuse.use(p)
	await wait(main, 6.0)
	check("chave de fenda tira a tampa do quadro", fuse.get_prompt() == "Desligar a energia" and p.input_enabled)
	e.reset_to(Vector3(-7.5, 0.1, -15.0))
	e.frozen = false
	fuse.use(p)
	await wait(main, 0.3)
	var lit := 0
	for kit in [casa, casa.ala]:
		for b in kit._bulbs:
			if b.light_energy > 0.01:
				lit += 1
	check("energia desligada: lâmpadas apagadas", not ex.power and lit == 0)
	check("sem energia a porta da adega abre", ex.adega_door.locked_by == "")
	check("Corpo-Seco vem ver o quadro", e.state == CorpoSeco.S.INVESTIGATE and e._target.distance_to(ex.fuse_at) < 0.5)
	fuse.use(p)
	await wait(main, 0.2)
	check("religar acende de novo e o fio volta", ex.power and ex.adega_door.locked_by != "")
	e.frozen = true
	# Frestas do duto de baixo: dá para ver o cômodo de dentro do duto.
	var space := p.get_world_3d().direct_space_state
	var seen := 0
	for x in CasaraoExtras.PEEK_T:
		var q := PhysicsRayQueryParameters3D.create(Vector3(x, 0.8, -28.6), Vector3(x, 0.8, -26.5), 1)
		if space.intersect_ray(q).is_empty():
			seen += 1
	check("frestas: do duto se vê o cômodo (%d/%d)" % [seen, CasaraoExtras.PEEK_T.size()], seen == CasaraoExtras.PEEK_T.size())
	# Sótão: grade pregada (pé de cabra), escada de corda sobe e desce.
	var hc := CasaraoExtras.ATTIC_HATCH.get_center()
	p.teleport(Vector3(hc.x, Casarao.F2 + 0.1, hc.y - 0.6))
	var grate := _find_it(ex, "Grade pregada no teto")
	Game.items.clear()
	grate.use(p)
	check("grade do sótão não sai sem pé de cabra", not ex.attic_open)
	Game.give_item("pe_de_cabra")
	Game.hold("pe_de_cabra")
	grate.use(p)
	await wait(main, 3.0)  # animação do pé de cabra
	check("pé de cabra arranca a grade do sótão", ex.attic_open)
	_find_it(ex, "Subir para o sótão").use(p)
	await wait(main, 2.6)
	check("sobe para o sótão (y=%.2f)" % p.global_position.y, p.global_position.y > CasaraoExtras.ATTIC_Y - 0.2 and p.input_enabled)
	await wait(main, 1.0)
	check("fica de pé no assoalho do sótão (y=%.2f)" % p.global_position.y, absf(p.global_position.y - CasaraoExtras.ATTIC_Y) < 0.15)
	_find_it(ex, "Descer").use(p)
	await wait(main, 2.6)
	check("desce do sótão (y=%.2f)" % p.global_position.y, absf(p.global_position.y - Casarao.F2) < 0.3 and p.input_enabled)
	# Rotina: vasculha um cômodo ~15 s e depois de 4-6 cômodos faz uma tarefa de 2-3 min.
	p.teleport(Vector3(18.0, 0.1, -26.0))
	e.reset_to(Vector3(-9.0, 0.1, -24.0))
	e.frozen = false
	e._start_room()
	var tr := 0.0
	while e.state == CorpoSeco.S.ROOM and tr < 25.0:
		await wait(main, 0.5)
		tr += 0.5
	check("vasculha o cômodo ~15 s (%.1f s)" % tr, tr >= 14.0 and tr <= 16.5)
	e._rooms_done = 99
	e._start_room()
	e._room_t = 0.1
	await wait(main, 0.4)
	check("depois de vários cômodos faz uma tarefa de 2-3 min", e.state == CorpoSeco.S.TASK and e._task_t > 110.0 and e._task_t <= 180.0)
	Game.emit_noise(e.global_position + Vector3(3, 0, 0), 10.0)
	await wait(main, 0.2)
	check("barulho interrompe a tarefa", e.state == CorpoSeco.S.INVESTIGATE)
	e.frozen = true
	Game.items.clear()


## Rodada 13: bilhetes, bandagens, 4 golpes, grito ao ouvir, buses de áudio, breu em casa.
static func _rodada13(main: Node, p: Player, e: CorpoSeco, casa: Casarao) -> void:
	var notes := casa.extras.find_children("*", "Interactable", true, false).filter(func(n): return n.prompt == "Ler bilhete")
	check("4 cartas do sobrevivente + bilhete do cadeado (%d)" % notes.size(), notes.size() == 5)
	check("uma carta fala do sótão e do pé de cabra", CasaraoExtras.NOTES.any(func(nd): return "sótão" in nd[0] and "pé de cabra" in nd[0]))
	p.teleport(Vector3(7.0, 0.1, -23.0))
	notes[0].use(p)
	check("ler o bilhete mostra a folha", main.note_view.visible and not p.input_enabled)
	main._close_note()
	check("fecha o bilhete e volta a andar", not main.note_view.visible and p.input_enabled)
	check("aguenta 4 golpes por noite", Game.MAX_HP == 4)
	# Bandagem: com a vida cheia fica no lugar; machucado, cura 1.
	var band := ""
	for k in casa.stashes.keys():
		if casa.stashes[k].get("model", "") == "bandagem" and (casa.stashes[k].give as Callable).is_valid():
			band = k
	check("bandagens escondidas pela casa", band != "")
	if band != "":
		Game.items.clear()
		var give: Callable = casa.stashes[band].give
		check("bandagem vai para o inventário", give.call() != false and Game.has_item("bandagem"))
		Game.hold("bandagem")
		Game.hp = Game.MAX_HP
		p._use_bandage()
		check("vida cheia: não gasta a bandagem", Game.has_item("bandagem") and Game.hp == Game.MAX_HP)
		Game.hp = 2
		p._use_bandage()
		check("usar a bandagem cura 1 golpe", not Game.has_item("bandagem") and Game.hp == 3)
		Game.hp = Game.MAX_HP
		Game.items.clear()
	var free0: int = main.sitio._free_stashes.size()
	main.sitio.add_bandage()
	check("noite nova esconde mais uma bandagem", main.sitio._free_stashes.size() < free0 or free0 == 0)
	# Barulho comum: vai ver em silêncio. Barulho alto (tiro/latido): grita e vem correndo.
	e.reset_to(Vector3(-9.0, 0.1, -15.0))
	e.frozen = false
	if is_instance_valid(e._scream):
		e._scream.stop()
	await wait(main, 0.3)
	Game.emit_noise(e.global_position + Vector3(4, 0, 0), 12.0)
	await wait(main, 0.2)
	check("barulho comum: vai ver sem gritar", e.state == CorpoSeco.S.INVESTIGATE
		and not (is_instance_valid(e._scream) and e._scream.playing))
	e.reset_to(Vector3(-9.0, 0.1, -15.0))
	e._hear_cd = 0.0
	await wait(main, 0.3)
	Game.emit_noise(e.global_position + Vector3(4, 0, 0), 60.0)
	await wait(main, 0.2)
	check("tiro: grita (alto) e corre", e.state == CorpoSeco.S.INVESTIGATE and is_instance_valid(e._scream) and e._scream.playing
		and e._scream.bus == &"Grito")
	# Rodada 14: revólver segurado como item; tiro no cachorro.
	e.frozen = true
	Game.give_item("revolver")
	Game.hold("revolver")
	await wait(main, 0.1)
	check("revólver na mão = arma sacada", p.gun_out and p.gun_model.visible)
	Game.hold("")
	await wait(main, 0.1)
	check("guardou o revólver", not p.gun_out)
	var ex2: CasaraoExtras = main.sitio.casa.extras
	var ag: int = Game.aggression
	ex2.shoot_dog()
	check("tiro no cachorro: deitado e Corpo-Seco mais irritado", ex2.dog_shot and Game.aggression == ag + 1)
	e.frozen = true
	check("resto do jogo no bus Mundo (-9 dB)", AudioServer.get_bus_index("Mundo") != -1
		and AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Mundo")) < -5.0)
	# Breu dentro de casa: sem luz ambiente e sem lua depois de uns segundos lá dentro.
	p.teleport(Vector3(0.0, 0.1, -15.0))
	await wait(main, 1.2)
	check("dentro de casa é breu (sem ambiente/lua)", main.world_env.ambient_light_energy < 0.01 and main.world_moon.light_energy < 0.01)


## Rodada 16: ala oeste com fechaduras (grampo quebra), duto U com grade parafusada,
## quarto lacrado só pelo duto, exaustor (só para sem energia) e galeria.
static func _rodada16(main: Node, p: Player, e: CorpoSeco, casa: Casarao) -> void:
	e.frozen = true
	e.reset_to(Vector3(9.0, 0.1, -15.0))
	var F := Casarao.F2
	var map: RID = p.get_world_3d().navigation_map
	for dst in [Vector3(-18.0, 0.1, -19.0), Vector3(-18.0, 0.1, -25.0), Vector3(-18.0, F + 0.1, -25.0), Vector3(-18.0, F + 0.1, -19.0)]:
		var path := NavigationServer3D.map_get_path(map, Vector3(0, 0.1, -19.0), dst, true)
		check("ala oeste alcançável (navmesh) até %s" % str(dst), path.size() > 0 and path[path.size() - 1].distance_to(dst) < 1.0)
	check("3 portas trancadas de fechadura", casa.oeste.locked.size() == 3 and casa.oeste.locked.all(func(d): return d.pick_lock and d.locked_by != ""))
	var grampos: int = main.sitio.find_children("*", "Interactable", true, false).filter(func(n): return n.prompt == "Pegar grampo de cabelo").size()
	var stash_g: int = casa.stashes.keys().filter(func(k): return casa.stashes[k].get("model", "") == "grampo").size()
	check("no começo só 1 grampo novo, numa gaveta (%d soltos + %d em gaveta)" % [grampos, stash_g], grampos == 0 and stash_g == 1)
	# Fechadura: só com grampo E chave de fenda; abre no minijogo, o grampo quebra.
	# Rodada 17: abre o quarto do BEBÊ primeiro (o caso que o Nick achou).
	var d: Door = casa.oeste.locked[2]
	Game.items.clear()
	p.teleport(d.global_position + d.global_basis.z * 0.8 + Vector3(0, 0.1, 0))
	d._try_pick(p)
	await wait(main, 0.2)
	check("sem grampo não abre a fechadura", d.locked_by != "" and p.input_enabled)
	Game.give_item("grampo")
	Game.give_item("chave_fenda")
	d._try_pick(p)
	await wait(main, 0.3)
	var lps := main.get_tree().root.find_children("*", "LockPick", true, false)
	check("grampo + chave de fenda abrem o minijogo", lps.size() == 1)
	if lps.size() == 1:
		(lps[0] as LockPick)._finish(true)
	await wait(main, 0.3)
	check("fechadura aberta: grampo quebrou, chave de fenda ficou", d.locked_by == "" and not Game.has_item("grampo") and Game.has_item("chave_fenda") and p.input_enabled)
	d.toggle(p.global_position, false)
	await wait(main, 1.0)
	check("porta destrancada abre normal", d.is_open)
	var near_g := func(at: Vector3) -> bool:
		return main.sitio.find_children("*", "Interactable", true, false).any(
			func(n): return n.prompt == "Pegar grampo de cabelo" and (n as Node3D).global_position.distance_to(at) < 0.5)
	check("abriu o bebê primeiro: grampo aparece lá dentro", near_g.call(casa.oeste.bebe_spot))
	casa.oeste.locked[0].locked_by = ""
	casa.oeste.locked[0].pick_lock = false  # como o _try_pick faz (o save lê pick_lock)
	casa.oeste.locked[0].picked_open.emit()
	await wait(main, 0.2)
	check("2º cômodo aberto também tem grampo", near_g.call(casa.oeste.biblioteca_spot))
	casa.oeste.locked[1].locked_by = ""
	casa.oeste.locked[1].pick_lock = false  # como o _try_pick faz (o save lê pick_lock)
	casa.oeste.locked[1].picked_open.emit()
	await wait(main, 0.2)
	check("3º cômodo não tem grampo (só existem 3)", not near_g.call(casa.oeste.avo_spot))
	# Quarto do bebê: olhando para a prateleira, a boneca cai e a caixinha toca sozinha.
	var ow: CasaraoOeste = casa.oeste
	check("quarto do bebê: susto ainda não aconteceu", not ow._scare_done)
	p.teleport(Vector3(-16.5, F + 0.1, -19.6))
	await wait(main, 0.2)
	var dd := ow._doll.global_position - p.cam.global_position
	p.rotation.y = atan2(-dd.x, -dd.z)
	p._pitch = atan2(dd.y, Vector2(dd.x, dd.z).length())
	p.head.rotation.x = p._pitch
	await wait(main, 6.0)
	check("porta do quarto do bebê bateu sozinha", not ow.locked[2].is_open)
	check("olhou a prateleira: boneca caiu e a caixinha tocou", ow._scare_done and ow._doll.global_position.y < F + 0.2 and ow._music.playing)
	check("quarto do bebê sem ambiência nem música", main._aud.amb_interno.volume_db < -40.0 and main._aud.musica.volume_db < -40.0)
	ow._music.stop()
	Game.items.clear()
	var ss := p.get_world_3d().direct_space_state
	var ray := func(a: Vector3, b: Vector3) -> bool:
		return ss.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, 1)).is_empty()
	# Grade parafusada no duto U.
	var zc := Casarao.Z0 - 0.725
	var dk: CasaraoDutos = casa.dutos
	var g_a := Vector3(-7.5, F + 0.6, zc)
	var g_b := Vector3(-10.0, F + 0.6, zc)
	check("grade parafusada fecha o fim do duto U", not ray.call(g_a, g_b))
	var git := _find_it(dk, "Grade parafusada")
	p.teleport(Vector3(-7.9, F + 0.1, zc))
	git.use(p)
	await wait(main, 0.3)
	check("sem chave de fenda na mão não abre", not dk.screw_open)
	Game.give_item("chave_fenda")
	Game.hold("chave_fenda")
	git.use(p)
	await wait(main, 6.5)
	check("com a chave de fenda: grade solta e passagem livre", dk.screw_open and ray.call(g_a, g_b) and p.input_enabled)
	check("mochila do sobrevivente com bandagem e balas", _item_near(main.sitio, dk.mochila_spots[0] + Vector3(0, 0.1, 0)) and _item_near(main.sitio, dk.mochila_spots[1] + Vector3(0, 0.1, 0)))
	Game.items.clear()
	# Duto U liga no S (canto do poço) e o S tem a boca do quarto lacrado.
	var xc := Casarao.X1 + 0.725
	check("duto U chega no canto do poço", ray.call(Vector3(5.0, F + 0.6, zc), Vector3(xc, F + 0.6, zc)))
	check("duto S tem a boca do quarto lacrado", ray.call(Vector3(xc, F + 0.6, Casarao.LACRADO_GRATE_Z), Vector3(16.0, F + 0.6, Casarao.LACRADO_GRATE_Z)))
	check("quarto lacrado não tem outra entrada", not ray.call(Vector3(17.0, F + 1.0, -24.5), Vector3(17.0, F + 1.0, -19.0))
		and not ray.call(Vector3(17.0, F + 1.0, -24.5), Vector3(24.0, F + 1.0, -24.5)) and not ray.call(Vector3(17.0, F + 1.0, -24.5), Vector3(17.0, F + 1.0, -30.0)))
	check("chave da caminhonete no quarto lacrado", main.sitio.find_children("*", "Interactable", true, false).any(
		func(n): return n.prompt == "Pegar chave da caminhonete" and (n as Node3D).global_position.distance_to(dk.lacrado_spot) < 0.5))
	# Rodada 18: porta do quarto da jaula (já arrombada) abre sozinha para ele; e antes de
	# arrombar, barulho lá de dentro não chega nele.
	var cb = main.cativeiros
	check("jaula arrombada: barulho de lá volta a contar", cb.porao_opened and not cb.in_locked_porao(cb.porao_root.global_position + Vector3(0, 0.5, 0)))
	if cb.porao_opened and not cb._porao_is_open.is_empty():
		if cb._porao_is_open[0]:
			cb._porao_toggle.call(false)  # fecha
		await wait(main, 1.0)
		var dc: Vector3 = cb.porao_door.global_position + cb.porao_door.global_basis.x * 0.45
		e.reset_to(dc + (dc - cb.porao_root.global_position).normalized() * 1.2)
		await wait(main, 0.6)
		check("porta da jaula fechada abre quando ele chega perto", cb._porao_is_open[0])
		e.reset_to(Vector3(9.0, 0.1, -15.0))
	# Rodada 18: puzzle do quarto lacrado (tiro no cadeado + pé de cabra).
	var cab := _find_it(dk, "Armarinho de grade")
	check("chave do lacrado presa no armarinho de grade", cab != null and not dk.cabinet_open)
	p.teleport(Vector3(19.6, F + 0.1, -26.0))
	await wait(main, 0.3)
	var lk: Vector3 = dk.lacrado_spot
	var padlock := Vector3(19.6 + 0.38, F + 0.6 + 0.43, -27.875 + 0.4 + 0.07)
	var dv := padlock - p.cam.global_position
	p.rotation.y = atan2(-dv.x, -dv.z)
	p._pitch = atan2(dv.y, Vector2(dv.x, dv.z).length())
	p.head.rotation.x = p._pitch
	await wait(main, 0.2)
	cab.use(p)
	await wait(main, 0.3)
	check("com cadeado não abre", not dk.cabinet_open)
	Game.ammo = 1
	p._shoot()
	await wait(main, 0.8)
	check("tiro no cadeado: ele estoura", dk.padlock_broken)
	cab.use(p)
	await wait(main, 0.5)
	check("sem pé de cabra a grade emperrada não abre", not dk.cabinet_open)
	Game.give_item("pe_de_cabra")
	Game.hold("pe_de_cabra")
	cab.use(p)
	await wait(main, 4.5)
	check("pé de cabra abre a grade: dá para pegar a chave", dk.cabinet_open and p.input_enabled and _item_near(main.sitio, lk + Vector3(0, 0.05, 0)))
	Game.items.clear()
	e.reset_to(Vector3(9.0, 0.1, -15.0))
	e.frozen = true
	# Duto U: entrar pela boca do corredor de cima (agachado).
	p.teleport(Vector3(-6.0, F + 0.1, -26.6), 0.0)
	Input.action_press("agachar")
	await wait(main, 0.5)
	Input.action_press("frente")
	await wait(main, 2.4)
	Input.action_release("frente")
	check("entra no duto U pelo corredor de cima", p.in_vent != null and p.global_position.z < Casarao.Z0)
	Input.action_release("agachar")
	# Lavanderia: grade do chão → escada → exaustor (bloqueia com energia) → galeria.
	var hc := CasaraoDutos.LAV_HOLE.get_center()
	p.teleport(Vector3(-5.2, 0.1, hc.y), -PI / 2.0)
	await wait(main, 0.3)
	var lg := _find_it(dk, "Grade no chão")
	lg.use(p)
	await wait(main, 1.0)
	var down := _find_it(dk, "Descer pela escada")
	check("grade da lavanderia levanta", dk.lav_open and down != null)
	if down:
		down.use(p)
		await wait(main, 3.0)
	check("desce a escada até o fundo do poço", absf(p.global_position.y - CasaraoAla.BF) < 0.4 and p.input_enabled)
	var f_a := Vector3(-4.8, CasaraoAla.BF + 0.6, CasaraoDutos.GAL_Z)
	var f_b := Vector3(-7.0, CasaraoAla.BF + 0.6, CasaraoDutos.GAL_Z)
	check("exaustor girando bloqueia o duto", dk.fan_speed > 10.0 and not ray.call(f_a, f_b))
	var fit := _find_it(dk, "Exaustor")
	fit.use(p)
	await wait(main, 0.3)
	check("com energia não dá para empurrar", not dk.fan_knocked)
	casa.extras.set_power(false)
	await wait(main, 7.0)
	check("sem energia as pás param", dk.fan_speed < 1.0)
	fit.use(p)
	await wait(main, 1.0)
	check("empurra o exaustor: cai e libera a passagem", dk.fan_knocked and ray.call(f_a, f_b))
	check("galeria tem o número do cofre e balas", _item_near(main.sitio, dk.galeria_ammo + Vector3(0, 0.1, 0))
		and casa.ala.find_children("*", "Label3D", true, false).any(func(l): return (l as Node3D).global_position.distance_to(CasaraoDutos.GALERIA_MARK[0]) < 0.1))
	casa.extras.set_power(true)
	var upi := _find_it(dk, "Subir pela escada")
	p.teleport(Vector3(hc.x, CasaraoAla.BF + 0.1, hc.y))
	await wait(main, 0.3)
	upi.use(p)
	await wait(main, 3.0)
	check("sobe a escada de volta para a lavanderia", p.global_position.y > -0.2 and p.input_enabled)
	Game.items.clear()
	e.frozen = false


## Rodada 19: relógio de pêndulo → fusível → luz negra (número do cofre); cachorro solto.
static func _rodada19(main: Node, p: Player, e: CorpoSeco, casa: Casarao) -> void:
	e.frozen = true
	e.reset_to(Vector3(9.0, 0.1, -15.0))
	var pz: CasaraoPuzzles = casa.puzzles
	var ex: CasaraoExtras = casa.extras
	Game.items.clear()
	check("relógio parado fora da hora do desenho", not pz.clock_solved and not (pz.clock_h == pz.target_h and pz.clock_m == pz.target_m))
	check("fusível não existe antes do relógio", not _item_near(main.sitio, pz.clock_spot))
	# Os furos de corda respondem ao clique na mira (click_only).
	p.teleport(CasaraoPuzzles.CLOCK_AT + Vector3(-0.075, 0.05, 0.75))
	await wait(main, 0.3)
	var hole: Vector3 = pz._knobs[0].global_position
	var dv := hole - p.cam.global_position
	p.rotation.y = atan2(-dv.x, -dv.z)
	p._pitch = atan2(dv.y, Vector2(dv.x, dv.z).length())
	p.head.rotation.x = p._pitch
	await wait(main, 0.2)
	var h0 := pz.clock_h
	check("mira no furo da esquerda = alvo de clique", p._click_target() == pz._knobs[0])
	if p._click_target():
		p._click_target().use(p)
	check("clique no furo da esquerda avança a hora", pz.clock_h == wrapi(h0 + 1, 1, 13))
	var guard := 0
	while pz.clock_h != pz.target_h and guard < 13:
		pz._turn_knob(p, 0)
		guard += 1
	while pz.clock_m != pz.target_m and guard < 40:
		pz._turn_knob(p, 1)
		guard += 1
	check("hora do desenho acertada: relógio resolvido", pz.clock_solved)
	await wait(main, 7.5)
	# O fusível tem que dar para pegar de frente do relógio (o raio não pode bater na caixa).
	p.teleport(CasaraoPuzzles.CLOCK_AT + Vector3(0.05, 0.05, 0.8))
	await wait(main, 0.3)
	var fv: Vector3 = pz.clock_spot + Vector3(0, 0.03, 0) - p.cam.global_position
	p.rotation.y = atan2(-fv.x, -fv.z)
	p._pitch = atan2(fv.y, Vector2(fv.x, fv.z).length())
	p.head.rotation.x = p._pitch
	await wait(main, 0.3)
	var col = p.ray.get_collider()
	check("portinha abriu: dá para pegar o fusível", col is Interactable and (col as Interactable).prompt == "Pegar fusível")
	if col is Interactable:
		(col as Interactable).use(p)
	check("pegou o fusível", Game.has_item("fusivel"))
	# Quadro de luz: soquete vazio. Sem fusível a luz negra fica apagada.
	ex.set_power(true)
	check("sem fusível a luz negra fica apagada (e a tinta invisível)", not pz.uv_on and casa.ala.uv_ink.size() >= 1
		and casa.ala.uv_ink.all(func(l): return not l.visible))
	var fb := _find_it(ex, "Quadro de luz")
	p.teleport(ex.fuse_at + Vector3(0.9, -1.1, 0))
	await wait(main, 0.2)
	Game.hold("fusivel")
	check("com o fusível na mão o quadro oferece colocar", fb.get_prompt() == "Colocar o fusível")
	fb.use(p)
	await wait(main, 2.0)
	check("fusível no lugar: luz negra acende e mostra o número", ex.fuse_in and pz.uv_on and pz._uv_light.visible
		and casa.ala.uv_ink.all(func(l): return l.visible) and p.input_enabled and not Game.has_item("fusivel"))
	ex.set_power(false)
	check("energia desligada apaga a luz negra", not pz.uv_on and casa.ala.uv_ink.all(func(l): return not l.visible))
	ex.set_power(true)
	check("religou: luz negra volta", pz.uv_on)
	check("sala do cofre sem lâmpada comum", casa.ala._bulbs.all(func(b): return (b as Node3D).global_position.distance_to(Vector3(11.0, CasaraoAla.BC - 0.45, -25.0)) > 0.8))
	# Cachorro: o teste da rodada 14 atirou nele; põe de pé de novo na argola.
	ex.dog_shot = false
	ex.dog.rotation = Vector3.ZERO
	ex.dog.global_position = CasaraoExtras.DOG_AT
	var dit: Interactable = null
	for c in ex.dog.find_children("*", "Interactable", true, false):
		dit = c
	Game.items.clear()
	Game.give_item("alicate")
	Game.hold("alicate")
	check("alicate na mão: cortar a corrente do cachorro", dit != null and dit.get_prompt() == "Cortar a corrente do cachorro (alicate)")
	ex.chain_door.locked_by = ""  # a corrente da escada já foi cortada antes (mesmo alicate)
	var barks := [0]
	var cnt := func(_pp, r: float) -> void:
		if r >= 40.0:
			barks[0] += 1
	Game.noise_emitted.connect(cnt)
	p.teleport(Vector3(13.0, 0.1, -15.0))
	dit.use(p)
	await wait(main, 2.0)  # animação do alicate
	check("cachorro solto", ex.dog_free and ex._dog_run)
	await wait(main, 12.0)
	var dp := ex.dog.global_position
	check("cachorro subiu do porão e corre pelo térreo (%.1f, %.1f, %.1f)" % [dp.x, dp.y, dp.z], dp.y > -0.6 and dp.distance_to(CasaraoExtras.DOG_AT) > 5.0)
	check("ele late correndo (barulho alto que chama o Corpo-Seco)", barks[0] >= 2)
	p.teleport(Vector3(-18.0, Casarao.F2 + 0.1, -25.0))  # longe: ele não pode te ver aqui
	await wait(main, 0.2)
	e.frozen = false
	e.reset_to(ex.dog.global_position + Vector3(0.3, 0.1, 0.3))
	await wait(main, 0.5)
	check("Corpo-Seco alcança: o cachorro cai e fica quieto", not ex._dog_run)
	check("ele para, golpeia e fica olhando o cachorro", e._prey_t > 2.0 and e._attack_t > 0.0)
	await wait(main, 1.0)
	var still := e.global_position
	await wait(main, 1.5)
	check("parado olhando o corpo (sem andar)", e.global_position.distance_to(still) < 0.2 and e._prey_t > 0.0)
	await wait(main, 2.5)
	check("depois vasculha o cômodo", e._prey_t <= 0.0 and e.state in [CorpoSeco.S.SEARCH, CorpoSeco.S.ROOM, CorpoSeco.S.PATROL, CorpoSeco.S.INVESTIGATE])
	var b0: int = barks[0]
	await wait(main, 1.0)
	check("caído não late mais", barks[0] == b0)
	Game.noise_emitted.disconnect(cnt)
	e.frozen = true
	e.reset_to(Vector3(9.0, 0.1, -15.0))
	Game.items.clear()
	e.frozen = false


## Rodada 21: diretor, tocaia, porta na cara, encarar o esconderijo, travas de progresso,
## cena da captura e sustos da casa. Roda sozinha com `-- --test21`.
static func rodada21(main: Node, p: Player, e: CorpoSeco, casa: Casarao) -> void:
	var F := Casarao.F2
	var far := Vector3(9.0, 0.1, -15.0)
	e.frozen = true
	Game.hp = Game.MAX_HP
	Game.aggression = 0
	# Diretor.
	var dr := e.diretor
	check("o Corpo-Seco tem diretor", dr != null)
	p.teleport(Vector3(-9.0, 0.1, -24.0))  # escritório
	var perto := 0
	var longe := 0
	dr.folga = 0.0
	dr.calma = 999.0
	for i in 40:
		var n := dr.proxima_parada(main.sitio.patrol_points, far)
		if absf(n.pos.y) < 1.0 and Vector2(n.pos.x + 9.0, n.pos.z + 24.0).length() <= 14.0:
			perto += 1
	dr.folga = 20.0
	for i in 40:
		var n := dr.proxima_parada(main.sitio.patrol_points, far)
		if absf(n.pos.y) > 1.6 or Vector2(n.pos.x + 9.0, n.pos.z + 24.0).length() > 14.0:
			longe += 1
	dr.folga = 0.0
	dr.calma = 0.0
	check("calmo demais: a ronda chega perto (%d/40)" % perto, perto == 40)
	check("depois da caçada: ele se afasta (%d/40)" % longe, longe == 40)
	# Tocaia: parado, calado, e te pega se você passar na frente.
	p.teleport(Vector3(-18.0, F + 0.1, -25.0))
	e.reset_to(Vector3(0.5, 0.1, -19.0))
	e.frozen = false
	e._start_lurk()
	e._groan_cd = 0.0
	e._voice.stop()
	var at := e.global_position
	await wait(main, 2.0)
	check("tocaia: imóvel e calado", e.lurking and e.global_position.distance_to(at) < 0.2 and not e._voice.playing)
	p.teleport(e.global_position - e.global_basis.z * 3.0)
	await wait(main, 0.4)
	check("passou na frente da tocaia: caça na hora", e.state == CorpoSeco.S.CHASE)
	# Porta fechada na cara segura ele, e depois cede. (sala, porta em x -7,5 z -18)
	var d: Door = casa.doors[0]
	if d.is_open:
		d.toggle(Vector3(-7.5, 0, -19), false)
		await wait(main, 1.0)
	e.frozen = true
	p.teleport(Vector3(-7.5, 0.1, -13.5))
	d.toggle(p.global_position, false)
	await wait(main, 1.0)
	d.toggle(p.global_position, false)  # o jogador fecha
	await wait(main, 1.0)
	e.reset_to(Vector3(-7.5, 0.1, -19.3))
	e.frozen = false
	e._last_seen_pos = p.global_position
	e._last_seen_t = e._time
	e._set_state(CorpoSeco.S.CHASE)
	await wait(main, 0.7)
	check("porta fechada na cara: segura e ele esmurra", not d.is_open and e._door_hold > 0.0)
	await wait(main, CorpoSeco.DOOR_HOLD + 0.3)
	check("a porta cede e a caçada continua", d.is_open and e._door_hold <= 0.0 and e.state == CorpoSeco.S.CHASE)
	# Batente da biblioteca (x -14, z -25): ele ficava minutos se esfregando na quina.
	p.teleport(Vector3(9.0, F + 0.1, -15.5))
	e.reset_to(Vector3(-14.262, 0.1, -24.719))
	e._set_state(CorpoSeco.S.INVESTIGATE)
	e._target = Vector3(-7.5, 0.1, -15.0)
	var tj := 0.0
	while e.global_position.distance_to(Vector3(-13.0, 0.1, -20.0)) > 2.0 and tj < 8.0:
		await wait(main, 0.1)
		tj += 0.1
	check("sai do batente da biblioteca sem enroscar (%.1f s)" % tj, tj < 8.0)
	# Encarar o esconderijo: para na frente, não encosta, vai embora.
	e.frozen = true
	Game.hp = Game.MAX_HP
	await wait(main, 0.3)
	var spot: HideSpot = null
	for h in main.get_tree().get_nodes_in_group("hide_spots"):
		if (h as HideSpot).global_position.distance_to(Vector3(-6.6, 1.0, -22.5)) < 1.5:
			spot = h
	check("guarda-roupa do escritório", spot != null)
	if spot:
		p.last_seen_by_enemy = -100000
		spot.use(p)
		e.peek_chance = 0.0
		e.sniff_chance = 1.0
		e.reset_to(Vector3(-9.5, 0.1, -25.5))
		e._target = Vector3(-9.0, 0.1, -24.0)
		e._heard_t = e._time
		e._last_seen_t = -100.0
		e.frozen = false
		e._set_state(CorpoSeco.S.SEARCH)
		var stared := false
		var t := 0.0
		while e.state == CorpoSeco.S.SEARCH and t < 20.0:
			await wait(main, 0.1)
			t += 0.1
			if not e._search_stops.is_empty() and e._search_stops[0].get("sniff") != null and e._search_wait > 0.0:
				stared = true
		check("para na frente do esconderijo e encara", stared)
		check("e vai embora sem encostar", p.hidden_in == spot and Game.hp == Game.MAX_HP)
		e.peek_chance = 0.2
		e.sniff_chance = 0.4
		e.frozen = true
		spot.exit(p)
	# Fôlego: zerou, tem que recuperar antes de correr.
	p.stamina = 0.01
	p.teleport(Vector3(-9.0, 0.1, -24.0))
	Input.action_press("frente")
	Input.action_press("correr")
	await wait(main, 0.5)
	check("sem fôlego: anda até recuperar", p.winded and Vector2(p.velocity.x, p.velocity.z).length() < Player.WALK + 0.1)
	Input.action_release("frente")
	Input.action_release("correr")
	p.stamina = 1.0
	p.winded = false
	# Trava 1: acabaram as balas e o cadeado continua fechado.
	var sit: SitioBuilder = main.sitio
	var boxes := sit._ammo_boxes
	var broke := casa.dutos.padlock_broken
	casa.dutos.padlock_broken = false
	Game.ammo = 0
	sit._ammo_boxes = 1
	sit.ensure_ammo()
	check("ainda tem caixa na casa: não cria outra", sit._ammo_boxes == 1)
	sit._ammo_boxes = 0
	sit.ensure_ammo()
	check("sem bala nenhuma: aparece mais uma caixa", sit._ammo_boxes == 1)
	casa.dutos.padlock_broken = broke
	sit._ammo_boxes = boxes
	# Manequim: só anda depois de visto e fora da vista.
	var su: CasaraoSustos = main.sustos
	e.reset_to(far)
	su.etapa = -1
	su._visto = false
	p.teleport(Vector3(9.0, 0.1, -24.0))
	await wait(main, 0.6)
	check("manequim nunca visto não se mexe", su.etapa == -1)
	su._visto = true
	await wait(main, 0.6)
	check("visto e agora fora da vista: virou", su.etapa == 0)
	su._visto = true
	await wait(main, 0.6)
	check("depois aparece no fim do corredor de cima", su.etapa == 1 and casa.manequim.global_position.distance_to(CasaraoSustos.MANEQUIM[1][0]) < 0.1)
	p.teleport(Vector3(0.5, F + 0.1, -18.0), PI)
	await wait(main, 0.6)
	check("com o jogador olhando ele não sai do lugar", su._visto and su.etapa == 1)
	# Captura com o pé de cabra DELE: a cena roda inteira e o pé de cabra não se perde.
	Game.items.clear()
	Game.give_item("pe_de_cabra")
	Game.give_item("tesoura")
	Game.captures = 1
	Game.hp = 1
	main.st = main.St.PLAYING
	p.teleport(Vector3(-7.5, 0.1, -13.5))
	e.reset_to(Vector3(-7.5, 0.1, -14.5))
	e._catch()
	await wait(main, 0.8)
	var face := e.head_n.global_position - p.cam.global_position
	check("captura: cara a cara", face.length() < 1.7 and (-p.cam.global_basis.z).dot(face.normalized()) > 0.9)
	await wait(main, 2.6)
	check("arrastado pelo corredor", e.drag_speed > 0.0 and p.head.position.y < 0.5 and e.global_position.x < p.global_position.x)
	var t2 := 0.0
	while main.st != main.St.PLAYING and t2 < 12.0:
		await wait(main, 0.25)
		t2 += 0.25
	check("acorda no próximo cativeiro (%.1f s)" % t2, Game.captures == 2 and p.global_position.distance_to(main.cativeiros.spawns[1]) < 1.0)
	t2 = 0.0
	while not p.input_enabled and t2 < 12.0:
		await wait(main, 0.25)
		t2 += 0.25
	check("levanta e anda", p.input_enabled and not p.scripted_head and absf(p.cam.rotation.z) < 0.01)
	main._drop_item("tesoura")
	Game.hold("pe_de_cabra")
	_find_it(main.cativeiros, "Tábuas pregadas").use(p)
	await wait(main, 2.0)
	check("usou o próprio pé de cabra no cativeiro e não perdeu", Game.has_item("pe_de_cabra"))
	var volta: Vector3 = CaptivityBuilder.DATA[1].volta
	check("item largado no cativeiro volta junto", main.get_tree().get_nodes_in_group("item_drop").any(func(n):
		return (n as Node3D).global_position.distance_to(volta) < 1.5))
	e.frozen = false
