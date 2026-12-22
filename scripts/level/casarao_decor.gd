class_name CasaraoDecor
extends Props
## Rodada visual: o que faltava nos cômodos. Só decoração: nada aqui tem colisão, é interagível
## ou entra no navmesh; tudo fica na parede, no chão (tapete) ou em cima de móvel.
## Ideia (Puppet Combo): cada cômodo tem UM detalhe errado que se lê de longe com a lanterna.

const F2 := Casarao.F2
const H1 := Casarao.H1
const E := 0.085   ## meia espessura das paredes internas + folga
const X := 0.135   ## idem das externas

var casa: Casarao


func build(c: Casarao) -> void:
	casa = c
	rng.seed = c.rng.randi()
	_ground()
	_upper()
	_windows()


## Quadro pendurado: `kind` = textura inteira na frente. `n` = para onde a parede olha.
func _picture(at: Vector3, n: Vector3, kind: String, w: float, h: float, tilt := 0.0) -> Node3D:
	var p := _node(at + n * 0.012, atan2(n.x, n.z))
	p.rotation.z = tilt
	var mi := MeshInstance3D.new()
	mi.mesh = Loft.box_mesh(Vector3(w, h, 0.024), kind, Vector2.ZERO, true)
	mi.material_override = Tex.mat(kind)
	p.add_child(mi)
	return p


## Folha de papel pregada.
func _paper(at: Vector3, n: Vector3, kind: String, w: float, h: float) -> void:
	var p := _picture(at - n * 0.008, n, kind, w, h, rng.randf_range(-0.09, 0.09))
	p.scale.z = 0.25


func _rug(at: Vector3, size: Vector2, yaw := 0.0) -> void:
	decal(at, size, "tapete", Vector3.UP, yaw, Color(0.68, 0.64, 0.6))


func _ground() -> void:
	var y := 0.066
	# SALA: tapete, retratos da família do Bento (os rostos das mulheres foram riscados).
	_rug(Vector3(-8.0, y, -15.4), Vector2(3.6, 2.4))
	_picture(Vector3(-3.0 - E, 1.75, -16.9), Vector3.LEFT, "retrato_1", 0.42, 0.56)
	_picture(Vector3(-3.0 - E, 1.68, -13.3), Vector3.LEFT, "retrato_2", 0.42, 0.56, 0.12)
	_picture(Vector3(-5.6, 1.85, -18.0 + E), Vector3.BACK, "retrato_3", 0.36, 0.48, -0.05)
	_picture(Vector3(-9.35, 1.7, -12.0 - X), Vector3.FORWARD, "retrato_0", 0.36, 0.48)
	# HALL: espelho estilhaçado (no lugar da chapa cinza), passadeira, folhinha riscada.
	_picture(Vector3(-3.0 + E, 1.65, -16.75), Vector3.RIGHT, "espelho", 0.62, 0.93, 0.03)
	_rug(Vector3(0, y, -15.0), Vector2(2.4, 1.6), PI / 2.0)
	_picture(Vector3(3.0 - E, 1.6, -16.7), Vector3.LEFT, "folhinha", 0.34, 0.45, -0.04)
	# JANTAR: a mesa está posta, com a comida apodrecida nos pratos.
	for i in 3:
		var pl := _plate(Vector3(6.3 + i * 1.2, Casarao.DINING_TOP + 0.03, -15.32), i)
		if casa.dining_lid:
			pl.reparent(casa.dining_lid)  # sobe junto quando ele levanta a mesa
	_picture(Vector3(4.6, 1.7, -18.0 + E), Vector3.BACK, "retrato_2", 0.46, 0.60, 0.05)
	_picture(Vector3(5.5, 1.7, -18.0 + E), Vector3.BACK, "retrato_3", 0.46, 0.60, -0.08)
	# CORREDOR: garras arrastadas ao longo da parede, retratos.
	decal(Vector3(-2.0 - 2.4, 1.35, -18.0 - E), Vector2(3.0, 0.75), "garras", Vector3.FORWARD, PI + 0.03)
	_picture(Vector3(4.6, 1.75, -20.0 + E), Vector3.BACK, "retrato_1", 0.36, 0.48, 0.16)
	_picture(Vector3(-6.9, 1.75, -20.0 + E), Vector3.BACK, "retrato_2", 0.36, 0.48, -0.03)
	# ESCRITÓRIO: cartazes de gente sumida pregados na parede, alguns com X.
	for k in 6:
		_paper(Vector3(-12.0 + X, 1.35 + (k % 2) * 0.52, -25.4 + (k / 2) * 0.46 + rng.randf_range(-0.04, 0.04)), Vector3.RIGHT, "sumido_%d" % (1 if k in [0, 2, 3, 5] else 0), 0.31, 0.44)
	_rug(Vector3(-9.0, y, -24.6), Vector2(2.6, 1.75), 0.06)
	# COZINHA: facas penduradas e a mancha embaixo delas; mão na parede.
	_knives(Vector3(5.0, 1.75, -28.0 + X))
	decal(Vector3(3.0 + E, 1.25, -20.9), Vector2(0.34, 0.34), "mao", Vector3.RIGHT, 0.3)
	# BANHEIRO de baixo: mãos escorrendo.
	decal(Vector3(-0.5 + E, 1.2, -25.2), Vector2(0.34, 0.34), "mao", Vector3.RIGHT, 0.2)
	decal(Vector3(-0.5 + E, 1.0, -25.6), Vector2(0.34, 0.34), "mao", Vector3.RIGHT, -0.4)
	# QUARTO DA EMPREGADA e HÓSPEDES.
	_picture(Vector3(17.0 + E, 1.65, -20.0), Vector3.RIGHT, "folhinha", 0.34, 0.45, 0.05)
	_picture(Vector3(-14.0 - E, 1.7, -17.2), Vector3.LEFT, "retrato_0", 0.36, 0.48, 0.2)
	_rug(Vector3(-18.6, y, -19.0), Vector2(2.4, 1.6), PI / 2.0)
	_rug(Vector3(-18.6, y, -24.6), Vector2(3.0, 2.0))
	_picture(Vector3(-14.0 - E, 1.7, -26.6), Vector3.LEFT, "retrato_3", 0.46, 0.60, -0.06)


func _upper() -> void:
	var y := F2 + 0.006
	# CASAL: o retrato do casal com o rosto dela arranhado, em cima da cômoda; tapete.
	_picture(Vector3(-3.0 - E, F2 + 1.65, -21.0), Vector3.LEFT, "retrato_2", 0.62, 0.82, 0.04)
	_rug(Vector3(-7.4, y, -22.0), Vector2(3.3, 2.2), 0.04)
	decal(Vector3(-6.5, F2 + 1.3, -18.0 - E), Vector2(2.2, 0.55), "garras", Vector3.FORWARD, 0.06)
	# CORREDORES de cima: fileira de retratos, passadeira.
	for k in 3:
		_picture(Vector3(1.5 - E, F2 + 1.62, -19.4 + k * 1.0), Vector3.LEFT, "retrato_%d" % [1, 3, 2][k], 0.34, 0.46, [0.03, -0.14, 0.05][k])
	_rug(Vector3(0.5, y, -21.4), Vector2(3.0, 1.2), PI / 2.0)
	# CRIANÇAS: régua de altura riscada na parede; a última marca não é de criança.
	decal(Vector3(5.2, F2 + 1.3, -19.0 - E), Vector2(0.80, 2.4), "altura", Vector3.FORWARD)
	_rug(Vector3(4.0, y, -22.4), Vector2(2.2, 1.5), 0.2)
	# COSTURA: garras na porta de quem tentou sair.
	decal(Vector3(-0.5 - E, F2 + 1.0, -17.1), Vector2(1.2, 0.4), "garras", Vector3.LEFT, -0.15)
	# BANHEIRO de cima.
	decal(Vector3(4.6, F2 + 1.3, -12.0 - X), Vector2(0.34, 0.34), "mao", Vector3.FORWARD, 0.25)
	# DEPÓSITO: quadros da família encostados no chão, virados para a gente.
	var q := _picture(Vector3(7.4, F2 + 0.31, -18.72), Vector3.BACK, "retrato_3", 0.46, 0.60)
	q.rotation.x = -0.22
	# QUARTO DA AVÓ: retratos de quem ela perdeu.
	for k in 3:
		_picture(Vector3(-14.0 - E, F2 + 1.6, -23.9 + k * 0.6), Vector3.LEFT, "retrato_%d" % [0, 1, 2][k], 0.34, 0.46, [0.0, 0.05, -0.1][k])
	_rug(Vector3(-17.4, y, -24.4), Vector2(2.7, 1.8), PI / 2.0)


## Prato fundo de louça com o resto de comida mofada, garfo e faca.
func _plate(at: Vector3, k: int) -> Node3D:
	var n := _node(at, 0.0)
	cyl(n, Vector3(0, 0.008, 0), 0.125, 0.075, 0.016, "liso", Color(0.55, 0.53, 0.46), 12)
	cyl(n, Vector3(0, 0.0165, 0), 0.085, 0.085, 0.002, "liso", Color(0.36, 0.34, 0.28), 12)
	for i in 5:
		_ball_mesh(n, Vector3(sin(i * 2.4 + k) * 0.04, 0.022, cos(i * 2.4 + k) * 0.04), Vector3(0.055, 0.035, 0.05)).material_override = \
			Tex.mat("lama", Vector2.ONE, [Color(1.6, 1.7, 1.0), Color(1.9, 0.8, 0.7), Color(1.2, 1.2, 0.9)][(i + k) % 3])
	for sx in [-0.17, 0.17]:
		box(Vector3(sx, 0.005, 0.0), Vector3(0.014, 0.004, 0.19), "metal", false, 1, Color(1.1, 1.1, 1.1), n)
	return n


## Barra com ganchos: cutelo, facas de tamanhos diferentes e um gancho vazio.
func _knives(at: Vector3) -> void:
	var n := _node(at, 0.0)
	box(Vector3(0, 0, 0.015), Vector3(1.3, 0.05, 0.03), "madeira", false, 1, Color(0.7, 0.6, 0.5), n)
	for k in 5:
		var x := -0.5 + k * 0.25
		_bar(n, Vector3(x, -0.01, 0.03), Vector3(x, -0.04, 0.045), 0.004, _iron_mat())
		if k == 3:
			continue  # falta uma
		var l: float = [0.20, 0.26, 0.17, 0.0, 0.22][k]
		var wd: float = [0.032, 0.040, 0.10, 0.0, 0.028][k]
		box(Vector3(x, -0.095, 0.045), Vector3(0.024, 0.11, 0.018), "madeira", false, 1, Color(0.45, 0.3, 0.22), n)
		box(Vector3(x, -0.15 - l / 2.0, 0.045), Vector3(wd, l, 0.004), "metal", false, 1, Color(1.35, 1.35, 1.35), n)
		box(Vector3(x, -0.15 - l * 0.8, 0.048), Vector3(wd * 0.9, l * 0.35, 0.002), "liso", false, 1, Color(0.2, 0.02, 0.02), n)
	decal(at + Vector3(0.13, -0.45, 0.002), Vector2(0.75, 0.75), "sangue_2", Vector3.BACK, 0.8)


## Cortinas em farrapos nas janelas pregadas, do lado de dentro.
func _windows() -> void:
	var cloth := Tex.mat("mortalha", Vector2.ONE, Color(0.85, 0.72, 0.62))
	for w in casa.windows:
		var c: Vector3 = w[0]
		var n: Vector3 = Vector3(0, 0, -1.0 if c.z > -20.0 else 1.0) if w[1] else Vector3(-signf(c.x), 0, 0)
		var p := _node(c + n * 0.235, atan2(n.x, n.z))
		_bar(p, Vector3(-0.85, 1.34, 0), Vector3(0.85, 1.34, 0), 0.012, _iron_mat())
		for sx in [-1.0, 1.0]:
			var q := QuadMesh.new()
			q.size = Vector2(0.46, rng.randf_range(1.35, 1.7))
			q.subdivide_width = 5
			var m := Loft.add(p, q, cloth, Vector3(sx * 0.60, 1.34 - q.size.y / 2.0, 0.015))
			m.rotation.z = sx * rng.randf_range(0.0, 0.06)
