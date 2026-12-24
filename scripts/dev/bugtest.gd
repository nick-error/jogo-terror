class_name BugTest
## Testes de regressão dos bugs achados na revisão geral (22/12). Rápido e sem gráficos:
## `godot --headless --fixed-fps 60 -- --bugtest` (com --fixed-fps o tempo simulado corre
## mais rápido que o real). O caminho normal do jogo fica no SelfTest; aqui só entram as
## situações "fora do roteiro": capturado no meio de um minijogo, mãos cheias, etc.

static var fails := 0


static func check(label: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + label)
	if not ok:
		fails += 1


static func wait(main: Node, seconds: float) -> void:
	await main.get_tree().create_timer(seconds).timeout


static func key(main: Node, code: Key) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.physical_keycode = code
		ev.keycode = code
		ev.pressed = down
		main.get_viewport().push_input(ev)
	await main.get_tree().process_frame


static func clear_hands() -> void:
	Game.hold("")
	Game.items.clear()


## Começa a noite 1 já com a jaula e a porta do quarto abertas e o vilão parado.
static func fresh(main: Node) -> void:
	main.get_tree().paused = false
	main.title_screen.visible = false
	main.hud.visible = true
	Game.new_run()
	Game.captures = 1
	main._begin_night()
	await wait(main, 9.0)
	main.cativeiros.cage_latch.force_open(main.player)
	Game.items["grampo"] = true
	Game.items["chave_fenda"] = true
	main.cativeiros._porao_open(main.cativeiros._porao_door_col)
	await wait(main, 3.0)
	main.enemy.stop()
	main.enemy.global_position = Vector3(40, 0.1, 40)


static func capture(main: Node) -> void:
	Game.hp = 1
	main.enemy._catch()
	await wait(main, 4.0)


static func find_it(root: Node, prompt: String) -> Interactable:
	for n in root.find_children("*", "Interactable", true, false):
		if (n as Interactable).prompt == prompt and not n.is_queued_for_deletion():
			return n
	return null


static func run(main: Node) -> void:
	await main.get_tree().process_frame
	await fresh(main)
	var p: Player = main.player
	var casa: Casarao = main.sitio.casa
	var F := Casarao.F2

	# --- inventário ---
	clear_hands()
	Game.items["corda"] = true
	main.inv_menu.toggle()
	await key(main, KEY_1)
	check("TAB aberto: tecla 1 segura o item", Game.held == "corda")
	main.inv_menu.toggle()
	Game.hold("")
	clear_hands()
	Game.give_item("bandagem")
	check("2ª bandagem não some (recusada, continua no lugar)", not Game.give_item("bandagem"))

	# Largar item colado numa parede: não pode atravessar.
	clear_hands()
	Game.items["corda"] = true
	p.teleport(Vector3(-5.0, 0.1, -17.55), 0.0)  # sala, de cara na parede do corredor (z -18)
	await wait(main, 0.3)
	main._drop_item("corda")
	await main.get_tree().process_frame
	var on_this_side := false
	for it in main.world.find_children("*", "Interactable", true, false):
		if (it as Interactable).prompt == "Pegar corda" and it.global_position.z > -17.9:
			on_this_side = true
	check("item largado colado na parede fica do lado do jogador", on_this_side)
	# Térreo: o piso visível fica 6 cm acima da colisão; a chave (2 cm) sumia dentro dele.
	Game.items["chave_pequena"] = true
	p.teleport(Vector3(-17.0, 0.1, -20.0), 0.0)  # ala oeste, quarto ao lado da biblioteca
	await wait(main, 0.3)
	main._drop_item("chave_pequena")
	await main.get_tree().process_frame
	var key_y := -1.0
	for it in main.world.find_children("*", "Interactable", true, false):
		if (it as Interactable).prompt == "Pegar chave pequena":
			key_y = (it.get_child(0) as Node3D).global_position.y
	check("item largado no térreo fica em cima do piso (base %.3f)" % key_y, key_y >= 0.059)

	# TAB durante a animação da ferramenta: trocar/largar não pode travar o jogador.
	clear_hands()
	Game.items["chave_fenda"] = true
	Game.hold("chave_fenda")
	p.teleport(Vector3(0, 0.1, -15), 0.0)
	main.inv_menu.toggle()
	p.tool_anim(p.global_position + Vector3(0, 1, -1), 2)
	await wait(main, 0.6)
	await key(main, KEY_G)
	await wait(main, 4.0)
	main.inv_menu.visible = false
	check("TAB+largar no meio da ferramenta: jogador não trava", p.input_enabled and not p.tool_busy)

	# Fôlego: acabou a estamina, tem que parar de correr de verdade.
	p.teleport(Vector3(-11, 0.1, -19), -PI / 2.0)
	p.stamina = 0.02
	Input.action_press("frente")
	Input.action_press("correr")
	await wait(main, 0.5)
	var x0 := p.global_position.x
	await wait(main, 0.5)
	var v := (p.global_position.x - x0) / 0.5
	Input.action_release("frente")
	Input.action_release("correr")
	check("sem fôlego anda na velocidade de andar (%.2f m/s)" % v, v < Player.WALK + 0.2)

	# --- luz ---
	var lit := func() -> int:
		var n := 0
		for l in main.sitio.find_children("*", "OmniLight3D", true, false):
			var ol := l as OmniLight3D
			if casa.oeste._bulbs.has(ol) or casa._bulbs.has(ol):
				if ol.is_visible_in_tree() and ol.light_energy > 0.0:
					n += 1
		return n
	casa.extras.set_power(false)
	check("energia desligada: nenhuma lâmpada acesa, nem na ala oeste", lit.call() == 0)
	casa.extras.set_power(true)
	p.teleport(Vector3(6.0, 0.1, -28.7), 0.0)
	await wait(main, 2.0)
	check("dentro do duto é escuro como na casa", p.in_vent != null and main.world_env.ambient_light_energy < 0.01)

	# --- portas que ele tranca de novo ---
	var e: CorpoSeco = main.enemy
	var d: Door = casa.oeste.locked[0]
	p.teleport(Vector3(-20, 0.1, -24), 0.0)  # dentro da biblioteca trancada
	e.global_position = Vector3(-15.2, 0.1, -25)
	e._set_state(CorpoSeco.S.PATROL)
	e.dev_blind = true
	e._target = Vector3(-13, 0, -20)
	var t := 0.0
	while e.global_position.x < -13.4 and t < 12.0:
		e._target = Vector3(-13, 0, -20)
		await wait(main, 0.1)
		t += 0.1
	e.stop()
	e.global_position = Vector3(40, 0.1, 40)
	await wait(main, 3.0)
	check("jogador dentro do cômodo: ele não tranca a porta com você lá", d.is_open)
	p.teleport(Vector3(-13, 0.1, -21), 0.0)
	await wait(main, 3.0)
	check("jogador saiu: a porta volta a ficar trancada", not d.is_open and d.locked_by != "")

	# --- bandagem nova em esconderijo já gasto ---
	var tin: Interactable = null
	for it in casa.find_children("*", "Interactable", true, false):
		if it.get_meta("kind", "") == "pote":
			tin = it
	casa.stashes["pote_farinha"].give = Callable()
	tin.use(p)
	main.sitio._free_stashes.assign(["pote_farinha"])
	main.sitio.add_bandage()
	check("bandagem nova não vai para pote já aberto", not (casa.stashes["pote_farinha"].give as Callable).is_valid())

	# --- capturado no meio de um minijogo ---
	clear_hands()
	Game.items["grampo"] = true
	Game.items["chave_fenda"] = true
	p.teleport(Vector3(-13.2, 0.1, -25), PI / 2.0)
	casa.oeste.locked[0]._try_pick(p)
	await wait(main, 0.3)
	await capture(main)
	check("capturado na fechadura: minijogo fecha",
		main.get_tree().root.find_children("*", "LockPick", true, false).is_empty() and not p.input_hook.is_valid())
	check("acordando: sem controle até levantar", not p.input_enabled or main.fade.color.a < 0.05)
	await wait(main, 10.5)  # captura do Terror é ~3,5 s mais longa
	check("noite 2 se chama NOITE 2 (%s)" % main.big_label.text, main.big_label.text == "NOITE 2")
	check("acordou no cativeiro 2 e controla", p.input_enabled and p.global_position.x > 400.0)

	# --- cativeiro com mãos cheias / com o pé de cabra da casa ---
	clear_hands()
	for id in ["pe_de_cabra", "chave_fenda", "chave_porta"]:
		Game.items[id] = true
	p.teleport(p.global_position + Vector3(0.6, 0, -0.6), 0.0)
	main._drop_item("chave_porta")
	Game.hold("pe_de_cabra")
	var ex := find_it(main.cativeiros, "Tábuas pregadas")
	ex.use(p)
	await wait(main, 2.5)
	check("sai do cativeiro 2", p.global_position.x < 100.0)
	check("pé de cabra da casa não é gasto no cativeiro", Game.has_item("pe_de_cabra"))
	check("item largado no cativeiro vem junto (não se perde)", main.world.find_children("*", "Interactable", true, false).any(
		func(i): return i.prompt == "Pegar chave da porta da frente" and i.global_position.distance_to(p.global_position) < 1.5))
	await wait(main, 2.0)

	# --- capturado no meio da tampa da privada ---
	e.stop()
	clear_hands()
	var toi: Interactable = null
	for it in casa.find_children("*", "Interactable", true, false):
		if it.get_meta("kind", "") == "privada" and it.global_position.y > 3.0:
			toi = it
	p.teleport(Vector3(2.0, F + 0.1, -17.8), 0.0)
	toi.use(p)
	await wait(main, 0.5)
	await capture(main)
	await wait(main, 10.5)  # captura do Terror é ~3,5 s mais longa
	check("capturado na privada: mouse livre na noite 3", p.input_enabled and not p.input_hook.is_valid() and p.cam.fov > 69.0)
	check("noite 3 (%s)" % main.big_label.text, main.big_label.text == "NOITE 3")

	# --- pausar e voltar ao menu em horas ruins ---
	Game.note_opened.emit("teste")
	main._set_paused(true)
	main._show_title()
	check("menu principal: carta aberta não fica por cima", not main.note_view.visible)
	await fresh(main)
	p = main.player
	Game.items["grampo"] = true
	Game.items["chave_fenda"] = true
	main.sitio.casa.oeste.locked[0]._try_pick(p)
	await main.get_tree().process_frame
	main._set_paused(true)
	main._show_title()
	await wait(main, 0.3)
	check("menu principal: minijogo não fica por cima",
		main.get_tree().root.find_children("*", "LockPick", true, false).is_empty())
	await fresh(main)
	Game.hp = 1
	main.enemy._catch()
	await wait(main, 1.0)
	main._set_paused(true)
	main._show_title()
	await wait(main, 4.0)
	check("saiu para o menu durante a captura: menu não fica preto", main.fade.color.a < 0.01 and main.st == main.St.TITLE)
	main.title_screen.visible = false
	Game.new_run()
	main._start_drive()
	await wait(main, 1.0)
	main._set_paused(true)
	main._show_title()
	await wait(main, 9.0)
	check("saiu para o menu na abertura: menu limpo", main.fade.color.a < 0.01 and main.fade.get_child_count() == 0)
	main.title_screen.visible = false
	main._start_drive()
	await wait(main, 9.0)
	main.intro.skip()
	await wait(main, 0.5)
	main._set_paused(true)
	await wait(main, 2.5)
	check("pausa entre a estrada e a noite 1: espera", main.st == main.St.PAUSED and main.player == null)
	main._set_paused(false)
	await wait(main, 10.0)
	check("despausou: noite 1 começa normal", main.st == main.St.PLAYING and main.player != null and main.player.input_enabled)
	main._set_paused(true)
	main._show_title()
	main.title_screen.visible = false
	main._start_drive()
	await wait(main, 9.0)
	main.intro.skip()
	await wait(main, 0.5)
	main._show_title()
	await wait(main, 3.0)
	check("menu logo após pular a estrada: não começa a noite sozinho", main.st == main.St.TITLE and main.player == null)

	# --- tiro não atravessa porta fechada ---
	await fresh(main)
	var leaf: Door = main.sitio.casa.doors[0]
	var side: Vector3 = leaf.global_basis.z
	var shooter: Player = main.player
	shooter.teleport(leaf.global_position + side * 1.2)
	shooter.rotation.y = atan2(side.x, side.z)
	shooter.head.rotation.x = 0.0
	main.enemy.reset_to(leaf.global_position - side * 1.2)
	main.enemy.stop()
	await wait(main, 0.2)
	Game.ammo = 2
	shooter._shoot()
	check("tiro na porta fechada não atordoa quem está atrás", main.enemy.state != CorpoSeco.S.STUNNED)
	leaf.toggle(shooter.global_position, false)
	main.enemy.reset_to(leaf.global_position - side * 1.2)
	main.enemy.stop()
	await wait(main, 1.0)
	shooter._shoot()
	check("com a porta aberta o tiro acerta", main.enemy.state == CorpoSeco.S.STUNNED)

	await _mesa(main)
	await _avo(main)
	await _caixinha(main)
	await _segredos(main)
	await _chiqueiro(main)
	await _armadilhas(main)
	await _duto_boca(main)

	print("BUGTEST: %d falha(s)" % fails)
	main.get_tree().quit(1 if fails > 0 else 0)


## Mesa de jantar (22/12): agachado embaixo esconde sem botão; barulho na sala = ele olha
## embaixo; se te viu entrar, levanta a mesa e golpeia. E ele não te sente de costas a 2 m.
static func _mesa(main: Node) -> void:
	var p: Player = main.player
	var e: CorpoSeco = main.enemy
	var casa: Casarao = main.sitio.casa
	var t: Area3D = main.get_tree().get_first_node_in_group("mesa_esconderijo")
	var c: Vector3 = t.get_meta("center")
	Game.hp = Game.MAX_HP
	e.reset_to(Vector3(40, 0.1, 40))
	e.stop()
	p.teleport(c + Vector3(0.4, 0.1, 1.3), PI)
	await wait(main, 0.6)
	# Rodada 24: entra pela animação (interagir na toalha).
	var mit: Interactable = null
	for n in casa.find_children("*", "Interactable", true, false):
		if (n as Interactable).get_prompt() == "Entrar embaixo da mesa":
			mit = n
	check("toalha da mesa: [E] entrar embaixo", mit != null)
	mit.used.emit(p)
	await wait(main, 1.3)
	check("entrou agachado pela animação (y %.2f)" % p.global_position.y, p.global_position.y < 0.3 and p.under_table == t and p.force_crouch and p.table_exit.is_valid())
	check("não viu entrar: escondido", not p.under_table_seen)
	# Ele passa rondando do lado e não te vê.
	e.reset_to(c + Vector3(-3.0, 0.1, 1.6))
	e._target = c + Vector3(3.5, 0.1, 1.6)
	e._set_state(CorpoSeco.S.PATROL)
	e._target = c + Vector3(3.5, 0.1, 1.6)
	var chased := false
	for i in 300:
		await main.get_tree().physics_frame
		chased = chased or e.state == CorpoSeco.S.CHASE
	check("rondando ao lado da mesa ele não te acha", not chased)
	# Barulho na sala de jantar: vai olhar embaixo da mesa e te acha.
	e.reset_to(c + Vector3(-1.0, 0.1, 2.2))
	e._set_state(CorpoSeco.S.PATROL)  # parado (IDLE) ele não ouve
	e._on_noise(c + Vector3(1.0, 0.1, 2.0), 10.0)
	var found := false
	var hp0 := Game.hp
	for i in 60 * 20:
		await main.get_tree().physics_frame
		if e.state == CorpoSeco.S.CHASE:
			found = true
		if Game.hp < hp0:
			break
	check("barulho na sala: ele olha embaixo da mesa e te acha", found and p.under_table_seen)
	check("achou embaixo da mesa e você ficou lá: levanta, encara e golpeia", Game.hp < hp0)
	check("depois de olhar ele fica de pé (y %.2f)" % e.model.position.y, absf(e.model.position.y) < 0.01)
	# Achou, levantou a mesa e encara: quem sai correndo nesse tempo não apanha.
	await wait(main, 1.0)
	Game.hp = Game.MAX_HP
	e.reset_to(Vector3(40, 0.1, 40))
	e.stop()
	p.force_crouch = true
	p.teleport(c + Vector3(0.4, 0.1, 0.0), PI)
	await wait(main, 0.6)
	p.under_table_seen = true
	e.reset_to(c + Vector3(0.0, 0.1, 2.0))
	e._last_seen_t = e._time
	e._set_state(CorpoSeco.S.CHASE)
	var lifted := false
	for i in 120:
		await main.get_tree().physics_frame
		if e._lift_table != null:
			lifted = true
			break
	check("te achou na mesa: levanta e fica encarando", lifted and Game.hp == Game.MAX_HP)
	p.force_crouch = false
	p.teleport(c + Vector3(0.0, 0.1, -6.0), PI)  # saiu pelo outro lado e correu
	e.frozen = false
	await wait(main, CorpoSeco.TABLE_HOLD + 0.2)
	check("saiu durante a encarada: não leva o golpe", Game.hp == Game.MAX_HP and e._lift_table == null)
	p.force_crouch = false
	p.teleport(c + Vector3(0, 0.1, 3.0), 0.0)
	e.reset_to(Vector3(40, 0.1, 40))
	e.stop()
	# De costas a 1,5 m: não sente mais (antes 2 m bastava).
	Game.hp = Game.MAX_HP
	p.teleport(Vector3(-5.0, 0.1, -14.0), 0.0)
	e.reset_to(Vector3(-5.0, 0.1, -15.5))
	e.rotation.y = 0.0  # olhando para -Z, de costas para o jogador
	e.stop()
	await wait(main, 0.2)
	check("de costas a 1,5 m ele não te vê", not e._can_see_player())


## Rodada 24: porcos gritam com barulho perto (e chamam ele); a palha ele não vasculha.
## Nick (24/12): "bugou na frente do duto, fica andando infinito". Você no duto, ele te
## vendo pela grade: vai até a boca, encara, vasculha o cômodo e larga.
static func _duto_boca(main: Node) -> void:
	var p: Player = main.player
	var e: CorpoSeco = main.enemy
	var casa: Casarao = main.sitio.casa
	var g: Dictionary = casa.vents[0].grates[0]
	for gg in casa.vents[0].grates:
		if absf(gg.room.x - 10.5) < 1.0:
			g = gg  # boca da cozinha (cômodo aberto)
	var duct: Vector3 = g.duct
	var room: Vector3 = g.room
	p.force_crouch = true
	p.teleport(duct + Vector3(2.5, 0.1, 0))  # já engatinhou um pouco para dentro
	await wait(main, 0.5)
	check("jogador dentro do duto", p.in_vent != null)
	var away := (room - duct)
	away.y = 0.0
	e.reset_to(room + away.normalized() * 3.0 + Vector3(0, 0.1, 0))
	e._set_state(CorpoSeco.S.CHASE)
	e._last_seen_pos = p.global_position
	e._last_seen_t = e._time
	var left_chase := -1.0
	var closest := INF
	var walked := 0.0
	var last := e.global_position
	for i in 60 * 16:
		await main.get_tree().physics_frame
		if e.state == CorpoSeco.S.CHASE:
			# Te vendo pela grade o tempo todo (no jogo: a fresta/boca do duto).
			e._last_seen_pos = p.global_position
			e._last_seen_t = e._time
		closest = minf(closest, Vector2(e.global_position.x - room.x, e.global_position.z - room.z).length())
		walked += e.global_position.distance_to(last)
		last = e.global_position
		if left_chase < 0.0 and e.state != CorpoSeco.S.CHASE:
			left_chase = i / 60.0
	check("foi até a boca do duto (%.2f m)" % closest, closest < 1.6)
	check("largou a caçada na boca em vez de andar no lugar (%.1f s)" % left_chase, left_chase > 0.0 and left_chase < 12.0)
	p.force_crouch = false
	e.reset_to(Vector3(40, 0.1, 40))
	e.stop()
	p.teleport(room + away.normalized() * 1.0 + Vector3(0, 0.1, 0))
	await wait(main, 0.3)


static func _chiqueiro(main: Node) -> void:
	var p: Player = main.player
	var e: CorpoSeco = main.enemy
	var ch: Chiqueiro = main.sitio.chiqueiro
	check("3 porcos no chiqueiro", ch.pigs.size() == 3)
	p.teleport(Vector3(-20.0, 0.1, 0.0), 0.0)
	e.reset_to(Vector3(-20.0, 0.1, -10.0))
	e._set_state(CorpoSeco.S.PATROL)
	var got := [false]
	ch.squealed.connect(func(): got[0] = true)
	Game.emit_noise(Vector3(-15.0, 0.1, 0.0), 15.0)
	await wait(main, 0.3)
	check("barulho longe dos porcos: quietos", not got[0])
	Game.emit_noise(ch.pigs[0].global_position + Vector3(2.0, 0.1, 0.0), 15.0)
	await wait(main, 0.3)
	check("barulho perto: os porcos gritam", got[0])
	check("e o grito chama o Corpo-Seco (estado %s)" % CorpoSeco.S.keys()[e.state], e.state in [CorpoSeco.S.INVESTIGATE, CorpoSeco.S.CHASE])
	e._search_center = Chiqueiro.HAY_AT
	e._search_room = Rect2()
	var peek := e._pick_peek_spot()
	check("o monte de palha nunca entra no sorteio de vasculhar", peek != ch.hay)
	e.reset_to(Vector3(40, 0.1, 40))
	e.stop()
	await wait(main, 6.5)  # o "cd" dos porcos


## Rodada 24: armadilhas mudam por noite; latas fazem barulho andando, agachado não.
static func _armadilhas(main: Node) -> void:
	var p: Player = main.player
	var ar: Armadilhas = main.sitio.armadilhas
	ar.place(1)
	var n1 := ar._nodes.map(func(n): return n.position)
	check("noite 1: 2 armadilhas", n1.size() == 2)
	ar.place(3)
	var n3 := ar._nodes.map(func(n): return n.position)
	check("noite 3: 4 armadilhas, em outros lugares", n3.size() == 4 and n3 != n1)
	# Latas num corredor fixo: andando derruba, agachado passa.
	for x in ar._nodes:
		x.queue_free()
	ar._nodes.clear()
	var r := RandomNumberGenerator.new()
	var at := Vector3(4.5, 0.0, -19.0)
	ar._nodes.append(ar._cans(at, false, 2.0, r))
	var heard := [0.0]
	var cb := func(_pos, rad): heard[0] = maxf(heard[0], rad)
	Game.noise_emitted.connect(cb)
	p.force_crouch = true
	p.teleport(at + Vector3(-1.5, 0.1, 0.0), -PI / 2.0)
	await wait(main, 0.4)
	p.teleport(at + Vector3(0.0, 0.1, 0.0), -PI / 2.0)
	await wait(main, 0.4)
	check("agachado passa pelas latas sem barulho", heard[0] < Armadilhas.CAN_NOISE)
	p.force_crouch = false
	p.teleport(at + Vector3(1.5, 0.1, 0.0), PI / 2.0)
	await wait(main, 0.6)
	p.teleport(at + Vector3(0.0, 0.1, 0.0), PI / 2.0)
	await wait(main, 0.4)
	check("andando derruba as latas (barulho %.0f)" % heard[0], heard[0] >= Armadilhas.CAN_NOISE)
	Game.noise_emitted.disconnect(cb)
	ar.night = 0
	ar.place(Game.night())


## Rodada 23: passagem da biblioteca, alçapão da cozinha e rádio do paiol.
static func _segredos(main: Node) -> void:
	var p: Player = main.player
	var e: CorpoSeco = main.enemy
	var sg: CasaraoSegredos = main.sitio.casa.segredos
	e.reset_to(Vector3(40, 0.1, 40))
	e.stop()
	# Passagem: puxa o livro, a estante gira; dentro, empurra o painel do quarto de hóspedes.
	var book: Interactable = SaveGame._pending(main).get("estante")
	check("livro da estante existe", book != null)
	p.teleport(Vector3(-20.6, 0.1, -24.8), PI / 2.0)
	book.used.emit(p)
	await wait(main, 3.0)
	check("a estante gira e abre a passagem", sg.shelf_open and absf(sg._shelf_hinge.rotation.y) > 1.0)
	p.teleport(Vector3(-22.7, 0.1, -24.6), PI)
	await wait(main, 0.5)
	check("dá para entrar na passagem (jogador ficou lá dentro)", p.global_position.x < -22.2 and p.global_position.y > -0.5)
	var panel: Interactable = SaveGame._pending(main).get("painel")
	panel.used.emit(p)
	await wait(main, 1.5)
	check("o painel do quarto de hóspedes abre por dentro", sg.panel_open)
	var map := p.get_world_3d().navigation_map
	var path := NavigationServer3D.map_get_path(map, Vector3(-18.0, 0.1, -25.0), Vector3(-22.7, 0.1, -22.0), true)
	check("o Corpo-Seco consegue entrar na passagem aberta (caminho até %s)" % [path[-1] if path.size() > 0 else "nada"],
		path.size() > 0 and path[-1].distance_to(Vector3(-22.7, 0.06, -22.0)) < 0.6)
	# Alçapão: de cima está preso; de baixo, sobe e abre.
	check("alçapão começa fechado", not sg.trap_open)
	sg._move_rug()
	await wait(main, 0.8)
	check("tirar o tapete mostra o alçapão (argola)", sg.rug_moved and sg._lid_it.visible)
	var hc := CasaraoSegredos.TRAP_HOLE.get_center()
	p.teleport(Vector3(hc.x - 0.3, CasaraoAla.BF + 0.1, hc.y), 0.0)
	await wait(main, 0.4)
	sg._trap_climb(p, true)
	await wait(main, 5.5)
	check("subindo por baixo destranca e sai na cozinha (y %.2f)" % p.global_position.y, sg.trap_open and p.global_position.y > -0.2 and p.global_position.y < 1.0)
	path = NavigationServer3D.map_get_path(map, Vector3(4.0, 0.1, -21.4), Vector3(8.5, 0.1, -21.4), true)
	var over_hole := false
	for q in path:
		if CasaraoSegredos.TRAP_HOLE.grow(-0.05).has_point(Vector2(q.x, q.z)):
			over_hole = true
	check("o caminho dele contorna o buraco do alçapão", path.size() > 0 and not over_hole)
	# Rádio: sem válvula não liga; com ela, na estação certa toca e chama o Corpo-Seco.
	sg._radio_use(p)
	await wait(main, 0.3)
	check("sem válvula o rádio não liga", not sg.radio_on)
	Game.items = {"valvula": true}
	Game.held = "valvula"
	sg._radio_use(p)
	check("encaixa a válvula", sg.radio_valve and not Game.has_item("valvula"))
	sg._radio_use(p)
	await wait(main, 2.8)
	check("liga e fica na estática", sg.radio_on and not sg.radio_playing)
	var guard := 0
	while sg.radio_idx != sg.station and guard < 10:
		sg._radio_use(p)
		guard += 1
	await wait(main, 0.2)
	e.reset_to(Vector3(20.0, 0.1, -10.0))
	e._set_state(CorpoSeco.S.PATROL)
	sg._radio_call_t = 0.0
	await wait(main, 0.4)
	check("na estação certa toca a valsa", sg.radio_playing and sg._radio_snd.playing)
	check("e chama o Corpo-Seco até o paiol (estado %s)" % CorpoSeco.S.keys()[e.state],
		e.state == CorpoSeco.S.INVESTIGATE and Vector2(e._target.x, e._target.z).distance_to(Vector2(CasaraoSegredos.RADIO_AT.x, CasaraoSegredos.RADIO_AT.z)) < 2.5)
	e.reset_to(CasaraoSegredos.RADIO_AT + Vector3(0, -0.8, -1.2))
	await wait(main, 0.3)
	check("ele chegando no rádio, o rádio cala", not sg.radio_on)
	e.reset_to(Vector3(40, 0.1, 40))
	e.stop()


## Caixinha do revólver (rodada 23): o livro de visitas tem o segredo; abre e o revólver aparece.
static func _caixinha(main: Node) -> void:
	var p: Player = main.player
	var sg: CasaraoSegredos = main.sitio.casa.segredos
	var ok := true
	for i in 3:
		var line := "%s. Ficou %d noites." % [CasaraoSegredos.KEY_GUESTS[i], sg.code[i]]
		ok = ok and line in sg.guest_text
	check("o livro de visitas tem as noites certas das 3 visitas (%s)" % [sg.code], ok and sg.code.size() == 3)
	var guns := func(): return main.get_tree().get_nodes_in_group("item_solto").filter(
		func(n): return n.get_meta("item_id") == "revolver" and not n.is_queued_for_deletion())
	check("revólver não está solto antes de abrir", guns.call().is_empty())
	var it: Interactable = sg._box_it
	it.used.emit(p)
	await wait(main, 0.5)
	var cl: CodeLock = main.get_tree().root.find_children("*", "CodeLock", true, false)[0]
	cl.digits = sg.code.duplicate()
	cl._check()
	await wait(main, 1.0)
	check("o segredo abre a caixinha", sg.box_opened)
	check("o revólver aparece dentro da caixinha", not guns.call().is_empty())


## Avó (rodada 24): ver não acorda; luz no rosto ou barulho no quarto sim; fora do quarto
## (inclusive a biblioteca, embaixo dela) ela para; tiro a cala.
static func _avo(main: Node) -> void:
	var p: Player = main.player
	var e: CorpoSeco = main.enemy
	var avo: Avo = main.sitio.casa.oeste.avo
	var a := avo.global_position
	var F := Casarao.F2
	p.force_crouch = false
	p.flashlight.visible = false
	e.reset_to(Vector3(5.0, 0.1, -15.0))
	e._set_state(CorpoSeco.S.PATROL)
	var front := a + avo.global_basis.z * 2.2 + Vector3(0, 0.1, 0)
	p.teleport(front, 0.0)
	await wait(main, 1.5)
	check("na frente dela, quieto e sem luz, a avó não grita", not avo.screaming)
	p.teleport(Vector3(a.x, 0.1, a.z + 0.5), 0.0)  # biblioteca, logo embaixo dela
	p.flashlight.visible = true
	Game.emit_noise(p.global_position, 20.0)
	await wait(main, 1.0)
	check("barulho na biblioteca (embaixo) não acorda a avó", not avo.screaming)
	p.teleport(front, 0.0)
	await wait(main, 0.3)
	Game.emit_noise(p.global_position, 6.0)
	await wait(main, 0.5)
	check("barulho no quarto dela: grita", avo.screaming)
	check("o grito chama o Corpo-Seco (estado %s)" % CorpoSeco.S.keys()[e.state],
		e.state in [CorpoSeco.S.INVESTIGATE, CorpoSeco.S.CHASE] and Vector2(e._target.x, e._target.z).distance_to(Vector2(a.x, a.z)) < 2.0)
	p.teleport(Vector3(-13.0, F + 0.1, -18.0), 0.0)  # corredor, fora do quarto
	await wait(main, 0.6)
	check("saiu do quarto: ela para logo", not avo.screaming)
	avo.shot()
	await wait(main, 0.8)
	p.teleport(front, 0.0)
	Game.emit_noise(p.global_position, 6.0)
	await wait(main, 0.5)
	check("depois do tiro ela fica quieta para sempre", avo.dead and not avo.screaming)
	e.reset_to(Vector3(40, 0.1, 40))
	e.stop()
