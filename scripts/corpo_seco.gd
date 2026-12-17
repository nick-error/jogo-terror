class_name CorpoSeco
extends CharacterBody3D
## O Corpo-Seco. Invencível. Patrulha, ouve barulho, vê em cone e caça.
##
## Máquina de estados:
##   PATROL      → anda entre pontos fixos do sítio
##   INVESTIGATE → ouviu algo; vai até o ponto do barulho
##   CHASE       → te viu; corre atrás (segue a última posição vista)
##   SEARCH      → perdeu você; vasculha em volta por alguns segundos
##   STUNNED     → levou tiro; caído por 3,5 s, depois volta mais agressivo
##   DRAG        → te pegou (o main.gd cuida da sequência de captura)

enum S { PATROL, INVESTIGATE, CHASE, SEARCH, STUNNED, DRAG, IDLE }

const GRAVITY := 18.0
const STUN_TIME := 3.5
const CATCH_DIST := 1.35
const FOV_DOT := 0.34       # cos(~70°) → cone de ~140° (visão periférica generosa)
const EYE_H := 1.75

var state: S = S.IDLE
var player: Player
var patrol_points: Array[Vector3] = []
var agent: NavigationAgent3D

var _target := Vector3.ZERO
var _last_seen_pos := Vector3.ZERO
var _last_seen_t := -100.0
var _timer := 0.0
var _search_center := Vector3.ZERO
var _vision_cd := 0.0
var _groan_cd := 5.0
var _time := 0.0
var _voice: AudioStreamPlayer3D
var _steps: AudioStreamPlayer3D
var _step_acc := 0.0
var _stuck_t := 0.0

# Partes do modelo para animação procedural.
var model: Node3D
var leg_l: Node3D
var leg_r: Node3D
var arm_l: Node3D
var arm_r: Node3D
var head_n: Node3D


func _ready() -> void:
	collision_layer = 16  # camada 5: o tiro do jogador acerta isso
	collision_mask = 1
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 2.0
	cs.shape = cap
	cs.position.y = 1.0
	add_child(cs)

	agent = NavigationAgent3D.new()
	agent.path_desired_distance = 0.6
	agent.target_desired_distance = 0.8
	agent.radius = 0.4
	agent.height = 2.0
	add_child(agent)

	_voice = AudioStreamPlayer3D.new()
	_voice.position.y = 1.7
	_voice.max_distance = 30.0
	_voice.unit_size = 5.0
	add_child(_voice)
	_steps = AudioStreamPlayer3D.new()
	_steps.max_distance = 22.0
	_steps.unit_size = 3.0
	add_child(_steps)

	_build_model()
	Game.noise_emitted.connect(_on_noise)


# --- modelo ----------------------------------------------------------------------
# Um corpo magro e comprido, pele de couro seco, braços longos demais, olhos claros.

func _build_model() -> void:
	model = Node3D.new()
	add_child(model)
	var skin := Tex.mat("pele", Vector2(1, 3))
	var cloth := Tex.mat("pano", Vector2(1, 2), Color(0.35, 0.3, 0.25))
	_part(model, Vector3(0, 1.35, 0), Vector3(0.38, 0.75, 0.2), cloth)        # tronco (camisa velha)
	_part(model, Vector3(0, 0.95, 0), Vector3(0.3, 0.15, 0.18), skin)         # quadril
	head_n = Node3D.new()
	head_n.position = Vector3(0, 1.82, 0.02)
	model.add_child(head_n)
	_part(head_n, Vector3(0, 0.08, 0), Vector3(0.2, 0.28, 0.22), skin)        # cabeça comprida
	_part(head_n, Vector3(0, -0.04, -0.1), Vector3(0.12, 0.05, 0.04), Tex.mat("liso", Vector2.ONE, Color(0.05, 0.03, 0.02)))  # boca aberta
	var eye := Tex.mat("liso", Vector2.ONE, Color(0.85, 0.85, 0.7), 2.5)
	_part(head_n, Vector3(-0.05, 0.1, -0.11), Vector3(0.035, 0.025, 0.01), eye)
	_part(head_n, Vector3(0.05, 0.1, -0.11), Vector3(0.035, 0.025, 0.01), eye)
	leg_l = _limb(Vector3(-0.1, 0.92, 0), Vector3(0.09, 0.92, 0.1), skin)
	leg_r = _limb(Vector3(0.1, 0.92, 0), Vector3(0.09, 0.92, 0.1), skin)
	arm_l = _limb(Vector3(-0.25, 1.68, 0), Vector3(0.07, 1.05, 0.07), skin)  # braços quase até o joelho
	arm_r = _limb(Vector3(0.25, 1.68, 0), Vector3(0.07, 1.05, 0.07), skin)


func _part(parent: Node3D, pos: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


## Membro com o pivô no topo (ombro/quadril) para girar como pêndulo.
func _limb(pivot: Vector3, size: Vector3, mat: Material) -> Node3D:
	var p := Node3D.new()
	p.position = pivot
	model.add_child(p)
	_part(p, Vector3(0, -size.y / 2.0, 0), size, mat)
	return p


# --- API ---------------------------------------------------------------------------

func setup(p: Player, points: Array[Vector3]) -> void:
	player = p
	patrol_points = points


func reset_to(pos: Vector3) -> void:
	global_position = pos
	velocity = Vector3.ZERO
	model.rotation = Vector3.ZERO
	_set_state(S.PATROL)


func stop() -> void:
	_set_state(S.IDLE)


func stun() -> void:
	if state == S.STUNNED or state == S.DRAG:
		return
	_set_state(S.STUNNED)
	_timer = STUN_TIME
	_voice.stream = Sfx.streams["gemido"]
	_voice.pitch_scale = 1.4
	_voice.play()


# --- lógica --------------------------------------------------------------------------

func _set_state(s: S) -> void:
	state = s
	_stuck_t = 0.0
	match s:
		S.PATROL:
			_pick_patrol()
		S.SEARCH:
			_timer = 9.0
			_search_center = global_position
			_target = _random_near(_search_center, 7.0)


func _speed() -> float:
	var a := Game.aggression
	match state:
		S.PATROL: return 1.5 + a * 0.1
		S.INVESTIGATE: return 2.6 + a * 0.2
		S.SEARCH: return 1.9 + a * 0.15
		S.CHASE: return 4.2 + a * 0.35
	return 0.0


func _hearing() -> float:
	return 1.0 + Game.aggression * 0.15


func _on_noise(pos: Vector3, radius: float) -> void:
	if state in [S.STUNNED, S.DRAG, S.IDLE]:
		return
	var d := global_position.distance_to(pos)
	if d > radius * _hearing():
		return
	if state == S.CHASE:
		# Durante a caça, barulho alto atualiza onde ele acha que você está.
		if radius >= 10.0:
			_last_seen_pos = pos
		return
	_target = pos
	_set_state(S.INVESTIGATE)
	_target = pos


func _physics_process(delta: float) -> void:
	_time += delta
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = 0.0

	if state == S.IDLE or state == S.DRAG or player == null:
		velocity.x = 0.0
		velocity.z = 0.0
		move_and_slide()
		_animate(delta, 0.0)
		return

	if state == S.STUNNED:
		_timer -= delta
		velocity.x = 0.0
		velocity.z = 0.0
		move_and_slide()
		# Caído para trás e tremendo.
		model.rotation.x = lerpf(model.rotation.x, -1.4, delta * 8.0)
		model.rotation.z = sin(_time * 40.0) * 0.03
		if _timer <= 0.0:
			model.rotation = Vector3.ZERO
			Game.aggression += 1  # levantou com raiva
			_last_seen_pos = player.global_position
			_last_seen_t = _time
			_set_state(S.CHASE)
			_roar()
		return

	_vision_cd -= delta
	if _vision_cd <= 0.0:
		_vision_cd = 0.12
		if _can_see_player():
			if state != S.CHASE:
				Sfx.play("susto", -2.0, 0.0)
				_roar()
			_set_state(S.CHASE)
			_last_seen_pos = player.global_position
			_last_seen_t = _time
			player.last_seen_by_enemy = Time.get_ticks_msec()

	match state:
		S.PATROL:
			if _go(_target, delta):
				_pick_patrol()
		S.INVESTIGATE:
			if _go(_target, delta):
				_set_state(S.SEARCH)
		S.SEARCH:
			_timer -= delta
			if _go(_target, delta):
				_target = _random_near(_search_center, 7.0)
			if _timer <= 0.0:
				_set_state(S.PATROL)
		S.CHASE:
			_chase(delta)

	_groan_cd -= delta
	if _groan_cd <= 0.0:
		_groan_cd = randf_range(7.0, 14.0) if state != S.CHASE else randf_range(3.0, 5.0)
		_voice.stream = Sfx.streams["gemido"]
		_voice.pitch_scale = randf_range(0.8, 1.05)
		_voice.play()


func _chase(delta: float) -> void:
	var p := player
	if p.hidden_in != null:
		if p.hidden_in.seen_entering:
			# Te viu entrando: vai direto ao esconderijo e te puxa.
			if _go(p.hidden_in.global_position, delta) or global_position.distance_to(p.hidden_in.global_position) < 1.8:
				_catch()
			return
		# Não viu: perde o rastro, vai até onde te viu por último e procura.
		if _go(_last_seen_pos, delta):
			_set_state(S.SEARCH)
		return

	var seen_recently := _time - _last_seen_t < 0.6
	var goal := p.global_position if seen_recently else _last_seen_pos
	var arrived := _go(goal, delta)
	if seen_recently and global_position.distance_to(p.global_position) < CATCH_DIST:
		_catch()
	elif not seen_recently and (arrived or _time - _last_seen_t > 6.0):
		_set_state(S.SEARCH)


func _catch() -> void:
	_set_state(S.DRAG)
	Game.player_caught.emit()


## Anda em direção a `goal` pelo navmesh. Devolve true quando chegou.
func _go(goal: Vector3, delta: float) -> bool:
	agent.target_position = goal
	var flat_dist := Vector2(goal.x - global_position.x, goal.z - global_position.z).length()
	if flat_dist < 0.9:
		velocity.x = 0.0
		velocity.z = 0.0
		move_and_slide()
		_animate(delta, 0.0)
		return true
	var next := agent.get_next_path_position()
	var dir := next - global_position
	dir.y = 0.0
	if dir.length() < 0.05:
		# Sem caminho (navmesh ainda não pronto, ou alvo fora dele): vai reto.
		dir = goal - global_position
		dir.y = 0.0
	dir = dir.normalized()
	var spd := _speed()
	velocity.x = dir.x * spd
	velocity.z = dir.z * spd
	var before := global_position
	move_and_slide()
	# Detecta se ficou preso em algum canto: desiste do alvo.
	if before.distance_to(global_position) < spd * delta * 0.2:
		_stuck_t += delta
		if _stuck_t > 2.0:
			_stuck_t = 0.0
			return true
	else:
		_stuck_t = 0.0
	# Gira suavemente para a direção do movimento.
	var yaw := atan2(-dir.x, -dir.z)
	rotation.y = lerp_angle(rotation.y, yaw, delta * 8.0)
	_animate(delta, spd)
	return false


func _can_see_player() -> bool:
	var p := player
	if p.hidden_in != null:
		return false
	var eye := global_position + Vector3(0, EYE_H, 0)
	var target := p.eye_position()
	var to_p := target - eye
	var dist := to_p.length()
	# Alcance depende do que o jogador está fazendo.
	var range_m := 16.0
	if p.flashlight.visible:
		range_m = 30.0
	elif p.crouching:
		range_m = 8.0
	if state == S.CHASE:
		range_m += 8.0
	if dist > range_m:
		return false
	# Muito perto: sente você mesmo de costas.
	if dist > 2.0:
		var fwd := -global_basis.z
		if fwd.dot(to_p.normalized()) < FOV_DOT:
			return false
	# Linha de visão bloqueada por paredes (1) e milharal/mato (camada 3 = bit 4).
	var q := PhysicsRayQueryParameters3D.create(eye, target, 1 | 4)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _pick_patrol() -> void:
	if patrol_points.is_empty():
		_target = global_position
		return
	_target = patrol_points[randi() % patrol_points.size()]


func _random_near(center: Vector3, r: float) -> Vector3:
	var p := center + Vector3(randf_range(-r, r), 0, randf_range(-r, r))
	var map := get_world_3d().navigation_map
	return NavigationServer3D.map_get_closest_point(map, p)


func _roar() -> void:
	_voice.stream = Sfx.streams["gemido"]
	_voice.pitch_scale = 0.7
	_voice.volume_db = 6.0
	_voice.play()


# --- animação procedural ---------------------------------------------------------

func _animate(delta: float, spd: float) -> void:
	var f := spd * 2.2
	var amp := clampf(spd / 4.0, 0.0, 1.0) * 0.7
	var s := sin(_time * f)
	leg_l.rotation.x = s * amp
	leg_r.rotation.x = -s * amp
	if state == S.CHASE:
		# Braços esticados para frente, tremendo: querendo te agarrar.
		arm_l.rotation.x = lerpf(arm_l.rotation.x, 1.3 + sin(_time * 23.0) * 0.08, delta * 10.0)
		arm_r.rotation.x = lerpf(arm_r.rotation.x, 1.2 + sin(_time * 19.0) * 0.08, delta * 10.0)
	else:
		arm_l.rotation.x = lerpf(arm_l.rotation.x, -s * amp * 0.4, delta * 6.0)
		arm_r.rotation.x = lerpf(arm_r.rotation.x, s * amp * 0.4, delta * 6.0)
	# Cabeça com espasmos ocasionais (inclinação torta).
	head_n.rotation.z = 0.25 + (0.3 if fmod(_time, 4.7) < 0.15 else 0.0)
	head_n.rotation.x = -0.15
	# Passos dele: pesados e arrastados.
	_step_acc += spd * delta
	if _step_acc > 0.9:
		_step_acc = 0.0
		_steps.stream = Sfx.streams[Sfx.pick("passo_forte")]
		_steps.pitch_scale = randf_range(0.5, 0.65)
		_steps.play()
