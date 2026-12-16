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


static func run(main: Node) -> void:
	await main.get_tree().process_frame
	Game.new_run()
	main.title_screen.visible = false
	main._begin_night()
	var p: Player = main.player
	var e: CorpoSeco = main.enemy
	await wait(main, 0.5)

	# 0) Mouse: evento real de movimento gira a câmera; tecla F liga a lanterna.
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await main.get_tree().process_frame
	var yaw0 := p.rotation.y
	var mm := InputEventMouseMotion.new()
	mm.relative = Vector2(200, 50)
	Input.parse_input_event(mm)
	var fk := InputEventKey.new()
	fk.physical_keycode = KEY_F
	fk.pressed = true
	Input.parse_input_event(fk)
	await wait(main, 0.2)
	check("mouse gira a câmera (modo do mouse: %d)" % Input.mouse_mode, absf(p.rotation.y - yaw0) > 0.1 and p.head.rotation.x < -0.01)
	check("tecla F liga a lanterna", p.flashlight.visible)
	p.flashlight.visible = false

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
	await wait(main, 0.4)
	check("vê o jogador e caça", e.state == CorpoSeco.S.CHASE)

	# 4) Captura → cativeiro 1.
	var t := 0.0
	while main.st != main.St.PLAYING or Game.captures == 0:
		await wait(main, 0.25)
		t += 0.25
		if t > 15.0:
			break
	check("é capturado (capturas = 1)", Game.captures == 1)
	check("acorda no porão", p.global_position.distance_to(main.cativeiros.spawns[0]) < 1.0)

	# 5) Fuga do porão com o grampo.
	var grade: Interactable = null
	for c in main.cativeiros.get_children():
		if c is Interactable and c.prompt == "Grade com cadeado":
			grade = c
	check("grade do porão existe", grade != null)
	grade.use(p)
	check("sem grampo não abre", p.global_position.distance_to(main.cativeiros.spawns[0]) < 1.0)
	Game.give_item("grampo")
	grade.use(p)
	await wait(main, 2.0)
	check("escapa para a despensa da casa", p.global_position.distance_to(Vector3(-4.5, 0.1, -17)) < 1.5)
	check("Corpo-Seco volta a patrulhar", e.state in [CorpoSeco.S.PATROL, CorpoSeco.S.INVESTIGATE, CorpoSeco.S.SEARCH])

	# 6) Esconderijo: se ele não viu entrar, não acha.
	var spot: HideSpot = null
	for c in main.sitio.get_children():
		if c is HideSpot:
			spot = c
			break
	p.last_seen_by_enemy = -100000
	spot.use(p)
	check("entra no esconderijo", p.hidden_in == spot and not spot.seen_entering)
	e.reset_to(spot.global_position + Vector3(2, 0, 0))
	await wait(main, 1.0)
	check("escondido não é visto", e.state != CorpoSeco.S.CHASE and main.st == main.St.PLAYING)
	spot.exit(p)

	# 6b) Navmesh: de fora da casa até dentro do quarto (passa por 2 portas).
	p.teleport(Vector3(40, 0.1, 40))
	e.reset_to(Vector3(0, 0.1, -9))
	Game.emit_noise(Vector3(-5.5, 0.1, -21.0), 30.0)
	t = 0.0
	while e.global_position.distance_to(Vector3(-5.5, e.global_position.y, -21.0)) > 1.5 and t < 20.0:
		await wait(main, 0.25)
		t += 0.25
	check("acha caminho até o quarto pelas portas (%.1f s)" % t, t < 20.0)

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
	chain.use(p)
	check("alicate corta a corrente", Game.gate_open)
	Game.give_item("chave_caminhonete")
	Game.give_item("galao")
	truck.use(p)
	check("com tudo, foge (vitória)", main.st == main.St.WIN)

	# 8) Game over na 5ª captura.
	await wait(main, 3.0)
	main._begin_night()
	p = main.player
	e = main.enemy
	Game.captures = 4
	p.teleport(Vector3(0, 0.1, 44))
	e.reset_to(Vector3(0, 0.1, 42.8))
	e.rotation.y = PI
	await wait(main, 5.0)
	check("5ª captura = game over", main.st == main.St.INTRO and Game.captures == 5)

	print("SELFTEST %s (%d falhas)" % ["OK" if fails == 0 else "FALHOU", fails])
	main.get_tree().quit(1 if fails > 0 else 0)
