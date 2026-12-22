class_name Door
extends Node3D
## Porta interna de madeira com dobradiça. [E] abre/fecha (abre para o lado oposto ao
## jogador). O Corpo-Seco abre sozinho quando chega perto andando na direção dela.
##
## Colisão na camada 6 (32): bloqueia o jogador e a VISÃO do Corpo-Seco, mas fica fora
## do navmesh (que só lê a camada 1) — assim o caminho dele passa pela porta fechada e
## ele simplesmente a abre ao chegar. Ele não colide com portas (não enrosca nunca).

const LAYER := 32

var hinge: Node3D
var is_open := false
var locked_by := ""      ## enquanto não vazio, a porta não abre (ex.: tábuas pregadas)
## O Corpo-Seco tem a chave/o jeito: abre a porta trancada, passa e tranca de novo atrás
## (corrente do porão, fio da adega). false = nem ele passa (porta do quarto pregado).
var enemy_key := true
## Rodada 16: fechadura que abre no minijogo (grampo + chave de fenda no inventário).
## O grampo quebra a cada porta aberta; a chave de fenda (a da casa) fica.
var pick_lock := false
signal picked_open
## Área trancada atrás da porta: `func(pos) -> bool`. Ele não tranca de novo enquanto o
## jogador estiver lá dentro (antes dava para entrar atrás dele e ficar preso sem saída).
var locked_area: Callable
var _relock := false
var _relock_t := 0.0
var _swing := 0.0
var _it: Interactable
var _width := 1.0
var _busy := false
## Quando o JOGADOR fechou a porta (msec). Fechada há pouco no meio de uma caçada, ela segura
## o Corpo-Seco por um instante (CorpoSeco.hold_at_door).
var _shut_ms := -100000
const SHUT_FRESH_MS := 8000


## `center` = centro do vão no chão; `axis_x` = parede corre ao longo de X (porta no plano XY).
static func create(kit: LevelKit, center: Vector3, axis_x: bool, width := 1.0, height := 2.4,
		tint := Color(0.75, 0.62, 0.48)) -> Door:
	var d := Door.new()
	kit.add_child(d)
	d.global_position = center
	d.rotation.y = 0.0 if axis_x else PI / 2.0
	d._width = width
	d._build(kit, width, height, tint)
	return d


func _build(kit: LevelKit, w: float, h: float, tint: Color) -> void:
	hinge = Node3D.new()
	add_child(hinge)
	hinge.position = Vector3(-w / 2.0 + 0.02, 0, 0)
	var lw := w - 0.04
	var lh := h - 0.03
	# Folha: porta almofadada (textura "porta" inteira em cada face), maçaneta dos dois lados.
	var leaf := kit.box(Vector3(lw / 2.0, lh / 2.0 + 0.01, 0), Vector3(lw, lh, 0.05), "tabua_escura", true, LAYER, tint, hinge)
	leaf.mesh = Loft.box_mesh(Vector3(lw, lh, 0.05), "porta", Vector2.ZERO, true)
	leaf.material_override = Tex.mat("porta", Vector2.ONE, Color(minf(tint.r * 1.25, 1.0), minf(tint.g * 1.3, 1.0), minf(tint.b * 1.35, 1.0)))
	# Batente: guarnição de madeira em volta do vão, dos dois lados (sem colisão).
	var trim := Color(0.62, 0.52, 0.42)
	for s in [-1.0, 1.0]:
		kit.box(Vector3(s * (w / 2.0 + 0.045), h / 2.0 + 0.04, 0), Vector3(0.1, h + 0.08, 0.33), "tabua_escura", false, 1, trim * 1.6, self)
	kit.box(Vector3(0, h + 0.05, 0), Vector3(w + 0.24, 0.12, 0.34), "tabua_escura", false, 1, trim * 1.6, self)
	for s in [-1.0, 1.0]:
		kit.box(Vector3(lw - 0.1, 1.05, s * 0.045), Vector3(0.09, 0.025, 0.03), "metal", false, 1, Color(1.1, 0.85, 0.45), hinge)
		kit.box(Vector3(lw - 0.1, 0.95, s * 0.03), Vector3(0.045, 0.2, 0.01), "metal", false, 1, Color(0.6, 0.48, 0.3), hinge)
	_it = Interactable.create(hinge, global_position + global_basis * Vector3(-w / 2.0 + lw / 2.0, 1.1, 0), Vector3(lw, 2.0, 0.2), "Porta")
	_it.prompt_func = func() -> String:
		if locked_by != "" and pick_lock:
			return "Forçar a fechadura" if Game.has_item("grampo") and Game.has_item("chave_fenda") else locked_by
		if locked_by != "":
			return locked_by
		return "Fechar a porta" if is_open else "Abrir a porta"
	_it.used.connect(func(pl):
		if _busy:
			return
		if locked_by != "":
			if pick_lock:
				_try_pick(pl as Player)
			return
		toggle((pl as Node3D).global_position, false))
	# Sensor do Corpo-Seco (camada 5 = 16).
	var a := Area3D.new()
	a.collision_layer = 0
	a.collision_mask = 16
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(w + 0.6, 2.0, 2.6)
	cs.shape = sh
	cs.position.y = 1.0
	a.add_child(cs)
	add_child(a)
	a.body_entered.connect(func(_b): set_physics_process(true))
	set_physics_process(false)


func _try_pick(p: Player) -> void:
	var pin := Game.has_item("grampo")
	var tool := Game.has_item("chave_fenda")
	if not (pin and tool):
		if pin or tool:
			Game.say("Só isso não vai... tá faltando alguma coisa pra fazer força junto.")
			Sfx.play_at("porta_trancada", global_position + Vector3.UP, -4.0, 8.0)
		else:
			Sfx.play_at("porta_trancada", global_position + Vector3.UP, -6.0, 8.0)
		return
	p.zoom_to(global_position + global_basis * Vector3(_width / 2.0 - 0.12, 1.0, 0.0), 26.0)
	var lp := LockPick.open(get_tree().root, p, false)
	lp.picked.connect(func() -> void:
		# O grampo entorta e quebra dentro da fechadura (mas ela abre).
		Game.take_item("grampo")
		locked_by = ""
		pick_lock = false
		Sfx.play_at("clique", global_position + Vector3.UP, 0.0, 10.0)
		Game.say("Abriu... mas o grampo quebrou dentro da fechadura.")
		picked_open.emit())


## Fecha com força, sozinha (susto do quarto do bebê). Não tranca.
func slam() -> void:
	if not is_open:
		return
	is_open = false
	_turn(0.0, 0.22, "porta_bate", 4.0)


## Abre/fecha. `from` = quem está mexendo: a porta abre para o lado oposto.
func toggle(from: Vector3, by_enemy: bool) -> void:
	if is_open:
		_turn(0.0, 0.7, "porta_fecha", -6.0)
		is_open = false
		if not by_enemy:
			_shut_ms = Time.get_ticks_msec()
		return
	var local := to_local(from)
	_swing = -1.6 if local.z > 0.0 else 1.6
	is_open = true
	if by_enemy:
		# Ele não abre com cuidado: empurra com força, a porta bate.
		_turn(_swing, 0.35, "porta_bate", -3.0)
	else:
		_turn(_swing, 0.8, "porta_abre", -6.0)


func _turn(to: float, dur: float, snd: String, db: float) -> void:
	_busy = true
	Sfx.play_at(snd, global_position + Vector3.UP, db, 18.0)
	var tw := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(hinge, "rotation:y", to, dur)
	tw.tween_callback(func(): _busy = false)


## Abre sozinha, bem devagar, rangendo (susto: CasaraoSustos). Para no meio do caminho.
func creep_open(from: Vector3) -> void:
	if is_open or _busy or locked_by != "":
		return
	_swing = -1.6 if to_local(from).z > 0.0 else 1.6
	is_open = true
	_turn(_swing * 0.7, 3.2, "ev_rangido_1", 0.0)


## Murro dele na porta fechada: a folha treme e solta poeira de barulho.
func shake() -> void:
	Sfx.play_at(Sfx.pick("soco_porta") if Sfx.has_any("soco_porta") else "baque", global_position + Vector3.UP * 1.3, 5.0, 28.0)
	var tw := create_tween()
	for a in [0.07, -0.04, 0.0]:
		tw.tween_property(hinge, "rotation:y", a, 0.05)


## Arrombada: escancara de uma vez (se o jogador já tinha aberto, não faz nada).
func burst_open(from: Vector3) -> void:
	_shut_ms = -100000
	if is_open:
		return
	Sfx.play_at("madeira", global_position + Vector3.UP, 4.0, 28.0)
	toggle(from, true)


## Enquanto o Corpo-Seco está no sensor: se vem andando na direção da porta fechada, abre.
func _physics_process(delta: float) -> void:
	var near := false
	for b in get_tree().get_nodes_in_group("corpo_seco"):
		var e := b as CharacterBody3D
		var to := global_position - e.global_position
		to.y = 0.0
		if to.length() > 2.2 or absf(e.global_position.y - global_position.y) > 1.5:
			continue
		near = true
		var v := Vector3(e.velocity.x, 0, e.velocity.z)
		var can := locked_by == "" or enemy_key
		if not is_open and can and not _busy and v.length() > 0.3 \
				and (v.normalized().dot(to.normalized()) > 0.3 or to.length() < 0.9):
			var cs := e as CorpoSeco
			if cs and cs._door_hold > 0.0:
				continue
			if cs and cs.state == CorpoSeco.S.CHASE and Time.get_ticks_msec() - _shut_ms < SHUT_FRESH_MS:
				_shut_ms = -100000
				cs.hold_at_door(self)
				continue
			_relock = locked_by != ""
			if _relock:
				Sfx.play_at("corrente", global_position + Vector3.UP, -3.0, 16.0)
			toggle(e.global_position, true)
	if near:
		return
	if not _relock or not is_open or locked_by == "":
		_relock = false
		set_physics_process(false)
		return
	# Ele passou: espera 1 s e tranca de novo (se o jogador não ficou lá dentro).
	_relock_t += delta
	var p := get_tree().get_first_node_in_group("player") as Node3D
	if p and locked_area.is_valid() and locked_area.call(p.global_position):
		_relock_t = 0.0
	if _relock_t >= 1.0 and not _busy:
		_relock = false
		_relock_t = 0.0
		_turn(0.0, 0.6, "porta_bate", -6.0)
		is_open = false
		set_physics_process(false)
