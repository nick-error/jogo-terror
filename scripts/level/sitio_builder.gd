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
var patrol_points: Array[Vector3] = [
	Vector3(0, 0, -12), Vector3(-6, 0, -22), Vector3(4, 0, -23), Vector3(24, 0, -5),
	Vector3(31, 0, -6), Vector3(-26, 0, 0), Vector3(-30, 0, 9), Vector3(-30, 0, -28),
	Vector3(-22, 0, -36), Vector3(8, 0, 8), Vector3(0, 0, 30), Vector3(-16, 0, 25),
	Vector3(18, 0, 20), Vector3(38, 0, -30), Vector3(-40, 0, 40), Vector3(0, 0, 44),
]

var gate_parts: Array[Node3D] = []
var rng := RandomNumberGenerator.new()


## Cômodos fechados (para a ambiência interna). Retângulos em XZ.
const INTERIORS := [
	Rect2(-7, -25, 14, 10),   # casa sede
	Rect2(-3, -31, 6, 6),     # porão (anexo nos fundos da casa)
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
	rng.seed = Game.rng.randi()
	_ground()
	_fence()
	_casa_sede(Vector3(0, 0, -20))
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
	if bake:
		_bake_navmesh()


# --- áreas do mapa -----------------------------------------------------------------

func _ground() -> void:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(160, 160)
	# Subdividido para a textura afim não entortar demais (o PS1 fazia o mesmo).
	pm.subdivide_width = 80
	pm.subdivide_depth = 80
	mi.mesh = pm
	mi.material_override = Tex.mat("grama", Vector2(80, 80))
	add_child(mi)
	var sb := StaticBody3D.new()
	sb.collision_mask = 0
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(160, 1, 160)
	cs.shape = sh
	cs.position.y = -0.5
	sb.add_child(cs)
	add_child(sb)
	# Estrada de terra da porteira até a casa. Planos bem subdivididos e 5 cm acima da
	# grama: caixas grandes a 1 cm do chão "piscavam" com o tremor de vértices do PS1
	# (polígonos grandes tremem diferente da grama em volta e o depth buffer não separa).
	_flat(Vector3(0, 0.05, 15), Vector2(4, 70), "terra")
	_flat(Vector3(15, 0.05, -8), Vector2(26, 3), "terra")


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
	chain.prompt_func = func():
		return "Cortar a corrente" if Game.has_item("alicate") else "Corrente com cadeado (precisa cortar)"
	chain.used.connect(func(_p):
		if not Game.has_item("alicate"):
			Game.say("Uma corrente grossa com cadeado. Preciso de algo para cortar.")
			return
		Sfx.play("metal", 4.0)
		Game.emit_noise(chain.global_position, 25.0)
		Game.gate_open = true
		Game.say("A corrente cedeu. O barulho ecoou pelo sítio...")
		for part in gate_parts:
			part.queue_free()
		gate_opened.emit())


func _casa_sede(c: Vector3) -> void:
	var x0 := c.x - 7.0
	var x1 := c.x + 7.0
	var z0 := c.z - 5.0  # fundo (norte)
	var z1 := c.z + 5.0  # frente (sul)
	var h := 2.8
	var win := 1.0  # janela: de 1,0 m a 2,0 m
	box(Vector3(c.x, 0.01, c.z), Vector3(14, 0.02, 10), "madeira", false)  # piso rente ao chão (sem degrau)
	wall_x(z1, x0, x1, h, "parede", [[c.x, 1.3, 0.0, 2.2], [c.x - 4.5, 1.2, win, 2.0], [c.x + 4.5, 1.2, win, 2.0]])
	# Fundos: porta para fora (x+4), janela do quarto e o vão da porta do porão (x = c.x).
	wall_x(z0, x0, x1, h, "parede", [[c.x + 4.0, 1.2, 0.0, 2.2], [c.x - 4.5, 1.0, win, 1.9], [c.x, 1.0, 0.0, 2.08]])
	wall_z(x0, z0, z1, h, "parede", [[c.z - 2.5, 1.0, win, 1.9]])
	wall_z(x1, z0, z1, h, "parede", [[c.z + 2.5, 1.2, win, 2.0], [c.z - 2.5, 1.2, win, 2.0]])
	# Divisórias internas.
	wall_z(c.x - 2.0, z0, z1, h, "reboco_sujo", [[c.z + 2.5, 1.1, 0.0, 2.1], [c.z - 2.5, 1.1, 0.0, 2.1]], 0.15)
	wall_x(c.z, x0, c.x - 2.0, h, "reboco_sujo", [], 0.15)
	wall_x(c.z, c.x - 2.0, x1, h, "reboco_sujo", [[c.x + 2.5, 1.2, 0.0, 2.1]], 0.15)
	box(Vector3(c.x, h + 0.05, c.z), Vector3(14.2, 0.1, 10.2), "tabua_escura", true)  # forro
	roof(Vector3(c.x, h + 0.1, c.z), 15.5, 11.5, 2.2)
	# Varanda.
	box(Vector3(c.x, 0.015, z1 + 1.2), Vector3(14, 0.03, 2.4), "tabua_escura", false)
	for px in [x0 + 0.2, c.x - 1.0, c.x + 1.0, x1 - 0.2]:
		box(Vector3(px, 1.4, z1 + 2.2), Vector3(0.15, 2.8, 0.15), "madeira")
	box(Vector3(c.x, 2.85, z1 + 1.2), Vector3(14.4, 0.1, 2.8), "telha", false)
	bulb(Vector3(c.x + 0.9, 2.6, z1 + 1.0), 0.8, Color(1.0, 0.7, 0.4), 6.0)  # lâmpada da varanda

	# Sala (sudeste): sofá, cadeira de balanço, TV de tubo desligada.
	box(Vector3(c.x + 5.5, 0.4, c.z + 1.0), Vector3(0.9, 0.8, 2.2), "pano", true, 1, Color(0.5, 0.35, 0.3))
	box(Vector3(c.x + 1.0, 0.45, c.z + 1.2), Vector3(0.7, 0.9, 0.6), "madeira")
	box(Vector3(c.x + 3.0, 0.75, c.z + 4.4), Vector3(0.7, 0.55, 0.5), "metal", true, 1, Color(0.4, 0.4, 0.4))
	# Cozinha (nordeste): mesa, fogão a lenha, armário. Lâmpada pendurada.
	box(Vector3(c.x + 3.0, 0.4, c.z - 3.0), Vector3(1.8, 0.8, 1.0), "madeira")
	box(Vector3(c.x + 6.2, 0.45, c.z - 3.0), Vector3(1.0, 0.9, 2.2), "tijolo")
	box(Vector3(c.x - 1.4, 1.0, c.z - 4.6), Vector3(0.9, 2.0, 0.5), "tabua_escura")
	bulb(Vector3(c.x + 3.0, 2.4, c.z - 3.0), 0.7)
	# Quarto (noroeste): cama, criado-mudo, guarda-roupa (esconderijo).
	box(Vector3(c.x - 4.0, 0.3, c.z - 3.5), Vector3(1.6, 0.6, 2.2), "pano", true, 1, Color(0.6, 0.55, 0.5))
	box(Vector3(c.x - 2.7, 0.3, c.z - 4.5), Vector3(0.5, 0.6, 0.5), "madeira")
	_wardrobe(Vector3(c.x - 6.45, 0, c.z - 1.3))
	# Despensa (sudoeste): prateleiras.
	box(Vector3(c.x - 6.6, 1.0, c.z + 2.5), Vector3(0.6, 2.0, 2.4), "madeira")
	box(Vector3(c.x - 4.0, 0.5, c.z + 4.5), Vector3(1.0, 1.0, 0.6), "madeira")


## Guarda-roupa OCO (antes era uma caixa maciça: por dentro não se via nada, as faces
## internas não são desenhadas). Fundo, laterais, teto e duas portas com uma fresta no meio:
## lá dentro a visão é só por essa fresta. Frente virada para +X.
func _wardrobe(at: Vector3) -> void:
	var n := Node3D.new()
	add_child(n)
	n.position = at
	var D := 0.9   # profundidade (X)
	var W := 1.4   # largura (Z)
	var H := 2.1
	var t := 0.05
	var k := "tabua_escura"
	box(Vector3(-D / 2.0 + t / 2.0, H / 2.0, 0), Vector3(t, H, W), k, true, 1, Color.WHITE, n)       # fundo
	box(Vector3(0, H / 2.0, -W / 2.0 + t / 2.0), Vector3(D, H, t), k, true, 1, Color.WHITE, n)       # laterais
	box(Vector3(0, H / 2.0, W / 2.0 - t / 2.0), Vector3(D, H, t), k, true, 1, Color.WHITE, n)
	box(Vector3(0, H - t / 2.0, 0), Vector3(D, t, W), k, false, 1, Color.WHITE, n)                     # teto
	box(Vector3(0, t / 2.0, 0), Vector3(D, t, W), k, false, 1, Color.WHITE, n)                         # chão
	# Portas: cada uma cobre metade menos 1,5 cm (a fresta do meio).
	var half := W / 2.0 - 0.015
	for sgn in [-1.0, 1.0]:
		box(Vector3(D / 2.0 - t / 2.0, H / 2.0, sgn * (0.015 + half / 2.0)), Vector3(t, H - 0.04, half), k, true, 1, Color(0.85, 0.8, 0.75), n)
		box(Vector3(D / 2.0 + 0.01, 1.05, sgn * 0.08), Vector3(0.03, 0.12, 0.02), "metal", false, 1, Color(0.5, 0.45, 0.3), n)  # puxador
	# Cabides e um casaco velho lá dentro (para ter o que ver no escuro).
	box(Vector3(-0.1, 1.8, 0), Vector3(0.02, 0.02, W - 0.1), "metal", false, 1, Color(0.4, 0.4, 0.4), n)
	box(Vector3(-0.15, 1.35, -0.4), Vector3(0.12, 0.85, 0.45), "pano", false, 1, Color(0.25, 0.22, 0.3), n)
	var hs := HideSpot.make(self, at + Vector3(0.55, 1.0, 0), Vector3(0.3, 1.8, 1.2),
		at + Vector3(-0.05, 0.1, 0), at + Vector3(1.15, 0.1, 0), "Entrar no guarda-roupa")
	hs.eye_height = 1.45
	hs.look_yaw = -PI / 2.0  # olhando para a frente (+X), pela fresta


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
	it.prompt_func = func():
		var missing := []
		if not Game.has_item("chave_caminhonete"): missing.append("chave")
		if not Game.has_item("galao"): missing.append("gasolina")
		if missing.is_empty():
			return "Ligar a caminhonete" if Game.gate_open else "Caminhonete (a porteira está acorrentada)"
		return "Caminhonete (falta: %s)" % ", ".join(missing)
	it.used.connect(func(_p):
		if not (Game.has_item("chave_caminhonete") and Game.has_item("galao")):
			Game.say("Sem a chave e sem gasolina ela não vai a lugar nenhum.")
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
	var avoid := [Rect2(-8, -26, 16, 14), Rect2(24, -10, 12, 10), Rect2(-36, -5, 12, 20),
		Rect2(-34, -42, 16, 12), Rect2(-25, 10, 18, 32), Rect2(-4, -10, 8, 60), Rect2(4, 2, 8, 6),
		Rect2(16, 6, 8, 8), Rect2(0, 40, 9, 10)]
	var count := 0
	var tries := 0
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
		cylinder(Vector3(p.x, h / 2.0, p.y), 0.22, h, "madeira", true, 5)
		var crown := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = rng.randf_range(1.6, 2.6)
		sm.height = sm.radius * 1.6
		sm.radial_segments = 6
		sm.rings = 3
		crown.mesh = sm
		crown.material_override = Tex.mat("liso", Vector2.ONE, Color(0.06, 0.09, 0.04))
		add_child(crown)
		crown.position = Vector3(p.x, h + sm.radius * 0.3, p.y)
		count += 1


# --- itens ---------------------------------------------------------------------------

func _items() -> void:
	# Cada item de missão sorteia uma posição entre as candidatas.
	_item("chave_caminhonete", _pick([Vector3(-2.7, 0.65, -24.5), Vector3(3.0, 0.85, -23.0), Vector3(-6.6, 1.25, -17.5)]),
		Vector3(0.12, 0.03, 0.06), Color(0.8, 0.75, 0.4))
	_item("galao", _pick([Vector3(-33.5, 0.25, 2.0), Vector3(-31.0, 0.3, 12.5), Vector3(-29.0, 0.25, -3.0)]),
		Vector3(0.3, 0.45, 0.2), Color(0.7, 0.15, 0.1))
	_item("alicate", _pick([Vector3(33.0, 0.95, -1.7), Vector3(27.0, 0.2, -7.5), Vector3(8.0, 0.95, 6.1)]),
		Vector3(0.35, 0.04, 0.08), Color(0.5, 0.5, 0.55))
	_item("revolver", Vector3(31.8, 0.95, -1.7), Vector3(0.25, 0.08, 0.06), Color(0.35, 0.35, 0.35))
	# Munição: 3 caixas em 7 lugares possíveis, 1 a 2 balas cada.
	var ammo_spots := [Vector3(29.0, 0.95, -1.6), Vector3(5.5, 0.85, -16.0), Vector3(-30.0, 1.05, -39.5),
		Vector3(-33.0, 0.65, -3.0), Vector3(-30.5, 0.15, 11.5), Vector3(-4.0, 1.05, -15.5), Vector3(18.5, 0.1, 10.0)]
	ammo_spots.shuffle()
	for i in 3:
		var n := rng.randi_range(1, 2)
		_pickup(ammo_spots[i], Vector3(0.12, 0.08, 0.08), Color(0.6, 0.5, 0.2), "Caixa de balas",
			func(): Game.add_ammo(n))


func _pick(options: Array) -> Vector3:
	return options[rng.randi() % options.size()]


func _item(id: String, pos: Vector3, size: Vector3, color: Color) -> void:
	_pickup(pos, size, color, Game.ITEM_NAMES[id], func(): return Game.give_item(id))


func _pickup(pos: Vector3, size: Vector3, color: Color, label: String, on_pick: Callable) -> void:
	# O objeto brilha levemente (emission) para ser achado com a lanterna.
	var it := Interactable.create(self, pos, size + Vector3(0.25, 0.25, 0.25), "Pegar " + label.to_lower())
	box(Vector3.ZERO, size, "liso", false, 1, color, it).material_override = Tex.mat("liso", Vector2.ONE, color, 0.35)
	it.used.connect(func(_p):
		if on_pick.call() == false:  # mãos cheias: o item fica onde está
			return
		Sfx.play("pegar", -6.0)
		it.queue_free())


func _glass_patches() -> void:
	# Cacos de garrafa: pisar faz muito barulho (menos se estiver agachado).
	var spots := [Vector3(-14, 0, 20), Vector3(-20, 0, 33), Vector3(-10, 0, 28), Vector3(0, 0, -13.6),
		Vector3(26, 0, -4), Vector3(-26, 0, 1.5), Vector3(8, 0, 7.5), Vector3(-28, 0, -31)]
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
	nm.filter_baking_aabb = AABB(Vector3(-52, -1, -52), Vector3(104, 8, 104))
	# Lê o sítio E o porão (que é montado pelo CaptivityBuilder, colado na casa).
	nm.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_GROUPS_WITH_CHILDREN
	nm.geometry_source_group_name = &"nav_src"
	add_to_group("nav_src")
	navigation_mesh = nm
	bake_navigation_mesh(false)  # síncrono: trava ~1 s no carregamento, mas é simples
	print("Navmesh: %d polígonos" % nm.get_polygon_count())


func farthest_patrol_point(from: Vector3) -> Vector3:
	var best := patrol_points[0]
	for p in patrol_points:
		if p.distance_to(from) > best.distance_to(from):
			best = p
	return best
