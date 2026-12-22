class_name CasaraoExtras
extends Props
## Rodada 12: os puzzles "simples" que o Nick aprovou, todos em cadeia (um item destrava o
## próximo). Montado depois da ala (precisa das portas do porão).
##
##   - armário trancado no quarto do casal (chave do armário, que vem do ralo) → chave de fenda
##   - geladeira da cozinha com carne (e mais carne na mesa da sala de carnes)
##   - lata de farinha na despensa, colchão rasgado no quarto das crianças (esconderijos)
##   - porta da escada do porão com CORRENTE (alicate). O Corpo-Seco tem a chave do cadeado:
##     abre, passa e tranca de novo atrás dele.
##   - CACHORRO acorrentado no porão: late (alto) e chama o Corpo-Seco. Com carne na mão,
##     ele come (~2,5 min) e fica quieto.
##   - QUADRO DE LUZ na caldeira (tampa parafusada → chave de fenda). Desligar apaga a casa
##     toda e desarma o fio desencapado na maçaneta da porta da adega. Ele vem ver o quadro.
##   - grades de espiar do duto de baixo (cozinha)
##   - SÓTÃO: alçapão no teto do corredor de cima com uma grade pregada (pé de cabra).
##     Lá em cima: alicate e munição. O Corpo-Seco não sobe.

const F2 := Casarao.F2
const BF := CasaraoAla.BF

## Alçapão do sótão no teto do corredor NS do 2º andar (o único lugar com altura lá em
## cima: o telhado de duas águas só dá ~2 m no meio da casa).
const ATTIC_HATCH := Rect2(0.0, -14.6, 1.0, 1.2)
const ATTIC_Y := F2 + Casarao.H2 + 0.14   ## piso do sótão (em cima do forro)
const ATTIC_X := 4.3                       ## meia largura onde dá para ficar em pé
const SKELETON_AT := Vector3(-2.9, ATTIC_Y, -22.5)  ## o sobrevivente das cartas, sentado no sótão
const ATTIC_NOTE_AT := Vector3(-2.45, ATTIC_Y + 0.005, -21.8)
## Grades de espiar no duto de baixo (parede dos fundos, z -28): x de cada uma.
const PEEK_T := [4.0]  ## frestas de espiar na cozinha (rodada 15: o duto não passa mais no escritório)

var casa: Casarao
var power := true
var chain_door: Door
var adega_door: Door
var fuse_at := Vector3.ZERO
var attic_open := false
var attic_spot := Vector3.ZERO      ## onde ficam o alicate e a munição (em cima de um caixote)
var attic_ammo_spot := Vector3.ZERO
var dog: Node3D
var dog_eat_t := 0.0                ## > 0: comendo, quieto
var dog_shot := false               ## levou tiro: deitado, chorando, nunca mais late
var _whimper_cd := 0.0
var _dog_bark_cd := 0.0
var _dog_head: Node3D
var _dog_tail: Node3D
var _dog_t := 0.0
## Rodada 19: cortar a corrente do cachorro com o alicate. Ele dispara escada acima e
## corre pelo térreo latindo (~45 s): o Corpo-Seco vai atrás dos latidos.
var dog_free := false
var _dog_run := false
var _dog_run_t := 0.0
var _dog_path := PackedVector3Array()
var _dog_path_i := 0
var _dog_legs: Array[Node3D] = []
var _dog_chain: MeshInstance3D
var _dog_body: CollisionObject3D
var _dog_last_target := -1
var _dog_nav := Vector3.ZERO    ## posição no caminho do navmesh (o corpo vai no chão)
signal dog_released
var _wire_it: Interactable
var _wire_spark: OmniLight3D
signal power_changed(on: bool)
## Rodada 19: o fusível que falta no quadro (luz negra da sala do cofre).
var fuse_in := false
var fuse_cover := true  ## tampa do quadro ainda parafusada
var _fuse_it: Interactable
var _fuse_slot := Vector3.ZERO
signal fuse_inserted


func build(c: Casarao) -> void:
	casa = c
	stashes = c.stashes
	rng.seed = c.rng.randi()
	_casal_cabinet()
	_fridge()
	_flour_tin()
	_mattress()
	_butcher_meat()
	_chain_door()
	_dog()
	_fuse_box()
	_adega_wire()
	_peek_louvers()
	_attic()
	_notes()


## Chamado pelo Casarao DEPOIS de _lights() (antes rodava dentro de build(), quando as
## lâmpadas do corpo principal da casa ainda nem existiam e só a ala era escurecida).
func dim_bulbs() -> void:
	# O sótão fica na camada visual 2, que as lâmpadas da casa NÃO iluminam: elas ficam logo
	# embaixo do forro e (sem sombra) atravessavam o piso do sótão, enchendo cada pedaço do
	# sótão de luzes até estourar o limite de luzes por objeto. Aí a lanterna não aparecia.
	var bi := 0
	for kit in [casa, casa.ala]:
		for b in (kit as LevelKit)._bulbs:
			b.light_cull_mask = b.light_cull_mask & ~ATTIC_LAYER
			# Rodada 13: casa bem mais escura (lanterna obrigatória). Só 1 em cada 3 lâmpadas
			# ainda funciona (as outras estão queimadas, vidro apagado) e as que sobram são
			# fracas e de alcance curto: só uma pocinha de luz embaixo de cada uma.
			var dead := bi % 3 != 0
			bi += 1
			b.set_meta("base", 0.0 if dead else float(b.get_meta("base")) * 0.2)
			b.light_energy = b.get_meta("base")
			b.omni_range *= 0.7
			if dead:
				b.visible = false
				var g = b.get_meta("glass", null)
				if g is MeshInstance3D:
					(g as MeshInstance3D).material_override = Tex.mat("liso", Vector2.ONE, Color(0.25, 0.22, 0.18))


# --- armário trancado do casal -------------------------------------------------------------

func _casal_cabinet() -> void:
	# Encostado na parede sul do quarto (z -18), de frente para o quarto (-Z).
	var n := _node(Vector3(-5.0, F2, -18.3), PI)
	var W := 0.9
	var H := 1.7
	var D := 0.45
	var wood := Color(0.42, 0.3, 0.2)
	box(Vector3(0, H / 2.0, -D / 2.0 + 0.02), Vector3(W, H, 0.04), "tabua_escura", false, 1, wood, n)   # fundo
	for sx in [-1.0, 1.0]:
		box(Vector3(sx * (W / 2.0 - 0.02), H / 2.0, 0), Vector3(0.04, H, D), "tabua_escura", false, 1, wood, n)
	box(Vector3(0, H - 0.02, 0), Vector3(W, 0.04, D), "tabua_escura", false, 1, wood, n)
	box(Vector3(0, 0.06, 0), Vector3(W, 0.12, D), "tabua_escura", false, 1, wood.darkened(0.2), n)
	box(Vector3(0, H * 0.55, 0), Vector3(W - 0.06, 0.03, D - 0.06), "madeira", false, 1, wood, n)        # prateleira
	box(Vector3(0, H + 0.03, 0.01), Vector3(W + 0.06, 0.06, D + 0.04), "tabua_escura", false, 1, wood.darkened(0.3), n)
	# Coisas velhas na prateleira de cima (para não ficar vazio).
	box(Vector3(-0.2, H * 0.55 + 0.1, -0.05), Vector3(0.25, 0.18, 0.2), "pano", false, 1, Color(0.5, 0.45, 0.4), n)
	cyl(n, Vector3(0.22, H * 0.55 + 0.08, -0.05), 0.05, 0.05, 0.14, "metal", Color(0.4, 0.35, 0.25), 8)
	var doors: Array[Node3D] = []
	for sx in [-1.0, 1.0]:
		var h := Node3D.new()
		n.add_child(h)
		h.position = Vector3(sx * (W / 2.0 - 0.01), 0, D / 2.0)
		box(Vector3(-sx * (W / 4.0 - 0.01), H / 2.0 + 0.04, 0.012), Vector3(W / 2.0 - 0.02, H - 0.12, 0.024), "madeira", false, 1, wood.lightened(0.08), h)
		box(Vector3(-sx * (W / 2.0 - 0.07), H * 0.5, 0.035), Vector3(0.02, 0.1, 0.02), "metal", false, 1, Color(0.5, 0.42, 0.25), h)
		doors.append(h)
	# Fechadura (espelho de latão com buraco).
	box(Vector3(0.05, H * 0.5, D / 2.0 + 0.028), Vector3(0.04, 0.07, 0.006), "metal", false, 1, Color(0.6, 0.5, 0.25), n)
	box(Vector3(0.05, H * 0.5 - 0.01, D / 2.0 + 0.032), Vector3(0.008, 0.025, 0.004), "liso", false, 1, Color.BLACK, n)
	# Colisão só no fundo e nas laterais: com as portas abertas a mão alcança lá dentro.
	_solid(n, Vector3(0, H / 2.0, -D / 2.0 + 0.075), Vector3(W, H, 0.15))
	for sx in [-1.0, 1.0]:
		_solid(n, Vector3(sx * (W / 2.0 - 0.03), H / 2.0, 0), Vector3(0.06, H, D))
	var st := _new_stash("armario_casal")
	var it := Interactable.create(n, n.to_global(Vector3(0, H / 2.0, D / 2.0 + 0.05)), Vector3(W, H, 0.12), "Armário trancado")
	it.set_meta("passo", "armario_casal")
	it.prompt_func = func() -> String:
		return "Destrancar o armário" if Game.holding("chave_armario") else "Armário trancado"
	it.used.connect(func(_p):
		if not Game.holding("chave_armario"):
			Sfx.play("porta_trancada", -8.0)
			return
		Game.take_item("chave_armario")
		Sfx.play("clique", -4.0)
		it.queue_free()
		for k in doors.size():
			var tw := create_tween().set_trans(Tween.TRANS_SINE)
			tw.tween_property(doors[k], "rotation:y", (1.0 if k == 0 else -1.0) * 1.8, 0.7)
		_reveal(st, n, Vector3(0.05, 0.12, 0.0)))


# --- cozinha / despensa / quarto das crianças / carnes ------------------------------------

func _fridge() -> void:
	# Geladeira velha de porta única, encostada nos fundos da cozinha. Frente para +Z.
	var n := _node(Vector3(9.0, 0.06, -27.5), 0.0)
	var W := 0.75
	var H := 1.65
	var D := 0.65
	var white := Color(0.78, 0.76, 0.68)
	box(Vector3(0, H / 2.0 + 0.05, -D / 2.0 + 0.02), Vector3(W, H, 0.04), "liso", false, 1, white, n)
	for sx in [-1.0, 1.0]:
		box(Vector3(sx * (W / 2.0 - 0.02), H / 2.0 + 0.05, 0), Vector3(0.04, H, D), "liso", false, 1, white, n)
	box(Vector3(0, H + 0.03, 0), Vector3(W, 0.06, D), "liso", false, 1, white, n)
	box(Vector3(0, 0.07, 0), Vector3(W, 0.06, D), "liso", false, 1, white, n)
	box(Vector3(0, 0.02, 0.02), Vector3(W - 0.1, 0.04, D - 0.1), "metal", false, 1, Color(0.15, 0.15, 0.15), n)  # pé/rodapé
	# Dentro: paredes manchadas, 2 grades.
	box(Vector3(0, H / 2.0 + 0.05, -D / 2.0 + 0.045), Vector3(W - 0.08, H - 0.1, 0.01), "liso", false, 1, Color(0.55, 0.52, 0.4), n)
	for y in [0.55, 1.05]:
		for i in 7:
			_bar(n, Vector3(-W / 2.0 + 0.06 + i * 0.105, y, -D / 2.0 + 0.06), Vector3(-W / 2.0 + 0.06 + i * 0.105, y, D / 2.0 - 0.06), 0.004, _iron_mat(Color(0.6, 0.6, 0.6)))
	box(Vector3(0.1, 1.06, -0.1), Vector3(0.2, 0.01, 0.15), "liso", false, 1, Color(0.3, 0.05, 0.03), n)  # sangue seco
	# Porta (dobradiça à direita de quem olha).
	var h := Node3D.new()
	n.add_child(h)
	h.position = Vector3(W / 2.0, 0, D / 2.0)
	box(Vector3(-W / 2.0, H / 2.0 + 0.05, 0.03), Vector3(W, H, 0.06), "liso", false, 1, white.lightened(0.05), h)
	box(Vector3(-W + 0.06, H * 0.62, 0.075), Vector3(0.03, 0.35, 0.04), "metal", false, 1, Color(0.7, 0.7, 0.72), h)  # puxador
	box(Vector3(-W / 2.0, H * 0.9, 0.062), Vector3(0.3, 0.06, 0.004), "metal", false, 1, Color(0.6, 0.6, 0.62), h)   # marca
	# Ferrugem.
	box(Vector3(-0.2, 0.3, 0.062), Vector3(0.25, 0.12, 0.004), "liso", false, 1, Color(0.4, 0.22, 0.1), h)
	_solid(n, Vector3(0, H / 2.0 + 0.05, -D / 2.0 + 0.1), Vector3(W, H + 0.1, 0.2))
	for sx in [-1.0, 1.0]:
		_solid(n, Vector3(sx * (W / 2.0 - 0.03), H / 2.0 + 0.05, 0), Vector3(0.06, H + 0.1, D))
	var it := Interactable.create(h, h.to_global(Vector3(-W / 2.0, H / 2.0, 0.08)), Vector3(W, H, 0.1), "")
	it.click_only = true
	it.set_meta("kind", "geladeira")
	var state := {"open": false, "busy": false, "shown": false}
	it.used.connect(func(_p):
		if state.busy:
			return
		state.busy = true
		state.open = not state.open
		Sfx.play_at("armario", n.global_position + Vector3.UP, -4.0, 10.0)
		if state.open and not state.shown:
			state.shown = true
			for k in fridge_meat:
				var meat := {"give": _take_fridge_meat, "label": "Pedaço de carne", "model": "carne"}
				_stash_pickup(n.to_global(Vector3(-0.15 + k * 0.3, 0.56, 0.0)), meat, self)
		var tw := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tw.tween_property(h, "rotation:y", 1.9 if state.open else 0.0, 0.5)
		tw.tween_callback(func(): state.busy = false))


## Carnes que ainda estão na geladeira.
var fridge_meat := 2

func _take_fridge_meat() -> bool:
	if not Game.give_item("carne"):
		return false
	fridge_meat -= 1
	return true


func _flour_tin() -> void:
	# Lata grande de farinha no canto da despensa. Clique tira a tampa.
	var n := _node(Vector3(2.6, 0.06, -20.5), 0.3)
	cyl(n, Vector3(0, 0.25, 0), 0.17, 0.17, 0.5, "metal", Color(0.55, 0.5, 0.35), 12)
	box(Vector3(0, 0.3, 0.171), Vector3(0.2, 0.14, 0.004), "liso", false, 1, Color(0.7, 0.25, 0.15), n)  # rótulo
	box(Vector3(0, 0.3, 0.174), Vector3(0.14, 0.04, 0.003), "liso", false, 1, Color(0.85, 0.8, 0.6), n)
	cyl(n, Vector3(0, 0.44, 0), 0.155, 0.155, 0.01, "liso", Color(0.88, 0.86, 0.8), 12)                   # farinha
	var lid := Node3D.new()
	n.add_child(lid)
	lid.position = Vector3(0, 0.5, 0)
	cyl(lid, Vector3(0, 0.015, 0), 0.18, 0.18, 0.03, "metal", Color(0.5, 0.45, 0.32), 12)
	cyl(lid, Vector3(0, 0.045, 0), 0.03, 0.03, 0.03, "metal", Color(0.3, 0.28, 0.2), 6)
	_solid(n, Vector3(0, 0.25, 0), Vector3(0.34, 0.5, 0.34))
	var st := _new_stash("pote_farinha")
	var it := Interactable.create(n, n.to_global(Vector3(0, 0.45, 0)), Vector3(0.45, 0.2, 0.45), "")
	it.click_only = true
	it.set_meta("kind", "pote")
	it.used.connect(func(_p):
		Sfx.play("metal", -20.0, 0.2)
		var tw := create_tween().set_trans(Tween.TRANS_SINE)
		# A tampa sai e fica encostada em pé do lado da lata.
		tw.tween_property(lid, "position", Vector3(0.24, 0.19, 0.0), 0.4)
		tw.parallel().tween_property(lid, "rotation:z", -1.45, 0.4)
		# O item fica meio enterrado na farinha.
		_reveal(st, n, Vector3(0, 0.43, 0))
		st.gone = true  # não abre de novo: nada mais é escondido aqui
		it.queue_free())


func _mattress() -> void:
	# Cama da direita no quarto das crianças: o colchão tem um rasgo costurado mal.
	# Clique → a mão puxa a costura, o forro abre e o que estava lá dentro aparece.
	var n := _node(Vector3(5.6, F2, -24.95), 0.0)
	var slit := box(Vector3(-0.15, 0.402, -0.25), Vector3(0.36, 0.004, 0.05), "liso", false, 1, Color(0.12, 0.1, 0.08), n)
	for i in 5:
		box(Vector3(-0.31 + i * 0.08, 0.404, -0.25), Vector3(0.008, 0.004, 0.08), "liso", false, 1, Color(0.2, 0.15, 0.12), n)  # pontos
	var st := _new_stash("colchao")
	var it := Interactable.create(n, n.to_global(Vector3(-0.15, 0.43, -0.25)), Vector3(0.5, 0.1, 0.3), "")
	it.click_only = true
	it.set_meta("kind", "colchao")
	it.used.connect(func(_p):
		Sfx.play("rasgo", -6.0, 0.15)
		slit.scale = Vector3(1.0, 1.0, 3.0)
		box(Vector3(-0.15, 0.41, -0.18), Vector3(0.3, 0.02, 0.08), "liso", false, 1, Color(0.7, 0.66, 0.55), n)  # espuma saindo
		_reveal(st, n, Vector3(-0.15, 0.405, -0.3))
		st.gone = true
		it.queue_free())


func _butcher_meat() -> void:
	# 2 pedaços de carne na mesa de açougue da sala de carnes (porão).
	for k in 2:
		place_meat(Vector3(4.6 + k * 0.7, BF + 0.85, -16.6))


func place_meat(at: Vector3) -> void:
	var meat := {"give": func(): return Game.give_item("carne"), "label": "Pedaço de carne", "model": "carne"}
	SaveGame.tag(_stash_pickup(at, meat, self), "carne", at)


# --- porta da escada do porão: corrente -----------------------------------------------------

func _chain_door() -> void:
	chain_door = casa._door(Vector3(14.0, 0, -16.6), false)
	chain_door.locked_by = "Corrente com cadeado"
	chain_door.enemy_key = true  # ele tem a chave do cadeado
	chain_door.locked_area = func(at: Vector3) -> bool:  # patamar da escada e porão
		return at.y < -0.5 or Rect2(14.0, -23.0, 3.0, 7.0).has_point(Vector2(at.x, at.z)) and at.y < 2.5
	# Corrente enrolada na maçaneta + argola no batente, cadeado pendurado (lado do corredor).
	var h := chain_door.hinge
	var chain := Node3D.new()
	h.add_child(chain)
	var iron := _iron_mat(Color(0.35, 0.33, 0.3))
	for i in 9:
		var a := Vector3(0.8 + i * 0.03, 1.2 - i * 0.04, -0.06 - (i % 2) * 0.015)
		var l := torus(chain, a, 0.012, 0.03, "metal", Color(0.4, 0.38, 0.35))
		l.rotation = Vector3(PI / 2.0 if i % 2 == 0 else 0.0, 0.0, 0.6)
	_bar(chain, Vector3(0.78, 1.25, -0.06), Vector3(1.05, 0.9, -0.06), 0.012, iron)
	box(Vector3(1.0, 0.85, -0.07), Vector3(0.07, 0.08, 0.03), "metal", false, 1, Color(0.55, 0.45, 0.2), chain)  # cadeado
	torus(chain, Vector3(1.0, 0.91, -0.07), 0.015, 0.03, "metal", Color(0.6, 0.6, 0.62))
	# Porta na parede x 14, girada 90°: -Z local = -X do mundo = lado do corredor.
	var it := Interactable.create(h, h.to_global(Vector3(0.55, 1.1, -0.15)), Vector3(0.9, 1.2, 0.15), "Corrente com cadeado")
	it.set_meta("passo", "corrente_porao")
	it.prompt_func = func() -> String:
		return "Cortar a corrente (faz barulho)" if Game.holding("alicate") else "Corrente com cadeado"
	it.used.connect(func(pl):
		if not Game.holding("alicate"):
			Sfx.play_at("corrente", it.global_position, -6.0, 8.0)
			return
		await (pl as Player).tool_anim(h.to_global(Vector3(1.0, 0.9, -0.07)))
		Sfx.play("corrente_cai", 0.0)
		Game.emit_noise(it.global_position, 22.0)
		chain_door.locked_by = ""
		chain_door.enemy_key = true
		chain.queue_free()
		it.queue_free()
		# A corrente cortada cai no chão.
		for i in 4:
			var l := torus(self, Vector3(13.6 + i * 0.05, 0.03, -16.3 - i * 0.04), 0.012, 0.03, "metal", Color(0.4, 0.38, 0.35))
			l.rotation.x = PI / 2.0
		chain_cut.emit())

signal chain_cut


# --- cachorro --------------------------------------------------------------------------------

const DOG_AT := Vector3(15.4, BF, -27.4)
const DOG_SEE := 6.0
const DOG_SMELL := 3.0
const DOG_EAT_TIME := 150.0


func _dog() -> void:
	# Vira-lata magro, sarnento, acorrentado numa argola da parede do fundo do corredor do
	# porão, olhando para a escada.
	dog = _node(DOG_AT, 0.0)
	dog.scale = Vector3.ONE * 1.35  # vira-lata grande (antes sumia no escuro)
	# Corpo num tubo só (peito fundo, barriga chupada, costelas marcadas), focinho comprido,
	# orelhas rasgadas e dentes à mostra.
	var fur := Tex.mat("pele", Vector2(2, 2), Color(1.35, 1.15, 0.92))
	var fur_d := Tex.mat("pele", Vector2(1, 1), Color(0.8, 0.66, 0.52))
	var black := Tex.mat("liso", Vector2.ONE, Color(0.02, 0.018, 0.016))
	var rings := [[Vector3(0, 0.44, -0.34), 0.03, 0.04, 0.7], [Vector3(0, 0.45, -0.29), 0.085, 0.09], [Vector3(0, 0.455, -0.20), 0.098, 0.105, 0.9], [Vector3(0, 0.475, -0.08), 0.070, 0.070, 0.7]]
	for i in 5:
		var z := -0.02 + i * 0.045
		rings.append([Vector3(0, 0.455 - i * 0.004, z), 0.085 + i * 0.005, 0.098 + i * 0.009, 0.55])
		rings.append([Vector3(0, 0.455 - i * 0.004, z + 0.018), 0.094 + i * 0.005, 0.108 + i * 0.009, 1.05])
	rings.append_array([[Vector3(0, 0.45, 0.25), 0.098, 0.13], [Vector3(0, 0.51, 0.33), 0.070, 0.085, 0.9], [Vector3(0, 0.56, 0.37), 0.058, 0.066, 0.8]])
	Loft.add(dog, Loft.tube(rings, 10, Vector2(2, 3)), fur)
	for i in 7:  # espinha saltada
		_ball_mesh(dog, Vector3(0, 0.555 + sin(i * 0.5) * 0.008, -0.27 + i * 0.08), Vector3(0.026, 0.03, 0.045)).material_override = fur_d
	_ball_mesh(dog, Vector3(0.075, 0.51, 0.10), Vector3(0.05, 0.09, 0.13)).material_override = Tex.mat("pele", Vector2.ONE, Color(1.5, 0.75, 0.62))  # sarna
	# Pernas penduradas num pivô no quadril (rodada 19: ele corre quando é solto).
	_dog_legs.clear()
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var hip := Node3D.new()
			dog.add_child(hip)
			hip.position = Vector3(sx * 0.075, 0.42, sz * 0.24)
			var back: bool = sz < 0.0
			var kz := 0.035 if back else -0.02     # joelho; o jarrete de trás dobra ao contrário
			var hz := -0.055 if back else 0.0
			Loft.add(hip, Loft.tube([[Vector3(0, 0.04, 0), 0.034, 0.060 if back else 0.045, 0.9], [Vector3(0, -0.09, kz * 0.6), 0.030, 0.045 if back else 0.032],
				[Vector3(0, -0.18, kz), 0.021, 0.024, 0.85], [Vector3(0, -0.28, hz), 0.017, 0.021, 0.85], [Vector3(0, -0.385, hz * 0.6), 0.016, 0.017, 0.7], [Vector3(0, -0.415, hz * 0.6 + 0.02), 0.024, 0.036, 0.6]], 7), fur)
			_dog_legs.append(hip)
	_dog_head = Node3D.new()
	dog.add_child(_dog_head)
	_dog_head.position = Vector3(0, 0.58, 0.36)
	Loft.add(_dog_head, Loft.tube([[Vector3(0, 0.0, -0.04), 0.05, 0.055, 0.8], [Vector3(0, 0.04, 0.02), 0.080, 0.080], [Vector3(0, 0.045, 0.09), 0.076, 0.072],
		[Vector3(0, 0.018, 0.14), 0.046, 0.044, 0.85], [Vector3(0, 0.010, 0.215), 0.034, 0.030], [Vector3(0, 0.008, 0.262), 0.028, 0.024, 0.8]], 9), fur)
	_ball_mesh(_dog_head, Vector3(0, 0.022, 0.265), Vector3(0.036, 0.028, 0.026)).material_override = black   # nariz
	var djaw := Node3D.new()
	_dog_head.add_child(djaw)
	djaw.position = Vector3(0, -0.012, 0.10)
	djaw.rotation.x = 0.16
	Loft.add(djaw, Loft.tube([[Vector3(0, -0.012, 0.0), 0.040, 0.020, 0.8], [Vector3(0, -0.012, 0.09), 0.026, 0.013], [Vector3(0, -0.008, 0.145), 0.017, 0.010]], 7), fur_d)
	box(Vector3(0, 0.004, 0.075), Vector3(0.036, 0.006, 0.12), "liso", false, 1, Color(0.30, 0.05, 0.05), djaw)
	for k in 8:  # dentes de cima e de baixo
		var up := k < 4
		var tx := (0.021 if k % 2 == 0 else -0.021)
		var tz := 0.13 if (k / 2) % 2 == 0 else 0.095
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0045 if up else 0.0
		cone.bottom_radius = 0.0 if up else 0.0045
		cone.height = 0.026
		cone.radial_segments = 4
		cone.rings = 1
		Loft.add(_dog_head if up else djaw, cone, Tex.mat("liso", Vector2.ONE, Color(0.72, 0.66, 0.48)), Vector3(tx, -0.022 if up else 0.008, tz + (0.10 if up else 0.0)))
	for sx in [-1.0, 1.0]:
		# Orelha pontuda (a esquerda caída e rasgada).
		var ear := Loft.add(_dog_head, Loft.tube([[Vector3(0, 0, 0), 0.028, 0.012], [Vector3(0, 0.05, -0.006), 0.022, 0.008, 0.8], [Vector3(sx * 0.008, 0.105, -0.01), 0.003, 0.002, 0.7]], 6), fur_d, Vector3(sx * 0.052, 0.095, 0.015))
		ear.rotation = Vector3(-0.25, 0, sx * -0.25) if sx > 0.0 else Vector3(0.5, 0, 1.15)
		_ball_mesh(_dog_head, Vector3(sx * 0.043, 0.062, 0.128), Vector3(0.036, 0.030, 0.020)).material_override = black
		# Olhos que brilham na lanterna.
		_ball_mesh(_dog_head, Vector3(sx * 0.043, 0.062, 0.137), Vector3(0.018, 0.016, 0.008)).material_override = Tex.mat("liso", Vector2.ONE, Color(0.9, 0.8, 0.3), 1.2)
	_dog_tail = Node3D.new()
	dog.add_child(_dog_tail)
	_dog_tail.position = Vector3(0, 0.49, -0.33)
	Loft.add(_dog_tail, Loft.tube([[Vector3(0, 0, 0.02), 0.020, 0.020], [Vector3(0, -0.06, -0.09), 0.013, 0.013, 0.8], [Vector3(0, -0.17, -0.13), 0.009, 0.009, 0.8], [Vector3(0, -0.24, -0.11), 0.003, 0.003, 0.7]], 6), fur)
	# Coleira, corrente até a argola na parede.
	var collar := torus(dog, Vector3(0, 0.535, 0.345), 0.062, 0.088, "pano", Color(1.1, 0.25, 0.2))
	collar.rotation.x = 1.1
	var ring := Vector3(DOG_AT.x, BF + 0.4, -27.85)
	torus(self, ring, 0.02, 0.05, "metal", Color(0.3, 0.3, 0.3)).rotation.x = PI / 2.0
	_dog_chain = _bar(self, ring, dog.to_global(Vector3(0, 0.5, 0.3)) + Vector3(0, -0.05, 0), 0.01, _iron_mat(Color(0.3, 0.28, 0.25)))
	# Pote de água vazio e osso.
	cyl(self, Vector3(DOG_AT.x + 0.5, BF + 0.04, -27.5), 0.12, 0.1, 0.08, "metal", Color(0.4, 0.4, 0.42), 10)
	box(Vector3(DOG_AT.x - 0.45, BF + 0.02, -26.9), Vector3(0.18, 0.03, 0.04), "liso", false, 1, Color(0.8, 0.78, 0.7))
	var dog_col := _solid(dog, Vector3(0, 0.35, 0), Vector3(0.35, 0.7, 0.8))
	# Tiro no cachorro (rodada 14, pedido do Nick): o Player._shoot chama "on_shot".
	dog_col.get_parent().set_meta("on_shot", shoot_dog)
	_dog_body = dog_col.get_parent() as CollisionObject3D
	# [E] no cachorro: com a carne na mão, joga para ele; com o alicate, corta a corrente.
	var it := Interactable.create(dog, dog.to_global(Vector3(0, 0.45, 0.1)), Vector3(0.6, 0.8, 1.0), "Cachorro")
	it.prompt_func = func() -> String:
		if dog_shot:
			return "Cachorro (ferido)"
		if dog_free:
			return "Cachorro"
		if Game.holding("alicate"):
			return "Cortar a corrente do cachorro (alicate)"
		if dog_eat_t > 0.0:
			return "Cachorro (comendo)"
		return "Jogar a carne para o cachorro" if Game.holding("carne") else "Cachorro"
	it.used.connect(func(pl):
		if dog_shot or dog_free:
			return
		if Game.holding("alicate"):
			await (pl as Player).tool_anim(dog.to_global(Vector3(0, 0.5, 0.3)))
			if not dog_shot and not dog_free:
				release_dog()
			return
		if dog_eat_t > 0.0 or not Game.holding("carne"):
			return
		feed_dog())


## Joga a carne: ele come por DOG_EAT_TIME segundos e não late (o pedaço acaba).
func feed_dog() -> void:
	Game.take_item("carne")
	dog_eat_t = DOG_EAT_TIME
	# A carne no chão, na frente dele (some quando ele termina).
	var m := Node3D.new()
	add_child(m)
	m.global_position = dog.to_global(Vector3(0, 0.0, 0.5))
	m.set_meta("dog_meat", true)
	ItemModels.build("carne", m)
	m.scale = Vector3.ONE * 1.3
	_dog_meat = m
	Sfx.play_at("mastigar", dog.global_position + Vector3.UP * 0.5, -4.0, 10.0)

var _dog_meat: Node3D


func _process(delta: float) -> void:
	super._process(delta)
	if dog == null:
		return
	_dog_t += delta
	_dog_bark_cd -= delta
	if dog_shot:
		# Deitado de lado, em silêncio (Nick: só o ganido na hora do tiro); só a respiração.
		_dog_head.rotation.x = 0.35 + sin(_dog_t * 1.3) * 0.04
		_dog_tail.rotation.y = 0.0
		return
	if dog_free:
		_free_dog_tick(delta)
		return
	if dog_eat_t > 0.0:
		# Comendo: cabeça baixa mastigando, rabo abanando devagar.
		dog_eat_t -= delta
		_dog_head.rotation.x = 0.7 + sin(_dog_t * 7.0) * 0.12
		_dog_tail.rotation.y = sin(_dog_t * 3.0) * 0.4
		if fmod(_dog_t, 2.2) < delta:
			Sfx.play_at("mastigar", dog.global_position + Vector3.UP * 0.5, -10.0, 8.0)
		if dog_eat_t <= 0.0 and _dog_meat:
			_dog_meat.queue_free()
			_dog_meat = null
		return
	var p := get_tree().get_first_node_in_group("player") as Player
	var barking := p != null and _dog_notices(p)
	if barking:
		# Latindo: cabeça para cima e para frente aos trancos, rabo duro.
		var d := p.global_position - dog.global_position
		dog.rotation.y = lerp_angle(dog.rotation.y, atan2(d.x, d.z), delta * 5.0)
		_dog_head.rotation.x = -0.25 + absf(sin(_dog_t * 9.0)) * -0.2
		_dog_tail.rotation.y = 0.0
		if _dog_bark_cd <= 0.0:
			_dog_bark_cd = 5.0  # 4 latidos (~3,6 s) e depois um intervalo
			bark()
	else:
		_dog_head.rotation.x = lerpf(_dog_head.rotation.x, 0.15, delta * 3.0)
		_dog_tail.rotation.y = sin(_dog_t * 1.5) * 0.15


# --- cachorro solto (rodada 19) ----------------------------------------------------------------

const DOG_RUN_TIME := 45.0
const DOG_RUN_SPEED := 4.6
## Pontos do térreo por onde ele corre (sala, hall, jantar, corredor, cozinha, escritório,
## corredor da ala de serviço).
const DOG_RUN_POINTS := [
	Vector3(-8.0, 0.06, -15.5), Vector3(0.0, 0.06, -15.0), Vector3(8.5, 0.06, -13.2),
	Vector3(-6.0, 0.06, -19.0), Vector3(6.0, 0.06, -19.0), Vector3(8.0, 0.06, -23.5),
	Vector3(-9.0, 0.06, -23.0), Vector3(13.0, 0.06, -23.0)]


func release_dog() -> void:
	dog_free = true
	_dog_run = true
	_dog_run_t = DOG_RUN_TIME
	dog_eat_t = 0.0
	if _dog_meat:
		_dog_meat.queue_free()
		_dog_meat = null
	Sfx.play("corrente_cai", -2.0)
	Game.emit_noise(dog.global_position, 18.0)
	if _dog_chain:
		_dog_chain.queue_free()
		_dog_chain = null
	# A ponta da corrente cai na argola.
	_bar(self, Vector3(DOG_AT.x, BF + 0.4, -27.85), Vector3(DOG_AT.x + 0.05, BF + 0.02, -27.6), 0.01, _iron_mat(Color(0.3, 0.28, 0.25)))
	# Enquanto corre não tem colisão (não empurra o jogador nem tranca o corredor).
	_dog_body.collision_layer = 0
	_dog_bark_cd = 2.0  # dá um tempinho para ele sair de perto antes de latir
	_dog_next_target()
	dog_released.emit()


func _dog_next_target() -> void:
	var map := get_world_3d().navigation_map
	var from := NavigationServer3D.map_get_closest_point(map, dog.global_position)
	_dog_nav = from
	for _try in 6:
		var k := rng.randi_range(0, DOG_RUN_POINTS.size() - 1)
		if k == _dog_last_target:
			continue
		var to := NavigationServer3D.map_get_closest_point(map, DOG_RUN_POINTS[k])
		var path := NavigationServer3D.map_get_path(map, from, to, true)
		if path.size() >= 2 and path[path.size() - 1].distance_to(to) < 0.6:
			_dog_last_target = k
			_dog_path = path
			_dog_path_i = 1
			return
	_dog_path = PackedVector3Array()


func _free_dog_tick(delta: float) -> void:
	if not _dog_run:
		# Deitado, quieto (cansado ou derrubado): só respira.
		_dog_head.rotation.x = 0.35 + sin(_dog_t * 1.3) * 0.04
		return
	_dog_run_t -= delta
	# O Corpo-Seco alcançou (rodada 19b, Nick escolheu): ele para e dá o golpe; no golpe o
	# cachorro gane e cai (sem sangue), e fica quieto para sempre. Ele fica olhando.
	for e in get_tree().get_nodes_in_group("corpo_seco"):
		var ce := e as CorpoSeco
		if ce.global_position.distance_to(dog.global_position) < 1.4 and ce.strike_dog(dog.global_position):
			_dog_run = false
			for l in _dog_legs:
				l.rotation.x = 0.0
			_dog_head.rotation.x = -0.3  # encolhe olhando para cima
			get_tree().create_timer(0.25).timeout.connect(func():
				Sfx.play_at("ganido", dog.global_position + Vector3.UP * 0.5, 4.0, 40.0, 10.0)
				_lie_down())
			return
	if _dog_run_t <= 0.0:
		_dog_run = false
		_lie_down()
		return
	if _dog_path_i >= _dog_path.size():
		_dog_next_target()
		if _dog_path.is_empty():
			return
	var tgt := _dog_path[_dog_path_i]
	var pos := _dog_nav
	var to := tgt - pos
	var step := DOG_RUN_SPEED * delta
	var nxt := tgt if to.length() <= step else pos + to.normalized() * step
	# Portas: empurra as fechadas no caminho. TRANCADA (corrente, fechadura, tábuas): não
	# passa; fica arranhando e latindo nela até cansar.
	var blocked := false
	for d in casa.doors:
		var door := d as Door
		if door.is_open:
			continue
		var dd := door.global_position - nxt
		if absf(dd.y) > 1.0 or Vector2(dd.x, dd.z).length() > 0.8:
			continue
		if door.locked_by != "":
			blocked = true
		elif not door._busy:
			door.toggle(dog.global_position, false)
		break
	if blocked:
		var fd := Vector3(to.x, 0, to.z)
		if fd.length() > 0.01:
			dog.rotation.y = lerp_angle(dog.rotation.y, atan2(fd.x, fd.z), delta * 6.0)
		_dog_head.rotation.x = -0.2 + absf(sin(_dog_t * 9.0)) * -0.2
		_dog_legs[1].rotation.x = sin(_dog_t * 14.0) * 0.6  # cava a porta com a pata da frente
		_dog_tail.rotation.y = 0.0
	else:
		_dog_nav = nxt
		if to.length() <= step:
			_dog_path_i += 1
		# O caminho do navmesh fica uns 20-30 cm acima do piso: as patas vão no chão de
		# verdade (o piso do térreo é só visual, 6 cm acima da colisão do sítio).
		var q := PhysicsRayQueryParameters3D.create(_dog_nav + Vector3.UP * 0.5, _dog_nav + Vector3.DOWN * 1.0, 1)
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		var gp: Vector3 = hit.position if not hit.is_empty() else _dog_nav
		if absf(gp.y) < 0.03:
			gp.y = 0.06
		dog.global_position = gp
		var flat := Vector3(to.x, 0, to.z)
		if flat.length() > 0.01:
			dog.rotation.y = lerp_angle(dog.rotation.y, atan2(flat.x, flat.z), delta * 10.0)
		# Galope: pernas da frente e de trás alternando, cabeça balançando.
		var ph := _dog_t * 16.0
		for i in _dog_legs.size():
			var front := i % 2 == 1  # sz +1 = frente
			_dog_legs[i].rotation.x = sin(ph + (0.0 if front else PI)) * 0.7
		_dog_head.rotation.x = -0.1 + sin(ph) * 0.08
		_dog_tail.rotation.y = sin(_dog_t * 10.0) * 0.5
	if _dog_bark_cd <= 0.0:
		_dog_bark_cd = 5.0
		bark()


## Deita de lado (sem som). Volta a ter colisão só para o tiro.
func _lie_down() -> void:
	for l in _dog_legs:
		l.rotation.x = 0.0
	var tw := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(dog, "rotation:z", PI / 2.0 * 0.95, 0.45)
	tw.parallel().tween_property(dog, "position:y", dog.position.y + 0.16, 0.45)
	if dog_free:
		_dog_body.collision_layer = 16


## Polígono chato (no plano XY do pai, virado para +Z) com triangulação do Godot.
func _flat_poly(parent: Node3D, pts: PackedVector2Array, offset: Vector3, col: Color) -> MeshInstance3D:
	var idx := Geometry2D.triangulate_polygon(pts)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3(0, 0, 1))
	for k in range(0, idx.size(), 3):
		# Ordem dos vértices virada para a face apontar para +Z.
		for m in [0, 2, 1]:
			var p2: Vector2 = pts[idx[k + m]]
			st.add_vertex(Vector3(p2.x, p2.y, 0.0))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = mat
	parent.add_child(mi)
	mi.position = offset
	return mi


## Levou tiro: gane alto, tomba de lado e fica deitado chorando. O Corpo-Seco fica mais
## irritado (agressividade +1) e, como todo tiro, vem gritando ver o que foi.
func shoot_dog() -> void:
	if dog_shot:
		return
	dog_shot = true
	dog_eat_t = 0.0
	Sfx.play_at("ganido", dog.global_position + Vector3.UP * 0.5, 6.0, 40.0, 10.0)
	Game.aggression += 1
	_whimper_cd = 5.0
	_dog_run = false
	_lie_down()
	# Poça de sangue baixa-resolução embaixo dele.
	var at := dog.global_position
	for b in [[Vector3(0.05, 0, 0.05), 0.35], [Vector3(-0.2, 0, 0.25), 0.22], [Vector3(0.22, 0, -0.18), 0.18]]:
		var pool := cyl(self, Vector3(at.x, at.y + 0.012, at.z) + b[0], 0.02, 0.02, 0.004, "liso", Color(0.28, 0.01, 0.02), 9)
		create_tween().tween_property(pool, "scale", Vector3(b[1] / 0.02, 1, b[1] / 0.02 * 0.8), 6.0)


## Volume do latido. Era 8 e batia no teto do volume, alto demais (Nick, 22/12).
const BARK_DB := -4.0
const BARK_TOP := -5.0  ## colado no cachorro


## Latido: ouvido da casa toda e chama o Corpo-Seco. A música de perseguição toca junto.
func bark() -> void:
	var at := dog.global_position + Vector3.UP * 0.6
	# unit 14: perde pouco volume com a distância (dá para ouvir da casa toda).
	Sfx.play_at("latido", at, BARK_DB, 70.0, 14.0, BARK_TOP)
	Game.emit_noise(at, 40.0)
	# O latido chama o Corpo-Seco de qualquer canto da casa: ele grita e vem correndo.
	for e in get_tree().get_nodes_in_group("corpo_seco"):
		(e as CorpoSeco).investigate(at, true)
	Game.alarm_until_ms = Time.get_ticks_msec() + 2600


func _dog_notices(p: Player) -> bool:
	if p.hidden_in != null:
		return false
	var head := dog.global_position + Vector3(0, 0.6, 0)
	var eye := p.global_position + Vector3(0, 1.0, 0)
	if absf(p.global_position.y - dog.global_position.y) > 1.6:
		return false
	var d := head.distance_to(eye)
	if d < DOG_SMELL:
		return true
	if d > DOG_SEE:
		return false
	var q := PhysicsRayQueryParameters3D.create(head, eye, 1 | Door.LAYER)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


# --- quadro de luz e fio da adega ------------------------------------------------------------

func _fuse_box() -> void:
	# Na parede oeste da caldeira (x 17), virado para dentro do cômodo (+X).
	var n := _node(Vector3(17.08, BF + 1.2, -27.0), PI / 2.0)
	fuse_at = n.global_position
	var grey := Color(0.4, 0.42, 0.4)
	box(Vector3(0, 0, 0.04), Vector3(0.5, 0.65, 0.08), "metal", false, 1, grey, n)
	# Por dentro: fusíveis de porcelana e a alavanca geral.
	# Rodada 19: falta UM fusível (embaixo à direita): é o circuito da luz negra da sala do
	# cofre. O fusível está escondido no relógio de pêndulo da sala (CasaraoPuzzles).
	for i in 3:
		for j in 2:
			var at := Vector3(-0.12 + i * 0.12, 0.1 - j * 0.16, 0.09)
			if i == 2 and j == 1:
				# Soquete vazio: rosca de latão escura com o buraco preto no meio.
				torus(n, at + Vector3(0, 0, -0.005), 0.018, 0.028, "metal", Color(0.45, 0.36, 0.18)).rotation.x = PI / 2.0
				cyl(n, at + Vector3(0, 0, -0.012), 0.017, 0.017, 0.004, "liso", Color(0.02, 0.02, 0.02), 8).rotation.x = PI / 2.0
				_fuse_slot = at
				continue
			cyl(n, at, 0.025, 0.025, 0.03, "liso", Color(0.46, 0.43, 0.36), 8).rotation.x = PI / 2.0
	var lever := Node3D.new()
	n.add_child(lever)
	lever.position = Vector3(0.0, -0.2, 0.09)
	_bar(lever, Vector3.ZERO, Vector3(0, 0.12, 0.03), 0.012, _iron_mat(Color(0.2, 0.2, 0.2)))
	box(Vector3(0, 0.13, 0.035), Vector3(0.06, 0.035, 0.035), "liso", false, 1, Color(0.6, 0.1, 0.08), lever)
	# Cano de fios subindo.
	_bar(n, Vector3(0, 0.32, 0.04), Vector3(0, 1.4, 0.04), 0.02, _iron_mat(Color(0.3, 0.3, 0.3)))
	# Tampa com 4 parafusos (e um raio de "PERIGO" pintado).
	var cover := Node3D.new()
	n.add_child(cover)
	cover.position = Vector3(0, 0, 0.09)
	# Tampa funda (6,5 cm): rasa, os fusíveis e a alavanca atravessavam a chapa.
	box(Vector3(0, 0, 0.0325), Vector3(0.52, 0.67, 0.065), "metal", false, 1, grey.lightened(0.1), cover)
	box(Vector3(0, 0.08, 0.067), Vector3(0.16, 0.2, 0.004), "liso", false, 1, Color(0.42, 0.31, 0.05), cover)
	_flat_poly(cover, PackedVector2Array([Vector2(0.012, 0.075), Vector2(-0.034, -0.012), Vector2(-0.004, -0.012), Vector2(-0.018, -0.075), Vector2(0.034, 0.016), Vector2(0.004, 0.016)]), Vector3(0, 0.08, 0.071), Color(0.05, 0.04, 0.03))
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			box(Vector3(sx * 0.22, sy * 0.29, 0.068), Vector3(0.025, 0.025, 0.006), "metal", false, 1, Color(0.6, 0.55, 0.4), cover)
	var it := Interactable.create(n, n.to_global(Vector3(0, 0, 0.12)), Vector3(0.55, 0.7, 0.1), "Quadro de luz")
	_fuse_it = it
	it.prompt_func = func() -> String:
		if fuse_cover:
			return "Desparafusar a tampa" if Game.holding("chave_fenda") else "Quadro de luz (tampa parafusada)"
		if not fuse_in and Game.holding("fusivel"):
			return "Colocar o fusível"
		return "Desligar a energia" if power else "Ligar a energia"
	it.used.connect(func(pl):
		if not fuse_cover and not fuse_in and Game.holding("fusivel"):
			# Rosqueia o fusível no soquete vazio (zoom, 3 estalos de rosca).
			var pf := pl as Player
			pf.input_enabled = false
			pf.zoom_to(n.to_global(_fuse_slot), 30.0, 0.4)
			Game.take_item("fusivel")
			var f := Node3D.new()
			n.add_child(f)
			f.position = _fuse_slot + Vector3(0, 0, 0.09)
			cyl(f, Vector3.ZERO, 0.025, 0.025, 0.03, "liso", Color(0.92, 0.9, 0.82), 8).rotation.x = PI / 2.0
			var tw0 := create_tween()
			tw0.tween_property(f, "position:z", _fuse_slot.z, 0.9)
			tw0.parallel().tween_property(f, "rotation:z", TAU * 1.5, 0.9)
			for k in 3:
				await get_tree().create_timer(0.3).timeout
				Sfx.play("clique", -10.0, 0.15)
			fuse_in = true
			fuse_inserted.emit()
			await get_tree().create_timer(0.4).timeout
			pf.zoom_reset()
			pf.input_enabled = true
			return
		if fuse_cover:
			if not Game.holding("chave_fenda"):
				return
			var p := pl as Player
			p.input_enabled = false
			p.zoom_to(n.global_position, 40.0, 0.4)
			await get_tree().create_timer(0.4).timeout
			await p.tool_anim(n.global_position, 4)
			fuse_cover = false
			var tw := create_tween().set_trans(Tween.TRANS_SINE)
			tw.tween_property(cover, "position", Vector3(0.1, -1.15, 0.3), 0.45)
			tw.parallel().tween_property(cover, "rotation", Vector3(-1.4, 0.3, 0.2), 0.45)
			tw.tween_callback(func(): Sfx.play_at("metal", cover.global_position, -8.0, 14.0))
			await get_tree().create_timer(0.5).timeout
			p.zoom_reset()
			p.input_enabled = true
			return
		set_power(not power)
		var tw := create_tween()
		tw.tween_property(lever, "rotation:x", 0.0 if power else PI * 0.8, 0.15))


## Liga/desliga a energia da casa toda. Desligar: as lâmpadas apagam, o fio da adega deixa
## de dar choque, e o Corpo-Seco vem ver o quadro (ele sabe que alguém mexeu).
func set_power(on: bool) -> void:
	if on == power:
		return
	power = on
	Sfx.play_at("disjuntor", fuse_at, 0.0, 20.0)
	for kit in [casa, casa.ala, self]:
		for b in (kit as LevelKit)._bulbs:
			if not b.has_meta("base0"):
				b.set_meta("base0", b.get_meta("base"))
			b.set_meta("base", b.get_meta("base0") if on else 0.0)
			b.light_energy = b.get_meta("base")
			var g = b.get_meta("glass", null)
			if g is MeshInstance3D and float(b.get_meta("base0")) > 0.0:  # queimada fica apagada
				(g as MeshInstance3D).material_override = Tex.mat("liso", Vector2.ONE,
					Color(1.0, 0.82, 0.55) if on else Color(0.25, 0.22, 0.18), 1.6 if on else 0.0)
	if adega_door:
		adega_door.locked_by = "Fio desencapado na maçaneta" if on else ""
	if _wire_it:
		_wire_it.collision_layer = 8 if on else 0
	if _wire_spark:
		_wire_spark.visible = on
	for e in get_tree().get_nodes_in_group("corpo_seco"):
		(e as CorpoSeco).investigate(fuse_at)
	power_changed.emit(on)


func _adega_wire() -> void:
	for d in casa.doors:
		if d.global_position.distance_to(Vector3(8.0, BF, -25.0)) < 0.2:
			adega_door = d
	if adega_door == null:
		push_error("porta da adega não encontrada")
		return
	adega_door.locked_by = "Fio desencapado na maçaneta"
	adega_door.enemy_key = true
	adega_door.locked_area = func(at: Vector3) -> bool:  # adega e sala de carnes
		return at.y < -0.5 and Rect2(2.0, -28.0, 6.0, 12.0).has_point(Vector2(at.x, at.z))
	# Fio descascado enrolado na maçaneta, do lado do cofre (+X do mundo = +Z local da
	# porta). O fio desce do teto pelo batente da dobradiça (que não sai do lugar) e corre
	# pela folha até a maçaneta: preso na folha, vai junto quando a porta abre.
	var h := adega_door.hinge
	var copper := _iron_mat(Color(0.75, 0.42, 0.2))
	var black := _iron_mat(Color(0.05, 0.05, 0.05))
	var hinge_w := h.global_position
	_bar(self, Vector3(8.1, BC_Y - 0.05, hinge_w.z), Vector3(8.1, BF + 1.12, hinge_w.z), 0.008, black)
	_bar(h, Vector3(0.04, 1.12, 0.045), Vector3(0.78, 1.1, 0.045), 0.01, black)
	_bar(h, Vector3(0.78, 1.1, 0.045), Vector3(0.86, 1.08, 0.06), 0.008, copper)
	# Fio de cobre enrolado várias voltas na maçaneta e a ponta solta, brilhando.
	for i in 6:
		var l := torus(h, Vector3(0.86, 1.0 + i * 0.022, 0.05), 0.025, 0.042, "metal", Color(0.95, 0.55, 0.25))
		l.rotation.x = PI / 2.0
	var tip := box(Vector3(0.9, 0.93, 0.07), Vector3(0.012, 0.1, 0.012), "metal", false, 1, Color(0.95, 0.55, 0.25), h)
	tip.rotation.z = 0.5
	# Plaquinha de choque pregada na porta: chapa amarela com borda preta, raio e "PERIGO".
	var plate := Node3D.new()
	h.add_child(plate)
	plate.position = Vector3(0.48, 1.55, 0.03)
	plate.rotation.z = 0.04  # meio torta, pregada às pressas
	box(Vector3(0, 0, 0.0), Vector3(0.3, 0.38, 0.006), "metal", false, 1, Color(0.06, 0.05, 0.04), plate)
	box(Vector3(0, 0, 0.004), Vector3(0.27, 0.35, 0.004), "metal", false, 1, Color(0.95, 0.75, 0.1), plate)
	var tag := Label3D.new()
	tag.text = "PERIGO"
	tag.font_size = 32
	tag.pixel_size = 0.0022
	tag.modulate = Color(0.05, 0.04, 0.03)
	tag.outline_size = 0
	plate.add_child(tag)
	tag.position = Vector3(0, 0.125, 0.008)
	# Raio (o símbolo de alta tensão) embaixo do PERIGO: polígono chato de verdade.
	var bolt := PackedVector2Array([
		Vector2(0.03, 0.09), Vector2(-0.055, -0.005), Vector2(-0.005, -0.005), Vector2(-0.04, -0.12),
		Vector2(0.06, 0.015), Vector2(0.01, 0.015), Vector2(0.05, 0.09)])
	_flat_poly(plate, bolt, Vector3(0, -0.035, 0.008), Color(0.05, 0.04, 0.03))
	for c in [Vector2(-0.12, 0.165), Vector2(0.12, 0.165), Vector2(-0.12, -0.165), Vector2(0.12, -0.165)]:
		box(Vector3(c.x, c.y, 0.008), Vector3(0.014, 0.014, 0.004), "metal", false, 1, Color(0.4, 0.38, 0.35), plate)  # pregos
	_wire_spark = OmniLight3D.new()
	_wire_spark.light_color = Color(0.6, 0.75, 1.0)
	_wire_spark.omni_range = 2.0
	_wire_spark.light_energy = 0.0
	h.add_child(_wire_spark)
	_wire_spark.position = Vector3(0.86, 1.05, 0.2)
	_wire_it = Interactable.create(h, h.to_global(Vector3(0.75, 1.05, 0.14)), Vector3(0.5, 0.5, 0.2), "Fio desencapado na maçaneta")
	_wire_it.used.connect(func(_p):
		if not power:
			return
		# CHOQUE: estalo alto, clarão azul, faz barulho.
		Sfx.play("choque", 2.0)
		Game.emit_noise(_wire_it.global_position, 14.0)
		_wire_spark.light_energy = 6.0
		var tw := create_tween()
		tw.tween_property(_wire_spark, "light_energy", 0.0, 0.35))

const BC_Y := CasaraoAla.BC


func _physics_process(_delta: float) -> void:
	# Faísca de vez em quando no fio ligado (estalinho e brilho azul).
	if power and _wire_spark and randf() < 0.008:
		_wire_spark.light_energy = 2.5
		Sfx.play_at("lampada", _wire_spark.global_position, -10.0, 8.0)
		create_tween().tween_property(_wire_spark, "light_energy", 0.0, 0.12)


# --- grades de espiar no duto de baixo -------------------------------------------------------
# Frestas na parede dos fundos, na altura de quem está agachado no duto. Do duto dá para
# espiar o cômodo (e quem está no cômodo pode te ver pela fresta, se olhar).

const PEEK_Y0 := 0.55
const PEEK_Y1 := 1.05
const PEEK_W := 0.9


func _peek_louvers() -> void:
	# Rodada 15 (Nick: "janelinha horrível e nem dá para ver"): no lugar das aletas
	# inclinadas, uma grade de barras finas verticais numa moldura de ferro, maior e na
	# altura do olho agachado dentro do duto. Dá para ver o cômodo inteiro por ela.
	var iron := _iron_mat(Color(0.22, 0.21, 0.2))
	var rust := _iron_mat(Color(0.35, 0.22, 0.14))
	var w := PEEK_W
	for x in PEEK_T:
		var zf := Casarao.Z0 + 0.13  # face do cômodo
		# Moldura (4 cantoneiras) dos dois lados da parede.
		for zz in [zf, Casarao.Z0 - 0.13]:
			box(Vector3(x, PEEK_Y0 - 0.025, zz), Vector3(w + 0.1, 0.05, 0.03), "metal", false, 1, Color(0.2, 0.19, 0.18))
			box(Vector3(x, PEEK_Y1 + 0.025, zz), Vector3(w + 0.1, 0.05, 0.03), "metal", false, 1, Color(0.2, 0.19, 0.18))
			for sx in [-1.0, 1.0]:
				box(Vector3(x + sx * (w / 2.0 + 0.025), (PEEK_Y0 + PEEK_Y1) / 2.0, zz), Vector3(0.05, PEEK_Y1 - PEEK_Y0 + 0.1, 0.03), "metal", false, 1, Color(0.2, 0.19, 0.18))
		# Barras verticais finas (uma enferrujada) e uma travessa no meio.
		var n := 7
		for k in n:
			var bx: float = float(x) - w / 2.0 + w * (k + 0.5) / n
			_bar(self, Vector3(bx, PEEK_Y0, zf - 0.01), Vector3(bx, PEEK_Y1, zf - 0.01), 0.007, rust if k == 2 else iron)
		_bar(self, Vector3(x - w / 2.0, (PEEK_Y0 + PEEK_Y1) / 2.0, zf - 0.01), Vector3(x + w / 2.0, (PEEK_Y0 + PEEK_Y1) / 2.0, zf - 0.01), 0.006, iron)
		# Parafusos nos cantos.
		for c in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
			box(Vector3(x + c.x * (w / 2.0 + 0.025), (PEEK_Y0 + PEEK_Y1) / 2.0 + c.y * ((PEEK_Y1 - PEEK_Y0) / 2.0 + 0.025), zf + 0.02),
				Vector3(0.018, 0.018, 0.01), "metal", false, 1, Color(0.5, 0.48, 0.44))


# --- sótão -----------------------------------------------------------------------------------

func _attic() -> void:
	var hc := ATTIC_HATCH.get_center()
	var ceil_y := F2 + Casarao.H2
	# Moldura do alçapão no forro + grade pregada por baixo.
	for sz in [-1.0, 1.0]:
		box(Vector3(hc.x, ceil_y - 0.02, hc.y + sz * (ATTIC_HATCH.size.y / 2.0 + 0.03)), Vector3(ATTIC_HATCH.size.x + 0.12, 0.06, 0.06), "madeira", false, 1, Color(0.35, 0.25, 0.18))
	for sx in [-1.0, 1.0]:
		box(Vector3(hc.x + sx * (ATTIC_HATCH.size.x / 2.0 + 0.03), ceil_y - 0.02, hc.y), Vector3(0.06, 0.06, ATTIC_HATCH.size.y), "madeira", false, 1, Color(0.35, 0.25, 0.18))
	var grate := Node3D.new()
	add_child(grate)
	grate.position = Vector3(hc.x, ceil_y - 0.06, hc.y)
	var iron := _iron_mat(Color(0.25, 0.25, 0.25))
	for i in 6:
		var x := -ATTIC_HATCH.size.x / 2.0 + 0.08 + i * (ATTIC_HATCH.size.x - 0.16) / 5.0
		_bar(grate, Vector3(x, 0, -ATTIC_HATCH.size.y / 2.0), Vector3(x, 0, ATTIC_HATCH.size.y / 2.0), 0.012, iron)
	for sz in [-1.0, 1.0]:
		box(Vector3(0, -0.01, sz * (ATTIC_HATCH.size.y / 2.0 - 0.04)), Vector3(ATTIC_HATCH.size.x, 0.03, 0.05), "metal", false, 1, Color(0.25, 0.25, 0.25), grate)
		for sx in [-1.0, 1.0]:
			box(Vector3(sx * 0.45, -0.03, sz * 0.55), Vector3(0.025, 0.025, 0.025), "metal", false, 1, Color(0.4, 0.4, 0.4), grate)  # pregos
	# Escuro lá em cima (tampa do buraco do forro por cima, vista de baixo pela grade).
	var it := Interactable.create(self, Vector3(hc.x, ceil_y - 0.15, hc.y), Vector3(ATTIC_HATCH.size.x, 0.3, ATTIC_HATCH.size.y), "Grade pregada no teto")
	it.set_meta("passo", "grade_sotao")
	it.prompt_func = func() -> String:
		return "Arrancar a grade (faz barulho)" if Game.holding("pe_de_cabra") else "Grade pregada no teto"
	it.used.connect(func(pl):
		if not Game.holding("pe_de_cabra"):
			Sfx.play("metal", -18.0, 0.2)
			return
		await (pl as Player).tool_anim(grate.global_position, 2)
		Sfx.play("tabua", 2.0)
		Sfx.play("metal", 0.0)
		Game.emit_noise(grate.global_position, 22.0)
		var tw := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_property(grate, "position:y", F2 + 0.03, 0.4)
		tw.parallel().tween_property(grate, "rotation", Vector3(0.1, 0.5, 0.15), 0.4)
		it.queue_free()
		_open_attic())
	_attic_room()


## Grade arrancada: desce a escada de corda; [E] nela sobe (e lá em cima, [E] desce).
func _open_attic() -> void:
	attic_open = true
	var hc := ATTIC_HATCH.get_center()
	var rope := Node3D.new()
	add_child(rope)
	rope.position = Vector3(hc.x, F2 + Casarao.H2, hc.y)
	var mat := Tex.mat("palha", Vector2.ONE, Color(0.55, 0.45, 0.3))
	for sx in [-0.2, 0.2]:
		_bar(rope, Vector3(sx, 0.1, 0), Vector3(sx, -Casarao.H2 + 0.1, 0.08), 0.012, mat)
	for i in 7:
		var y := -0.3 - i * 0.36
		_bar(rope, Vector3(-0.2, y, 0.01 * i), Vector3(0.2, y, 0.01 * i), 0.015, Tex.mat("madeira"))
	var up := Interactable.create(self, Vector3(hc.x, F2 + 1.2, hc.y), Vector3(0.6, 2.2, 0.4), "Subir para o sótão")
	up.used.connect(func(pl): _climb(pl as Player, true))
	var down := Interactable.create(self, Vector3(hc.x, ATTIC_Y + 0.2, hc.y), Vector3(ATTIC_HATCH.size.x, 0.4, ATTIC_HATCH.size.y), "Descer")
	down.used.connect(func(pl): _climb(pl as Player, false))


## Sobe ou desce a escada de corda (cena curta: o jogador sobe/desce reto pelo buraco e
## dá um passo para o lado). A física do jogador fica parada durante a cena.
func _climb(p: Player, going_up: bool) -> void:
	if not p.input_enabled:
		return
	var hc := ATTIC_HATCH.get_center()
	p.input_enabled = false
	p.set_physics_process(false)
	var top := Vector3(hc.x, ATTIC_Y + 0.05, hc.y)
	var bottom := Vector3(hc.x, F2 + 0.05, hc.y)
	var path: Array[Vector3] = []
	if going_up:
		path.assign([bottom, top, top + Vector3(0, 0, -1.0)])
	else:
		path.assign([top, bottom, bottom + Vector3(0, 0, -0.9)])
	Sfx.play("ev_rangido", -6.0)
	var tw := create_tween().set_trans(Tween.TRANS_SINE)
	tw.tween_property(p, "global_position", path[0], 0.35)
	tw.tween_property(p, "global_position", path[1], 1.1)
	tw.tween_callback(func(): Sfx.play("passo_madeira_forte", -14.0))
	tw.tween_property(p, "global_position", path[2], 0.4)
	await tw.finished
	p.velocity = Vector3.ZERO
	p.set_physics_process(true)
	p.input_enabled = true


const ATTIC_LAYER := 2


func _attic_room() -> void:
	var before := get_child_count()
	_attic_room_build()
	for i in range(before, get_child_count()):
		_set_layer(get_child(i))


func _set_layer(n: Node) -> void:
	if n is VisualInstance3D and not n is Light3D:
		(n as VisualInstance3D).layers = ATTIC_LAYER
	for c in n.get_children():
		_set_layer(c)


func _attic_room_build() -> void:
	var y := ATTIC_Y
	var z0 := Casarao.Z0 + 0.4
	var z1 := Casarao.Z1 - 0.4
	var hc := ATTIC_HATCH.get_center()
	# Assoalho de tábuas soltas (com o buraco do alçapão).
	var area := Rect2(-ATTIC_X - 0.3, z0, (ATTIC_X + 0.3) * 2.0, z1 - z0)
	# Em pedaços pequenos: um piso grande pega luz demais das lâmpadas dos cômodos de baixo
	# (limite de luzes por objeto) e aí a lanterna não aparece nele.
	for r in CasaraoAla._minus(area, ATTIC_HATCH):
		var rc: Rect2 = r
		var nx := maxi(1, int(ceil(rc.size.x / 1.6)))
		var nz := maxi(1, int(ceil(rc.size.y / 1.6)))
		for ix in nx:
			for iz in nz:
				var tw := rc.size.x / nx
				var td := rc.size.y / nz
				var c := Vector2(rc.position.x + tw * (ix + 0.5), rc.position.y + td * (iz + 0.5))
				box(Vector3(c.x, y - 0.03, c.y), Vector3(tw, 0.06, td), "madeira", true, 1, Color(0.62, 0.52, 0.42))
	# Tira o forro do corredor em cima do buraco (o forro é só visual: tampa com um vão).
	# (O forro do corredor NS é uma caixa só; por cima dele passa este assoalho. O buraco
	# fica escuro por cima da grade porque o assoalho tem o vão e o telhado é longe.)
	# Paredes de tábua (visíveis) onde o telhado fica baixo demais e nas pontas. Antes eram
	# só colisão invisível e o chão parecia acabar num vazio preto (Nick, rodada 13).
	var wall_col := Color(0.5, 0.42, 0.34)
	var knee_h := 2.85 * (1.0 - (ATTIC_X + 0.15) / (((Casarao.X1 - Casarao.X0) + 1.2) / 2.0)) + 0.1
	for sx in [-1.0, 1.0]:
		_solid(self, Vector3(sx * (ATTIC_X + 0.1), y + 1.5, (z0 + z1) / 2.0), Vector3(0.2, 3.0, z1 - z0))
		for k in 6:
			var zl := (z1 - z0) / 6.0
			box(Vector3(sx * (ATTIC_X + 0.04), y + knee_h / 2.0, z0 + zl * (k + 0.5)), Vector3(0.06, knee_h, zl), "madeira", false, 1, wall_col)
			# Montante (ripa vertical) a cada pedaço.
			box(Vector3(sx * (ATTIC_X - 0.01), y + knee_h / 2.0, z0 + zl * k + 0.05), Vector3(0.05, knee_h, 0.08), "madeira", false, 1, wall_col.darkened(0.3))
	var hw2 := ((Casarao.X1 - Casarao.X0) + 1.2) / 2.0
	for z in [z0 - 0.04, z1 + 0.04]:
		_solid(self, Vector3(0, y + 1.5, z + (-0.06 if z < -20.0 else 0.06)), Vector3(ATTIC_X * 2.0 + 0.4, 3.0, 0.2))
		# Oitão em ripas verticais até o telhado (a altura segue a inclinação).
		for k in 15:
			var x := -ATTIC_X - 0.1 + (k + 0.5) * (ATTIC_X * 2.0 + 0.2) / 15.0
			var hh := 2.85 * (1.0 - (absf(x) + 0.3) / hw2) + 0.1
			box(Vector3(x, y + hh / 2.0, z), Vector3((ATTIC_X * 2.0 + 0.2) / 15.0 + 0.01, hh, 0.05), "madeira", false, 1, wall_col.darkened(0.1 * (k % 2)))
	# Telhado por dentro: o telhado de fora só tem faces para fora. Aqui, tábuas inclinadas
	# rentes por baixo dele, em fatias ao longo de Z (objeto grande demais pega luz demais
	# das lâmpadas de baixo e a lanterna some nele), e os oitões das pontas em ripas.
	var hw := ((Casarao.X1 - Casarao.X0) + 1.2) / 2.0
	var by := F2 + Casarao.H2 + 0.15
	var sl := atan2(2.85, hw)
	var slen := sqrt(hw * hw + 2.85 * 2.85)
	var nseg := 8
	var zz0 := z0 - 0.3
	var segd := (z1 - z0 + 0.6) / nseg
	var plank := Color(0.42, 0.35, 0.3)
	for i in nseg:
		var zc := zz0 + segd * (i + 0.5)
		for sx in [-1.0, 1.0]:
			var b := box(Vector3(sx * hw / 2.0, by + 2.85 / 2.0 - 0.06, zc), Vector3(slen, 0.04, segd), "tabua_escura", false, 1, plank)
			b.rotation.z = -sx * sl
	for z in [zz0, zz0 + segd * nseg]:
		for k in 13:
			var x := -4.8 + k * 0.8
			var hh := 2.85 * (1.0 - (absf(x) + 0.4) / hw)
			box(Vector3(x, by + hh / 2.0, z), Vector3(0.8, hh, 0.04), "tabua_escura", false, 1, plank.darkened(0.15))
	# Caibros (vigas inclinadas, rentes ao telhado de dentro) e a cumeeira.
	var half_w := ((Casarao.X1 - Casarao.X0) + 1.2) / 2.0
	var base_y := F2 + Casarao.H2 + 0.15
	var slope := atan2(2.85, half_w)
	for i in 8:
		var z := z0 + 0.3 + i * (z1 - z0 - 0.6) / 7.0
		for sx in [-1.0, 1.0]:
			var cx: float = sx * 3.0
			var cy := base_y + 2.85 * (1.0 - 3.0 / half_w) - 0.07
			var b := box(Vector3(cx, cy, z), Vector3(6.2, 0.1, 0.08), "madeira", false, 1, Color(0.5, 0.4, 0.3))
			b.rotation.z = -sx * slope
	box(Vector3(0, base_y + 2.85 - 0.12, (z0 + z1) / 2.0), Vector3(0.12, 0.12, z1 - z0), "madeira", false, 1, Color(0.45, 0.35, 0.25))
	# Tralha: caixotes, mala velha, cadeira de balanço quebrada, um berço, lençóis, ratos.
	_carton(Vector3(-3.4, y, -25.5), 0.2, Vector3(0.7, 0.6, 0.6))
	_carton(Vector3(-3.3, y + 0.6, -25.5), -0.3, Vector3(0.5, 0.4, 0.45), true)
	_carton(Vector3(3.5, y, -22.0), 0.1, Vector3(0.6, 0.5, 0.6), true)
	_carton(Vector3(-3.5, y, -16.0), 0.4, Vector3(0.6, 0.5, 0.5))
	box(Vector3(2.8, y + 0.15, -26.5), Vector3(0.8, 0.3, 0.5), "pele", true, 1, Color(0.35, 0.22, 0.15))   # mala
	box(Vector3(2.8, y + 0.31, -26.5), Vector3(0.82, 0.02, 0.1), "metal", false, 1, Color(0.5, 0.45, 0.3))
	_chair(Vector3(-2.0, y, -20.0), 1.2, true)
	# Berço velho com um lençol manchado.
	var crib := _node(Vector3(3.2, y, -17.5), -0.3)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			box(Vector3(sx * 0.35, 0.45, sz * 0.6), Vector3(0.05, 0.9, 0.05), "madeira", false, 1, Color(0.7, 0.65, 0.55), crib)
	for i in 9:
		box(Vector3(-0.35, 0.55, -0.55 + i * 0.137), Vector3(0.02, 0.5, 0.02), "madeira", false, 1, Color(0.7, 0.65, 0.55), crib)
		box(Vector3(0.35, 0.55, -0.55 + i * 0.137), Vector3(0.02, 0.5, 0.02), "madeira", false, 1, Color(0.7, 0.65, 0.55), crib)
	box(Vector3(0, 0.3, 0), Vector3(0.7, 0.06, 1.2), "pano", false, 1, Color(0.6, 0.55, 0.5), crib)
	box(Vector3(0.1, 0.335, 0.2), Vector3(0.3, 0.005, 0.25), "liso", false, 1, Color(0.3, 0.05, 0.03), crib)
	_solid(crib, Vector3(0, 0.45, 0), Vector3(0.75, 0.9, 1.25))
	# Caixote onde ficam o alicate e a munição (perto da parede, à vista da lanterna).
	_carton(Vector3(-2.6, y, -13.6), 0.0, Vector3(0.8, 0.55, 0.6))
	attic_spot = Vector3(-2.75, y + 0.55, -13.6)
	attic_ammo_spot = Vector3(-2.35, y + 0.55, -13.55)
	# Poeira, cocô de rato e manchas.
	for _i in 14:
		var m := box(Vector3(rng.randf_range(-ATTIC_X, ATTIC_X), y + 0.002, rng.randf_range(z0, z1)),
			Vector3(rng.randf_range(0.2, 0.8), 0.003, rng.randf_range(0.2, 0.6)), "liso", false, 1,
			Color(0.08, 0.07, 0.05) if rng.randf() < 0.7 else Color(0.2, 0.03, 0.02))
		m.rotation.y = rng.randf() * PI
	# Um fio de luz vindo do alçapão (de baixo) para achar a saída no escuro.
	glow_light(Vector3(hc.x, y + 0.3, hc.y), 0.15, Color(1.0, 0.8, 0.6), 2.5)


# --- bilhetes do sobrevivente -----------------------------------------------------------------
# Rodada 13 (Nick): dica do sótão. Três folhas de caderno de um homem que ficou preso aqui
# antes; uma delas conta que ele se escondeu no sótão (alçapão no teto do corredor de cima).
# Ler não pausa o jogo.

## Cartas do sobrevivente (rodada 15, texto pedido pelo Nick). Ordem em que se acham:
## 1) costura, a sala logo depois do cativeiro; 2) criado-mudo do quarto do casal;
## 3) escrivaninha do escritório (dica do sótão); 4) no sótão, do lado do esqueleto dele.
const NOTES := [
	["Não sei quantos dias se passaram. Perdi a conta. A última coisa de que me lembro é a estrada de terra, de noite, voltando pra casa de carro. Eu estava perdido fazia uma hora, procurando a placa da cidade. Aí tinha um bicho no meio da estrada. Em pé. Magro, comprido demais pra ser gente. Pisei no freio... e do nada tudo ficou preto.\n\nAcordei aqui, trancado num quarto com uma jaula. Até agora não sei se isso é alguma brincadeira de mau gosto. Não pode ser de verdade.\n\nEstou com muita fome. A casa fede a coisa podre, um cheiro doce que gruda na garganta. De noite ela faz barulho: tábua estalando, porta batendo, alguma coisa arrastando lá embaixo. Vou escrever tudo o que eu descobrir. Se eu não sair, pelo menos alguém vai saber.\n\n— R.",
		Vector3(-4.15, F2 + 0.785, -17.55), 0.25],
	["Agora eu já vi ele direito. Não é gente. É seco, a pele grudada no osso, escura feito couro velho. Os olhos brilham no escuro, amarelos, igual bicho do mato na luz do farol. Anda curvado, devagar, de cômodo em cômodo, abrindo as portas.\n\nO que aprendi até agora:\nEle ouve MUITO bem. Qualquer barulho e ele vem. Se você correr, ele escuta os passos e segue até onde você parou. Andar agachado é mais seguro.\nQuando ele perde você de vista, ele não vai embora. Fica rondando o cômodo, parado, virando a cabeça. Às vezes abre um armário.\nQuando ele grita, é porque te achou. Aí não tem o que pensar: corre.\n\nEstou com medo. Muito medo. Quase não durmo, e quando durmo acordo achando que ele está do lado da cama.\n\n— R.",
		Vector3(-11.5, F2 + 0.6, -25.6), 0.2],
	["Descobri um sótão. Fica no teto do corredor do segundo andar, perto da frente da casa. Dá pra ver o alçapão lá em cima, mas pregaram tudo por baixo, tábua e grade, bem pregado. Na mão não sai. Tentei com uma faca de cozinha e quase quebrei o dedo.\n\nAi, como eu queria ter um pé de cabra...\n\nTenho certeza de que ele não vai lá em cima. Os outros cômodos ele revira todo dia, mas embaixo do alçapão ele só passa direto. Se eu conseguir subir, talvez eu tenha um lugar pra respirar. Vou procurar alguma ferramenta pela casa. Tem que ter alguma coisa nesse lugar.\n\n— R.",
		Vector3(-8.75, 0.85, -27.25), -0.3],
	["FINALMENTE. Encontrei um lugar onde ele não sobe!! Ele parou embaixo do alçapão, ficou olhando pra cima um tempão... e foi embora. Pela primeira vez em dias eu dormi.\n\nLá no porão tem um cachorro acorrentado. Não parece nada amigável: late pra tudo, e quando ele late, aquela coisa vem correndo. Talvez ele aceite uns pedaços de carne da cozinha e fique quieto.\n\nEstou com tanta fome que a barriga já nem dói mais. Tem carne na geladeira e pendurada no porão, mas não tenho coragem. Está crua, verde, cheia de bicho. Não sei nem de que animal é. Não quero saber.\n\nSinto muita falta da minha família. Da minha mulher, das crianças, da comida da minha mãe no domingo. Se alguém achar isso: diz a eles que eu tentei. Diz que eu tentei de verdade.\n\n— R.",
		ATTIC_NOTE_AT, 0.5],
]


func _notes() -> void:
	for k in NOTES.size() - 1:
		_note(NOTES[k][1], NOTES[k][2], NOTES[k][0])
	# A última carta e o esqueleto ficam no sótão: camada visual do sótão (ver _attic_room).
	var before := get_child_count()
	var last: Array = NOTES[NOTES.size() - 1]
	_note(last[1], last[2], last[0])
	_skeleton(SKELETON_AT, PI / 2.0)
	for i in range(before, get_child_count()):
		_set_layer(get_child(i))


## Esqueleto sentado encostado no caixote, pernas esticadas, braços caídos, restos da
## camisa e um sapato. Ossos com cor de osso velho; nada de sangue.
func _skeleton(at: Vector3, yaw: float) -> void:
	var n := _node(at, yaw)
	var bone := Tex.mat("liso", Vector2.ONE, Color(0.78, 0.74, 0.62))
	var bone_d := Tex.mat("liso", Vector2.ONE, Color(0.55, 0.5, 0.4))
	# Caixote nas costas.
	_carton(at + (n.global_basis * Vector3(0, 0, -0.35)), yaw, Vector3(0.6, 0.55, 0.4))
	# Bacia no chão e coluna inclinada para trás, encostada.
	box(Vector3(0, 0.1, 0.0), Vector3(0.3, 0.12, 0.16), "liso", false, 1, Color(0.78, 0.74, 0.62), n)
	var neck := Vector3(0, 0.68, -0.14)
	_bar(n, Vector3(0, 0.14, -0.02), neck, 0.022, bone)
	for k in 6:
		var t := 0.32 + k * 0.055
		var c := Vector3(0, 0.14, -0.02).lerp(neck, t + 0.2)
		var w := 0.14 - absf(k - 2.0) * 0.012
		_bar(n, c + Vector3(-w, -0.03, 0.06), c + Vector3(0, 0.0, -0.01), 0.008, bone)
		_bar(n, c + Vector3(w, -0.03, 0.06), c + Vector3(0, 0.0, -0.01), 0.008, bone)
		_bar(n, c + Vector3(-w, -0.03, 0.06), c + Vector3(-0.02, -0.05, 0.11), 0.007, bone)
		_bar(n, c + Vector3(w, -0.03, 0.06), c + Vector3(0.02, -0.05, 0.11), 0.007, bone)
	# Crânio caído de lado, com órbitas e mandíbula.
	var head := Node3D.new()
	n.add_child(head)
	head.position = neck + Vector3(0, 0.1, 0.02)
	head.rotation = Vector3(0.35, 0.0, 0.45)
	var sk := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.09
	sm.height = 0.2
	sm.radial_segments = 10
	sm.rings = 6
	sk.mesh = sm
	sk.material_override = bone
	head.add_child(sk)
	box(Vector3(0, -0.07, 0.05), Vector3(0.1, 0.06, 0.08), "liso", false, 1, Color(0.75, 0.71, 0.6), head)  # face
	for sx in [-1.0, 1.0]:
		box(Vector3(sx * 0.033, -0.005, 0.083), Vector3(0.035, 0.03, 0.02), "liso", false, 1, Color(0.05, 0.04, 0.03), head)  # órbitas
	box(Vector3(0, -0.045, 0.092), Vector3(0.018, 0.022, 0.01), "liso", false, 1, Color(0.05, 0.04, 0.03), head)  # nariz
	var jaw := box(Vector3(0, -0.12, 0.05), Vector3(0.085, 0.025, 0.07), "liso", false, 1, Color(0.72, 0.68, 0.57), head)
	jaw.rotation.x = 0.35  # boca aberta
	# Ombros e braços caídos ao lado do corpo.
	var sh := neck + Vector3(0, -0.05, 0.0)
	for sx in [-1.0, 1.0]:
		var s0 := sh + Vector3(sx * 0.17, 0, 0)
		_bar(n, sh, s0, 0.012, bone)  # clavícula
		var el := s0 + Vector3(sx * 0.05, -0.27, 0.05)
		_bar(n, s0, el, 0.017, bone)
		var wr := el + Vector3(sx * 0.03, -0.2, 0.12)
		_bar(n, el, wr, 0.013, bone)
		for f in 4:
			_bar(n, wr, wr + Vector3(sx * 0.01 + (f - 1.5) * 0.012, -0.02, 0.07), 0.004, bone_d)
	# Pernas esticadas para a frente (+Z).
	for sx in [-1.0, 1.0]:
		var hip := Vector3(sx * 0.09, 0.1, 0.04)
		var knee := hip + Vector3(sx * 0.03, 0.06, 0.4)
		var ankle := knee + Vector3(sx * 0.02, -0.12, 0.38)
		_bar(n, hip, knee, 0.022, bone)
		_bar(n, knee, ankle, 0.018, bone)
		cyl(n, knee + Vector3(0, 0.015, 0), 0.03, 0.03, 0.03, "liso", Color(0.75, 0.7, 0.6), 8)  # patela
		box(ankle + Vector3(0, -0.02, 0.06), Vector3(0.07, 0.04, 0.16), "liso", false, 1, Color(0.7, 0.66, 0.55), n)  # pé
	# Sapato velho caído e trapo da camisa preso nas costelas.
	box(Vector3(0.35, 0.04, 0.75), Vector3(0.1, 0.08, 0.26), "pele", false, 1, Color(0.2, 0.14, 0.1), n).rotation.y = 0.7
	var rag := box(Vector3(0.05, 0.42, -0.02), Vector3(0.3, 0.22, 0.01), "pano", false, 1, Color(0.4, 0.36, 0.3), n)
	rag.rotation.x = -0.35
	# Lápis do lado da mão.
	_bar(n, Vector3(0.28, 0.01, 0.35), Vector3(0.36, 0.01, 0.43), 0.004, Tex.mat("liso", Vector2.ONE, Color(0.85, 0.65, 0.15)))


func _note(at: Vector3, yaw: float, text: String) -> void:
	var n := _node(at, yaw)
	box(Vector3(0, 0.002, 0), Vector3(0.2, 0.003, 0.27), "liso", false, 1, Color(0.82, 0.78, 0.66), n)
	for i in 9:
		box(Vector3(0.0, 0.004, -0.1 + i * 0.024), Vector3(0.15 - (i % 3) * 0.02, 0.001, 0.004), "liso", false, 1, Color(0.2, 0.2, 0.3), n)
	box(Vector3(0.06, 0.004, 0.09), Vector3(0.05, 0.001, 0.04), "liso", false, 1, Color(0.35, 0.08, 0.05), n)  # mancha
	var it := Interactable.create(n, n.to_global(Vector3(0, 0.03, 0)), Vector3(0.3, 0.12, 0.35), "Ler bilhete")
	it.used.connect(func(_p): Game.note_opened.emit(text))
