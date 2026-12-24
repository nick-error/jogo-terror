class_name Avo
extends Node3D
## A avó do quarto da ala oeste (pedido do Nick, 22/12): sentada na cadeira de balanço, de
## cabeça baixa, parece inofensiva. Rodada 24 (Nick): só VER não acorda mais. Ela grita se
## você aponta a lanterna no rosto dela ou faz barulho no quarto dela (correr, largar coisa,
## gaveta...). Quieto e sem luz nela, dá para passar. Grita enquanto a luz continua nela e
## uns 3 s depois do último barulho; saiu do quarto, ela para. Um tiro a cala para sempre
## (o tiro em si ainda chama o Corpo-Seco). O grito chama o Corpo-Seco de qualquer canto.
## Frente = +Z local (como a cadeira).

const SEE_DIST := 5.5        ## até onde ela te vê na frente dela
const SEE_DOT := 0.35        ## cone da frente (~70° para cada lado)
const NOTICE := 0.7          ## quanto tempo te vendo até começar a gritar
const LIGHT_DIST := 8.0      ## lanterna no rosto: acorda daqui
const CALM := 3.0            ## sem luz nem barulho novo por este tempo, ela para
## Quarto dela (2º andar da ala oeste). Fora daqui ela não reage e para de gritar.
const ROOM := Rect2(-22.0, -28.0, 8.0, 6.0)
const NOISE_EVERY := 1.5     ## de quanto em quanto tempo o grito "chama" o Corpo-Seco

var head: Node3D
var mouth: MeshInstance3D
var arm_l: Node3D
var arm_r: Node3D
var body: Node3D
var screaming := false
var _noise_t := 0.0
var _t := 0.0
var _voice: AudioStreamPlayer3D
var _murmur_t := 6.0
var dead := false
var _calm_t := 0.0     ## tempo desde o último motivo para gritar


func _ready() -> void:
	add_to_group("avo")
	_voice = AudioStreamPlayer3D.new()
	_voice.position = Vector3(0, 1.1, 0.1)
	_voice.max_distance = 40.0
	_voice.unit_size = 9.0
	_voice.bus = "Grito"
	add_child(_voice)
	Game.noise_emitted.connect(_on_noise)


## Barulho no quarto dela (com o jogador lá dentro) acorda; o grito dela mesma não conta.
func _on_noise(pos: Vector3, radius: float) -> void:
	if dead or head == null or radius <= 0.0:
		return
	if pos.distance_to(global_position) < 1.0:
		return
	var p := get_tree().get_first_node_in_group("player") as Player
	if p == null or not in_room(p.global_position) or not in_room(pos):
		return
	if not screaming:
		_start_scream(p)
	_calm_t = 0.0


func in_room(at: Vector3) -> bool:
	return absf(at.y - global_position.y) < 2.0 and ROOM.has_point(Vector2(at.x, at.z))


## Levou um tiro: tomba para o lado e fica quieta para sempre.
func shot() -> void:
	if dead:
		return
	dead = true
	screaming = false
	_voice.stop()
	set_physics_process(false)
	var tw := create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
	tw.tween_property(body, "rotation", Vector3(0.25, 0.0, 0.5), 0.6)
	tw.tween_property(head, "rotation", Vector3(0.9, 0.0, 0.3), 0.6)
	tw.tween_property(arm_l, "rotation", Vector3(-0.2, 0.0, -0.1), 0.6)
	tw.tween_property(arm_r, "rotation", Vector3(-0.2, 0.0, 0.1), 0.6)
	tw.tween_property(mouth, "scale:y", 0.03, 0.6)


func build() -> void:
	var skin := Tex.mat("liso", Vector2.ONE, Color(0.62, 0.55, 0.48))
	var gown := Tex.mat("pano", Vector2(3, 3), Color(1.25, 1.2, 1.05))
	var shawl := Tex.mat("pano", Vector2(3, 2), Color(0.55, 0.42, 0.4))
	var hair := Tex.mat("pano", Vector2(1, 3), Color(1.9, 1.9, 1.85))
	var dark := Tex.mat("liso", Vector2.ONE, Color(0.03, 0.02, 0.02))
	body = Node3D.new()
	add_child(body)
	# Quadril no assento (0,51 m) e coxas para a frente.
	_ball(body, Vector3(0, 0.6, 0.0), Vector3(0.36, 0.17, 0.34), gown)
	for sx in [-0.09, 0.09]:
		Loft.add(body, Loft.tube([[Vector3(sx, 0.6, 0.02), 0.075, 0.07], [Vector3(sx, 0.6, 0.36), 0.06, 0.055]], 8), gown)
		# Canelas finas descendo até o chão, pés descalços.
		Loft.add(body, Loft.tube([[Vector3(sx, 0.58, 0.38), 0.04, 0.04, 0.8], [Vector3(sx * 1.1, 0.08, 0.44), 0.03, 0.03]], 7), skin)
		_ball(body, Vector3(sx * 1.1, 0.03, 0.5), Vector3(0.07, 0.05, 0.16), skin)
	# Barra da camisola caindo do joelho.
	var hem := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(0.36, 0.34, 0.02)
	hem.mesh = hm
	hem.material_override = gown
	hem.position = Vector3(0, 0.45, 0.4)
	hem.rotation.x = 0.12
	body.add_child(hem)
	# Tronco curvado (corcunda), xale nos ombros.
	Loft.add(body, Loft.tube([[Vector3(0, 0.62, -0.02), 0.17, 0.14], [Vector3(0, 0.85, -0.06), 0.16, 0.12], [Vector3(0, 1.02, -0.03), 0.17, 0.11], [Vector3(0, 1.1, 0.0), 0.06, 0.05]], 12), gown)
	Loft.add(body, Loft.tube([[Vector3(0, 1.12, 0.0), 0.07, 0.06, 0.8], [Vector3(0, 1.06, -0.01), 0.2, 0.13], [Vector3(0, 0.88, -0.04), 0.21, 0.15, 0.9]],
		12, Vector2.ONE, 0.85), shawl)
	# Cabeça (pivô no pescoço): pele pálida, olhos fundos, boca que abre, cabelo branco solto.
	head = Node3D.new()
	head.position = Vector3(0, 1.12, 0.0)
	body.add_child(head)
	_ball(head, Vector3(0, 0.12, 0.01), Vector3(0.17, 0.21, 0.19), skin)
	for sx in [-0.035, 0.035]:
		_ball(head, Vector3(sx, 0.14, 0.09), Vector3(0.04, 0.03, 0.03), dark)  # olhos fundos
	mouth = _ball(head, Vector3(0, 0.06, 0.095), Vector3(0.045, 0.012, 0.02), dark)
	Loft.add(head, Loft.tube([[Vector3(0, 0.23, -0.0), 0.04, 0.04], [Vector3(0, 0.2, -0.01), 0.1, 0.105], [Vector3(0, 0.1, -0.03), 0.11, 0.1, 0.9],
		[Vector3(0, -0.12, -0.06), 0.13, 0.08, 0.7]], 10, Vector2(1, 1), 0.72), hair)  # cabelo caindo pelas costas
	for sx in [-1.0, 1.0]:
		Loft.add(head, Loft.tube([[Vector3(sx * 0.08, 0.16, 0.03), 0.025, 0.02], [Vector3(sx * 0.09, -0.05, 0.06), 0.02, 0.015]], 6), hair)  # mechas na frente
	# Braços (pivô no ombro): mãos no colo; gritando, apontam para você.
	var arms: Array[Node3D] = []
	for sx in [-0.18, 0.18]:
		var arm := Node3D.new()
		arm.position = Vector3(sx, 1.0, -0.03)
		body.add_child(arm)
		Loft.add(arm, Loft.tube([[Vector3(0, 0.02, 0), 0.045, 0.045, 0.8], [Vector3(0, -0.26, 0), 0.04, 0.04]], 7), shawl)
		Loft.add(arm, Loft.tube([[Vector3(0, -0.24, 0), 0.026, 0.026, 0.7], [Vector3(0, -0.46, 0), 0.02, 0.022], [Vector3(0, -0.53, 0.0), 0.028, 0.016]], 7), skin)
		for f in 3:
			Loft.add(arm, Loft.tube([[Vector3((f - 1) * 0.012, -0.52, 0), 0.006, 0.006], [Vector3((f - 1) * 0.016, -0.6, 0.01), 0.004, 0.004]], 4), skin)  # dedos compridos
		arms.append(arm)
	arm_l = arms[0]
	arm_r = arms[1]
	_pose(0.0)


func _ball(parent: Node3D, at: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	sm.radial_segments = 10
	sm.rings = 5
	var mi := Loft.add(parent, sm, mat, at)
	mi.scale = size
	return mi


## 0 = quieta (cabeça caída, mãos no colo), 1 = gritando (cabeça erguida, braços apontando).
func _pose(k: float) -> void:
	head.rotation.x = lerpf(0.85, -0.25, k)
	arm_l.rotation = Vector3(lerpf(-0.75, -1.75, k), 0.0, lerpf(-0.15, 0.1, k))
	arm_r.rotation = Vector3(lerpf(-0.8, -1.55, k), 0.0, lerpf(0.15, -0.25, k))
	mouth.scale.y = lerpf(0.012, 0.075, k)
	mouth.position.y = lerpf(0.06, 0.04, k)


var _k := 0.0

func _physics_process(delta: float) -> void:
	if head == null:
		return
	_t += delta
	var p := get_tree().get_first_node_in_group("player") as Player
	var here := p != null and in_room(p.global_position)
	if here and _light_on_face(p):
		if not screaming:
			_start_scream(p)
		_calm_t = 0.0
	else:
		_calm_t += delta
	if screaming and (not here or _calm_t > CALM):
		screaming = false
		_voice.stop()
	_k = move_toward(_k, 1.0 if screaming else 0.0, delta * (7.0 if screaming else 1.2))
	_pose(_k)
	if screaming:
		# Treme, vira o corpo para você e grita em seguida, um atrás do outro.
		if p:
			var d := to_local(p.global_position)
			body.rotation.y = lerp_angle(body.rotation.y, clampf(atan2(d.x, d.z), -0.6, 0.6), delta * 6.0)
		body.position.x = sin(_t * 47.0) * 0.006
		if not _voice.playing:
			_shriek()
		_noise_t -= delta
		if _noise_t <= 0.0:
			_noise_t = NOISE_EVERY
			_call_him()
	else:
		# Balança devagar na cadeira, murmurando de vez em quando.
		body.rotation.y = lerp_angle(body.rotation.y, 0.0, delta * 2.0)
		body.rotation.x = sin(_t * 1.3) * 0.035
		body.position.x = 0.0
		_murmur_t -= delta
		if _murmur_t <= 0.0:
			_murmur_t = randf_range(9.0, 16.0)
			if Sfx.has_any("avo_murmurio") and not Game.restoring:
				Sfx.play_at(Sfx.pick("avo_murmurio"), global_position + Vector3.UP * 1.1, 0.0, 12.0, 4.0)


## Lanterna acesa, apontada para o rosto dela (de qualquer lado da frente).
func _light_on_face(p: Player) -> bool:
	if not p.flashlight.visible or p.hidden_in != null:
		return false
	var face := head.global_position + Vector3.UP * 0.12
	var to := face - p.cam.global_position
	if to.length() > LIGHT_DIST:
		return false
	if (-p.cam.global_basis.z).dot(to.normalized()) < 0.985:
		return false
	return _clear(p.cam.global_position, p, face)


func _clear(from: Vector3, p: Player, to := Vector3.INF) -> bool:
	var target := p.eye_position() if to == Vector3.INF else to
	var q := PhysicsRayQueryParameters3D.create(from, target, 1 | Door.LAYER)
	q.exclude = [p.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	# O próprio corpo dela (colisão) não conta.
	return hit.is_empty() or (hit.position as Vector3).distance_to(global_position + Vector3.UP * 0.6) < 0.6


func _start_scream(p: Player) -> void:
	screaming = true
	_noise_t = 0.0
	_calm_t = 0.0
	if p:
		p.last_seen_by_enemy = Time.get_ticks_msec()  # entrar num esconderijo agora conta como visto


func _shriek() -> void:
	if Game.restoring:
		return
	if Sfx.has_any("avo_grito"):
		var nm := Sfx.pick("avo_grito")
		_voice.stream = Sfx.streams[nm]
		_voice.pitch_scale = randf_range(0.97, 1.03)
		Sfx.played.emit(nm, _voice.global_position, _voice.max_distance)  # legenda
	else:
		# Provisório até chegar a gravação: o ganido bem agudo e rasgado.
		_voice.stream = Sfx.streams["ganido"]
		_voice.pitch_scale = randf_range(1.55, 1.75)
	_voice.volume_db = 4.0
	_voice.play()


## O grito é barulho alto: ele grita e vem correndo até ela.
func _call_him() -> void:
	var at := global_position + Vector3.UP * 0.5
	Game.emit_noise(at, 45.0)
	for e in get_tree().get_nodes_in_group("corpo_seco"):
		(e as CorpoSeco).investigate(at, true)
