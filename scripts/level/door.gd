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
	# Folha: tábuas verticais + travessas, maçaneta dos dois lados.
	kit.box(Vector3(lw / 2.0, lh / 2.0 + 0.01, 0), Vector3(lw, lh, 0.05), "tabua_escura", true, LAYER, tint, hinge)
	for y in [0.35, lh * 0.5, lh - 0.35]:
		for s in [-1.0, 1.0]:
			kit.box(Vector3(lw / 2.0, y, s * 0.03), Vector3(lw - 0.1, 0.1, 0.012), "madeira", false, 1, tint * 0.8, hinge)
	for s in [-1.0, 1.0]:
		kit.box(Vector3(lw - 0.1, 1.05, s * 0.045), Vector3(0.04, 0.04, 0.04), "metal", false, 1, Color(0.55, 0.5, 0.35), hinge)
		kit.box(Vector3(lw - 0.1, 0.95, s * 0.03), Vector3(0.03, 0.06, 0.008), "metal", false, 1, Color(0.2, 0.18, 0.15), hinge)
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
			Sfx.play_at("metal", global_position + Vector3.UP, -14.0, 8.0)
		else:
			Sfx.play_at("clique", global_position + Vector3.UP, -10.0, 8.0)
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
	_turn(0.0, 0.22, "baque", 4.0)
	Sfx.play_at("madeira", global_position + Vector3.UP, -6.0, 20.0)


## Abre/fecha. `from` = quem está mexendo: a porta abre para o lado oposto.
func toggle(from: Vector3, by_enemy: bool) -> void:
	if is_open:
		_turn(0.0, 0.7, "ev_rangido_0", -10.0)
		is_open = false
		return
	var local := to_local(from)
	_swing = -1.6 if local.z > 0.0 else 1.6
	is_open = true
	if by_enemy:
		# Ele não abre com cuidado: empurra com força, a porta bate.
		_turn(_swing, 0.35, "baque", -4.0)
	else:
		_turn(_swing, 0.8, "ev_rangido_1", -8.0)


func _turn(to: float, dur: float, snd: String, db: float) -> void:
	_busy = true
	Sfx.play_at(snd, global_position + Vector3.UP, db, 18.0)
	var tw := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(hinge, "rotation:y", to, dur)
	tw.tween_callback(func(): _busy = false)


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
			_relock = locked_by != ""
			if _relock:
				Sfx.play_at("metal", global_position + Vector3.UP, -6.0, 16.0)  # cadeado/corrente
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
		_turn(0.0, 0.6, "baque", -8.0)
		is_open = false
		set_physics_process(false)
