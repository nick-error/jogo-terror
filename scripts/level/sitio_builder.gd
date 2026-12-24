class_name SitioBuilder
extends LevelKit
## Constrói o Sítio São Bento inteiro por código: chão, cerca, casa, paiol, chiqueiro,
## capela, milharal, árvores, itens e pontos de patrulha. Depois "assa" o navmesh
## (malha de navegação do Corpo-Seco) a partir dos colisores estáticos.
##
## Coordenadas: norte = -Z. Porteira no sul (z = +50). Casa no centro-norte.

signal gate_opened
signal truck_used

const HALF := 50.0  # cerca vai de -50 a +50 em X e Z

var player_spawn := Vector3(0, 0.1, 44)
var enemy_spawn := Vector3(-22, 0.1, -36)
## Onde o Corpo-Seco anda. Começa só com os pontos de DENTRO do casarão; quando o
## jogador abre uma saída, ganha também os de fora (ver `open_outside`).
var patrol_points: Array[Vector3] = []
const OUTSIDE_POINTS: Array[Vector3] = [
	Vector3(0, 0, -8), Vector3(24, 0, -5), Vector3(16, 0, -30), Vector3(-16, 0, -31),
	Vector3(31, 0, -6), Vector3(-26, 0, 0), Vector3(-30, 0, 9), Vector3(-30, 0, -28),
	Vector3(-22, 0, -36), Vector3(8, 0, 8), Vector3(0, 0, 30), Vector3(-16, 0, 25),
	Vector3(18, 0, 20), Vector3(38, 0, -30), Vector3(-40, 0, 40), Vector3(0, 0, 44),
]
var casa: Casarao
var chiqueiro: Chiqueiro
var armadilhas: Armadilhas  ## rodada 24: latas e cacos que ele espalha a cada noite
var fueled := false  ## gasolina já despejada na caminhonete

var gate_parts: Array[Node3D] = []
var rng := RandomNumberGenerator.new()


## Cômodos fechados (para a ambiência interna). Retângulos em XZ.
const INTERIORS := [
	Rect2(-12, -28, 24, 16),  # casarão (os dois andares)
	Rect2(12, -28, 10, 12),   # ala de serviço (e o porão embaixo)
	Rect2(-22, -28, 10, 12),  # ala oeste (rodada 16) e a galeria embaixo da casa
	CasaraoSegredos.AREA,     # passagem secreta da biblioteca (rodada 23)
	Rect2(25, -9, 10, 8),     # paiol
	Rect2(-33, -40.5, 6, 9),  # capela
	Rect2(-35, -4, 5, 8),     # galpão do chiqueiro
	Rect2(-32, 10.5, 4, 3),   # galinheiro
]


func is_interior(pos: Vector3) -> bool:
	for r in INTERIORS:
		if r.has_point(Vector2(pos.x, pos.z)):
			return true
	return false


## `bake = false` pula o navmesh (usado pelo cenário do menu, onde ninguém anda).
func build(bake := true) -> void:
	rng.seed = Game.run_seed  # mesma semente = mesma casa (SaveGame)
	_ground()
	_fence()
	casa = Casarao.new()
	add_child(casa)
	casa.build_house(rng.randi())
	patrol_points = casa.patrol_points.duplicate()
	enemy_spawn = casa.enemy_spawn
	_paiol(Vector3(30, 0, -5))
	_chiqueiro(Vector3(-30, 0, 0))
	_capela(Vector3(-30, 0, -36))
	_poco(Vector3(8, 0, 5))
	_milharal()
	_caixa_dagua(Vector3(20, 0, 10))
	_caminhonete(Vector3(4, 0, 45))
	_trees()
	_items()
	_glass_patches()
	armadilhas = Armadilhas.new()
	add_child(armadilhas)
	armadilhas.place(Game.night())
	Game.ammo_spent.connect(ensure_ammo, CONNECT_DEFERRED)  # depois do tiro acertar (ou não) o cadeado
	if bake:
		_bake_navmesh()
		casa.lock_exits()


## O jogador abriu uma saída do casarão: o Corpo-Seco passa a andar pelo sítio também.
func open_outside() -> void:
	for p in OUTSIDE_POINTS:
		if not p in patrol_points:
			patrol_points.append(p)


# --- áreas do mapa -----------------------------------------------------------------

func _ground() -> void:
	# Chão do sítio (grama + colisão), recortado onde desce a escada do porão.
	var all := Rect2(-80, -80, 160, 160)
	# Dois buracos: escada do porão (ala) e o poço da grade da lavanderia (rodada 16).
	# Rodada 23: e o alçapão da cozinha (desce para a sala de carnes do porão).
	var pieces := [all]
	for hole in [CasaraoAla.STAIR_HOLE, CasaraoDutos.LAV_HOLE, CasaraoSegredos.TRAP_HOLE]:
		var next := []
		for r in pieces:
			var rc: Rect2 = r
			if rc.encloses(hole):
				next.append_array(_cut(rc, hole))
			else:
				next.append(rc)
		pieces = next
	for r in pieces:
		var rc: Rect2 = r
		var mi := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = rc.size
		# Subdividido para a textura afim não entortar demais (o PS1 fazia o mesmo).
		pm.subdivide_width = maxi(int(rc.size.x / 2.0), 1)
		pm.subdivide_depth = maxi(int(rc.size.y / 2.0), 1)
		mi.mesh = pm
		mi.material_override = Tex.mat("grama", rc.size / 2.0)
		add_child(mi)
		mi.position = Vector3(rc.get_center().x, 0, rc.get_center().y)
		var sb := StaticBody3D.new()
		sb.collision_mask = 0
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = Vector3(rc.size.x, 1, rc.size.y)
		cs.shape = sh
		cs.position = Vector3(rc.get_center().x, -0.5, rc.get_center().y)
		sb.add_child(cs)
		add_child(sb)
	# Estrada de terra da porteira até a casa. Planos bem subdivididos e 5 cm acima da
	# grama: caixas grandes a 1 cm do chão "piscavam" com o tremor de vértices do PS1
	# (polígonos grandes tremem diferente da grama em volta e o depth buffer não separa).
	_flat(Vector3(0, 0.05, 15), Vector2(4, 70), "terra")
	_flat(Vector3(15, 0.05, -8), Vector2(26, 3), "terra")


## Retângulo menos um buraco: 4 pedaços (esquerda, direita, frente e trás do buraco).
func _cut(r: Rect2, h: Rect2) -> Array:
	return [
		Rect2(r.position.x, r.position.y, h.position.x - r.position.x, r.size.y),
		Rect2(h.end.x, r.position.y, r.end.x - h.end.x, r.size.y),
		Rect2(h.position.x, r.position.y, h.size.x, h.position.y - r.position.y),
		Rect2(h.position.x, h.end.y, h.size.x, r.end.y - h.end.y),
	]


## Plano horizontal sem colisão, com quadrados de ~1 m (textura repete a cada 2 m).
func _flat(center: Vector3, size: Vector2, kind: String) -> void:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = size
	pm.subdivide_width = int(size.x)
	pm.subdivide_depth = int(size.y)
	mi.mesh = pm
	mi.material_override = Tex.mat(kind, size / 2.0)
	add_child(mi)
	mi.position = center


func _fence() -> void:
	var h := 2.6
	wall_x(-HALF, -HALF, HALF, h, "tabua_escura", [], 0.15)
	wall_z(-HALF, -HALF, HALF, h, "tabua_escura", [], 0.15)
	wall_z(HALF, -HALF, HALF, h, "tabua_escura", [], 0.15)
	wall_x(HALF, -HALF, HALF, h, "tabua_escura", [[0.0, 5.0, 0.0, h]], 0.15)
	# Porteira acorrentada (duas folhas). Some quando a corrente é cortada.
	for side in [-1.25, 1.25]:
		var g := box(Vector3(side, 1.1, HALF), Vector3(2.5, 2.2, 0.12), "madeira")
		gate_parts.append(g)
	var chain := Interactable.create(self, Vector3(0, 1.1, HALF - 0.2), Vector3(0.8, 0.8, 0.4), "Corrente")
	gate_parts.append(chain)
	box(Vector3(0, 1.1, HALF - 0.1), Vector3(0.3, 0.4, 0.06), "metal", false, 1, Color(0.7, 0.7, 0.7), chain)
	chain.set_meta("passo", "porteira")
	chain.prompt_func = func():
		return "Cortar a corrente" if Game.holding("alicate") else "Corrente com cadeado (precisa cortar)"
	chain.used.connect(func(pl):
		if not Game.holding("alicate"):
			Game.say("Uma corrente grossa, com cadeado.")
			return
		await (pl as Player).tool_anim(chain.global_position)
		Sfx.play("corrente_cai", 2.0)
		Game.emit_noise(chain.global_position, 25.0)
		Game.gate_open = true
		Game.say("A corrente cedeu. O barulho ecoou pelo sítio...")
		for part in gate_parts:
			part.queue_free()
		gate_opened.emit())


func _paiol(c: Vector3) -> void:
	var h := 3.5
	box(Vector3(c.x, 0.01, c.z), Vector3(10, 0.02, 8), "tabua_escura", false)
	wall_x(c.z - 4.0, c.x - 5.0, c.x + 5.0, h, "madeira")
	wall_x(c.z + 4.0, c.x - 5.0, c.x + 5.0, h, "madeira", [[c.x + 2.0, 0.8, 1.4, 2.0]])
	wall_z(c.x + 5.0, c.z - 4.0, c.z + 4.0, h, "madeira")
	wall_z(c.x - 5.0, c.z - 4.0, c.z + 4.0, h, "madeira", [[c.z, 2.6, 0.0, 2.8]])
	roof(Vector3(c.x, h, c.z), 11.0, 9.0, 1.8, "ferrugem")
	# Fardos de palha (bloqueiam visão) e bancada.
	for p in [Vector3(c.x + 3.5, 0.5, c.z - 3.0), Vector3(c.x + 3.5, 1.5, c.z - 3.0), Vector3(c.x + 2.3, 0.5, c.z - 3.0),
			Vector3(c.x - 3.5, 0.5, c.z + 3.0), Vector3(c.x + 3.5, 0.5, c.z + 1.0)]:
		box(p, Vector3(1.2, 1.0, 1.0), "palha")
	box(Vector3(c.x + 3.0, 0.45, c.z + 3.3), Vector3(2.4, 0.9, 0.8), "madeira")  # bancada
	bulb(Vector3(c.x, h - 0.4, c.z), 0.5, Color(0.9, 0.8, 0.6), 8.0)


func _chiqueiro(c: Vector3) -> void:
	# Galpão coberto (metade oeste) + cercado baixo de tábuas (metade leste).
	var h := 2.4
	box(Vector3(c.x - 2.5, 0.03, c.z), Vector3(5, 0.06, 8), "lama", false)
	box(Vector3(c.x + 2.5, 0.02, c.z), Vector3(5, 0.04, 8), "lama", false)
	wall_z(c.x - 5.0, c.z - 4.0, c.z + 4.0, h, "tabua_escura")
	wall_x(c.z - 4.0, c.x - 5.0, c.x, h, "tabua_escura")
	wall_x(c.z + 4.0, c.x - 5.0, c.x, h, "tabua_escura")
	wall_z(c.x, c.z - 4.0, c.z + 4.0, h, "tabua_escura", [[c.z + 1.5, 1.2, 0.0, 2.0]])
	box(Vector3(c.x - 2.5, h + 0.05, c.z), Vector3(5.4, 0.1, 8.4), "ferrugem", false)
	wall_x(c.z - 4.0, c.x, c.x + 5.0, 1.1, "madeira", [], 0.1)
	wall_x(c.z + 4.0, c.x, c.x + 5.0, 1.1, "madeira", [], 0.1)
	wall_z(c.x + 5.0, c.z - 4.0, c.z + 4.0, 1.1, "madeira", [[c.z, 1.4, 0.0, 1.1]], 0.1)
	box(Vector3(c.x - 3.5, 0.3, c.z - 3.0), Vector3(1.4, 0.6, 0.6), "metal")  # cocho
	# Rodada 24: porcos no cercado e o monte de palha (esconderijo) no galpão.
	chiqueiro = Chiqueiro.new()
	add_child(chiqueiro)
	chiqueiro.build(rng.randi())
	# Galinheiro ao lado.
	var g := c + Vector3(0, 0, 12)
	box(Vector3(g.x, 0.01, g.z), Vector3(4, 0.02, 3), "palha", false)
	wall_x(g.z - 1.5, g.x - 2.0, g.x + 2.0, 2.0, "madeira")
	wall_x(g.z + 1.5, g.x - 2.0, g.x + 2.0, 2.0, "madeira")
	wall_z(g.x - 2.0, g.z - 1.5, g.z + 1.5, 2.0, "madeira")
	wall_z(g.x + 2.0, g.z - 1.5, g.z + 1.5, 2.0, "madeira", [[g.z, 0.9, 0.0, 1.6]])
	box(Vector3(g.x, 2.05, g.z), Vector3(4.4, 0.1, 3.4), "ferrugem", false)


func _capela(c: Vector3) -> void:
	var h := 4.0
	box(Vector3(c.x, 0.01, c.z), Vector3(6, 0.02, 9), "pedra", false)
	wall_x(c.z - 4.5, c.x - 3.0, c.x + 3.0, h, "parede")
	wall_x(c.z + 4.5, c.x - 3.0, c.x + 3.0, h, "parede", [[c.x, 1.4, 0.0, 2.6]])
	wall_z(c.x - 3.0, c.z - 4.5, c.z + 4.5, h, "parede", [[c.z, 0.6, 2.0, 3.2]])
	wall_z(c.x + 3.0, c.z - 4.5, c.z + 4.5, h, "parede", [[c.z, 0.6, 2.0, 3.2]])
	roof(Vector3(c.x, h, c.z), 7.0, 10.0, 2.5)
	box(Vector3(c.x, 0.5, c.z - 3.5), Vector3(1.6, 1.0, 0.8), "pedra")  # altar
	for z in [c.z - 1.0, c.z + 0.6, c.z + 2.2]:  # bancos
		box(Vector3(c.x - 1.3, 0.25, z), Vector3(1.8, 0.5, 0.4), "madeira")
		box(Vector3(c.x + 1.3, 0.25, z), Vector3(1.8, 0.5, 0.4), "madeira")
	box(Vector3(c.x, h + 2.2, c.z + 4.5), Vector3(0.15, 1.2, 0.15), "madeira", false)  # cruz
	box(Vector3(c.x, h + 2.4, c.z + 4.5), Vector3(0.7, 0.15, 0.15), "madeira", false)
	# Cemitério: covas com cruzes tortas. A cova aberta é de onde ele saiu.
	for i in 6:
		var p := Vector3(-24 + (i % 3) * 2.5, 0, -40 + (i / 3) * 3.5)
		box(p + Vector3(0, 0.12, 0), Vector3(0.9, 0.25, 1.9), "terra", false)
		var cross := box(p + Vector3(0, 0.6, -1.0), Vector3(0.08, 1.2, 0.08), "madeira", false)
		cross.rotation.z = rng.randf_range(-0.3, 0.3)
	# Cova aberta: buraco escuro + monte de terra revirada.
	box(Vector3(-20, 0.01, -36), Vector3(1.0, 0.02, 2.0), "liso", false, 1, Color(0.02, 0.015, 0.01))
	box(Vector3(-18.9, 0.3, -36), Vector3(0.9, 0.6, 2.0), "terra", false)


func _poco(c: Vector3) -> void:
	cylinder(c + Vector3(0, 0.45, 0), 0.9, 0.9, "pedra")
	box(c + Vector3(0, 0.92, 0), Vector3(1.2, 0.02, 1.2), "liso", false, 1, Color(0, 0, 0))
	box(c + Vector3(-0.9, 1.2, 0), Vector3(0.12, 2.4, 0.12), "madeira")
	box(c + Vector3(0.9, 1.2, 0), Vector3(0.12, 2.4, 0.12), "madeira")
	box(c + Vector3(0, 2.3, 0), Vector3(2.0, 0.12, 0.12), "madeira", false)


func _caixa_dagua(c: Vector3) -> void:
	cylinder(c + Vector3(0, 0.75, 0), 1.0, 1.5, "metal")
	HideSpot.make(self, c + Vector3(0, 0.75, 1.05), Vector3(1.2, 1.4, 0.3),
		c + Vector3(0, 0.3, 0), c + Vector3(0, 0.1, 1.6), "Entrar na caixa d'água vazia")


func _caminhonete(c: Vector3) -> void:
	var red := Color(0.55, 0.2, 0.15)
	box(c + Vector3(0, 0.75, 0), Vector3(1.9, 0.7, 4.6), "metal", true, 1, red)
	box(c + Vector3(0, 1.45, -0.6), Vector3(1.8, 0.8, 1.5), "metal", true, 1, red)
	box(c + Vector3(0, 1.5, -1.36), Vector3(1.6, 0.6, 0.02), "liso", false, 1, Color(0.1, 0.12, 0.14))
	for w in [Vector3(-0.95, 0.35, -1.5), Vector3(0.95, 0.35, -1.5), Vector3(-0.95, 0.35, 1.5), Vector3(0.95, 0.35, 1.5)]:
		var wh := cylinder(c + w, 0.35, 0.25, "liso", false, 8)
		wh.rotation.z = PI / 2.0
		wh.material_override = Tex.mat("liso", Vector2.ONE, Color(0.05, 0.05, 0.05))
	var it := Interactable.create(self, c + Vector3(-1.05, 1.2, -0.6), Vector3(0.3, 1.0, 1.4), "Caminhonete")
	# Item NA MÃO: com o galão, enche o tanque; com a chave (e tanque cheio), liga.
	it.prompt_func = func():
		if Game.holding("galao") and not fueled:
			return "Pôr gasolina"
		if Game.holding("chave_caminhonete"):
			return "Ligar a caminhonete"
		return "Caminhonete"
	it.used.connect(func(_p):
		if Game.holding("galao") and not fueled:
			Game.take_item("galao")
			fueled = true
			Sfx.play("ev_rangido_0", -12.0)
			Game.say("Despejei a gasolina no tanque.")
		elif not Game.holding("chave_caminhonete"):
			Game.say("Sem a chave e sem gasolina ela não vai a lugar nenhum." if not fueled else "Tem gasolina. Falta a chave.")
		elif not fueled:
			Game.say("A chave gira, mas o tanque está seco.")
		elif not Game.gate_open:
			Game.say("Mesmo ligando, a porteira está acorrentada.")
		else:
			truck_used.emit())


func _milharal() -> void:
	# Milho em "X" (dois quads cruzados) desenhado com MultiMesh (um draw call).
	# Cada fileira tem um colisor fino na camada 3: bloqueia a VISÃO do Corpo-Seco,
	# mas não bloqueia o movimento de ninguém.
	var quad := QuadMesh.new()
	quad.size = Vector2(1.3, 2.3)
	quad.center_offset = Vector3(0, 1.15, 0)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = quad
	var xforms: Array[Transform3D] = []
	var x := -24.0
	while x <= -8.0:
		var z := 12.0
		while z <= 40.0:
			var pos := Vector3(x + rng.randf_range(-0.2, 0.2), 0, z + rng.randf_range(-0.3, 0.3))
			var yaw := rng.randf_range(0, PI)
			var s := rng.randf_range(0.85, 1.15)
			xforms.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(s, s, s)), pos))
			xforms.append(Transform3D(Basis(Vector3.UP, yaw + PI / 2.0).scaled(Vector3(s, s, s)), pos))
			z += 1.0
		var blocker := StaticBody3D.new()
		blocker.collision_layer = 4
		blocker.collision_mask = 0
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = Vector3(0.3, 2.2, 28.0)
		cs.shape = sh
		blocker.add_child(cs)
		blocker.position = Vector3(x, 1.1, 26.0)
		add_child(blocker)
		x += 1.6
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	# Material recortado (alpha) e sem culling: os quads aparecem dos dois lados.
	mmi.material_override = Tex.mat("milho")
	add_child(mmi)


func _trees() -> void:
	# Árvores longe das construções. Fora da cerca também, para a silhueta da mata.
	var avoid := [Rect2(-24, -31, 48, 21), Rect2(24, -10, 12, 10), Rect2(-36, -5, 12, 20),
		Rect2(-34, -42, 16, 12), Rect2(-25, 10, 18, 32), Rect2(-4, -10, 8, 60), Rect2(4, 2, 8, 6),
		Rect2(16, 6, 8, 8), Rect2(0, 40, 9, 10)]
	var count := 0
	var tries := 0
	var crowns: Array[Transform3D] = []
	while count < 70 and tries < 2000:
		tries += 1
		var p := Vector2(rng.randf_range(-75, 75), rng.randf_range(-75, 75))
		if absf(absf(p.x) - HALF) < 2.0 or absf(absf(p.y) - HALF) < 2.0:
			continue
		var bad := false
		for r in avoid:
			if r.grow(1.5).has_point(p):
				bad = true
				break
		if bad:
			continue
		var h := rng.randf_range(4.0, 7.0)
		cylinder(Vector3(p.x, h / 2.0, p.y), 0.22, h, "madeira", true, 6)
		var r := rng.randf_range(3.6, 5.6)
		crowns.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(r, r * 0.95, r)), Vector3(p.x, h - r * 0.36, p.y)))
		count += 1
	_scatter(tree_mesh(), crowns, "copa")
	_grass(avoid)


func _scatter(mesh: Mesh, xforms: Array[Transform3D], kind: String) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = Tex.mat(kind)
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


## Tufos de capim espalhados pelo terreiro (em quadras de 25 m, para o recorte da câmera e o
## limite de luzes por objeto), mais altos junto das cercas e paredes.
func _grass(avoid: Array) -> void:
	var tuft := _cards("capim", 2)
	for gx in range(-2, 2):
		for gz in range(-2, 2):
			var xf: Array[Transform3D] = []
			for k in 150:
				var p := Vector2(gx * 25.0 + rng.randf() * 25.0, gz * 25.0 + rng.randf() * 25.0)
				if absf(p.x) < 2.3 and p.y > -20.0:
					continue  # caminho de terra
				if (avoid[0] as Rect2).grow(0.3).has_point(p) or (avoid[1] as Rect2).has_point(p) or (avoid[2] as Rect2).has_point(p) or Rect2(-33.4, -41, 7, 10).has_point(p):
					continue
				var s := rng.randf_range(0.5, 1.15)
				xf.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s * 1.5, s * 0.6, s * 1.5)), Vector3(p.x, -0.02, p.y)))
			_scatter(tuft, xf, "capim")


# --- itens ---------------------------------------------------------------------------

func _items() -> void:
	# Rodada 12: NADA fácil. No começo só dá para achar 2 coisas (linha e tesoura, em
	# gavetas); cada item destrava o próximo:
	#   linha → ralo da pia de cima → chave do armário → armário do casal → chave de fenda
	#     → tampa do quadro de luz (porão) → desliga a energia → porta da adega (número)
	#   tesoura → boneca → chave pequena → cristaleira → pé de cabra
	#     → grade do sótão → alicate → corrente da escada do porão (e porteira do sítio)
	#     → também: tábuas do quarto pregado (revólver) e da porta dos fundos
	#   4 números → cofre do porão → chave da porta da frente
	#   (rodada 16) duto S → quarto lacrado → chave da caminhonete
	#   (rodada 19) desenho → relógio → fusível → luz negra (número); alicate solta o cachorro
	# Um candidato String é o nome de um esconderijo do casarão (casa.stashes).
	var f2 := Casarao.F2
	var used := {}
	var linha_at := "comoda_costura_%d" % rng.randi_range(0, 2)
	var tesoura_at := "comoda_casal_%d" % rng.randi_range(0, 2)
	used[linha_at] = true
	used[tesoura_at] = true
	_item("linha", linha_at)
	_item("tesoura", tesoura_at)
	_item("chave_armario", "ralo_cima")
	_item("chave_fenda", "armario_casal")
	casa.cristaleira_opened.connect(func(): _item("pe_de_cabra", casa.cristaleira_spot))
	_item("alicate", casa.extras.attic_spot)
	_place(casa.extras.attic_ammo_spot, "municao", "Caixa de balas", func(): Game.add_ammo(2))
	casa.ala.safe_open.connect(func(key_at: Vector3, ammo_at: Vector3):
		_item("chave_porta", key_at)
		_place(ammo_at, "municao", "Caixa de balas", func(): Game.add_ammo(2)))
	# Rodada 19: relógio de pêndulo (hora do desenho das crianças) → fusível → quadro de
	# luz → luz negra na sala do cofre (um dos números).
	casa.puzzles.clock_opened.connect(func(): _item("fusivel", casa.puzzles.clock_spot))
	# Rodada 16: a chave da caminhonete fica no quarto lacrado (só pelo duto).
	_item("chave_caminhonete", casa.dutos.lacrado_spot)
	# Grampos (cada um quebra numa fechadura): 1 na gaveta do quarto de hóspedes.
	# Mochila do sobrevivente (atrás da grade parafusada) e a galeria
	# do exaustor têm balas e uma bandagem.
	var hosp_at := "comoda_hospedes_%d" % rng.randi_range(0, 2)
	used[hosp_at] = true
	_grampo(hosp_at)
	# O 2º e o 3º grampo aparecem nos 2 primeiros cômodos abertos (qualquer ordem).
	casa.oeste.lock_opened.connect(func(spot: Vector3, first_ones: bool):
		if first_ones:
			_grampo(spot))
	_place(casa.oeste.biblioteca_ammo, "municao", "Caixa de balas", func(): Game.add_ammo(1))
	_item("bandagem", casa.dutos.mochila_spots[0])
	_place(casa.dutos.mochila_spots[1], "municao", "Caixa de balas", func(): Game.add_ammo(2))
	_place(casa.dutos.galeria_ammo, "municao", "Caixa de balas", func(): Game.add_ammo(2))
	_item("galao", _pick([Vector3(-33.5, 0.025, 2.0), Vector3(-31.0, 0.075, 12.5), Vector3(-29.0, 0.025, -3.0)]))
	# Revólver: na caixinha com segredo em cima do criado-mudo do quarto pregado (precisa
	# arrancar as tábuas e achar o segredo: biblioteca + livro de visitas).
	casa.segredos.box_open.connect(func(): _item("revolver", casa.segredos.box_spot))
	# Rodada 23: a válvula do rádio do paiol fica na passagem secreta da biblioteca.
	_item("valvula", casa.segredos.valve_spot)
	# Munição: 3 caixas sorteadas entre os esconderijos que sobraram (gavetas, pote de
	# farinha, forno, colchão, privadas) e 2 lugares do sítio; 1 a 2 balas cada.
	var ammo_spots: Array = [Vector3(29.0, 0.91, -1.6), Vector3(-30.0, 1.01, -39.5)]
	for st_name in casa.stashes.keys():
		if not used.has(st_name) and st_name not in ["ralo_cima", "armario_casal", "ralo_baixo"]:
			ammo_spots.append(st_name)
	SaveGame.shuffle(ammo_spots, rng)
	for i in 3:
		var n := rng.randi_range(1, 2)
		_place(ammo_spots[i], "municao", "Caixa de balas", func(): Game.add_ammo(n))
		used[ammo_spots[i]] = true
	# Bandagens (rodada 13): raras. 3 escondidas no começo e +1 a cada noite nova
	# (add_bandage). Esconderijos que sobraram: gavetas, pote, forno, colchão, privadas.
	for st_name in casa.stashes.keys():
		if not used.has(st_name) and st_name not in ["ralo_cima", "armario_casal", "ralo_baixo"]:
			_free_stashes.append(st_name)
	SaveGame.shuffle(_free_stashes, rng)
	for i in 3:
		add_bandage()


var _free_stashes: Array = []
var _ammo_boxes := 0  ## caixas de bala que o jogador ainda não pegou


## Trava corrigida na rodada 21: o cadeado do quarto lacrado só abre com tiro. Quem gastava
## todas as balas antes nunca mais terminava o jogo. Sem bala no tambor nem em lugar nenhum,
## aparece mais uma caixa: num esconderijo ainda fechado ou, se não sobrou, na mesa da cozinha.
func ensure_ammo() -> void:
	if Game.ammo > 0 or _ammo_boxes > 0 or casa.dutos.padlock_broken:
		return
	var give := func(): Game.add_ammo(2)
	while not _free_stashes.is_empty():
		var st_name: String = _free_stashes.pop_back()
		var st: Dictionary = casa.stashes[st_name]
		if (st.give as Callable).is_valid() or st.get("shown", false):
			continue
		_place(st_name, "municao", "Caixa de balas", give)
		return
	_place(Vector3(7.5, 0.85, -24.5), "municao", "Caixa de balas", give)


## Esconde mais uma bandagem num esconderijo ainda vazio. Pega como item (ocupa uma mão);
## segurando ela, clique faz o curativo (Player._use_bandage).
func add_bandage() -> void:
	while not _free_stashes.is_empty():
		var st_name: String = _free_stashes.pop_back()
		var st: Dictionary = casa.stashes[st_name]
		if (st.give as Callable).is_valid() or st.get("shown", false) or st.get("gone", false):
			continue  # já tem coisa (ou já foi aberto)
		_item("bandagem", st_name)  # vai para as mãos; segure (1-3) e clique para usar
		return


## Grampo: só dá para ter um de cada vez (o inventário não empilha).
func _grampo(where) -> void:
	_place(where, "grampo", Game.ITEM_NAMES["grampo"], func():
		if Game.has_item("grampo"):
			Game.say("Já tenho um grampo.")
			return false
		return Game.give_item("grampo"))


func _pick(options: Array):
	return options[rng.randi() % options.size()]


func _item(id: String, where) -> void:
	_place(where, id, Game.ITEM_NAMES[id], func(): return Game.give_item(id))


## Põe o item num ponto (em cima de algo) ou dentro de um esconderijo do casarão.
func _place(where, model_id: String, label: String, on_pick: Callable) -> void:
	if where is String:
		var st: Dictionary = casa.stashes[where]
		st.give = on_pick
		if model_id == "municao":
			_ammo_boxes += 1
			st.give = func():
				_ammo_boxes -= 1
				return on_pick.call()
		st.label = label
		st.model = model_id
		if st.has("on_fill"):
			(st.on_fill as Callable).call()
		return
	var base: Vector3 = where
	var ms := ItemModels.size_of(model_id)
	# O item brilha levemente (emission) para ser achado com a lanterna.
	if model_id == "municao":
		_ammo_boxes += 1
	var it := Interactable.create(self, base + Vector3(0, ms.y / 2.0, 0), ms + Vector3(0.25, 0.25, 0.25), "Pegar " + label.to_lower())
	var holder := Node3D.new()
	it.add_child(holder)
	holder.position.y = -ms.y / 2.0
	holder.rotation.y = rng.randf_range(-0.7, 0.7)
	ItemModels.build(model_id, holder)
	ItemModels.sparkle(holder, ms)
	SaveGame.tag(it, model_id, base)
	it.used.connect(func(_p):
		if on_pick.call() == false:  # mãos cheias: o item fica onde está
			return
		if model_id == "municao":
			_ammo_boxes -= 1
		Sfx.play("pegar", -6.0)
		it.queue_free())


func _glass_patches() -> void:
	# Cacos de garrafa: pisar faz muito barulho (menos se estiver agachado).
	var spots := [Vector3(-14, 0, 20), Vector3(-20, 0, 33), Vector3(-10, 0, 28), Vector3(0, 0, -13.6),
		Vector3(26, 0, -4), Vector3(-22, 0, 8.5), Vector3(8, 0, 7.5), Vector3(-28, 0, -31)]
	for s in spots:
		var a := Area3D.new()
		a.collision_layer = 0
		a.collision_mask = 2  # só o jogador
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = Vector3(1.4, 0.6, 1.4)
		cs.shape = sh
		a.add_child(cs)
		add_child(a)
		a.position = s + Vector3(0, 0.3, 0)
		for i in 7:
			var shard := box(Vector3(rng.randf_range(-0.6, 0.6), -0.28, rng.randf_range(-0.6, 0.6)),
				Vector3(0.08, 0.01, 0.05), "liso", false, 1, Color.WHITE, a)
			shard.material_override = Tex.mat("liso", Vector2.ONE, Color(0.5, 0.7, 0.5), 0.6)
		a.body_entered.connect(func(b):
			if b is Player:
				Sfx.play("vidro", -2.0 if not b.crouching else -10.0)
				Game.emit_noise(b.global_position, 6.0 if b.crouching else 15.0))


# --- navmesh ---------------------------------------------------------------------------

func _bake_navmesh() -> void:
	var nm := NavigationMesh.new()
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = 1  # ignora milharal (camada 3) e interagíveis
	nm.agent_radius = 0.25
	nm.agent_height = 1.5  # menor que o vão real das portas (2,1 m) depois de voxelizar
	nm.agent_max_climb = 0.25
	nm.cell_size = 0.25
	nm.cell_height = 0.25
	# Até y = 5: pega o 2º andar (3,2) mas não o teto da jaula nem cima de móveis altos.
	# De y -4 (porão, piso -3,6) até 5.
	nm.filter_baking_aabb = AABB(Vector3(-52, -4.2, -52), Vector3(104, 9.2, 104))
	# Lê o sítio E o porão (que é montado pelo CaptivityBuilder, colado na casa).
	nm.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_GROUPS_WITH_CHILDREN
	nm.geometry_source_group_name = &"nav_src"
	add_to_group("nav_src")
	navigation_mesh = nm
	bake_navigation_mesh(false)  # síncrono: trava ~1 s no carregamento, mas é simples
	print("Navmesh: %d polígonos" % nm.get_polygon_count())


## `ground_only`: só pontos do térreo (o Corpo-Seco começa sempre no 1º andar).
func farthest_patrol_point(from: Vector3, ground_only := false) -> Vector3:
	var best := Vector3.INF
	for p in patrol_points:
		if ground_only and p.y > 1.0:
			continue
		if best == Vector3.INF or p.distance_to(from) > best.distance_to(from):
			best = p
	return best if best != Vector3.INF else enemy_spawn
