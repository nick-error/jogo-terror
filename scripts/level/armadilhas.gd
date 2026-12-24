class_name Armadilhas
extends Props
## Rodada 24 (ideia aprovada pelo Nick): a cada noite o Corpo-Seco espalha armadilhas de
## barulho pela casa, em lugares sorteados. A rota decorada na noite anterior deixa de ser
## segura.
##  - LATAS: barbante na altura da canela atravessando o corredor, com latas penduradas.
##    Passar andando derruba as latas (barulho que ele vem ver). Agachado, você passa por
##    baixo devagar sem encostar. Depois de derrubadas, somem.
##  - CACOS: vidro quebrado no chão. Andando faz barulho; agachado, bem menos. Ficam.
## Noite 1: 2 armadilhas; +1 por noite (máx. 6). O sorteio usa a semente da partida e a
## noite, então continuar um salvamento monta as mesmas.

const F2 := Casarao.F2
const BF := CasaraoAla.BF
## [posição no chão, barbante ao longo de X (true) ou de Z (false), largura do vão]
const SPOTS := [
	[Vector3(-8.0, 0.0, -19.0), false, 2.0],     # corredor do térreo
	[Vector3(4.5, 0.0, -19.0), false, 2.0],
	[Vector3(10.0, 0.0, -19.0), false, 2.0],
	[Vector3(-13.0, 0.0, -22.0), true, 2.0],     # corredor da ala oeste
	[Vector3(-6.0, F2, -27.0), false, 2.0],      # corredor dos fundos (2º andar)
	[Vector3(6.0, F2, -27.0), false, 2.0],
	[Vector3(0.5, F2, -22.5), true, 2.0],        # corredor norte-sul (2º andar)
	[Vector3(-13.0, F2, -21.0), true, 2.0],      # corredor oeste (2º andar)
	[Vector3(15.5, BF, -25.5), true, 3.0],       # corredor do porão
	[Vector3(-7.5, 0.0, -14.5), false, 0.0],     # sala (só cacos)
	[Vector3(0.0, 0.0, -14.0), false, 0.0],      # hall (só cacos)
]
const CAN_NOISE := 24.0
const GLASS_NOISE := 15.0

var night := 0
var _nodes: Array[Node3D] = []


func place(n: int) -> void:
	if n == night and not _nodes.is_empty():
		return
	night = n
	for x in _nodes:
		if is_instance_valid(x):
			x.queue_free()
	_nodes.clear()
	var r := RandomNumberGenerator.new()
	r.seed = hash([Game.run_seed, n, "armadilhas"])
	var idx := range(SPOTS.size())
	SaveGame.shuffle(idx, r)
	var count := mini(1 + n, 6)
	for k in count:
		var s: Array = SPOTS[idx[k]]
		var cans: bool = s[2] > 0.0 and r.randf() < 0.6
		_nodes.append(_cans(s[0], s[1], s[2], r) if cans else _glass(s[0], r))


func _area(at: Vector3, size: Vector3) -> Area3D:
	var a := Area3D.new()
	a.collision_layer = 0
	a.collision_mask = 2  # só o jogador
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	a.add_child(cs)
	add_child(a)
	a.position = at + Vector3(0, size.y / 2.0, 0)
	return a


func _cans(at: Vector3, along_x: bool, w: float, r: RandomNumberGenerator) -> Node3D:
	var a := _area(at, Vector3(w, 0.5, 0.3) if along_x else Vector3(0.3, 0.5, w))
	a.position.y = at.y + 0.25
	var holder := Node3D.new()
	a.add_child(holder)
	holder.position.y = -0.25
	var dir := Vector3.RIGHT if along_x else Vector3.BACK
	var y := 0.3
	# Pregos nas paredes e o barbante.
	for sgn in [-1.0, 1.0]:
		box(dir * sgn * (w / 2.0 - 0.02) + Vector3(0, y, 0), Vector3(0.03, 0.03, 0.03), "metal", false, 1, Color(0.3, 0.3, 0.3), holder)
	var string := box(Vector3(0, y, 0), (Vector3(w - 0.04, 0.006, 0.006) if along_x else Vector3(0.006, 0.006, w - 0.04)), "liso", false, 1, Color(0.75, 0.7, 0.55), holder)
	string.material_override = Tex.mat("liso", Vector2.ONE, Color(0.75, 0.7, 0.55), 0.25)
	var cans: Array[Node3D] = []
	var n := int(w / 0.4)
	for i in n:
		var t := -w / 2.0 + 0.3 + i * (w - 0.6) / maxf(n - 1, 1)
		var c := Node3D.new()
		holder.add_child(c)
		c.position = dir * t + Vector3(0, y, 0)
		box(Vector3(0, -0.06, 0), Vector3(0.003, 0.12, 0.003), "liso", false, 1, Color(0.75, 0.7, 0.55), c)
		# Lata brilhante (pega a luz da lanterna de longe).
		var can := cyl(c, Vector3(0, -0.17, 0), 0.035, 0.035, 0.1, "metal", Color(0.75, 0.72, 0.65), 8)
		can.rotation.z = r.randf_range(-0.2, 0.2)
		cans.append(c)
	a.body_entered.connect(func(b):
		if not (b is Player) or (b as Player).crouching or a.has_meta("caiu"):
			return
		a.set_meta("caiu", true)
		Sfx.play_at("metal", a.global_position, 4.0, 30.0)
		Sfx.play_at("louca", a.global_position, -2.0, 25.0)
		Game.emit_noise(a.global_position, CAN_NOISE)
		string.visible = false
		for c in cans:
			var tw := c.create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			tw.tween_property(c, "position:y", 0.12, 0.25)
			tw.parallel().tween_property(c, "rotation:z", r.randf_range(1.2, 1.6), 0.25))
	return a


func _glass(at: Vector3, r: RandomNumberGenerator) -> Node3D:
	var a := _area(at, Vector3(1.3, 0.6, 1.3))
	var floor_y := 0.065 if absf(at.y) < 0.5 else 0.01
	for i in 9:
		var shard := box(Vector3(r.randf_range(-0.55, 0.55), floor_y - 0.3, r.randf_range(-0.55, 0.55)),
			Vector3(r.randf_range(0.04, 0.1), 0.008, r.randf_range(0.03, 0.06)), "liso", false, 1, Color.WHITE, a)
		shard.rotation.y = r.randf() * TAU
		shard.material_override = Tex.mat("liso", Vector2.ONE, Color(0.55, 0.7, 0.55), 0.6)
	a.body_entered.connect(func(b):
		if b is Player:
			var low: bool = (b as Player).crouching
			Sfx.play("vidro", -10.0 if low else -2.0)
			Game.emit_noise((b as Player).global_position, 5.0 if low else GLASS_NOISE))
	return a
