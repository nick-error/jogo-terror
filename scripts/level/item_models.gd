class_name ItemModels
extends RefCounted
## Modelos dos itens que se pegam (no lugar das caixinhas coloridas de antes).
## Cada item é montado com várias peças pequenas para ter forma reconhecível de longe:
## revólver com tambor e cabo de madeira, caixa de balas aberta com os cartuchos em pé,
## chave antiga com argola e dentes, pé de cabra com a ponta curva, etc.
##
## `build(id, parent)` monta o item com a base em y = 0 (deitado, como fica num móvel)
## e devolve o tamanho aproximado (para o Interactable). Os materiais têm um leve
## brilho próprio (emission) para o item ser achado com a lanterna.

const GLOW := 0.3


## Itens pequenos ficam maiores que o real: na resolução baixa do jogo (PS1) uma chave
## de 12 cm virava 2 pixels. Esse exagero é comum nos jogos da época.
static func scale_of(id: String) -> float:
	match id:
		"chave_porta", "chave_caminhonete", "chave_ferrugem", "chave_fenda", "grampo", "chave_pequena", "chave_armario": return 1.7
		"tesoura": return 1.4
		"linha": return 1.6
		"fusivel": return 1.6
		"valvula": return 1.6
		"municao": return 1.5
		"revolver": return 1.3
	return 1.0


static func size_of(id: String) -> Vector3:
	return _raw_size(id) * scale_of(id)


static func _raw_size(id: String) -> Vector3:
	match id:
		"revolver": return Vector3(0.3, 0.06, 0.16)
		"municao": return Vector3(0.14, 0.1, 0.09)
		"chave_porta": return Vector3(0.16, 0.02, 0.06)
		"chave_caminhonete": return Vector3(0.12, 0.02, 0.05)
		"chave_ferrugem": return Vector3(0.12, 0.02, 0.05)
		"pe_de_cabra": return Vector3(0.75, 0.06, 0.1)
		"galao": return Vector3(0.32, 0.42, 0.18)
		"alicate": return Vector3(0.45, 0.04, 0.14)
		"chave_fenda": return Vector3(0.18, 0.03, 0.03)
		"grampo": return Vector3(0.07, 0.01, 0.02)
		"corda": return Vector3(0.3, 0.08, 0.3)
		"arame": return Vector3(0.4, 0.02, 0.22)
		"linha": return Vector3(0.05, 0.06, 0.05)
		"chave_armario": return Vector3(0.08, 0.01, 0.03)
		"carne": return Vector3(0.22, 0.08, 0.14)
		"bandagem": return Vector3(0.1, 0.08, 0.1)
		"tesoura": return Vector3(0.2, 0.02, 0.08)
		"chave_pequena": return Vector3(0.06, 0.01, 0.025)
		"fusivel": return Vector3(0.09, 0.035, 0.035)
		"valvula": return Vector3(0.1, 0.04, 0.04)
	return Vector3(0.15, 0.08, 0.1)


static func build(id: String, into: Node3D) -> void:
	var parent := Node3D.new()
	into.add_child(parent)
	parent.scale = Vector3.ONE * scale_of(id)
	match id:
		"revolver":
			# Deitado de lado em cima do móvel.
			var g := revolver(parent)
			g.rotation = Vector3(0, PI / 2.0, PI / 2.0)
			g.position.y = 0.022
		"municao": _ammo_box(parent)
		"chave_porta": _old_key(parent, Color(0.5, 0.42, 0.25), 1.15)
		"chave_ferrugem": _old_key(parent, Color(0.45, 0.25, 0.12), 0.9)
		"chave_caminhonete": _car_key(parent)
		"pe_de_cabra": _crowbar(parent)
		"galao": _jerrycan(parent)
		"alicate": _bolt_cutter(parent)
		"chave_fenda": _screwdriver(parent)
		"grampo": _bar(parent, Vector3(-0.035, 0.004, 0), Vector3(0.035, 0.004, 0), 0.002, Color(0.15, 0.15, 0.17))
		"corda": _rope(parent)
		"arame": _hanger(parent)
		"linha": _spool(parent)
		"chave_armario": _old_key(parent, Color(0.3, 0.3, 0.32), 0.7)
		"carne": _meat(parent)
		"bandagem": _bandage(parent)
		"tesoura": _scissors(parent)
		"chave_pequena": _old_key(parent, Color(0.75, 0.62, 0.25), 0.5)
		"fusivel": _fuse(parent)
		"valvula": _valve(parent)
		_: _box(parent, Vector3(0, 0.04, 0), Vector3(0.15, 0.08, 0.1), Color(0.5, 0.5, 0.5))


## Estrelinha piscando em cima do item (no mundo; não na mão nem no inventário).
## `size` = tamanho do item (para a estrela ficar logo acima e proporcional).
static var _spark_mat: ShaderMaterial

static func sparkle(parent: Node3D, size: Vector3) -> MeshInstance3D:
	if _spark_mat == null:
		_spark_mat = ShaderMaterial.new()
		_spark_mat.shader = load("res://shaders/brilho_item.gdshader")
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	var s := clampf(maxf(size.x, size.z) * 0.9, 0.18, 0.4)
	q.size = Vector2(s, s)
	mi.mesh = q
	mi.material_override = _spark_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.add_to_group("brilho_item")
	parent.add_child(mi)
	mi.position = Vector3(0, size.y + 0.04, 0)
	return mi


# --- peças ---------------------------------------------------------------------------------

static func _mat(col: Color, kind := "liso", glow := GLOW) -> Material:
	return Tex.mat(kind, Vector2.ONE, col, glow)


static func _box(parent: Node3D, pos: Vector3, size: Vector3, col: Color, kind := "liso") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := Loft.box_mesh(size, kind)
	mi.mesh = bm
	mi.material_override = _mat(col, kind)
	parent.add_child(mi)
	mi.position = pos
	return mi


## Cilindro de `a` até `b`.
static func _bar(parent: Node3D, a: Vector3, b: Vector3, r: float, col: Color, kind := "liso", sides := 8, r_b := -1.0) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r if r_b < 0.0 else r_b
	cm.height = a.distance_to(b)
	cm.radial_segments = sides
	cm.rings = 1
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	mi.material_override = _mat(col, kind)
	parent.add_child(mi)
	mi.position = (a + b) / 2.0
	var dir := (b - a).normalized()
	if absf(dir.dot(Vector3.UP)) < 0.999:
		mi.basis = Basis(Quaternion(Vector3.UP, dir))
	elif dir.y < 0.0:
		mi.basis = Basis(Vector3.RIGHT, PI)
	return mi


static func _ring(parent: Node3D, pos: Vector3, r_in: float, r_out: float, col: Color, axis_up := true) -> MeshInstance3D:
	var tm := TorusMesh.new()
	tm.inner_radius = r_in
	tm.outer_radius = r_out
	tm.rings = 10
	tm.ring_segments = 5
	var mi := MeshInstance3D.new()
	mi.mesh = tm
	mi.material_override = _mat(col, "metal")
	parent.add_child(mi)
	mi.position = pos
	if not axis_up:
		mi.rotation.x = PI / 2.0
	return mi


# --- itens ---------------------------------------------------------------------------------

## Revólver em pé (cano para -Z, cabo para baixo). Usado também na mão do jogador.
## Origem no meio do tambor.
static func revolver(parent: Node3D) -> Node3D:
	var g := Node3D.new()
	parent.add_child(g)
	var steel := Color(0.32, 0.33, 0.35)
	var dark := Color(0.14, 0.14, 0.15)
	var wood := Color(0.42, 0.24, 0.12)
	# Cano redondo com a costela de mira por cima e a massa de mira na ponta.
	_bar(g, Vector3(0, 0.012, -0.03), Vector3(0, 0.012, -0.2), 0.011, steel, "metal")
	_box(g, Vector3(0, 0.026, -0.115), Vector3(0.008, 0.008, 0.17), steel, "metal")
	_box(g, Vector3(0, 0.034, -0.195), Vector3(0.004, 0.01, 0.01), dark)
	# Haste do extrator embaixo do cano.
	_bar(g, Vector3(0, -0.006, -0.035), Vector3(0, -0.006, -0.15), 0.005, steel, "metal")
	# Tambor (cilindro com 6 câmaras marcadas na frente).
	_bar(g, Vector3(0, 0, -0.03), Vector3(0, 0, 0.03), 0.026, steel, "metal", 12)
	for k in 6:
		var a := k * TAU / 6.0
		_bar(g, Vector3(cos(a) * 0.016, sin(a) * 0.016, -0.031), Vector3(cos(a) * 0.016, sin(a) * 0.016, -0.033), 0.006, dark, "liso", 6)
	# Armação: corpo atrás do tambor, cão (martelo) e o arco do gatilho.
	_box(g, Vector3(0, 0.002, 0.05), Vector3(0.026, 0.05, 0.03), steel, "metal")
	var hammer := _box(g, Vector3(0, 0.032, 0.066), Vector3(0.008, 0.022, 0.012), dark)
	hammer.rotation.x = -0.5
	_ring(g, Vector3(0, -0.04, 0.02), 0.014, 0.019, steel, false).rotation = Vector3(0, PI / 2.0, 0)
	_box(g, Vector3(0, -0.033, 0.024), Vector3(0.005, 0.02, 0.005), dark)  # gatilho
	# Cabo de madeira inclinado para trás, com a base de metal.
	var grip := _box(g, Vector3(0, -0.055, 0.085), Vector3(0.03, 0.1, 0.034), wood, "madeira")
	grip.rotation.x = 0.35
	var cap := _box(g, Vector3(0, -0.103, 0.104), Vector3(0.031, 0.01, 0.036), steel, "metal")
	cap.rotation.x = 0.35
	return g


## Caixa de papelão aberta com cartuchos em pé (latão com ponta de chumbo).
static func _ammo_box(parent: Node3D) -> void:
	var card := Color(0.55, 0.38, 0.2)
	var w := 0.13
	var d := 0.08
	var h := 0.045
	_box(parent, Vector3(0, 0.004, 0), Vector3(w, 0.008, d), card)
	for sz in [-1.0, 1.0]:
		_box(parent, Vector3(0, h / 2.0, sz * d / 2.0), Vector3(w, h, 0.004), card)
	for sx in [-1.0, 1.0]:
		_box(parent, Vector3(sx * w / 2.0, h / 2.0, 0), Vector3(0.004, h, d), card)
	# Tampa aberta para trás, com a faixa vermelha da marca.
	var lid := _box(parent, Vector3(0, h + 0.02, -d / 2.0 - 0.012), Vector3(w, 0.05, 0.004), card)
	lid.rotation.x = -0.45
	_box(parent, Vector3(0, h + 0.022, -d / 2.0 - 0.01), Vector3(w * 0.8, 0.014, 0.005), Color(0.6, 0.1, 0.08))
	# Cartuchos: 3 fileiras de 5, alguns faltando (já usaram).
	var brass := Color(0.78, 0.62, 0.25)
	var lead := Color(0.45, 0.45, 0.48)
	for row in 3:
		for col in 5:
			if (row == 0 and col == 4) or (row == 2 and col == 0):
				continue
			var p := Vector3(-0.045 + col * 0.0225, 0.008, -0.022 + row * 0.022)
			_bar(parent, p, p + Vector3(0, 0.05, 0), 0.0075, brass, "metal", 6)
			_bar(parent, p + Vector3(0, 0.05, 0), p + Vector3(0, 0.064, 0), 0.003, lead, "metal", 6, 0.0075)
	# Um cartucho deitado do lado de fora.
	_bar(parent, Vector3(0.08, 0.008, 0.02), Vector3(0.13, 0.008, 0.03), 0.0075, brass, "metal", 6)


## Chave antiga de ferro: argola, haste comprida e o "pente" na ponta.
static func _old_key(parent: Node3D, col: Color, s: float) -> void:
	_ring(parent, Vector3(-0.055 * s, 0.006, 0), 0.012 * s, 0.022 * s, col)
	_bar(parent, Vector3(-0.034 * s, 0.006, 0), Vector3(0.07 * s, 0.006, 0), 0.0045 * s, col, "metal")
	_box(parent, Vector3(0.058 * s, 0.006, 0.012 * s), Vector3(0.012 * s, 0.006, 0.022 * s), col, "metal")
	_box(parent, Vector3(0.042 * s, 0.006, 0.009 * s), Vector3(0.008 * s, 0.006, 0.016 * s), col, "metal")


## Chave de carro dos anos 90: cabeça de plástico preto, lâmina e um chaveiro.
static func _car_key(parent: Node3D) -> void:
	_box(parent, Vector3(-0.03, 0.007, 0), Vector3(0.035, 0.014, 0.03), Color(0.08, 0.08, 0.08))
	_box(parent, Vector3(0.015, 0.004, 0), Vector3(0.055, 0.004, 0.012), Color(0.7, 0.7, 0.72), "metal")
	_ring(parent, Vector3(-0.058, 0.004, 0), 0.008, 0.013, Color(0.6, 0.6, 0.6))
	# Chaveiro de couro com a marca gasta.
	_box(parent, Vector3(-0.085, 0.004, 0.005), Vector3(0.035, 0.006, 0.022), Color(0.35, 0.18, 0.08))


## Pé de cabra: barra sextavada vermelha descascada, ponta reta e a curva com a unha.
static func _crowbar(parent: Node3D) -> void:
	var red := Color(0.55, 0.1, 0.08)
	var y := 0.015
	_bar(parent, Vector3(-0.3, y, 0), Vector3(0.28, y, 0), 0.013, red, "metal", 6)
	_box(parent, Vector3(-0.32, y - 0.004, 0), Vector3(0.05, 0.01, 0.03), Color(0.4, 0.4, 0.42), "metal")  # ponta chata
	# Curva: 3 segmentos dobrando e terminando na unha aberta.
	var pts := [Vector3(0.28, y, 0), Vector3(0.33, y, 0.015), Vector3(0.36, y, 0.05), Vector3(0.36, y, 0.09)]
	for i in 3:
		_bar(parent, pts[i], pts[i + 1], 0.013, red, "metal", 6)
	_box(parent, Vector3(0.36, y, 0.1), Vector3(0.022, 0.012, 0.02), Color(0.4, 0.4, 0.42), "metal")


## Galão de gasolina vermelho: corpo achatado, alça tripla e o bico.
static func _jerrycan(parent: Node3D) -> void:
	var red := Color(0.62, 0.1, 0.07)
	_box(parent, Vector3(0, 0.17, 0), Vector3(0.3, 0.34, 0.16), red)
	_box(parent, Vector3(0, 0.17, 0.081), Vector3(0.22, 0.24, 0.004), Color(0.5, 0.08, 0.05))  # "X" estampado
	for x in [-0.08, 0.0, 0.08]:
		_bar(parent, Vector3(x, 0.34, -0.03), Vector3(x, 0.4, -0.03), 0.01, red)
	_bar(parent, Vector3(-0.1, 0.4, -0.03), Vector3(0.1, 0.4, -0.03), 0.012, red)
	_bar(parent, Vector3(0.11, 0.34, 0.03), Vector3(0.14, 0.4, 0.03), 0.02, Color(0.15, 0.15, 0.15))  # bico


## Alicate de corte (corta-vergalhão): dois cabos compridos com borracha e mandíbula curta.
static func _bolt_cutter(parent: Node3D) -> void:
	var steel := Color(0.4, 0.4, 0.42)
	var grip := Color(0.75, 0.2, 0.12)
	for sz in [-1.0, 1.0]:
		_bar(parent, Vector3(-0.2, 0.015, sz * 0.05), Vector3(0.1, 0.015, sz * 0.012), 0.009, steel, "metal", 6)
		_bar(parent, Vector3(-0.22, 0.015, sz * 0.055), Vector3(-0.1, 0.015, sz * 0.035), 0.013, grip, "liso", 6)
		var jaw := _box(parent, Vector3(0.14, 0.015, sz * 0.008), Vector3(0.08, 0.02, 0.014), steel, "metal")
		jaw.rotation.y = sz * 0.15
	_bar(parent, Vector3(0.1, 0.0, 0), Vector3(0.1, 0.03, 0), 0.012, Color(0.2, 0.2, 0.2), "metal", 6)  # pino


static func _screwdriver(parent: Node3D) -> void:
	# Cabo âmbar com pescoço e virola (escuro de propósito: na mão ele fica colado na lanterna).
	var amber := Color(0.36, 0.20, 0.035)
	_bar(parent, Vector3(-0.08, 0.014, 0), Vector3(-0.034, 0.014, 0), 0.013, amber, "liso", 6)
	_bar(parent, Vector3(-0.034, 0.014, 0), Vector3(-0.022, 0.014, 0), 0.008, amber.darkened(0.4), "liso", 6)
	_bar(parent, Vector3(-0.022, 0.014, 0), Vector3(-0.012, 0.014, 0), 0.011, amber, "liso", 6)
	_bar(parent, Vector3(-0.012, 0.014, 0), Vector3(-0.004, 0.014, 0), 0.006, Color(0.3, 0.3, 0.3), "metal", 6)
	_bar(parent, Vector3(-0.004, 0.014, 0), Vector3(0.072, 0.014, 0), 0.0035, Color(0.45, 0.45, 0.45), "metal", 6)
	_box(parent, Vector3(0.076, 0.014, 0), Vector3(0.01, 0.003, 0.009), Color(0.45, 0.45, 0.45), "metal")


## Corda enrolada: três voltas grossas umas sobre as outras.
static func _rope(parent: Node3D) -> void:
	for k in 3:
		var tm := TorusMesh.new()
		tm.inner_radius = 0.09 + k * 0.012
		tm.outer_radius = 0.12 + k * 0.012
		tm.rings = 12
		tm.ring_segments = 5
		var mi := MeshInstance3D.new()
		mi.mesh = tm
		mi.material_override = _mat(Color(0.6, 0.5, 0.32), "palha")
		parent.add_child(mi)
		mi.position = Vector3(0.01 * k, 0.015 + k * 0.022, 0)
		mi.rotation.z = (k - 1) * 0.08


## Cabide de arame: triângulo com o gancho em cima (deitado).
static func _hanger(parent: Node3D) -> void:
	var c := Color(0.62, 0.62, 0.6)
	var y := 0.005
	var l := Vector3(-0.2, y, 0.08)
	var r := Vector3(0.2, y, 0.08)
	var top := Vector3(0, y, -0.05)
	_bar(parent, l, r, 0.003, c, "metal", 5)
	_bar(parent, l, top, 0.003, c, "metal", 5)
	_bar(parent, r, top, 0.003, c, "metal", 5)
	_bar(parent, top, Vector3(0, y, -0.1), 0.003, c, "metal", 5)
	_bar(parent, Vector3(0, y, -0.1), Vector3(0.03, y, -0.13), 0.003, c, "metal", 5)
	_bar(parent, Vector3(0.03, y, -0.13), Vector3(0.0, y, -0.15), 0.003, c, "metal", 5)


## Tesoura de costura: duas lâminas abertas em X e as argolas pretas.
## Carretel de linha de costura: madeira nas pontas, linha grossa enrolada e uma ponta
## solta caindo de lado.
static func _spool(parent: Node3D) -> void:
	var wood := Color(0.55, 0.38, 0.2)
	_bar(parent, Vector3(0, 0.0, 0), Vector3(0, 0.006, 0), 0.025, wood, "madeira", 10)
	_bar(parent, Vector3(0, 0.054, 0), Vector3(0, 0.06, 0), 0.025, wood, "madeira", 10)
	_bar(parent, Vector3(0, 0.006, 0), Vector3(0, 0.054, 0), 0.02, Color(0.75, 0.72, 0.62), "pano", 10)
	_bar(parent, Vector3(0.02, 0.04, 0), Vector3(0.05, 0.0, 0.01), 0.0015, Color(0.75, 0.72, 0.62), "liso", 4)


## Pedaço de carne crua com osso aparecendo (para o cachorro).
static func _meat(parent: Node3D) -> void:
	var m := _box(parent, Vector3(0, 0.04, 0), Vector3(0.18, 0.07, 0.12), Color(0.5, 0.08, 0.07))
	m.rotation.y = 0.2
	_box(parent, Vector3(0.01, 0.075, 0.0), Vector3(0.14, 0.012, 0.09), Color(0.75, 0.6, 0.5))  # gordura
	_bar(parent, Vector3(-0.12, 0.04, 0.02), Vector3(0.06, 0.04, -0.01), 0.012, Color(0.85, 0.82, 0.72))  # osso
	_ring(parent, Vector3(-0.125, 0.04, 0.02), 0.008, 0.02, Color(0.85, 0.82, 0.72), false)


static func _scissors(parent: Node3D) -> void:
	var steel := Color(0.7, 0.7, 0.72)
	for sgn in [-1.0, 1.0]:
		var blade := _box(parent, Vector3(0.04, 0.005, sgn * 0.008), Vector3(0.12, 0.004, 0.012), steel, "metal")
		blade.rotation.y = sgn * 0.18
		var ring := _ring(parent, Vector3(-0.055, 0.006, sgn * 0.022), 0.01, 0.017, Color(0.08, 0.08, 0.08))
		ring.scale = Vector3(1.0, 1.0, 1.3)
	_bar(parent, Vector3(0, 0.0, 0), Vector3(0, 0.012, 0), 0.004, Color(0.5, 0.5, 0.5), "metal", 6)


## Rolo de atadura branca, meio encardido, com a ponta solta e um esparadrapo.
static func _bandage(parent: Node3D) -> void:
	var white := Color(0.86, 0.84, 0.78)
	var roll := _bar(parent, Vector3(0, 0.0, 0), Vector3(0, 0.075, 0), 0.04, white, "pano", 12)
	roll.name = "rolo"
	_bar(parent, Vector3(0, -0.001, 0), Vector3(0, 0.076, 0), 0.012, Color(0.55, 0.5, 0.42), "liso", 8)  # miolo
	_box(parent, Vector3(0.055, 0.003, 0.02), Vector3(0.08, 0.004, 0.06), white.darkened(0.08), "pano")  # ponta solta
	_box(parent, Vector3(-0.02, 0.04, 0.041), Vector3(0.03, 0.05, 0.004), Color(0.7, 0.55, 0.4))         # esparadrapo
	_box(parent, Vector3(0.03, 0.06, 0.035), Vector3(0.02, 0.015, 0.006), Color(0.5, 0.08, 0.06))        # manchinha


## Fusível de rolha antigo (rodada 19): corpo de porcelana branca, deitado, com as duas
## pontas de latão e a janelinha de mica no meio.
static func _fuse(parent: Node3D) -> void:
	var y := 0.0175
	_bar(parent, Vector3(-0.03, y, 0), Vector3(0.03, y, 0), 0.0175, Color(0.9, 0.88, 0.8), "liso", 10)
	for sx in [-1.0, 1.0]:
		_bar(parent, Vector3(sx * 0.03, y, 0), Vector3(sx * 0.045, y, 0), 0.012, Color(0.75, 0.6, 0.3), "metal", 10)
	_box(parent, Vector3(0, y + 0.016, 0), Vector3(0.02, 0.004, 0.014), Color(0.35, 0.3, 0.25))


## Válvula de rádio antigo deitada: bulbo de vidro escuro com o miolo de metal e a base
## de baquelite com os pinos.
static func _valve(parent: Node3D) -> void:
	var y := 0.018
	_bar(parent, Vector3(-0.02, y, 0), Vector3(0.04, y, 0), 0.016, Color(0.35, 0.4, 0.38), "liso", 10)
	_bar(parent, Vector3(0.04, y, 0), Vector3(0.05, y, 0), 0.01, Color(0.35, 0.4, 0.38), "liso", 8)
	_bar(parent, Vector3(-0.005, y, 0), Vector3(0.03, y, 0), 0.008, Color(0.6, 0.6, 0.62), "metal", 6)
	_bar(parent, Vector3(-0.045, y, 0), Vector3(-0.02, y, 0), 0.017, Color(0.12, 0.1, 0.08), "liso", 10)
	for k in 4:
		var a := k * TAU / 4.0
		_bar(parent, Vector3(-0.045, y + sin(a) * 0.008, cos(a) * 0.008), Vector3(-0.055, y + sin(a) * 0.008, cos(a) * 0.008), 0.0015, Color(0.7, 0.6, 0.3), "metal", 4)
