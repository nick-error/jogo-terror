class_name SaveTest
extends Node
## Dev: `godot -- --savetest`. Joga o SelfTest inteiro guardando uma foto da partida toda vez
## que algo muda na casa; no fim, "continua" de cada foto e confere se voltou tudo igual.
## check() são as checagens curtas do menu e do arquivo, chamadas pelo UiShots.check_ui.

const SHOTS := "user://fotos_partida.bin"

var m: Node
var shots: Array[Dictionary] = []
var _keys := {}
var _t := 0.0


static func run(main: Node) -> void:
	var rec := SaveTest.new()
	rec.m = main
	main.add_child(rec)
	await SelfTest.play(main)
	rec.set_process(false)
	print("SALVAMENTO: %d fotos da partida" % rec.shots.size())
	var f := FileAccess.open(SHOTS, FileAccess.WRITE)
	f.store_var(rec.shots)
	f.close()
	await replay(main, 0, 1)


## `-- --savereplay 0/3`: só a segunda parte, com as fotos do último --savetest. Dá para
## dividir em vários processos (parte/partes), cada um com o seu XDG_DATA_HOME.
static func replay(main: Node, part: int, parts: int) -> void:
	var all: Array = FileAccess.open(SHOTS, FileAccess.READ).get_var()
	for i in range(part, all.size(), parts):
		await _round_trip(main, all[i])
	print("SAVETEST: %d falha(s)" % SelfTest.fails)
	main.get_tree().quit(1 if SelfTest.fails > 0 else 0)


func _process(delta: float) -> void:
	_t -= delta
	if _t > 0.0 or m.st != m.St.PLAYING or m.player == null or m.sitio == null:
		return
	_t = 0.5
	var p: Player = m.player
	var pz: CasaraoPuzzles = m.sitio.casa.puzzles
	if not p.input_enabled or p.input_hook.is_valid() or p.tool_busy or p.hidden_in != null \
			or m.sitio.casa.extras._dog_run or (pz.clock_solved and is_instance_valid(pz._door_it)):
		return
	var d := SaveGame.snapshot(m)
	var key := hash([d.casa, d.itens])
	if not _keys.has(key):
		_keys[key] = true
		shots.append(d)


static func load_shot(main: Node, d: Dictionary) -> bool:
	SaveGame._write(d)
	main._continue_game()
	var t := 0
	while main.st != main.St.PLAYING and t < 2000:
		await main.get_tree().process_frame
		t += 1
	return main.st == main.St.PLAYING


static func _round_trip(main: Node, d: Dictionary) -> void:
	var ok := await load_shot(main, d)
	var bad := diff(d, SaveGame.snapshot(main)) if ok else ["não carregou"]
	SelfTest.check("continua igual: noite %d, %d passos, %d itens soltos%s" % [d.jogo.captures, d.casa.passos.size(),
		d.itens.soltos.size(), "" if bad.is_empty() else "  → " + "; ".join(bad)], bad.is_empty())


## Diferenças entre duas fotos (posição e tempo com folga).
static func diff(a: Dictionary, b: Dictionary) -> Array:
	var out := []
	for k in a.jogo:
		if k == "play_time":
			if absf(a.jogo[k] - b.jogo[k]) > 5.0:
				out.append("tempo de jogo")
		elif a.jogo[k] != b.jogo[k]:
			out.append("%s %s / %s" % [k, a.jogo[k], b.jogo[k]])
	for k in a.casa:
		if k == "cachorro":
			for q in a.casa[k]:
				var x = a.casa[k][q]
				var y = b.casa[k].get(q)
				if (x is Vector3 and x.distance_to(y) > 0.05) or (not x is Vector3 and str(x) != str(y)):
					out.append("cachorro %s %s / %s" % [q, x, y])
		elif a.casa[k] != b.casa[k]:
			out.append("%s %s / %s" % [k, a.casa[k], b.casa[k]])
	if a.itens.esconderijos != b.itens.esconderijos:
		for k in a.itens.esconderijos:
			if a.itens.esconderijos[k] != b.itens.esconderijos[k]:
				out.append("%s %s / %s" % [k, a.itens.esconderijos[k], b.itens.esconderijos[k]])
	if a.itens.livres != b.itens.livres or a.itens.geladeira != b.itens.geladeira:
		out.append("esconderijos livres ou geladeira")
	var left: Array = b.itens.soltos.duplicate()
	for i in a.itens.soltos:
		var hit := left.filter(func(j): return j[0] == i[0] and j[1].distance_to(i[1]) < 0.3)
		if hit.is_empty():
			out.append("faltou %s em %s" % i)
		else:
			left.erase(hit[0])
	for j in left:
		out.append("sobrou %s em %s" % j)
	for i in a.portas.size():
		if signf(a.portas[i]) != signf(b.portas[i]):
			out.append("porta %d %.1f / %.1f" % [i, a.portas[i], b.portas[i]])
	if a.jogador.pos.distance_to(b.jogador.pos) > 0.4:
		out.append("jogador %s / %s" % [a.jogador.pos, b.jogador.pos])
	return out


## Menu e arquivo. Deixa o jogo no menu, sem partida salva.
static func check(main: Node) -> void:
	var tree := main.get_tree()
	SaveGame.erase()
	main._show_title()
	SelfTest.check("sem partida salva: menu sem Continuar", not main.continue_btn.visible and main.play_btn.text == "Jogar")
	main._start_at_house()
	while main.st != main.St.PLAYING:
		await tree.process_frame
	SelfTest.check("acordar já salva a noite", SaveGame.exists())
	var t := 0.0
	while not main.player.input_enabled and t < 25.0:
		await SelfTest.wait(main, 0.25)
		t += 0.25
	var p: Player = main.player
	var casa: Casarao = main.sitio.casa
	# Sai do quarto da jaula e pega uma coisa numa gaveta.
	main.cativeiros.cage_latch.force_open(p)
	main.cativeiros._porao_open(main.cativeiros._porao_door_col)
	p.teleport(Vector3(-3.0, Casarao.F2 + 0.1, -15.0))
	main.enemy.frozen = true
	main.enemy.reset_to(Vector3(8, 0.1, -24))
	Game.give_item("lanterna")
	var from: String = casa.stashes.keys().filter(func(k): return casa.stashes[k].get("model", "") == "linha")[0]
	(casa.stashes[from].give as Callable).call()
	casa.stashes[from].give = Callable()
	await SelfTest.wait(main, 1.0)
	main.enemy._last_seen_t = main.enemy._time
	SelfTest.check("logo depois de ser visto, não salva", not SaveGame.calm(main))
	main.enemy._last_seen_t = -100.0
	main.enemy.state = CorpoSeco.S.CHASE
	SelfTest.check("em perseguição, não salva", not SaveGame.calm(main))
	main.enemy.state = CorpoSeco.S.PATROL
	SaveGame._next_check = 0.0
	await SelfTest.wait(main, 0.3)
	SelfTest.check("pegou um item e está calmo: salva sozinho", SaveGame.read().jogo.items.has("linha"))
	var before := SaveGame.snapshot(main)
	main._set_paused(true)
	SelfTest.check("a pausa diz que a partida está salva", "salva" in main.pause_menu._loss() and SaveGame.age() == 0)
	main._show_title()
	SelfTest.check("menu com Continuar em primeiro", main.continue_btn.visible and main.continue_btn.get_index() < main.play_btn.get_index())
	SelfTest.check("partida nova avisa antes de perder a salva", not main._confirm_new(main.play_btn) and main._confirm_new(main.play_btn))
	main._continue_game()
	while main.st != main.St.PLAYING:
		await tree.process_frame
	var bad := diff(before, SaveGame.snapshot(main))
	SelfTest.check("Continuar volta igual " + "; ".join(bad), bad.is_empty())
	SelfTest.check("e o Corpo-Seco começa longe, sem ter visto", main.enemy.global_position.distance_to(main.player.global_position) > SaveGame.SAFE_DIST
		and main.enemy.state == CorpoSeco.S.PATROL and Engine.time_scale == 1.0 and not Game.restoring)
	await SelfTest.wait(main, 2.0)
	SelfTest.check("o jogador anda depois de continuar", main.player.input_enabled and main.player.is_physics_processing() and main.fade.color.a < 0.05)
	# Arquivo estragado ou de outra versão: o menu só não oferece Continuar.
	var raw := FileAccess.get_file_as_bytes(SaveGame.path())
	raw[60] = raw[60] ^ 0xFF
	var f := FileAccess.open(SaveGame.path(), FileAccess.WRITE)
	f.store_buffer(raw)
	f.close()
	SelfTest.check("arquivo estragado não quebra o menu", not SaveGame.exists())
	before.format = SaveGame.FORMAT + 1
	SaveGame._write(before)
	SelfTest.check("arquivo de outra versão é ignorado", not SaveGame.exists())
	before.format = SaveGame.FORMAT
	SaveGame._write(before)
	main._game_over()
	SelfTest.check("fim de jogo apaga a partida salva", not SaveGame.exists())
	main._show_title()
