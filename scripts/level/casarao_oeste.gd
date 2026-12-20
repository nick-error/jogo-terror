class_name CasaraoOeste
extends Props
## Rodada 16: ALA OESTE do casarão (2 andares), colada na parede oeste. Pedido do Nick:
## casa maior, com portas TRANCADAS que abrem com o minijogo do grampo (grampo + chave de
## fenda). Cada grampo quebra depois de abrir uma porta, e só existem 3 grampos na casa,
## em cadeia:
##   gaveta do quarto de hóspedes → BIBLIOTECA (grampo 2) → QUARTO DA AVÓ (grampo 3)
##   → QUARTO DO BEBÊ (um dos 4 números do cofre pintado na parede).
##
##   TÉRREO (x -22..-12, z -28..-16)        2º ANDAR
##   z-28 +-----------------+--+            z-28 +-----------------+--+
##        |   BIBLIOTECA    |C |                 |  QUARTO DA AVÓ  |C |
##        |   (trancada)    |O |                 |   (trancada)    |O |
##   z-22 +-----------------+R |            z-22 +-----------------+R |
##        | QUARTO HÓSPEDES |R |                 | QUARTO DO BEBÊ  |R |
##        |                 |  |                 |   (trancada)    |  |
##   z-16 +-----------------+--+            z-16 +-----------------+--+
##       x-22             -14 -12
##
## O corredor da ala liga na casa por 2 portas em cada andar (parede x -12).

const F2 := Casarao.F2
const H1 := Casarao.H1
const H2 := Casarao.H2
const WX0 := -22.0
const WX1 := -12.0
const WZ0 := -28.0
const WZ1 := -16.0
const AREA := Rect2(-22, -28, 10, 12)
## Portas na parede oeste da casa (z), térreo (corredor, escritório) e 2º andar
## (corredor dos fundos, quarto do casal).
const HOUSE_DOORS_G := [-19.0, -26.5]
const HOUSE_DOORS_U := [-27.0, -22.6]
const GROUND_ROOMS := [
	[Rect2(-14, -28, 2, 12), "piso_sujo"],     # corredor oeste
	[Rect2(-22, -28, 8, 6), "tabua_escura"],   # biblioteca
	[Rect2(-22, -22, 8, 6), "piso_sujo"],      # quarto de hóspedes
]
const UPPER_ROOMS := [
	[Rect2(-14, -28, 2, 12), "piso_sujo"],     # corredor oeste de cima
	[Rect2(-22, -28, 8, 6), "piso_sujo"],      # quarto da avó
	[Rect2(-22, -22, 8, 6), "tabua_escura"],   # quarto do bebê
]
## Marca do cofre que veio da costura (CasaraoAla._code_marks usa esta posição).
const CODE_MARK := [Vector3(-21.86, F2 + 1.55, -20.8), PI / 2.0]

var casa: Casarao
var up2: Node3D
var locked: Array[Door] = []
## Onde o SitioBuilder põe os itens (topo de móveis).
var biblioteca_spot := Vector3.ZERO   ## grampo 2
var biblioteca_ammo := Vector3.ZERO
var avo_spot := Vector3.ZERO          ## grampo 3
var bebe_spot := Vector3.ZERO         ## bandagem


func build(c: Casarao) -> void:
	casa = c
	stashes = c.stashes
	rng.seed = c.rng.randi()
	up2 = Node3D.new()
	add_child(up2)
	up2.position.y = F2
	_floors()
	_walls()
	_doors()
	_roof()
	_furnish()
	_lights()
	_grime()
	for p in [Vector3(-13, 0, -22), Vector3(-18, 0, -25), Vector3(-18, 0, -19),
			Vector3(-13, F2, -22), Vector3(-18, F2, -25), Vector3(-18, F2, -19)]:
		c.patrol_points.append(p)


func _floors() -> void:
	for r in GROUND_ROOMS:
		var rc: Rect2 = r[0]
		var cc := rc.get_center()
		box(Vector3(cc.x, 0.03, cc.y), Vector3(rc.size.x, 0.06, rc.size.y), r[1], false)
	for r in UPPER_ROOMS:
		var rc: Rect2 = r[0]
		var cc := rc.get_center()
		# Laje (piso do 2º andar / forro do térreo), com colisão; forro do 2º andar.
		box(Vector3(cc.x, (H1 + F2) / 2.0, cc.y), Vector3(rc.size.x, F2 - H1, rc.size.y), r[1])
		box(Vector3(cc.x, F2 + H2 + 0.05, cc.y), Vector3(rc.size.x, 0.1, rc.size.y), "tabua_escura", false)


func _hole(center: float, w := 1.0, top := Casarao.DOOR_H) -> Array:
	return [center, w, 0.0, top]


func _walls() -> void:
	var k := "reboco_sujo"
	var pp := "papel_parede"
	var t := 0.25
	var xe := Casarao.X0 - 0.125  # encosta na face de fora da parede oeste da casa
	# Externas (térreo até a laje, e o 2º andar).
	wall_x(WZ0, WX0 - 0.125, xe, F2, k, [], t)
	wall_x(WZ1, WX0 - 0.125, xe, F2, k, [], t)
	wall_z(WX0, WZ0, WZ1, F2, k, [], t)
	wall_x(WZ0, WX0 - 0.125, xe, H2 + 0.1, k, [], t, up2)
	wall_x(WZ1, WX0 - 0.125, xe, H2 + 0.1, k, [], t, up2)
	wall_z(WX0, WZ0, WZ1, H2 + 0.1, k, [], t, up2)
	# Internas: corredor x cômodos, e a divisória entre os dois cômodos.
	wall_z(-14, WZ0, WZ1, H1, pp, [_hole(-25), _hole(-19)], 0.15)
	wall_x(-22, WX0, -14, H1, "papel_parede", [], 0.15)
	wall_z(-14, WZ0, WZ1, H2, pp, [_hole(-25), _hole(-19)], 0.15, up2)
	wall_x(-22, WX0, -14, H2, pp, [], 0.15, up2)
	# Janelas pregadas.
	for wz in [-25.0, -19.0]:
		casa._boarded_window(Vector3(WX0, 1.0, wz), false)
		casa._boarded_window(Vector3(WX0, F2 + 1.0, wz), false)
	casa._boarded_window(Vector3(-18.0, F2 + 1.0, WZ1), true)


func _doors() -> void:
	for wz in HOUSE_DOORS_G:
		casa._door(Vector3(Casarao.X0, 0, wz), false)
	for wz in HOUSE_DOORS_U:
		casa._door(Vector3(Casarao.X0, F2, wz), false)
	casa._door(Vector3(-14.0, 0, -19.0), false)  # hóspedes (aberta)
	for p in [Vector3(-14.0, 0, -25.0), Vector3(-14.0, F2, -25.0), Vector3(-14.0, F2, -19.0)]:
		var d := casa._door(p, false)
		d.locked_by = "Trancada"
		d.pick_lock = true
		d.enemy_key = true  # ele tem as chaves: abre, passa e tranca de novo
		locked.append(d)


func _roof() -> void:
	roof(Vector3((WX0 + WX1) / 2.0 - 0.3, F2 + H2 + 0.15, (WZ0 + WZ1) / 2.0), (WX1 - WX0) + 1.0, (WZ1 - WZ0) + 1.6, 2.4)


# --- móveis ---------------------------------------------------------------------------------

func _furnish() -> void:
	var y := 0.06
	var u := F2
	# BIBLIOTECA: estantes nas paredes, mesa de leitura com castiçal, poltrona coberta,
	# guarda-roupa de arquivos (esconderijo), livros caídos.
	_bookshelf(Vector3(-20.6, y, -27.7), 0.0, 2.4, 2.2, 0.35)
	_bookshelf(Vector3(-17.4, y, -27.7), 0.0, 2.4, 2.2, 0.35)
	_bookshelf(Vector3(-21.7, y, -25.4), PI / 2.0, 2.4, 2.2, 0.35)
	_table(Vector3(-18.6, y, -24.9), 0.0, 1.8, 0.9, 0.78, true)
	_chair(Vector3(-18.6, y, -24.1), PI)
	_chair(Vector3(-17.3, y, -25.8), 0.6, true)
	_candle(Vector3(-19.2, y + 0.78, -25.0))
	_covered_armchair(Vector3(-15.0, y, -27.2), 0.4)
	casa._wardrobe(Vector3(-20.6, y, -22.55), PI / 2.0)
	biblioteca_spot = Vector3(-18.2, y + 0.78, -24.8)
	biblioteca_ammo = Vector3(-17.9, y + 0.78, -25.1)
	for i in 6:
		var b := box(Vector3(-16.5 + rng.randf_range(-1.0, 1.0), y + 0.02, -26.6 + rng.randf_range(-0.6, 0.6)),
			Vector3(0.16, 0.035, 0.23), "liso", false, 1, [Color(0.4, 0.1, 0.08), Color(0.15, 0.2, 0.3), Color(0.35, 0.3, 0.15)][i % 3])
		b.rotation.y = rng.randf() * TAU
	# QUARTO DE HÓSPEDES: duas camas de solteiro, cômoda (o 1º grampo fica numa gaveta),
	# guarda-roupa (esconderijo), cadeira.
	_single_bed(Vector3(-20.95, y, -20.6), PI / 2.0, Color(0.45, 0.4, 0.3))
	_single_bed(Vector3(-20.95, y, -17.4), PI / 2.0, Color(0.3, 0.35, 0.42))
	_dresser(Vector3(-17.0, y, -16.35), PI, 1.2, 0.9, 0.45, 3, Color.WHITE, "comoda_hospedes")
	casa._wardrobe(Vector3(-17.0, y, -21.475), -PI / 2.0)
	_chair(Vector3(-15.0, y, -17.0), -2.2)
	# QUARTO DA AVÓ: cama (esconderijo embaixo), cadeira de balanço, oratório com velas,
	# cômoda com o 3º grampo em cima, espelho coberto.
	casa._bed_hide(Vector3(-19.6, u, -26.75), 1.4, 2.0, 0.0)
	casa._rocking_chair(Vector3(-15.4, u, -23.0), PI * 0.75)
	_small_altar(Vector3(-21.75, u, -23.2), PI / 2.0)
	_dresser(Vector3(-16.4, u, -27.65), 0.0, 1.2, 0.9, 0.45, 3)
	avo_spot = Vector3(-16.7, u + 0.9, -27.6)
	_covered_mirror(Vector3(-21.8, u, -26.5), PI / 2.0)
	# QUARTO DO BEBÊ: berço, cadeira de balanço, baú de brinquedos (esconderijo), ursinho,
	# móbile, e um dos números do cofre pintado na parede (ver CODE_MARK).
	_crib(Vector3(-20.9, u, -17.2), PI / 2.0)
	_chest(self, Vector3(-15.0, u + 0.06, -21.4), 0.0)
	_teddy(Vector3(-19.6, u + 0.06, -20.6), 0.7)
	_teddy(Vector3(-20.9, u + 0.42, -17.0), -1.2)
	_dresser(Vector3(-17.2, u, -16.35), PI, 0.9, 0.8, 0.4, 2)
	bebe_spot = Vector3(-17.2, u + 0.8, -16.4)


## Vela grossa num pires (sem luz: está apagada).
func _candle(at: Vector3) -> void:
	cyl(self, at + Vector3(0, 0.01, 0), 0.07, 0.06, 0.02, "liso", Color(0.6, 0.58, 0.55), 10)
	cyl(self, at + Vector3(0, 0.08, 0), 0.025, 0.025, 0.13, "liso", Color(0.85, 0.8, 0.65), 8)
	box(at + Vector3(0, 0.155, 0), Vector3(0.004, 0.02, 0.004), "liso", false, 1, Color(0.05, 0.05, 0.05))


## Oratório de parede: caixinha de madeira com portinhas abertas, santinho e velas.
func _small_altar(at: Vector3, yaw: float) -> void:
	var n := _node(at, yaw)
	box(Vector3(0, 0.45, 0.15), Vector3(0.7, 0.9, 0.3), "madeira", false, 1, Color(0.6, 0.45, 0.35), n)  # mesinha
	_solid(n, Vector3(0, 0.45, 0.15), Vector3(0.7, 0.9, 0.3))
	box(Vector3(0, 1.25, 0.1), Vector3(0.45, 0.6, 0.2), "madeira", false, 1, Color(0.45, 0.3, 0.2), n)
	box(Vector3(0, 1.25, 0.2), Vector3(0.37, 0.5, 0.005), "liso", false, 1, Color(0.18, 0.08, 0.06), n)  # fundo escuro
	for sx in [-1.0, 1.0]:
		var dr := box(Vector3(sx * 0.3, 1.25, 0.27), Vector3(0.2, 0.5, 0.02), "madeira", false, 1, Color(0.45, 0.3, 0.2), n)
		dr.rotation.y = sx * 0.9
	# Santinho (corpo de manto, cabeça) e velas derretidas.
	cyl(n, Vector3(0, 1.17, 0.12), 0.04, 0.07, 0.24, "liso", Color(0.35, 0.4, 0.6), 8)
	_ball_mesh(n, Vector3(0, 1.32, 0.12), Vector3(0.06, 0.07, 0.06)).material_override = Tex.mat("liso", Vector2.ONE, Color(0.8, 0.7, 0.6))
	for k in 3:
		cyl(n, Vector3(-0.2 + k * 0.2, 0.95, 0.22), 0.02, 0.025, 0.08 + k * 0.03, "liso", Color(0.85, 0.82, 0.7), 8)
	# Terço pendurado.
	for k in 8:
		_ball_mesh(n, Vector3(-0.1 + k * 0.028, 0.85 - absf(k - 3.5) * -0.012 - 0.05, 0.31), Vector3(0.015, 0.015, 0.015)).material_override = Tex.mat("liso", Vector2.ONE, Color(0.25, 0.18, 0.12))


## Berço de madeira com grades, colchãozinho e um lençol manchado.
func _crib(at: Vector3, yaw: float) -> void:
	var n := _node(at, yaw)
	var w := 0.7
	var l := 1.25
	var h := 0.95
	var wood := Color(0.85, 0.75, 0.6)
	var mat := Tex.mat("madeira", Vector2.ONE, wood)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			box(Vector3(sx * w / 2.0, h / 2.0, sz * l / 2.0), Vector3(0.05, h, 0.05), "madeira", false, 1, wood, n)
	for sx in [-1.0, 1.0]:  # corrimões compridos
		box(Vector3(sx * w / 2.0, h - 0.03, 0), Vector3(0.04, 0.04, l), "madeira", false, 1, wood, n)
		box(Vector3(sx * w / 2.0, 0.35, 0), Vector3(0.04, 0.04, l), "madeira", false, 1, wood, n)
		for i in 9:
			_bar(n, Vector3(sx * w / 2.0, 0.35, -l / 2.0 + 0.12 + i * 0.125), Vector3(sx * w / 2.0, h - 0.03, -l / 2.0 + 0.12 + i * 0.125), 0.012, mat)
	for sz in [-1.0, 1.0]:  # cabeceiras
		box(Vector3(0, 0.62, sz * l / 2.0), Vector3(w, 0.6, 0.03), "madeira", false, 1, wood, n)
	box(Vector3(0, 0.38, 0), Vector3(w - 0.05, 0.08, l - 0.05), "pano", false, 1, Color(0.7, 0.68, 0.6), n)
	box(Vector3(0.05, 0.425, 0.15), Vector3(0.35, 0.005, 0.3), "liso", false, 1, Color(0.3, 0.05, 0.04), n)
	_solid(n, Vector3(0, h / 2.0, 0), Vector3(w, h, l))
	# Móbile pendurado em cima.
	_bar(n, Vector3(0, 2.7, 0), Vector3(0, 1.75, 0), 0.006, _iron_mat(Color(0.4, 0.4, 0.4)))
	for k in 4:
		var a := k * TAU / 4.0
		var p := Vector3(cos(a) * 0.22, 1.6, sin(a) * 0.22)
		_bar(n, Vector3(0, 1.75, 0), p + Vector3(0, 0.08, 0), 0.004, _iron_mat(Color(0.4, 0.4, 0.4)))
		_ball_mesh(n, p, Vector3(0.07, 0.07, 0.07)).material_override = Tex.mat("liso", Vector2.ONE, [Color(0.6, 0.3, 0.3), Color(0.3, 0.4, 0.6), Color(0.6, 0.6, 0.3), Color(0.4, 0.55, 0.4)][k])


## Ursinho de pelúcia sentado (sujo, um olho só).
func _teddy(at: Vector3, yaw: float) -> void:
	var n := _node(at, yaw)
	var fur := Tex.mat("pano", Vector2.ONE, Color(0.45, 0.32, 0.2))
	_ball_mesh(n, Vector3(0, 0.1, 0), Vector3(0.18, 0.2, 0.15)).material_override = fur
	_ball_mesh(n, Vector3(0, 0.25, 0.01), Vector3(0.14, 0.13, 0.13)).material_override = fur
	for sx in [-1.0, 1.0]:
		_ball_mesh(n, Vector3(sx * 0.055, 0.315, 0.0), Vector3(0.05, 0.05, 0.03)).material_override = fur  # orelhas
		_ball_mesh(n, Vector3(sx * 0.1, 0.12, 0.03), Vector3(0.06, 0.1, 0.06)).material_override = fur    # braços
		_ball_mesh(n, Vector3(sx * 0.06, 0.03, 0.09), Vector3(0.07, 0.06, 0.1)).material_override = fur   # pernas
	_ball_mesh(n, Vector3(0, 0.235, 0.07), Vector3(0.05, 0.04, 0.03)).material_override = Tex.mat("pano", Vector2.ONE, Color(0.7, 0.6, 0.45))
	box(Vector3(-0.03, 0.27, 0.067), Vector3(0.018, 0.018, 0.01), "liso", false, 1, Color(0.02, 0.02, 0.02), n)


# --- luz e sujeira ---------------------------------------------------------------------------

func _lights() -> void:
	casa.hanging_bulb(Vector3(-13.0, H1 - 0.05, -22.0), 0.3, 0.3)
	casa.hanging_bulb(Vector3(-13.0, F2 + H2 - 0.05, -21.0), 0.3, 0.3)
	casa.hanging_bulb(Vector3(-18.0, H1 - 0.05, -25.0), 0.4, 0.5)


func _grime() -> void:
	var floors := GROUND_ROOMS.map(func(r): return [r[0], 0.065]) + UPPER_ROOMS.map(func(r): return [r[0], F2 + 0.005])
	for f in floors:
		var rc: Rect2 = f[0]
		var yy: float = f[1]
		for _i in int(rc.get_area() / 10.0) + 1:
			var p := Vector2(rng.randf_range(rc.position.x + 0.4, rc.end.x - 0.4), rng.randf_range(rc.position.y + 0.4, rc.end.y - 0.4))
			var col := Color(0.16, 0.02, 0.02) if rng.randf() < 0.3 else Color(0.05, 0.04, 0.03)
			var m := box(Vector3(p.x, yy, p.y), Vector3(rng.randf_range(0.3, 1.0), 0.005, rng.randf_range(0.2, 0.7)), "liso", false, 1, col)
			m.rotation.y = rng.randf() * PI
