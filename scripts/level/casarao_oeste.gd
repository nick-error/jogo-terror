class_name CasaraoOeste
extends Props
## Rodada 16: ALA OESTE do casarão (2 andares), colada na parede oeste. Pedido do Nick:
## casa maior, com portas TRANCADAS que abrem com o minijogo do grampo (grampo + chave de
## fenda). Cada grampo quebra depois de abrir uma porta, e só existem 3 grampos na casa:
## o 1º numa gaveta do quarto de hóspedes; o 2º e o 3º aparecem dentro dos DOIS PRIMEIROS
## cômodos que o jogador abrir, em qualquer ordem (rodada 17: antes era uma ordem fixa, e
## abrir o quarto do bebê primeiro deixava os outros dois sem grampo).
## O quarto do bebê tem um dos 4 números do cofre e o susto da caixinha de música.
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
var avo: Avo
## Cadeira da avó virada para o meio do quarto: quem entra pela porta passa na frente dela.
const AVO_YAW := -2.3
var locked: Array[Door] = []
## Onde o SitioBuilder põe os itens (topo de móveis).
var biblioteca_spot := Vector3.ZERO   ## grampo 2
var biblioteca_ammo := Vector3.ZERO
var avo_spot := Vector3.ZERO          ## grampo 3
var bebe_spot := Vector3.ZERO         ## grampo, se for um dos 2 primeiros abertos
var opened_count := 0
## Um cômodo trancado foi aberto no grampo: `spot` = onde cabe o próximo grampo (o
## SitioBuilder põe um grampo ali se ainda for um dos 2 primeiros).
signal lock_opened(spot: Vector3, first_ones: bool)
const BABY := Rect2(-22, -22, 8, 6)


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
	_baby_room()
	var spots := [biblioteca_spot, avo_spot, bebe_spot]
	for i in locked.size():
		var d := locked[i]
		var spot: Vector3 = spots[i]
		d.picked_open.connect(func():
			opened_count += 1
			lock_opened.emit(spot, opened_count <= 2))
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
	# Rodada 23: dois vãos para a passagem secreta (atrás da estante da biblioteca e do
	# painel do quarto de hóspedes). Ver CasaraoSegredos.
	wall_z(WX0, WZ0, WZ1, F2, k, [[CasaraoSegredos.LIB_GAP_Z, 1.0, 0.0, Casarao.DOOR_H],
		[CasaraoSegredos.GUEST_GAP_Z, 0.9, 0.0, Casarao.DOOR_H]], t)
	wall_x(WZ0, WX0 - 0.125, xe, H2 + 0.1, k, [], t, up2)
	wall_x(WZ1, WX0 - 0.125, xe, H2 + 0.1, k, [], t, up2)
	wall_z(WX0, WZ0, WZ1, H2 + 0.1, k, [], t, up2)
	# Internas: corredor x cômodos, e a divisória entre os dois cômodos.
	wall_z(-14, WZ0, WZ1, H1, pp, [_hole(-25), _hole(-19)], 0.15)
	wall_x(-22, WX0, -14, H1, "papel_parede", [], 0.15)
	wall_z(-14, WZ0, WZ1, H2, pp, [_hole(-25), _hole(-19)], 0.15, up2)
	wall_x(-22, WX0, -14, H2, pp, [], 0.15, up2)
	# Janelas pregadas.
	for wz in [-25.0, -19.0]:  # as de baixo ficaram atrás da passagem secreta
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
		var room := Rect2(-22.0, p.z - 3.0, 8.0, 6.0)
		var upstairs: bool = p.y > 1.0
		d.locked_area = func(at: Vector3) -> bool:
			return room.has_point(Vector2(at.x, at.z)) and (at.y > F2 - 0.5) == upstairs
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
	_bookshelf(Vector3(-21.7, y, -26.0), PI / 2.0, 1.2, 2.2, 0.35)  # a outra metade gira (CasaraoSegredos)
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
	casa._rocking_chair(Vector3(-15.2, u, -23.0), AVO_YAW)
	# A avó sentada nela (Avo): grita quando te vê e chama o Corpo-Seco.
	avo = Avo.new()
	add_child(avo)
	avo.position = Vector3(-15.2, u, -23.0)
	avo.rotation.y = AVO_YAW
	avo.build()
	var avo_col := _solid(avo, Vector3(0, 0.55, 0.1), Vector3(0.5, 1.1, 0.7))
	avo_col.get_parent().set_meta("on_shot", avo.shot)  # rodada 24: um tiro a cala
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
	bebe_spot = Vector3(-16.9, u + 0.8, -16.4)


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
	var mob := Node3D.new()
	mob.name = "Mobile"
	n.add_child(mob)
	mob.position = Vector3(0, 1.75, 0)
	for k in 4:
		var a := k * TAU / 4.0
		var p := Vector3(cos(a) * 0.22, -0.15, sin(a) * 0.22)
		_bar(mob, Vector3.ZERO, p + Vector3(0, 0.08, 0), 0.004, _iron_mat(Color(0.4, 0.4, 0.4)))
		_ball_mesh(mob, p, Vector3(0.07, 0.07, 0.07)).material_override = Tex.mat("liso", Vector2.ONE, [Color(0.6, 0.3, 0.3), Color(0.3, 0.4, 0.6), Color(0.6, 0.6, 0.3), Color(0.4, 0.55, 0.4)][k])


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
			casa._stain(Vector3(p.x, yy, p.y), rng.randf() < 0.3)
		casa._cobwebs(rc, H1 if yy < 1.0 else F2 + H2)


# --- quarto do bebê (rodada 17): desenhos, brinquedos e o susto ------------------------------
# Nick: quarto assustador, desenhos estranhos, brinquedos, algo paranormal (um objeto
# caindo), SEM som ambiente, só um som perturbador. Ao entrar fica tudo mudo (main corta a
# ambiência e a música aqui dentro). Na primeira vez que o jogador OLHA para a prateleira
# (raio sem parede no meio), um rangido chama a atenção, a boneca de porcelana cai no chão
# e, logo depois, a caixinha de música da cômoda abre sozinha e toca (desafinada, perdendo
# corda até parar). O cavalinho de balanço começa a balançar sozinho.

const SHELF_AT := Vector3(-18.5, F2 + 1.45, -21.78)
var _scare_done := false
var _scare_t := -1.0
var _doll: Node3D
var _horse: Node3D
var _horse_amp := 0.0
var _horse_t := 0.0
var _mobile: Node3D
var _box_lid: Node3D
var _dancer: Node3D
var _music: AudioStreamPlayer3D


func in_baby_room(pos: Vector3) -> bool:
	return pos.y > F2 - 0.5 and pos.y < F2 + 2.5 and BABY.has_point(Vector2(pos.x, pos.z))


func _baby_room() -> void:
	var u := F2
	# Prateleira na parede norte com brinquedos (a boneca fica na beirada).
	box(SHELF_AT, Vector3(1.4, 0.04, 0.26), "madeira", false, 1, Color(0.85, 0.75, 0.6))
	for sx in [-0.55, 0.55]:
		box(SHELF_AT + Vector3(sx, -0.1, -0.05), Vector3(0.03, 0.18, 0.16), "madeira", false, 1, Color(0.7, 0.6, 0.5))
	_toy_train(SHELF_AT + Vector3(0.35, 0.02, 0.0))
	for i in 3:
		box(SHELF_AT + Vector3(-0.5 + i * 0.1, 0.06, -0.02), Vector3(0.08, 0.08, 0.08), "madeira", false, 1, [Color(0.7, 0.3, 0.2), Color(0.3, 0.4, 0.7), Color(0.8, 0.7, 0.3)][i])
	_doll = _porcelain_doll(SHELF_AT + Vector3(-0.1, 0.02, 0.07))
	_doll.scale = Vector3.ONE * 1.7  # boneca grande de porcelana (pequena sumia na prateleira)
	# Cavalinho de balanço, caixinha de música na cômoda, móbile que gira sozinho.
	_horse = _rocking_horse(Vector3(-16.0, u, -18.2), -0.6)
	_music_box(Vector3(-17.5, u + 0.8, -16.4))
	_mobile = find_child("Mobile", true, false) as Node3D
	# Desenhos de criança nas paredes (e alguns no chão) e o "homem alto" desenhado em
	# carvão na parede, do tamanho de uma pessoa.
	var sheets := [
		[Vector3(-19.4, u + 1.0, -21.915), 0.0, 0], [Vector3(-17.4, u + 0.85, -21.915), 0.0, 2],
		[Vector3(-21.865, u + 0.95, -17.9), PI / 2.0, 3], [Vector3(-21.865, u + 1.25, -21.3), PI / 2.0, 4],
		[Vector3(-15.9, u + 1.15, -16.14), PI, 1], [Vector3(-14.6, u + 0.9, -16.14), PI, 5],
		[Vector3(-14.09, u + 1.1, -20.6), -PI / 2.0, 4], [Vector3(-14.09, u + 0.95, -17.3), -PI / 2.0, 2],
	]
	for sh in sheets:
		_drawing_sheet(sh[0], sh[1], sh[2], rng.randf_range(-0.12, 0.12))
	for i in 4:  # folhas no chão
		var fl := _drawing_sheet(Vector3(-19.5 + i * 1.1 + rng.randf_range(-0.3, 0.3), u + 0.008, -19.5 + rng.randf_range(-1.0, 1.0)), 0.0, i % 6, 0.0)
		fl.rotation = Vector3(-PI / 2.0, rng.randf() * TAU, 0)
	var tall := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(1.0, 2.0)
	tall.mesh = qm
	tall.material_override = _paper_mat(_wall_figure(), true)
	add_child(tall)
	tall.position = Vector3(-20.8, u + 1.05, -21.91)
	var l := Label3D.new()
	l.text = "ELE TÁ AQUI"
	l.font_size = 46
	l.outline_size = 0
	l.pixel_size = 0.005
	l.modulate = Color(0.45, 0.05, 0.04)
	l.shaded = true
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	add_child(l)
	l.position = Vector3(-20.0, u + 0.55, -21.905)
	l.rotation.z = 0.12
	# Bonecas sentadas viradas para a parede, num canto.
	for i in 2:
		var dl := _porcelain_doll(Vector3(-21.6 + i * 0.3, u + 0.0, -21.6))
		dl.rotation.y = PI + 0.3 * i


func _paper_mat(tex: Texture2D, alpha := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if alpha:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.3
	return m


func _drawing_sheet(at: Vector3, yaw: float, kind: int, tilt: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(0.3, 0.4)
	mi.mesh = qm
	mi.material_override = _paper_mat(_drawing(kind))
	add_child(mi)
	mi.position = at
	mi.rotation = Vector3(0, yaw, tilt)
	return mi


# Giz de cera: linhas grossas e tortas, com falhas (pixels pulados).
func _ln(img: Image, a: Vector2, b: Vector2, col: Color, w := 1) -> void:
	var n := int(maxf(absf(b.x - a.x), absf(b.y - a.y))) + 1
	for i in n + 1:
		var p := a.lerp(b, float(i) / n) + Vector2(rng.randf_range(-0.4, 0.4), rng.randf_range(-0.4, 0.4))
		for dx in range(-w + 1, w):
			for dy in range(-w + 1, w):
				if rng.randf() < 0.85:
					_px(img, int(p.x) + dx, int(p.y) + dy, col)


func _px(img: Image, x: int, y: int, col: Color) -> void:
	if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
		img.set_pixel(x, y, col)


func _circ(img: Image, c: Vector2, r: float, col: Color, w := 1) -> void:
	var n := int(r * 7) + 8
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		_ln(img, c + Vector2(cos(a0), sin(a0)) * r, c + Vector2(cos(a1), sin(a1)) * r, col, w)


func _scrib(img: Image, r: Rect2, col: Color, count: int, w := 1) -> void:
	var p := r.get_center()
	for i in count:
		var q := Vector2(rng.randf_range(r.position.x, r.end.x), rng.randf_range(r.position.y, r.end.y))
		_ln(img, p, q, col, w)
		p = q


func _stick(img: Image, base: Vector2, h: float, col: Color, arms_up := false) -> void:
	var head := base + Vector2(0, -h)
	_circ(img, head + Vector2(0, h * 0.12), h * 0.12, col)
	var neck := head + Vector2(0, h * 0.25)
	var hip := base + Vector2(0, -h * 0.4)
	_ln(img, neck, hip, col)
	_ln(img, hip, base + Vector2(-h * 0.15, 0), col)
	_ln(img, hip, base + Vector2(h * 0.15, 0), col)
	var ay := -h * 0.2 if arms_up else h * 0.15
	_ln(img, neck + Vector2(0, h * 0.05), neck + Vector2(-h * 0.22, ay), col)
	_ln(img, neck + Vector2(0, h * 0.05), neck + Vector2(h * 0.22, ay), col)


## O "homem alto" (o Corpo-Seco visto por uma criança): preto, magro, braços compridos
## até o chão, olhos vazios.
func _tall_man(img: Image, base: Vector2, h: float) -> void:
	var k := Color(0.05, 0.05, 0.05)
	var head := base + Vector2(0, -h)
	_scrib(img, Rect2(head.x - h * 0.07, head.y, h * 0.14, h * 0.2), k, 14)
	var neck := head + Vector2(0, h * 0.2)
	var hip := base + Vector2(0, -h * 0.45)
	_scrib(img, Rect2(neck.x - h * 0.06, neck.y, h * 0.12, hip.y - neck.y), k, 16)
	_ln(img, hip, base + Vector2(-h * 0.1, 0), k)
	_ln(img, hip, base + Vector2(h * 0.1, 0), k)
	for sx in [-1.0, 1.0]:
		var hand := base + Vector2(sx * h * 0.3, -h * 0.08)
		_ln(img, neck + Vector2(0, h * 0.04), hand, k)
		for f in 3:
			_ln(img, hand, hand + Vector2(sx * (f - 1) * h * 0.03, h * 0.07), k)
	for sx in [-1.0, 1.0]:
		_px(img, int(head.x + sx * h * 0.035), int(head.y + h * 0.08), Color(0.95, 0.92, 0.85))


func _drawing(kind: int) -> ImageTexture:
	var img := Image.create(48, 64, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.86, 0.83, 0.74))
	for i in 30:  # papel sujo
		_px(img, rng.randi_range(0, 47), rng.randi_range(0, 63), Color(0.7, 0.66, 0.55))
	var red := Color(0.7, 0.08, 0.06)
	var blue := Color(0.15, 0.25, 0.65)
	var green := Color(0.2, 0.5, 0.15)
	var yellow := Color(0.85, 0.7, 0.1)
	match kind:
		0:  # família de mãos dadas e o homem alto atrás
			_ln(img, Vector2(0, 56), Vector2(47, 56), green)
			_circ(img, Vector2(40, 8), 4, yellow)
			_tall_man(img, Vector2(36, 56), 46)
			_stick(img, Vector2(10, 56), 22, blue)
			_stick(img, Vector2(19, 56), 13, red)
			_stick(img, Vector2(27, 56), 20, Color(0.6, 0.2, 0.5))
			_scrib(img, Rect2(24, 34, 6, 5), Color(0.1, 0.1, 0.1), 10)  # rosto da mãe riscado
		1:  # a casa, com ELE na janela
			_ln(img, Vector2(6, 58), Vector2(42, 58), Color(0.4, 0.25, 0.1))
			for e in [[Vector2(8, 58), Vector2(8, 30)], [Vector2(40, 58), Vector2(40, 30)], [Vector2(6, 31), Vector2(24, 14)], [Vector2(24, 14), Vector2(42, 31)]]:
				_ln(img, e[0], e[1], Color(0.4, 0.25, 0.1))
			for wx in [13, 29]:
				_ln(img, Vector2(wx, 36), Vector2(wx + 7, 36), Color(0.2, 0.2, 0.2))
				_ln(img, Vector2(wx, 44), Vector2(wx + 7, 44), Color(0.2, 0.2, 0.2))
				_ln(img, Vector2(wx, 36), Vector2(wx, 44), Color(0.2, 0.2, 0.2))
				_ln(img, Vector2(wx + 7, 36), Vector2(wx + 7, 44), Color(0.2, 0.2, 0.2))
			_scrib(img, Rect2(30, 37, 5, 6), Color(0.05, 0.05, 0.05), 12)
			_px(img, 32, 39, red)
			_px(img, 33, 39, red)
			_stick(img, Vector2(4, 63), 10, blue)
			_ln(img, Vector2(3, 55), Vector2(3, 58), Color(0.3, 0.5, 0.9))  # lágrima
		2:  # ELE de perto: olhos vermelhos e boca cheia de dentes
			_scrib(img, Rect2(8, 6, 32, 54), Color(0.06, 0.06, 0.06), 70, 2)
			_circ(img, Vector2(18, 24), 3, red, 2)
			_circ(img, Vector2(30, 24), 3, red, 2)
			_ln(img, Vector2(14, 40), Vector2(34, 40), Color(0.9, 0.88, 0.8))
			for tx in range(15, 34, 3):
				_ln(img, Vector2(tx, 40), Vector2(tx + 1, 44), Color(0.9, 0.88, 0.8))
		3:  # criança na cama e ELE no pé da cama
			_ln(img, Vector2(4, 46), Vector2(30, 46), Color(0.4, 0.25, 0.1), 2)
			_ln(img, Vector2(4, 40), Vector2(4, 52), Color(0.4, 0.25, 0.1))
			_scrib(img, Rect2(9, 40, 18, 5), blue, 12)
			_circ(img, Vector2(8, 40), 3, Color(0.8, 0.6, 0.45))
			_tall_man(img, Vector2(38, 60), 50)
		4:  # folha toda riscada de preto, dois olhos
			_scrib(img, Rect2(2, 2, 44, 60), Color(0.05, 0.05, 0.05), 160, 2)
			for e in [Vector2(18, 26), Vector2(28, 26)]:
				_px(img, int(e.x), int(e.y), red)
				_px(img, int(e.x) + 1, int(e.y), red)
		5:  # ELE levando a criança pela mão para o milharal
			for i in 9:
				_ln(img, Vector2(2 + i * 5, 60), Vector2(3 + i * 5, 34), yellow)
			_tall_man(img, Vector2(30, 60), 50)
			_stick(img, Vector2(16, 60), 14, red, true)
			_ln(img, Vector2(18, 50), Vector2(24, 54), Color(0.05, 0.05, 0.05))
	return ImageTexture.create_from_image(img)


func _wall_figure() -> ImageTexture:
	# Desenhado com carvão direto na parede, do tamanho de um homem: silhueta cheia (traço
	# grosso), senão some no papel de parede manchado.
	var img := Image.create(64, 128, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var k := Color(0.03, 0.03, 0.03)
	var base := Vector2(32, 124)
	var h := 118.0
	var head := base + Vector2(0, -h)
	_scrib(img, Rect2(head.x - 6, head.y, 12, 20), k, 40, 3)          # cabeça comprida
	_scrib(img, Rect2(base.x - 6, head.y + 22, 12, 46), k, 70, 3)     # tronco magro
	for sx in [-1.0, 1.0]:
		_ln(img, Vector2(base.x + sx * 3, head.y + 66), base + Vector2(sx * 9, 0), k, 3)          # pernas
		var hand := base + Vector2(sx * 25, -14)
		_ln(img, Vector2(base.x + sx * 5, head.y + 24), hand, k, 2)                              # braços até o joelho
		for f in 4:
			_ln(img, hand, hand + Vector2(sx * (f - 1.5) * 2.5, 9), k, 1)                         # dedos compridos
		_ln(img, Vector2(base.x + sx * 2.5, head.y + 8), Vector2(base.x + sx * 2.5, head.y + 9), Color(0.92, 0.9, 0.82), 2)  # olhos vazios
	_ln(img, Vector2(base.x - 3, head.y + 15), Vector2(base.x + 3, head.y + 15), Color(0.6, 0.06, 0.04), 1)  # boca
	# Marcas de mão pequenas em volta (giz vermelho).
	for i in 4:
		var c := Vector2(rng.randf_range(6, 58), rng.randf_range(70, 120))
		_scrib(img, Rect2(c.x - 2, c.y - 2, 4, 4), Color(0.6, 0.08, 0.05, 1), 6)
	return ImageTexture.create_from_image(img)


func _porcelain_doll(at: Vector3) -> Node3D:
	var n := _node(at, 0.0)
	var skin := Tex.mat("liso", Vector2.ONE, Color(0.88, 0.84, 0.78))
	var dress := Tex.mat("pano", Vector2.ONE, Color(0.45, 0.12, 0.14))
	_ball_mesh(n, Vector3(0, 0.07, 0), Vector3(0.11, 0.14, 0.09)).material_override = dress
	_ball_mesh(n, Vector3(0, 0.17, 0), Vector3(0.075, 0.08, 0.075)).material_override = skin
	box(Vector3(0, 0.2, -0.005), Vector3(0.085, 0.05, 0.07), "pano", false, 1, Color(0.18, 0.12, 0.08), n)  # cabelo
	for sx in [-1.0, 1.0]:
		box(Vector3(sx * 0.016, 0.175, 0.036), Vector3(0.012, 0.012, 0.004), "liso", false, 1, Color(0.02, 0.02, 0.03), n)
		_ball_mesh(n, Vector3(sx * 0.03, 0.01, 0.05), Vector3(0.025, 0.025, 0.06)).material_override = skin
	box(Vector3(0.012, 0.15, 0.037), Vector3(0.004, 0.03, 0.002), "liso", false, 1, Color(0.2, 0.18, 0.15), n)  # rachadura
	return n


func _toy_train(at: Vector3) -> void:
	var n := _node(at, 0.2)
	box(Vector3(0, 0.04, 0), Vector3(0.2, 0.06, 0.07), "madeira", false, 1, Color(0.6, 0.15, 0.1), n)
	box(Vector3(-0.05, 0.09, 0), Vector3(0.08, 0.06, 0.07), "madeira", false, 1, Color(0.2, 0.3, 0.6), n)
	cyl(n, Vector3(0.06, 0.09, 0), 0.015, 0.015, 0.05, "madeira", Color(0.1, 0.1, 0.1), 6)
	for sx in [-0.06, 0.06]:
		for sz in [-0.04, 0.04]:
			cyl(n, Vector3(sx, 0.018, sz), 0.018, 0.018, 0.01, "madeira", Color(0.15, 0.15, 0.15), 8).rotation.x = PI / 2.0


func _rocking_horse(at: Vector3, yaw: float) -> Node3D:
	var root := _node(at, yaw)
	var n := Node3D.new()  # balança em torno do meio do arco
	root.add_child(n)
	var wood := Color(0.75, 0.6, 0.42)
	var paint := Color(0.85, 0.82, 0.75)
	# Arcos (cada um em 5 pedaços inclinados) e travessas.
	for sx in [-0.16, 0.16]:
		for i in 5:
			var a := -0.5 + i * 0.25
			var p := Vector3(sx, 0.32 - cos(a) * 0.3, sin(a) * 0.6)
			var seg := box(p, Vector3(0.04, 0.03, 0.16), "madeira", false, 1, wood, n)
			seg.rotation.x = -a * 0.9
	box(Vector3(0, 0.04, -0.2), Vector3(0.32, 0.03, 0.04), "madeira", false, 1, wood, n)
	box(Vector3(0, 0.04, 0.2), Vector3(0.32, 0.03, 0.04), "madeira", false, 1, wood, n)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			box(Vector3(sx * 0.1, 0.2, sz * 0.18), Vector3(0.04, 0.3, 0.04), "madeira", false, 1, paint, n)  # pernas
	box(Vector3(0, 0.38, 0), Vector3(0.18, 0.16, 0.5), "madeira", false, 1, paint, n)  # corpo
	var neck := box(Vector3(0, 0.5, 0.25), Vector3(0.1, 0.24, 0.1), "madeira", false, 1, paint, n)
	neck.rotation.x = -0.5
	box(Vector3(0, 0.6, 0.36), Vector3(0.1, 0.1, 0.2), "madeira", false, 1, paint, n)  # cabeça
	for sx in [-1.0, 1.0]:
		box(Vector3(sx * 0.051, 0.62, 0.38), Vector3(0.004, 0.02, 0.02), "liso", false, 1, Color(0.05, 0.05, 0.05), n)  # olhos
	box(Vector3(0, 0.56, 0.22), Vector3(0.03, 0.22, 0.14), "pano", false, 1, Color(0.25, 0.15, 0.1), n)  # crina
	box(Vector3(0, 0.46, 0.04), Vector3(0.2, 0.03, 0.18), "pano", false, 1, Color(0.6, 0.1, 0.1), n)  # sela
	box(Vector3(0, 0.4, -0.28), Vector3(0.03, 0.14, 0.05), "pano", false, 1, Color(0.25, 0.15, 0.1), n)  # rabo
	_solid(root, Vector3(0, 0.3, 0), Vector3(0.36, 0.6, 1.0))
	return n


func _music_box(at: Vector3) -> void:
	var n := _node(at, PI + 0.2)
	n.scale = Vector3.ONE * 1.4
	box(Vector3(0, 0.045, 0), Vector3(0.18, 0.09, 0.13), "madeira", false, 1, Color(0.55, 0.3, 0.25), n)
	box(Vector3(0, 0.091, 0), Vector3(0.16, 0.002, 0.11), "liso", false, 1, Color(0.45, 0.1, 0.12), n)  # forro
	box(Vector3(0.091, 0.045, 0.0), Vector3(0.004, 0.02, 0.02), "metal", false, 1, Color(0.7, 0.6, 0.3), n)  # manivela
	_box_lid = Node3D.new()
	n.add_child(_box_lid)
	_box_lid.position = Vector3(0, 0.09, -0.065)
	box(Vector3(0, 0.01, 0.065), Vector3(0.18, 0.02, 0.13), "madeira", false, 1, Color(0.55, 0.3, 0.25), _box_lid)
	box(Vector3(0, -0.002, 0.065), Vector3(0.14, 0.003, 0.09), "liso", false, 1, Color(0.6, 0.65, 0.7), _box_lid)  # espelhinho
	_dancer = Node3D.new()
	n.add_child(_dancer)
	_dancer.position = Vector3(0, 0.09, 0.0)
	_dancer.scale = Vector3.ONE * 0.01  # escondida até abrir
	cyl(_dancer, Vector3(0, 0.02, 0), 0.025, 0.002, 0.03, "pano", Color(0.85, 0.8, 0.85), 8)  # saia
	_bar(_dancer, Vector3(0, 0.02, 0), Vector3(0, 0.06, 0), 0.006, Tex.mat("liso", Vector2.ONE, Color(0.85, 0.8, 0.75)))
	_ball_mesh(_dancer, Vector3(0, 0.068, 0), Vector3(0.014, 0.014, 0.014)).material_override = Tex.mat("liso", Vector2.ONE, Color(0.85, 0.8, 0.75))
	_music = AudioStreamPlayer3D.new()
	_music.stream = Sfx.streams.get("caixinha")
	_music.bus = &"Efeitos"
	_music.volume_db = 4.0
	_music.unit_size = 3.0
	_music.max_distance = 14.0
	n.add_child(_music)


func _process(delta: float) -> void:
	if _mobile:
		_mobile.rotation.y += delta * 0.25  # gira devagar, sem vento nenhum
	if _horse:
		_horse_t += delta
		_horse_amp = move_toward(_horse_amp, 0.0, delta * 0.006)
		_horse.rotation.x = sin(_horse_t * 2.4) * _horse_amp
	if _dancer and _music and _music.playing:
		_dancer.rotation.y += delta * 2.0
	if _scare_done or _doll == null:
		return
	var p := get_tree().get_first_node_in_group("player") as Player
	if p == null or not in_baby_room(p.global_position) or not p.input_enabled:
		return
	var eye := p.cam.global_position
	var to := _doll.global_position - eye
	if to.length() > 7.0 or (-p.cam.global_basis.z).dot(to.normalized()) < 0.88:
		return
	var q := PhysicsRayQueryParameters3D.create(eye, _doll.global_position + Vector3(0, 0.1, 0.1), 1 | Door.LAYER)
	if not get_world_3d().direct_space_state.intersect_ray(q).is_empty():
		return
	_scare_done = true
	scare()


## O susto: rangido → a boneca cai → a caixinha abre e toca sozinha.
func scare() -> void:
	_scare_done = true
	Sfx.play_at("ev_rangido", SHELF_AT, -2.0, 14.0)
	await get_tree().create_timer(0.8).timeout
	var floor_at := Vector3(_doll.position.x + 0.15, F2 + 0.02, _doll.position.z + 0.55)
	var tw := create_tween()
	tw.tween_property(_doll, "position:z", _doll.position.z + 0.2, 0.15)
	tw.parallel().tween_property(_doll, "rotation:x", 0.7, 0.15)
	tw.tween_property(_doll, "position", floor_at + Vector3(0, 0.05, 0), 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(_doll, "rotation", Vector3(PI / 2.0, 0.6, 0.3), 0.42)
	tw.tween_callback(func():
		Sfx.play_at("baque", floor_at, -3.0, 16.0)
		Sfx.play_at("pano", floor_at, -4.0, 10.0))
	tw.tween_property(_doll, "position", floor_at, 0.12)
	await tw.finished
	_horse_amp = 0.12
	# Rodada 18 (Nick): a porta do quarto bate sozinha logo depois.
	await get_tree().create_timer(1.1).timeout
	if locked.size() > 2:
		locked[2].slam()
	await get_tree().create_timer(1.4).timeout
	if _music and _music.stream:
		var lt := create_tween().set_trans(Tween.TRANS_SINE)
		lt.tween_property(_box_lid, "rotation:x", -1.7, 0.6)
		lt.parallel().tween_property(_dancer, "scale", Vector3.ONE, 0.6)
		_music.play()
