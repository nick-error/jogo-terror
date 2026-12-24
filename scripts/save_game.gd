class_name SaveGame
extends RefCounted
## Salvamento da partida: um arquivo só, gravado sozinho e lido pelo "Continuar" do menu.
##
## A casa é montada por código a partir de uma semente. Então o arquivo guarda a SEMENTE, e
## não a casa: ao continuar, a mesma casa é montada de novo e cada puzzle já resolvido é
## refeito pelo próprio código do puzzle (sem som, sem barulho e com o tempo acelerado, atrás
## da tela preta). Assim não existe uma segunda versão de cada puzzle só para o salvamento.
## Depois disso os itens são acertados um a um com o que estava no arquivo.
##
## Quando salva: ao acordar em cada noite e, dentro da casa, sempre que algo mudou (item,
## porta, puzzle) e a situação está calma. Nunca em perseguição, escondido ou no meio de uma
## cena, para o jogador não ficar preso num salvamento sem saída.
##
## Puzzle novo: `it.set_meta("passo", "nome")` no Interactable que SOME quando o puzzle é
## resolvido, e uma linha em STEPS (ferramenta que precisa estar na mão). Se ele tem estado
## próprio, também em `_puzzles()` e `_redo()`. Item novo no mundo: `SaveGame.tag(...)`.

## Mudou a planta, os sorteios ou os puzzles de um jeito que estraga partidas antigas? Some 1.
const FORMAT := 3  ## rodada 24: chiqueiro com porcos (sorteio do sítio mudou)
const PATH := "user://partida.save"
const DEV_PATH := "user://partida_teste.save"  ## testes não encostam na partida de quem joga

const CHECK_EVERY := 2.0    ## de quanto em quanto tempo confere se há algo para salvar
const RESAVE := 60.0        ## sem nada novo, ainda guarda a posição a cada minuto
const SAFE_DIST := 10.0     ## o Corpo-Seco tem que estar mais longe que isso (mesmo andar)
const SAFE_SEEN := 15.0     ## e sem ver o jogador há tantos segundos
const SPEED := 20.0         ## tempo acelerado enquanto refaz os puzzles

## Puzzles que se resolvem usando a ferramenta no lugar, na ordem em que são refeitos.
const STEPS := {
	"boneca": "tesoura",
	"cristaleira": "chave_pequena",
	"armario_casal": "chave_armario",
	"tampa_poco": "chave_fenda",
	"grade_duto": "chave_fenda",
	"grade_lavanderia": "",
	"grade_sotao": "pe_de_cabra",
	"fundos": "pe_de_cabra",
	"pregado": "pe_de_cabra",
	"frente": "chave_porta",
	"corrente_porao": "alicate",
	"porteira": "alicate",
	"armarinho": "pe_de_cabra",
	"cofre": "",
	"caixinha": "",
	"estante": "",
	"painel": "",
}

static var _next_check := 0.0
static var _last_key := 0      ## resumo do que estava no último salvamento
static var _last_at := -1.0     ## tempo de jogo (Game.play_time) no último salvamento


# --- marcas nos itens do mundo --------------------------------------------------------------

## Marca um item solto (em cima de um móvel, no chão). `at` = o ponto onde ele foi posto.
static func tag(it: Node3D, id: String, at: Vector3) -> void:
	it.add_to_group("item_solto")
	it.set_meta("item_id", id)
	it.set_meta("base", at - it.global_position)


## Embaralha com o sorteio da partida. O shuffle() comum usa o sorteio global, que não se
## repete: a casa sairia diferente ao continuar.
static func shuffle(a: Array, rng: RandomNumberGenerator) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t = a[i]
		a[i] = a[j]
		a[j] = t


# --- arquivo ---------------------------------------------------------------------------------

static func path() -> String:
	return DEV_PATH if Game.dev_run else PATH


static func exists() -> bool:
	return not read().is_empty()


## {} se não há partida salva, se o arquivo está estragado ou se é de outra versão.
static func read() -> Dictionary:
	if not FileAccess.file_exists(path()):
		return {}
	var f := FileAccess.open(path(), FileAccess.READ)
	if f == null or f.get_length() < 8:
		return {}
	var size := f.get_32()
	if f.get_length() != size + 36:
		return {}  # cortado no meio da gravação
	var sum := f.get_buffer(32)
	var raw := f.get_buffer(size)
	if _sha(raw) != sum:
		return {}
	var d = bytes_to_var(raw)
	return d if d is Dictionary and d.get("format", 0) == FORMAT else {}


## Grava num arquivo provisório e só depois troca: se faltar luz no meio, o anterior fica.
static func _write(d: Dictionary) -> bool:
	var raw := var_to_bytes(d)
	var tmp := path() + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_warning("não deu para salvar: %s" % error_string(FileAccess.get_open_error()))
		return false
	f.store_32(raw.size())
	f.store_buffer(_sha(raw))
	f.store_buffer(raw)
	var ok := f.get_error() == OK
	f.close()
	return ok and DirAccess.rename_absolute(tmp, path()) == OK


static func _sha(raw: PackedByteArray) -> PackedByteArray:
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(raw)
	return h.finish()


static func erase() -> void:
	_last_at = -1.0
	if FileAccess.file_exists(path()):
		DirAccess.remove_absolute(path())


## Segundos de jogo desde o último salvamento desta partida (-1 = ainda não salvou).
static func age() -> int:
	return -1 if _last_at < 0.0 else int(Game.play_time - _last_at)


# --- quando salvar ------------------------------------------------------------------------------

## Partida nova: esquece o último salvamento. `loaded`: acabou de continuar de um.
static func reset_clock(loaded := false) -> void:
	_next_check = CHECK_EVERY
	_last_key = 0
	_last_at = Game.play_time if loaded else -1.0


## Chamado pelo main a cada quadro de jogo.
static func tick(m: Node, delta: float) -> void:
	_next_check -= delta
	if _next_check > 0.0:
		return
	_next_check = CHECK_EVERY
	if calm(m):
		save(m)


## Situação em que dá para voltar sem morrer na hora nem ficar preso numa cena.
static func calm(m: Node) -> bool:
	var p: Player = m.player
	if m.st != m.St.PLAYING or p == null or not p.input_enabled or p.hidden_in != null or p.in_vent != null \
			or p.tool_busy or p.input_hook.is_valid() or not p.is_on_floor():
		return false
	var casa: Casarao = m.sitio.casa
	if casa.extras._dog_run or (casa.puzzles.clock_solved and is_instance_valid(casa.puzzles._door_it)):
		return false
	var e: CorpoSeco = m.enemy
	if e.state == CorpoSeco.S.IDLE:
		return true
	if e.state not in [CorpoSeco.S.PATROL, CorpoSeco.S.TASK, CorpoSeco.S.ROOM] or e.seen_ago() < SAFE_SEEN:
		return false
	var d := e.global_position - p.global_position
	return absf(d.y) > 2.0 or Vector2(d.x, d.z).length() > SAFE_DIST


## Salva se mudou alguma coisa que importa (ou se já faz um minuto).
static func save(m: Node, force := false) -> bool:
	var d := snapshot(m)
	var key := hash([d.casa, d.itens, d.jogo.items, d.jogo.captures, d.jogo.ammo, d.jogo.hp, d.jogo.letters])
	if not force and key == _last_key and age() >= 0 and age() < RESAVE:
		return false
	if not _write(d):
		return false
	_last_key = key
	_last_at = Game.play_time
	return true


# --- o que é salvo --------------------------------------------------------------------------------

const GAME_VARS := ["captures", "ammo", "aggression", "items", "held", "hp", "gate_open", "house_open",
	"recording", "gear_lost", "letters", "play_time", "run_seed"]


static func snapshot(m: Node) -> Dictionary:
	var p: Player = m.player
	var jogo := {}
	for k in GAME_VARS:
		var v = Game.get(k)
		jogo[k] = v.duplicate() if v is Dictionary or v is Array else v
	if not Game.items.has(Game.held):
		jogo.held = ""
	return {
		"format": FORMAT,
		"jogo": jogo,
		"jogador": {"pos": p.global_position, "yaw": p.rotation.y, "agachado": p.crouching,
			"lanterna": p.flashlight.visible, "fita": m._vhs_seconds},
		"casa": _puzzles(m),
		"itens": _items(m),
		"portas": m.sitio.casa.doors.map(func(d: Door): return d._swing if d.is_open and d.locked_by == "" else 0.0),
	}


static func _puzzles(m: Node) -> Dictionary:
	var casa: Casarao = m.sitio.casa
	var ex := casa.extras
	var pend := _pending(m)
	var d := {
		"passos": STEPS.keys().filter(func(k): return not pend.has(k)),
		"jaula": m.cativeiros.cage_latch.done,
		"porao": m.cativeiros.porao_opened,
		"fechaduras": casa.oeste.locked.map(func(l: Door): return not l.pick_lock),
		"susto_bebe": casa.oeste._scare_done,
		"relogio": [casa.puzzles.clock_h, casa.puzzles.clock_m, casa.puzzles.clock_solved],
		"quadro_aberto": not ex.fuse_cover,
		"fusivel": ex.fuse_in,
		"energia": ex.power,
		"exaustor": casa.dutos.fan_knocked,
		"cadeado": casa.dutos.padlock_broken,
		"tanque": m.sitio.fueled,
		"alcapao": casa.segredos.trap_open,
		"tapete": casa.segredos.rug_moved,
		"radio_valvula": casa.segredos.radio_valve,
		"avo_baleada": casa.oeste.avo.dead,
		"cachorro": {"solto": ex.dog_free, "baleado": ex.dog_shot, "comendo": ceilf(ex.dog_eat_t / 30.0) * 30.0},
	}
	if ex.dog_free:
		d.cachorro.pos = ex.dog.global_position
		d.cachorro.yaw = ex.dog.rotation.y
	# Coisas da rodada 21 (sustos da casa e pé de cabra levado para o cativeiro).
	if "keep_tool" in m.cativeiros:
		d.keep_tool = m.cativeiros.get("keep_tool")
	var su = m.get("sustos")
	if su != null:
		d.sustos = [su.etapa, su.portas]
	return d


static func _items(m: Node) -> Dictionary:
	var casa: Casarao = m.sitio.casa
	var st := {}
	for k in casa.stashes:
		var s: Dictionary = casa.stashes[k]
		var full: bool = (s.give as Callable).is_valid()
		# Aberto e com o item ainda lá dentro volta fechado: ao abrir, o item está lá.
		st[k] = [s.get("model", "") if full else "", bool(s.get("shown", false)) and not full]
	var loose := []
	for it in _loose(m):
		loose.append([it.get_meta("item_id"), it.global_position + it.get_meta("base")])
	return {"esconderijos": st, "soltos": loose, "geladeira": casa.extras.fridge_meat,
		"livres": m.sitio._free_stashes.duplicate()}


static func _loose(m: Node) -> Array:
	return m.get_tree().get_nodes_in_group("item_solto").filter(func(n: Node):
		return m.world.is_ancestor_of(n) and not n.is_queued_for_deletion())


## Puzzles ainda por resolver: nome → Interactable.
static func _pending(m: Node) -> Dictionary:
	var out := {}
	for it in m.world.find_children("*", "Interactable", true, false):
		if it.has_meta("passo") and not it.is_queued_for_deletion():
			out[it.get_meta("passo")] = it
	return out


# --- continuar --------------------------------------------------------------------------------------

## O mundo já foi montado com a semente do arquivo. Refaz o que o jogador tinha feito.
static func restore(m: Node, d: Dictionary) -> void:
	var tree := m.get_tree()
	var p: Player = m.player
	var e: CorpoSeco = m.enemy
	e.stop()
	e.set_physics_process(false)  # arrombar o porão o solta: ele andaria acelerado pela casa
	p.input_enabled = false
	p.set_physics_process(false)
	Game.restoring = true
	Engine.time_scale = SPEED
	for i in 2:
		await tree.physics_frame
	_restore_stashes(m, d.itens)
	await _redo(m, d.casa)
	Engine.time_scale = 1.0
	if m.world == null or m.player != p:
		Game.restoring = false
		return
	_restore_loose(m, d.itens)
	_restore_doors(m, d.portas)
	# Por último o estado do jogador: refazer os puzzles gastou e deu itens.
	for k in GAME_VARS:
		if Game.get(k) is Array:
			(Game.get(k) as Array).assign(d.jogo[k])
		elif Game.get(k) is Dictionary:
			Game.set(k, d.jogo[k].duplicate())
		elif k != "held":
			Game.set(k, d.jogo[k])
	Game.hold(d.jogo.held)
	Game.inventory_changed.emit()
	Game.restoring = false
	m.sitio.armadilhas.place(Game.night())  # as armadilhas da noite em que ele estava
	m._vhs_seconds = d.jogador.fita
	p.flashlight.visible = d.jogador.lanterna
	p.teleport(d.jogador.pos + Vector3.UP * 0.03, d.jogador.yaw)
	p.head.rotation.x = 0.0
	p._pitch = 0.0
	p.cam.fov = Game.settings.fov
	p.input_hook = Callable()
	# Estava agachado embaixo de algo baixo: começa agachado e só levanta se couber.
	p.force_crouch = d.jogador.agachado
	p.set_physics_process(true)
	for i in 3:
		await tree.physics_frame
	if m.player != p:
		return
	p.force_crouch = false
	e.set_physics_process(true)
	e.reset_to(m.sitio.farthest_patrol_point(d.jogador.pos, true))
	if m._in_captivity(d.jogador.pos):
		e.stop()
		e.global_position = m.sitio.enemy_spawn


static func _redo(m: Node, c: Dictionary) -> void:
	var tree := m.get_tree()
	var casa: Casarao = m.sitio.casa
	var ex := casa.extras
	var cat: CaptivityBuilder = m.cativeiros
	if c.jaula:
		cat.cage_latch.force_open(m.player)
	if c.porao:
		cat._porao_open(cat._porao_door_col)
	for i in c.fechaduras.size():
		if c.fechaduras[i]:
			var l: Door = casa.oeste.locked[i]
			l.locked_by = ""
			l.pick_lock = false
			l.picked_open.emit()
	if c.cadeado:
		(casa.dutos._padlock.get_meta("on_shot") as Callable).call()
	if c.get("alcapao", false):
		casa.segredos.open_trap(true)
	elif c.get("tapete", false):
		casa.segredos._move_rug()
	if c.get("radio_valvula", false):
		casa.segredos.put_valve()
	if c.get("avo_baleada", false):
		casa.oeste.avo.shot()
	var pend := _pending(m)
	for k in STEPS:
		if k in c.passos and pend.has(k):
			_use(m, pend[k], STEPS[k])
			if k in ["cofre", "caixinha"]:
				for cl in tree.root.find_children("*", "CodeLock", true, false):
					cl._finish(true)
	if c.quadro_aberto:
		_use(m, ex._fuse_it, "chave_fenda")
		while ex.fuse_cover:
			await tree.process_frame
	if c.fusivel:
		_use(m, ex._fuse_it, "fusivel")
	if not c.energia:
		ex.set_power(false)
	if c.exaustor:
		casa.dutos._knock_fan()
	m.sitio.fueled = c.tanque
	casa.puzzles.set_time(c.relogio[0], c.relogio[1])
	if c.susto_bebe:
		casa.oeste.scare()
	_restore_dog(m, c.cachorro)
	if c.has("keep_tool"):
		m.cativeiros.set("keep_tool", c.keep_tool)
	var su = m.get("sustos")
	if su != null and c.has("sustos"):
		su.etapa = c.sustos[0]
		su.portas = c.sustos[1]
		if su.etapa >= 0:
			casa.manequim.global_position = su.MANEQUIM[su.etapa][0]
			casa.manequim.rotation.y = su.MANEQUIM[su.etapa][1]
	# A cena mais comprida é a do relógio (badaladas + portinha: 6,8 s).
	await tree.create_timer(8.0).timeout
	for i in 5:
		await tree.process_frame


## Usa um puzzle com a ferramenta certa na mão. O modelo da mão não é montado: sem ele o
## Player.tool_anim termina na hora.
static func _use(m: Node, it: Interactable, tool: String) -> void:
	Game.items = {} if tool == "" else {tool: true}
	Game.held = tool
	it.used.emit(m.player)


static func _restore_dog(m: Node, c: Dictionary) -> void:
	var ex: CasaraoExtras = m.sitio.casa.extras
	if c.solto:
		ex.release_dog()
		ex._dog_run = false
		ex.dog.global_position = c.pos - Vector3.UP * 0.16  # _lie_down sobe isso ao tombar
		ex.dog.rotation.y = c.yaw
		if not c.baleado:
			ex._lie_down()
	if c.baleado:
		ex.shoot_dog()
	elif c.comendo > 0.0:
		ex.feed_dog()
		ex.dog_eat_t = c.comendo + 8.0  # os 8 s acelerados do carregamento


static func _restore_stashes(m: Node, d: Dictionary) -> void:
	var casa: Casarao = m.sitio.casa
	for k in d.esconderijos:
		if not casa.stashes.has(k):
			continue
		var s: Dictionary = casa.stashes[k]
		var want: String = d.esconderijos[k][0]
		var has: String = s.get("model", "") if (s.give as Callable).is_valid() else ""
		if want == "":
			s.give = Callable()
			s.shown = d.esconderijos[k][1]
			if s.has("on_empty"):
				(s.on_empty as Callable).call()
		elif want != has:
			_put(m, want, k)
	m.sitio._free_stashes = d.livres.duplicate()
	casa.extras.fridge_meat = d.geladeira


## Tira do mundo o que o jogador já tinha pegado e devolve o que estava em outro lugar.
static func _restore_loose(m: Node, d: Dictionary) -> void:
	var left: Array = d.soltos.duplicate()
	for it in _loose(m):
		var at: Vector3 = it.global_position + it.get_meta("base")
		var found := -1
		for i in left.size():
			if left[i][0] == it.get_meta("item_id") and at.distance_to(left[i][1]) < 0.3:
				found = i
				break
		if found >= 0:
			left.remove_at(found)
		else:
			it.queue_free()
	for l in left:
		_put(m, l[0], l[1])
	# Caixas de bala que sobram: a proteção contra ficar sem nenhuma bala usa essa conta.
	if "_ammo_boxes" in m.sitio:
		var n := 0
		for s in m.sitio.casa.stashes.values():
			if (s.give as Callable).is_valid() and s.get("model", "") == "municao":
				n += 1
		m.sitio.set("_ammo_boxes", n + d.soltos.filter(func(l): return l[0] == "municao").size())


static func _put(m: Node, id: String, where) -> void:
	match id:
		"municao":
			m.sitio._place(where, "municao", "Caixa de balas", func(): Game.add_ammo(2))
		"grampo":
			m.sitio._grampo(where)
		"carne" when where is Vector3:
			m.sitio.casa.extras.place_meat(where)
		_:
			if where is Vector3:
				ItemDrop.spawn(m.world, id, where)
			else:
				m.sitio._item(id, where)


static func _restore_doors(m: Node, swings: Array) -> void:
	var doors: Array = m.sitio.casa.doors
	for i in mini(doors.size(), swings.size()):
		var d: Door = doors[i]
		d.is_open = swings[i] != 0.0
		d._swing = swings[i]
		d.hinge.rotation.y = swings[i]
