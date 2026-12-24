class_name Chiqueiro
extends Props
## Rodada 24 (ideia aprovada pelo Nick): o chiqueiro vira um lugar com função do lado de
## fora. Três porcos andam pelo cercado. No galpão tem um MONTE DE PALHA para se esconder:
## o Corpo-Seco nunca vasculha esse esconderijo (ele evita os porcos). O preço: qualquer
## barulho seu perto dos porcos (correr, largar coisa...) faz eles gritarem, e o grito dos
## porcos é barulho alto: ele vem correndo.

const PEN := Rect2(-29.5, -3.4, 3.8, 6.8)   ## cercado (metade leste do chiqueiro)
const HAY_AT := Vector3(-33.6, 0.0, 2.6)     ## monte de palha no canto do galpão
const SCARE_DIST := 5.0                       ## barulho até aqui dos porcos assusta
const SQUEAL_NOISE := 40.0
const SQUEAL_CD := 6.0

var pigs: Array[Node3D] = []
var _targets: Array[Vector3] = []
var _wait: Array[float] = []
var _squeal_cd := 0.0
var _grunt_t := 5.0
var _t := 0.0
var hay: HideSpot
signal squealed


func build(seed_v: int) -> void:
	rng.seed = seed_v
	for i in 3:
		var p := _pig(Vector3(rng.randf_range(PEN.position.x, PEN.end.x), 0.0, rng.randf_range(PEN.position.y, PEN.end.y)), rng.randf() * TAU, i)
		pigs.append(p)
		_targets.append(p.position)
		_wait.append(rng.randf_range(0.0, 3.0))
	_hay()
	Game.noise_emitted.connect(_on_noise)


# --- porcos -------------------------------------------------------------------------------

func _pig(at: Vector3, yaw: float, i: int) -> Node3D:
	# Corpo que bloqueia o jogador (camada das portas: o navmesh não vê os porcos).
	var body := AnimatableBody3D.new()
	body.collision_layer = Door.LAYER
	body.collision_mask = 0
	body.sync_to_physics = false  # com sync, a posição montada fora da árvore voltava a (0,0,0)
	add_child(body)
	body.position = at
	body.rotation.y = yaw
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(0.5, 0.6, 1.0)
	cs.shape = sh
	cs.position.y = 0.35
	body.add_child(cs)
	var skin: Color = [Color(0.48, 0.34, 0.3), Color(0.4, 0.3, 0.26), Color(0.24, 0.2, 0.18)][i % 3]
	var mud: Color = skin.darkened(0.45)
	var mat := Tex.mat("liso", Vector2.ONE, skin)
	var m := Node3D.new()
	m.name = "modelo"
	body.add_child(m)
	_ell(m, Vector3(0, 0.42, 0), Vector3(0.46, 0.4, 0.86), mat)                  # corpo
	_ell(m, Vector3(0, 0.3, 0.05), Vector3(0.4, 0.2, 0.7), Tex.mat("liso", Vector2.ONE, mud))  # barriga suja
	var head := Node3D.new()
	head.name = "cabeca"
	m.add_child(head)
	head.position = Vector3(0, 0.46, 0.42)
	_ell(head, Vector3(0, 0, 0.08), Vector3(0.3, 0.28, 0.3), mat)
	cyl(head, Vector3(0, -0.03, 0.25), 0.07, 0.08, 0.08, "liso", skin.lightened(0.1), 10).rotation.x = PI / 2.0  # focinho
	for sx in [-1.0, 1.0]:
		box(Vector3(sx * 0.025, -0.03, 0.292), Vector3(0.015, 0.025, 0.004), "liso", false, 1, Color(0.15, 0.08, 0.08), head)  # narinas
		box(Vector3(sx * 0.08, 0.05, 0.2), Vector3(0.025, 0.02, 0.01), "liso", false, 1, Color(0.05, 0.04, 0.04), head)      # olhos
		var ear := box(Vector3(sx * 0.11, 0.14, 0.05), Vector3(0.09, 0.01, 0.12), "liso", false, 1, skin.darkened(0.1), head)
		ear.rotation = Vector3(0.5, 0, sx * 0.6)
	var legs := []
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var leg := Node3D.new()
			m.add_child(leg)
			leg.position = Vector3(sx * 0.13, 0.3, sz * 0.27)
			box(Vector3(0, -0.14, 0), Vector3(0.08, 0.3, 0.08), "liso", false, 1, mud, leg)
			legs.append(leg)
	m.set_meta("legs", legs)
	var tail := cyl(m, Vector3(0, 0.5, -0.45), 0.015, 0.015, 0.1, "liso", skin, 6)
	tail.rotation.x = -0.8
	return body


func _ell(parent: Node3D, pos: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	sm.radial_segments = 10
	sm.rings = 6
	mi.mesh = sm
	mi.material_override = mat
	mi.scale = size
	mi.position = pos
	parent.add_child(mi)
	return mi


func _physics_process(delta: float) -> void:
	_t += delta
	_squeal_cd -= delta
	for i in pigs.size():
		var p := pigs[i]
		var legs: Array = (p.get_node("modelo") as Node3D).get_meta("legs")
		var to := _targets[i] - p.position
		to.y = 0.0
		var scared := _squeal_cd > SQUEAL_CD - 3.0  # correm por 3 s depois do grito
		var speed := 1.6 if scared else 0.45
		if to.length() < 0.2 or _wait[i] > 0.0:
			_wait[i] -= delta
			if _wait[i] <= 0.0 and to.length() < 0.2:
				_targets[i] = Vector3(rng.randf_range(PEN.position.x, PEN.end.x), 0.0, rng.randf_range(PEN.position.y, PEN.end.y))
				_wait[i] = 0.0 if scared else rng.randf_range(2.0, 7.0)
			for l in legs:
				(l as Node3D).rotation.x = 0.0
			# Parado: fuça o chão.
			(p.get_node("modelo/cabeca") as Node3D).rotation.x = 0.35 + sin(_t * 3.0 + i) * 0.12
			continue
		var yaw := atan2(to.x, to.z)
		p.rotation.y = lerp_angle(p.rotation.y, yaw, delta * 4.0)
		p.position += to.normalized() * minf(speed * delta, to.length())
		(p.get_node("modelo/cabeca") as Node3D).rotation.x = 0.0
		for k in legs.size():
			(legs[k] as Node3D).rotation.x = sin(_t * (14.0 if scared else 7.0) + (PI if k % 3 == 0 else 0.0)) * 0.45
	_grunt_t -= delta
	if _grunt_t <= 0.0:
		_grunt_t = rng.randf_range(5.0, 11.0)
		if Sfx.has_any("porco_ronco"):
			var p := pigs[rng.randi() % pigs.size()]
			Sfx.play_at(Sfx.pick("porco_ronco"), p.global_position + Vector3.UP * 0.4, -4.0, 14.0, 3.0)


## Barulho perto dos porcos (que não seja deles mesmos): todos gritam e correm.
func _on_noise(pos: Vector3, radius: float) -> void:
	if _squeal_cd > 0.0 or radius < 2.0:
		return
	var near := false
	for p in pigs:
		var d := Vector2(p.global_position.x - pos.x, p.global_position.z - pos.z).length()
		if d < SCARE_DIST and absf(pos.y - p.global_position.y) < 2.0:
			near = true
	if not near:
		return
	squeal()


func squeal() -> void:
	_squeal_cd = SQUEAL_CD
	for i in pigs.size():
		_targets[i] = Vector3(rng.randf_range(PEN.position.x, PEN.end.x), 0.0, rng.randf_range(PEN.position.y, PEN.end.y))
		_wait[i] = 0.0
	var c := Vector3(PEN.get_center().x, 0.5, PEN.get_center().y)
	if Sfx.has_any("porco_grito"):
		for k in 2:
			var p := pigs[k]
			Sfx.play_at(Sfx.pick("porco_grito"), p.global_position + Vector3.UP * 0.4, 6.0, 45.0, 8.0)
	squealed.emit()
	Game.emit_noise(c, SQUEAL_NOISE)


# --- monte de palha (esconderijo que ele não vasculha) --------------------------------------

func _hay() -> void:
	var n := _node(HAY_AT, 0.4)
	var straw := Color(0.75, 0.62, 0.35)
	_ell(n, Vector3(0, 0.45, 0), Vector3(1.7, 0.95, 1.3), Tex.mat("palha", Vector2(2, 2), straw))
	_ell(n, Vector3(0.45, 0.3, 0.35), Vector3(1.0, 0.6, 0.8), Tex.mat("palha", Vector2(2, 2), straw.darkened(0.1)))
	_ell(n, Vector3(-0.5, 0.25, -0.3), Vector3(0.9, 0.5, 0.8), Tex.mat("palha", Vector2(2, 2), straw.darkened(0.2)))
	# Fiapos de palha espalhados pelo chão em volta.
	for k in 14:
		var a := rng.randf() * TAU
		var r := rng.randf_range(0.8, 1.5)
		var b := box(Vector3(cos(a) * r, 0.02, sin(a) * r), Vector3(0.25, 0.01, 0.02), "palha", false, 1, straw, n)
		b.rotation.y = rng.randf() * TAU
	var exit_at := HAY_AT + Vector3(1.4, 0.1, -0.4)
	hay = HideSpot.make(self, HAY_AT + Vector3(0, 0.5, 0), Vector3(1.6, 1.0, 1.3), HAY_AT + Vector3(0, 0.05, 0), exit_at, "Entrar no monte de palha")
	hay.eye_height = 0.45
	hay.set_meta("porcos", true)  # CorpoSeco._pick_peek_spot e o "farejar" pulam este
