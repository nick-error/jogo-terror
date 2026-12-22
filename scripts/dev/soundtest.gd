class_name SoundTest
## Grava a mixagem do jogo de verdade, em trechos marcados, para medir volume e filtros:
##   godot --write-movie t.avi --fixed-fps 30 -- --soundtest=ambiente
## Partes independentes (rode em paralelo): ambiente, efeitos, eco, cacada.
## Cada linha "MARCA nome início fim" (em segundos do vídeo) diz onde medir.

static func _now() -> float:
	return Engine.get_process_frames() / 30.0  # --fixed-fps 30


static func _wait(main: Node, seconds: float) -> void:
	await main.get_tree().create_timer(seconds).timeout


## Grava um trecho com nome. `act` dispara o som; `dur` é quanto medir.
static func _mark(main: Node, label: String, dur: float, act := Callable()) -> void:
	var a := _now()
	if act.is_valid():
		act.call()
	await _wait(main, dur)
	print("MARCA %s %.2f %.2f" % [label, a, _now()])


static func run(main: Node, part: String) -> void:
	main.get_viewport().disable_3d = true  # só o som interessa: sem 3D grava muito mais rápido
	await main.get_tree().process_frame
	if part == "ambiente":
		await _mark(main, "menu", 5.0)
	main.title_screen.visible = false
	Game.new_run()
	Game.captures = 1
	main._begin_night()
	await _wait(main, 2.0)
	var e: CorpoSeco = main.enemy
	var p: Player = main.player
	p.input_enabled = false
	e.frozen = true
	e.global_position = Vector3(-10.0, 0.05, -24.0)
	p.teleport(Vector3(0.0, 0.05, 10.0))
	if part == "ambiente":
		await _wait(main, 6.0)
		await _mark(main, "fora", 5.0)
		p.teleport(Vector3(6.0, 0.05, -20.0))
		await _wait(main, 6.0)
		await _mark(main, "casa", 5.0)
	elif part == "cacada":
		await _wait(main, 1.0)
		# Trilha da caçada sozinha (o alarme do cachorro usa a mesma) e depois com o grito.
		Game.alarm_until_ms = Time.get_ticks_msec() + 600000
		await _wait(main, 1.5)
		await _mark(main, "trilha_cacada", 5.0)
		await _mark(main, "grito_na_trilha", 3.0, func(): e._scream_tick())
	else:
		p.teleport(Vector3(6.0, 0.05, -20.0))
		await _wait(main, 6.0)
		# Cada efeito sozinho, com a música e a ambiência cortadas.
		AudioServer.set_bus_mute(AudioServer.get_bus_index("Musica"), true)
		AudioServer.set_bus_mute(AudioServer.get_bus_index("Ambiente"), true)
	if part == "efeitos":
		await _mark(main, "silencio", 1.0)
		await _mark(main, "passo_terra", 1.0, func(): Sfx.play("passo", -15.0, 0.0))
		await _mark(main, "passo_andando", 1.0, func(): Sfx.play(Sfx.step_for("passo"), -15.0, 0.0))
		await _mark(main, "passo_correndo", 1.0, func(): Sfx.play(Sfx.step_for("passo_forte"), -11.0, 0.0))
		await _mark(main, "porta", 1.6, func(): Sfx.play("porta_abre", -6.0, 0.0))
		await _mark(main, "gaveta", 1.6, func(): Sfx.play("gaveta_abre", -9.0, 0.0))
		await _mark(main, "tiro", 2.0, func(): Sfx.play("tiro", 2.0, 0.0))
		await _mark(main, "golpe", 1.5, func(): Sfx.play("golpe", 0.0, 0.0))
		await _mark(main, "susto", 4.0, func(): Sfx.play("susto", 0.0, 0.0))
		await _mark(main, "jumpscare", 3.5, func(): Sfx.play("jumpscare", 2.0, 0.0))
		await _mark(main, "grito", 3.2, func(): e._scream_tick())
	if part == "eco":
		# O mesmo passo dele, de 4 m: perto, atrás da parede e no andar de cima.
		for w: Array in [["dele_livre", &"Efeitos"], ["dele_parede", &"Parede"], ["dele_andar", &"Andar"]]:
			await _mark(main, w[0], 1.0, func():
				var s := AudioStreamPlayer3D.new()
				s.stream = Sfx.streams["passo_dele_0"]
				s.unit_size = 3.0
				s.bus = w[1]
				main.world.add_child(s)
				s.global_position = p.global_position + Vector3(4, 0, 0)
				s.play())
		# Eco de cada lugar com o mesmo som.
		for room: String in Sfx.ROOMS:
			main.set_process(false)
			for i in 60:
				Sfx.set_room(room, 0.1)
			await _mark(main, "eco_" + room, 2.5, func(): Sfx.play("metal_1", 0.0, 0.0))
	main.get_tree().quit()
