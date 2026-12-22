class_name Soak
## Simulações longas (sem gráficos), para achar o que o teste roteirizado não acha:
## `godot --headless --fixed-fps 60 -- --soak ia` : o Corpo-Seco anda, ouve barulhos em
##   lugares sorteados e tem que chegar em todos (acusa se ficar preso ou cair do mapa).
## `godot --headless --fixed-fps 60 -- --soak macaco` : usa tudo que é interagível, em ordem
##   sorteada, com itens sorteados na mão, largando, apanhando e sendo capturado no meio.
## Erros de script aparecem no log do Godot; o resto sai como "SOAK ...".

static func run(main: Node, mode: String) -> void:
	await main.get_tree().process_frame
	await BugTest.fresh(main)
	if mode == "macaco":
		await _monkey(main, 400)
	else:
		await _ai(main, 60)
	print("SOAK fim")
	main.get_tree().quit()


static func _ai(main: Node, trips: int) -> void:
	var e: CorpoSeco = main.enemy
	var p: Player = main.player
	var sitio: SitioBuilder = main.sitio
	e.dev_blind = true
	p.teleport(Vector3(0, CasaraoExtras.ATTIC_Y + 0.05, -20.0))
	e.reset_to(sitio.enemy_spawn)
	var bad := 0
	for i in trips:
		if i == trips / 2:
			# Segunda metade: casa aberta, o sítio inteiro vale.
			sitio.casa._open_exit({"col": sitio.casa._exit_cols[0], "link": sitio.casa._links[0], "hinge": Node3D.new()}, 0.0)
		var pts := sitio.patrol_points
		var to: Vector3 = pts[randi() % pts.size()]
		var from := e.global_position
		e._set_state(CorpoSeco.S.PATROL)
		e._target = to
		e._set_state(CorpoSeco.S.PATROL)
		e._target = to
		var t := 0.0
		var still := 0.0
		var worst := 0.0
		var last := from
		var anchor := from
		var anchor_t := 0.0
		var spins := 0
		var door_to := Vector2(to.x, to.z)
		while e.state == CorpoSeco.S.PATROL and t < 150.0:
			await main.get_tree().physics_frame
			t += 1.0 / 60.0
			still = still + 1.0 / 60.0 if e.global_position.distance_to(last) < 0.004 else 0.0
			worst = maxf(worst, still)
			if still > 1.0 and still < 1.02:
				for k in e.get_slide_collision_count():
					var c := e.get_slide_collision(k)
					var pn := e.agent.get_current_navigation_path()
					print("SOAK parado em %s alvo %s: %s em %s normal %s vel %s wp %s" % [e.global_position.snapped(Vector3.ONE * 0.01), to, (c.get_collider() as Node).get_path(), c.get_position().snapped(Vector3.ONE * 0.01), c.get_normal().snapped(Vector3.ONE * 0.1), e.velocity, pn.slice(e._wp - 1, e._wp + 2)])
			last = e.global_position
			# Rodando no mesmo lugar (vai e volta): mostra o caminho que ele está seguindo.
			if e.global_position.distance_to(anchor) > 1.0:
				anchor = e.global_position
				anchor_t = t
			elif t - anchor_t > 6.0:
				var path := []
				for pp in e.agent.get_current_navigation_path():
					path.append(pp.snapped(Vector3.ONE * 0.01))
				print("SOAK preso em %s vel %s link %s idx %d caminho %s" % [e.global_position.snapped(Vector3.ONE * 0.01), e.velocity.snapped(Vector3.ONE * 0.1),
					e._link_exit, e.agent.get_current_navigation_path_index(), path.slice(0, 6)])
				spins += 1
				anchor_t = t
				if spins > 3:
					break
		var d := Vector2(e.global_position.x, e.global_position.z).distance_to(door_to)
		if d > 1.6 or absf(e.global_position.y - to.y) > 1.2 or worst > 2.0 or spins > 0:
			bad += 1
			print("SOAK FALHA de %s para %s: parou em %s (%.1f s, parado %.1f s)" % [from.snapped(Vector3.ONE * 0.1), to, e.global_position.snapped(Vector3.ONE * 0.1), t, worst])
			if t >= 150.0 or worst > 2.0 or spins > 3:
				e.reset_to(sitio.enemy_spawn)
	print("SOAK ia: %d de %d trajetos com problema" % [bad, trips])


static func _monkey(main: Node, n: int) -> void:
	var ids: Array = Game.ITEM_NAMES.keys()
	for i in n:
		if main.st != main.St.PLAYING:
			if main.st == main.St.CAPTURED:
				await BugTest.wait(main, 0.5)
				continue
			main._show_title()
			await BugTest.fresh(main)
		var p: Player = main.player
		var its: Array = main.world.find_children("*", "Interactable", true, false).filter(
			func(x): return x.collision_layer != 0 and not x.is_queued_for_deletion())
		var it: Interactable = its[randi() % its.size()]
		if randf() < 0.7 and not (it is HideSpot):
			for id in Game.carried():
				if Game.carried().size() >= 2:
					Game.take_item(id)
			var id: String = ids[randi() % ids.size()]
			Game.items[id] = true
			Game.hold(id)
		if p.hidden_in == null and p.input_enabled:
			if main.sitio.casa.is_inside(it.global_position) or it.global_position.x > 300.0:
				p.teleport(it.global_position + it.global_basis.z * 0.8)
			it.use(p)
		await BugTest.wait(main, randf_range(0.05, 2.0))
		if not is_instance_valid(p) or main.player != p:
			continue
		match randi() % 8:
			0:
				main._drop_item(Game.carried()[0]) if not Game.carried().is_empty() else null
			1:
				p.abort_minigame()
			2:
				Game.player_hit.emit(p.global_position + Vector3(1, 0, 0))
			3:
				if randf() < 0.15 and main.st == main.St.PLAYING:
					Game.hp = 1
					main.enemy._catch()
			4:
				main._set_paused(true)
				main._set_paused(false)
			5:
				if p.hidden_in:
					p.hidden_in.exit(p)
			6:
				if main.note_view.visible:
					main._close_note()
		if i % 20 == 0:
			# Depois de tudo parar, o jogador tem que ter o controle de volta.
			if p.hidden_in:
				p.hidden_in.exit(p)
			main._close_note()
			p.abort_minigame()
			await BugTest.wait(main, 14.0)
			if main.st == main.St.PLAYING and main.player == p and not p.input_enabled:
				print("SOAK FALHA jogador travado depois de usar: ", it.get_prompt() if is_instance_valid(it) else "?")
				p.input_enabled = true
				p.tool_busy = false
	print("SOAK macaco: %d usos" % n)

