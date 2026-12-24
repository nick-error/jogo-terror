class_name Casarao
extends Props
## O casarão do sítio: 2 andares, ~18 cômodos, escada, esconderijos e saídas trancadas.
## Substitui a casa sede pequena. O Corpo-Seco fica PRESO aqui dentro até o jogador
## abrir uma das saídas (porta da frente com a chave, ou a porta dos fundos arrancando
## as tábuas). Aí ele também pode sair (ver `house_opened`).
##
## Tudo em coordenadas do mundo (o casarão fica na origem). Norte = -Z (fundos).
## Planta (vista de cima, X para a direita, frente/sul embaixo):
##
##   TÉRREO (piso 0, pé-direito 3,0)          2º ANDAR (piso 3,2, pé-direito 2,8)
##   z-28 +------+---+----+----+---------+    z-28 +------------------------------+
##        |ESCRIT|LAV|ESC.|BANH|         |         |     corredor dos fundos      |
##        |      |   |ADA |----| COZINHA |    z-26 +----------+V+--+------+------+
##        |      |   |    |DESP|         |         | CASAL    |A|NS|CRIAN-|PREGA-|
##   z-20 +------+---+----+----+---------+         |          |O|  | ÇAS  | DO   |
##        |         corredor             |    z-19 |          +-+  +------+------+
##   z-18 +---------+--------+-----------+    z-18 +----+-----+    |BANH. |DEPÓ- |
##        |  SALA   |  HALL  |  JANTAR   |         |JAU-|COSTU|    |      |SITO  |
##   z-12 +---------+--porta-+-----------+    z-12 |LA  |RA   |    |      |      |
##
## A "jaula" do 2º andar é o cativeiro da noite 1 (montado pelo CaptivityBuilder, que já
## traz as próprias paredes). VÃO = buraco da escada no piso de cima, com guarda-corpo.

signal house_opened  ## alguma saída abriu: o Corpo-Seco pode sair da casa

const X0 := -12.0
const X1 := 12.0
const Z0 := -28.0   # fundos
const Z1 := -12.0   # frente
const H1 := 3.0     # teto do térreo (embaixo da laje)
const F2 := 3.2     # piso do 2º andar
const H2 := 2.8     # pé-direito do 2º andar
## Escada: rampa (colisão) com degraus por cima (só visual). Sobe de z -20,4 a -26.
const STAIR_X0 := -3.0
const STAIR_X1 := -0.5
const STAIR_Z_LOW := -20.4
const STAIR_Z_TOP := -26.0

const DOOR := 1.0     # largura de porta interna
const DOOR_H := 2.4  ## vãos altos: o Corpo-Seco tem ~2,4 m

var ala: CasaraoAla   ## ala de serviço (leste) + porão (CasaraoAla)
var puzzles: CasaraoPuzzles  ## rodada 19: relógio de pêndulo, fusível, luz negra
var segredos: CasaraoSegredos  ## rodada 23: caixinha do revólver e as pistas dela
var extras: CasaraoExtras  ## puzzles da rodada 12 (cachorro, quadro de luz, sótão...)
var oeste: CasaraoOeste   ## rodada 16: ala oeste (2 andares) com portas de fechadura
var dutos: CasaraoDutos   ## rodada 16: grade parafusada, quarto lacrado, exaustor e galeria
var up: Node3D        ## nó do 2º andar (y = F2): paredes do andar de cima usam coordenadas locais dele
var opened := false
var _exit_cols: Array[CollisionShape3D] = []   ## portas de fora: fechadas depois do navmesh
var _links: Array[NavigationLink3D] = []

## Pontos de patrulha DENTRO da casa (térreo e 2º andar).
var patrol_points: Array[Vector3] = [
	Vector3(-7.5, 0, -15), Vector3(0, 0, -15), Vector3(7.5, 0, -15), Vector3(-9, 0, -19),
	Vector3(9, 0, -19), Vector3(-9, 0, -24), Vector3(-4.5, 0, -24), Vector3(1.2, 0, -22),
	Vector3(6, 0, -22.5), Vector3(1.2, 0, -26),
	Vector3(-8, F2, -27), Vector3(8, F2, -27), Vector3(0.5, F2, -16), Vector3(0.5, F2, -23),
	Vector3(-7.5, F2, -22), Vector3(-3.0, F2, -15), Vector3(4, F2, -22.5), Vector3(3.7, F2, -15.5),
	Vector3(9, F2, -15.5),
]
var enemy_spawn := Vector3(7.5, 0.1, -22.0)  ## cozinha (térreo)


func build_house(seed_n: int) -> void:
	rng.seed = seed_n
	add_to_group("casarao")  # o Corpo-Seco usa room_at() para vasculhar o cômodo
	# (Não entra no grupo "nav_src": é filho do sítio, que já lê os filhos.)
	up = Node3D.new()
	add_child(up)
	up.position.y = F2
	_floors()
	_ground_walls()
	_upper_walls()
	_doors()
	_stairs()
	_exterior()
	_roof()
	_vents()
	ala = CasaraoAla.new()
	add_child(ala)
	ala.build(self)
	extras = CasaraoExtras.new()
	add_child(extras)
	extras.build(self)
	oeste = CasaraoOeste.new()
	add_child(oeste)
	oeste.build(self)
	dutos = CasaraoDutos.new()
	add_child(dutos)
	dutos.build(self)
	puzzles = CasaraoPuzzles.new()
	add_child(puzzles)
	puzzles.build(self)
	segredos = CasaraoSegredos.new()
	add_child(segredos)
	segredos.build(self)
	_front_door()
	_back_door()
	_pregado_door()
	_furnish_ground()
	_furnish_upper()
	_lights()
	extras.dim_bulbs()
	_grime()
	var decor := CasaraoDecor.new()
	add_child(decor)
	decor.build(self)


## Depois do navmesh: as saídas passam a bloquear (o navmesh foi assado com elas fechadas
## também, então dentro e fora ficam separados até um NavigationLink3D ser ligado).
func lock_exits() -> void:
	for c in _exit_cols:
		c.disabled = false


## Retângulo (XZ) do cômodo onde `pos` está, no andar certo. Rect2() se fora da casa.
func room_at(pos: Vector3) -> Rect2:
	var rooms: Array = UPPER_ROOMS + CasaraoOeste.UPPER_ROOMS + CasaraoDutos.UPPER_ROOMS if pos.y > F2 - 0.5 \
		else GROUND_ROOMS + CasaraoAla.WING_ROOMS + CasaraoOeste.GROUND_ROOMS + CasaraoSegredos.GROUND_ROOMS
	if pos.y < -1.0:
		rooms = CasaraoAla.BASEMENT_ROOMS + CasaraoDutos.BASEMENT_ROOMS
	for r in rooms:
		if (r[0] as Rect2).has_point(Vector2(pos.x, pos.z)):
			return r[0]
	return Rect2()


func is_inside(pos: Vector3) -> bool:
	return (pos.x > X0 and pos.x < X1 and pos.z > Z0 and pos.z < Z1) or CasaraoOeste.AREA.has_point(Vector2(pos.x, pos.z)) \
		or (pos.y < 2.0 and CasaraoSegredos.AREA.has_point(Vector2(pos.x, pos.z)))


# --- pisos, lajes, tetos -------------------------------------------------------------------

const GROUND_ROOMS := [
	[Rect2(-12, -18, 9, 6), "piso_sujo"],    # sala
	[Rect2(-3, -18, 6, 6), "piso_sujo"],     # hall
	[Rect2(3, -18, 9, 6), "piso_sujo"],      # jantar
	[Rect2(-12, -20, 24, 2), "piso_sujo"],   # corredor
	[Rect2(-12, -28, 6, 8), "piso_sujo"],    # escritório
	[Rect2(-6, -28, 3, 8), "chao_porao"],    # lavanderia
	[Rect2(-3, -28, 2.5, 8), "tabua_escura"],# escada / quartinho
	[Rect2(-0.5, -24, 3.5, 4), "chao_porao"],# despensa
	[Rect2(-0.5, -28, 3.5, 4), "azulejo"],   # banheiro de baixo
	[Rect2(3, -28, 9, 8), "azulejo"],        # cozinha
]
const UPPER_ROOMS := [
	[Rect2(-12, -28, 24, 2), "piso_sujo"],   # corredor dos fundos
	[Rect2(-12, -26, 9, 8), "piso_sujo"],    # quarto do casal
	[Rect2(-12, -18, 6, 6), "piso_sujo"],    # jaula (cativeiro 1)
	[Rect2(-6, -18, 5.5, 6), "piso_sujo"],   # costura
	[Rect2(-3, -20.4, 2.5, 2.4), "piso_sujo"],  # patamar da escada
	[Rect2(-0.5, -26, 2, 14), "piso_sujo"],  # corredor NS
	[Rect2(1.5, -26, 5, 7), "piso_sujo"],    # crianças
	[Rect2(6.5, -26, 5.5, 7), "piso_sujo"],  # pregado
	[Rect2(1.5, -19, 4.5, 7), "azulejo"],    # banheiro de cima
	[Rect2(6, -19, 6, 7), "piso_sujo"],      # depósito
]


func _floors() -> void:
	# Um piso por cômodo (pisos enormes juntavam luz de muitas lâmpadas: limite de 16).
	for r in GROUND_ROOMS:
		var rc: Rect2 = r[0]
		# 6 cm acima da grama do sítio, sem colisão (quem segura é o chão do sítio).
		# A lavanderia tem o buraco da grade do exaustor (rodada 16).
		var cut := [rc]
		for hole in [CasaraoDutos.LAV_HOLE, CasaraoSegredos.TRAP_HOLE]:
			if rc.encloses(hole):
				cut = CasaraoAla._minus(rc, hole)
		for pc in cut:
			var pr: Rect2 = pc
			var c := pr.get_center()
			box(Vector3(c.x, 0.03, c.y), Vector3(pr.size.x, 0.06, pr.size.y), r[1], false)
	for r in UPPER_ROOMS:
		var rc: Rect2 = r[0]
		var c := rc.get_center()
		# Laje: em cima é o piso do 2º andar, embaixo é o forro do térreo.
		box(Vector3(c.x, (H1 + F2) / 2.0, c.y), Vector3(rc.size.x, F2 - H1, rc.size.y), r[1])
		# Forro do 2º andar (com o vão do alçapão do sótão no corredor NS).
		var pieces: Array = [rc]
		if rc.encloses(CasaraoExtras.ATTIC_HATCH):
			pieces = CasaraoAla._minus(rc, CasaraoExtras.ATTIC_HATCH)
		for pc in pieces:
			var pr: Rect2 = pc
			var pcc := pr.get_center()
			box(Vector3(pcc.x, F2 + H2 + 0.05, pcc.y), Vector3(pr.size.x, 0.1, pr.size.y), "tabua_escura", false)
	# Forro em cima do vão da escada.
	box(Vector3((STAIR_X0 + STAIR_X1) / 2.0, F2 + H2 + 0.05, (STAIR_Z_LOW + STAIR_Z_TOP) / 2.0),
		Vector3(STAIR_X1 - STAIR_X0, 0.1, STAIR_Z_LOW - STAIR_Z_TOP), "tabua_escura", false)


# --- paredes -------------------------------------------------------------------------------

func _hole(center: float, w := DOOR, top := DOOR_H) -> Array:
	return [center, w, 0.0, top]


func _ground_walls() -> void:
	var pp := "papel_parede"
	# Corredor x salas da frente.
	wall_x(-18, X0, X1, H1, pp, [_hole(-7.5), _hole(0, 2.4, 2.4), _hole(9)], 0.15)
	wall_z(-3, -18, -12, H1, pp, [_hole(-15, 1.2, 2.5)], 0.15)
	wall_z(3, -18, -12, H1, pp, [_hole(-15, 1.2, 2.5)], 0.15)
	# Corredor x cômodos dos fundos (escritório, lavanderia, escada, despensa, cozinha).
	wall_x(-20, X0, X1, H1, pp, [_hole(-9), _hole(-4.5), _hole(-1.75, 2.4, 2.7), _hole(1.25), _hole(7.5, 1.6, 2.5)], 0.15)
	wall_z(-6, Z0, -20, H1, "reboco_sujo", [_hole(-26)], 0.15)              # escritório x lavanderia
	wall_z(STAIR_X0, Z0, -20, H1, "reboco_sujo", [_hole(-27, 1.1, DOOR_H)], 0.15)  # lavanderia x escada (porta do quartinho; <1 m some do navmesh; 1,9 m de altura batia na cabeça do Corpo-Seco)
	wall_z(STAIR_X1, Z0, -20, H1, "reboco_sujo", [], 0.15)                  # escada x despensa/banheiro
	wall_x(-24, STAIR_X1, 3, H1, "azulejo", [], 0.15)                        # despensa x banheiro
	wall_z(3, Z0, -20, H1, "azulejo", [_hole(-26), _hole(-22)], 0.15)        # banheiro/despensa x cozinha
	# Quartinho debaixo da escada: parede embaixo do fim da rampa (não encosta na rampa).
	wall_x(STAIR_Z_TOP, STAIR_X0, STAIR_X1, 2.75, "reboco_sujo", [], 0.12)


# --- portas internas ------------------------------------------------------------------------
# Cômodos têm porta (pedido do Nick); passagens (hall, cozinha, escada, corredores) não.

var doors: Array[Door] = []
var pregado_door: Door


func _door(at: Vector3, axis_x: bool, w := DOOR, h := DOOR_H) -> Door:
	var d := Door.create(self, at, axis_x, w, h)
	doors.append(d)
	return d


func _doors() -> void:
	# Térreo.
	_door(Vector3(-7.5, 0, -18), true)     # sala
	_door(Vector3(9.0, 0, -18), true)      # jantar
	_door(Vector3(-9.0, 0, -20), true)     # escritório
	_door(Vector3(-4.5, 0, -20), true)     # lavanderia
	_door(Vector3(1.25, 0, -20), true)     # despensa
	_door(Vector3(-6.0, 0, -26), false)    # escritório x lavanderia
	_door(Vector3(STAIR_X0, 0, -27), false, 1.1, DOOR_H)  # quartinho debaixo da escada (1,1: o Corpo-Seco não passava)
	_door(Vector3(3.0, 0, -26), false)     # banheiro de baixo (pela cozinha)
	_door(Vector3(3.0, 0, -22), false)     # despensa x cozinha
	# 2º andar.
	_door(Vector3(-7.5, F2, -26), true)    # casal
	_door(Vector3(4.0, F2, -26), true)     # crianças (fundos)
	pregado_door = _door(Vector3(9.0, F2, -26), true)  # pregado (tábuas por fora)
	pregado_door.locked_by = "Porta emperrada"
	pregado_door.enemy_key = false
	_door(Vector3(STAIR_X1, F2, -15.5), false)  # costura
	_door(Vector3(1.5, F2, -22.5), false)  # crianças (lado)
	_door(Vector3(1.5, F2, -15.5), false)  # banheiro de cima
	_door(Vector3(6.0, F2, -14), false)    # banheiro x depósito


func _upper_walls() -> void:
	var pp := "papel_parede"
	var h := H2
	# Corredor dos fundos x quartos (o trecho do vão da escada fica aberto).
	wall_x(-26, X0, STAIR_X0, h, pp, [_hole(-7.5)], 0.15, up)
	wall_x(-26, 1.5, X1, h, pp, [_hole(4), _hole(9)], 0.15, up)
	# Casal x vão da escada / patamar.
	wall_z(STAIR_X0, -26, -18, h, pp, [], 0.15, up)
	# Guarda-corpo do vão (madeira, 1 m).
	wall_z(STAIR_X1, STAIR_Z_TOP, STAIR_Z_LOW, 1.0, "madeira", [], 0.08, up)
	wall_x(STAIR_Z_LOW, STAIR_X0, STAIR_X1, 1.0, "madeira", [], 0.08, up)
	for z in [STAIR_Z_TOP, -23.2, STAIR_Z_LOW]:
		box(Vector3(STAIR_X1, F2 + 0.55, z), Vector3(0.12, 1.1, 0.12), "madeira")  # pilares
	# Casal/patamar x costura (a parte da jaula vem pronta do cativeiro).
	wall_x(-18, -6, STAIR_X1, h, pp, [], 0.15, up)
	# Jaula x costura: vão da porta trancada do cativeiro.
	wall_z(-6, -18, -12, h, "reboco_sujo", [[-15.0, 1.0, 0.0, 2.08]], 0.15, up)
	# Costura x corredor NS.
	wall_z(STAIR_X1, -18, -12, h, pp, [_hole(-15.5)], 0.15, up)
	# Corredor NS x lado leste (crianças tem duas portas: dá para fazer volta).
	wall_z(1.5, -26, -12, h, pp, [_hole(-22.5), _hole(-15.5)], 0.15, up)
	wall_z(6.5, -26, -19, h, pp, [], 0.15, up)                    # crianças x pregado
	wall_x(-19, 1.5, X1, h, pp, [], 0.15, up)                     # quartos x banheiro/depósito
	wall_z(6, -19, -12, h, "azulejo", [_hole(-14)], 0.15, up)     # banheiro x depósito
	# Remendos acima das paredes da jaula (ela tem 2,6 m; o andar tem 2,8).
	for b in [[Vector3(-9, 0, -12), Vector3(6, 0, 0.3)], [Vector3(-12, 0, -15), Vector3(0.3, 0, 6)], [Vector3(-9, 0, -18), Vector3(6, 0, 0.3)]]:
		var s: Vector3 = b[1]
		box(b[0] + Vector3(0, F2 + 2.6 + (h + 0.1 - 2.6) / 2.0, 0), Vector3(maxf(s.x, 0.3), h + 0.1 - 2.6, maxf(s.z, 0.3)), "reboco_sujo", false)


func _exterior() -> void:
	var k := "reboco_sujo"
	var t := 0.25
	# Térreo (cobre a borda da laje: vai até F2).
	wall_x(Z1, X0, X1, F2, k, [[0.0, 1.2, 0.0, 2.3]], t)        # frente, porta principal
	# Fundos: porta da lavanderia + as 3 bocas do duto de baixo (quartinho, banheiro, cozinha).
	var gh := [[-4.5, 1.0, 0.0, 2.2]]
	for gx in DUCT_T_GRATES:
		gh.append([gx, VENT_W, 0.0, VENT_H])
	for px in CasaraoExtras.PEEK_T:  # frestas de espiar (do duto para o cômodo)
		gh.append([px, CasaraoExtras.PEEK_W, CasaraoExtras.PEEK_Y0, CasaraoExtras.PEEK_Y1])
	wall_x(Z0, X0, X1, F2, k, gh, t)
	# Oeste: portas para a ala oeste (rodada 16).
	var wh := []
	for wz in CasaraoOeste.HOUSE_DOORS_G:
		wh.append(_hole(wz))
	wall_z(X0, Z0, Z1, F2, k, wh, t)
	# Leste: agora dá para a ala de serviço (CasaraoAla): porta da cozinha e da sala de jantar.
	wall_z(X1, Z0, Z1, F2, k, [_hole(-21.0), _hole(-17.0)], t)
	# 2º andar (a jaula tem as próprias paredes no canto sudoeste).
	wall_x(Z1, -6, X1, H2 + 0.1, k, [], t, up)
	var uh := []
	for gx in DUCT_U_GRATES:  # bocas do duto U (2º andar, fundos)
		uh.append([gx, VENT_W, 0.0, VENT_H])
	wall_x(Z0, X0, X1, H2 + 0.1, k, uh, t, up)
	var wuh := []
	for wz in CasaraoOeste.HOUSE_DOORS_U:
		wuh.append(_hole(wz))
	wall_z(X0, Z0, -18, H2 + 0.1, k, wuh, t, up)
	var eh := []
	for gz in DUCT_S_GRATES:
		eh.append([gz, VENT_W, 0.0, VENT_H])
	wall_z(X1, Z0, Z1, H2 + 0.1, k, eh, t, up)  # leste: bocas do duto de cima
	# Janelas pregadas (por dentro e por fora: moldura escura + tábuas atravessadas).
	for wx in [-7.5, 7.5]:
		_boarded_window(Vector3(wx, 1.0, Z1), true)
	# 2º andar da frente: só a da direita (a da esquerda caía dentro da jaula e brigava
	# com a parede dela).
	_boarded_window(Vector3(7.5, F2 + 1.0, Z1), true)
	# Fundos do 2º andar: mais altas (embaixo delas passa o duto U, por fora).
	for wx in [-7.5, 4.0, 9.0]:
		_boarded_window(Vector3(wx, F2 + 1.45, Z0), true)
	# Oeste: só a da sala (o resto agora dá para a ala oeste).
	for wz in [-15.0]:
		_boarded_window(Vector3(X0, 1.0, wz), false)
	_boarded_window(Vector3(X1, 1.0, -14.0), false)  # jantar (o resto do leste é a ala)
	# Varanda da frente.
	box(Vector3(0, 0.04, Z1 + 1.4), Vector3(16, 0.08, 2.8), "tabua_escura", false)
	for px in [-7.8, -2.0, 2.0, 7.8]:
		box(Vector3(px, 1.5, Z1 + 2.6), Vector3(0.16, 3.0, 0.16), "madeira")
	box(Vector3(0, 3.05, Z1 + 1.4), Vector3(16.4, 0.1, 3.0), "telha", false)


## Janela pregada: vão escuro (sem buraco de verdade) + 3 tábuas tortas, dos dois lados.
var windows: Array = []  ## [centro do peitoril, corre em X] de cada janela pregada (cortinas)

func _boarded_window(c: Vector3, along_x: bool) -> void:
	windows.append([c, along_x])
	var w := 1.1
	var h := 1.1
	for side in [-1.0, 1.0]:
		var off := (Vector3(0, 0, side * 0.14) if along_x else Vector3(side * 0.14, 0, 0))
		var sz := Vector3(w, h, 0.02) if along_x else Vector3(0.02, h, w)
		box(c + off + Vector3(0, h / 2.0, 0), sz, "liso", false, 1, Color(0.02, 0.02, 0.025))
		for i in 3:
			var plank := box(c + off * 1.2 + Vector3(0, 0.2 + i * 0.36, 0),
				Vector3(w + 0.3, 0.16, 0.04) if along_x else Vector3(0.04, 0.16, w + 0.3), "madeira", false)
			if along_x:
				plank.rotation.z = rng.randf_range(-0.18, 0.18)
			else:
				plank.rotation.x = rng.randf_range(-0.18, 0.18)


func _roof() -> void:
	roof(Vector3(0, F2 + H2 + 0.15, (Z0 + Z1) / 2.0), (X1 - X0) + 1.6, (Z1 - Z0) + 1.6, 3.0)


# --- dutos de ventilação -------------------------------------------------------------------
# Correm POR FORA das paredes (caixas de chapa grudadas na casa), com bocas abertas rentes
# ao chão dos cômodos. Só cabe agachado (1,2 m). O Corpo-Seco não tem navmesh aqui dentro:
# ele só entra atrás do jogador (ver CorpoSeco._chase / _vent_tick).

const VENT_W := 0.9
const VENT_H := 1.2
## x das bocas no térreo (quartinho debaixo da escada, banheiro, cozinha). Rodada 15: o duto
## começa DEPOIS da porta dos fundos (x -4,5); antes passava na frente dela e a porta dava no duto.
const DUCT_T_GRATES := [-1.75, 1.2, 10.5]
const DUCT_T_X0 := -2.7
## z das bocas no 2º andar. Só o depósito (rodada 13: o Nick tirou a boca do quarto
## pregado; o duto de cima virou só o atalho para descer ao térreo pelo poço).
const DUCT_S_GRATES := [-13.5]
## Rodada 16: duto U (2º andar, fundos). Começa em x -11,6 (trecho sem saída atrás de uma
## grade parafusada, ver CasaraoDutos) e tem boca no corredor de cima em x -6.
const DUCT_U_X0 := -11.6
const DUCT_U_GRATES := [-6.0]
## z da boca lateral do duto S que dá no quarto lacrado (em cima da ala).
const LACRADO_GRATE_Z := -24.5

var vents: Array = []   ## cada duto: {"a", "b", "grates": [{"room", "duct"}], "area"}


func _vents() -> void:
	var wall_out := 0.125  # meia espessura da parede de fora
	var inner := 1.2       # largura interna do duto
	var e := inner / 2.0 + 0.06  # da linha do duto até a face de fora da chapa
	# T: térreo, atrás da parede dos fundos (z < -28), do quartinho (x -2,7) até a ala (21,5).
	# U (rodada 16): 2º andar, atrás da parede dos fundos, de x -11,6 até o canto leste.
	# S: 2º andar, por fora da parede leste, em cima da laje da ala, até z -12,5.
	# U e S se juntam no canto (12,7; -28,7): ali tem um POÇO que desce para o T, fechado
	# por uma tampa parafusada (só abre com a chave de fenda). Só desce: não dá para subir.
	var zc := Z0 - wall_out - inner / 2.0
	var xc := X1 + wall_out + inner / 2.0
	shaft_at = Vector3(xc, 0.0, zc)
	var t := _duct(Vector3(DUCT_T_X0, 0.0, zc), Vector3(21.5, 0.0, zc), true, inner, Vector3.INF, shaft_at)
	for gx in DUCT_T_GRATES:
		_grate_frame(Vector3(gx, 0.0, Z0), true)
		t.grates.append({"room": Vector3(gx, 0.1, Z0 + 0.9), "duct": Vector3(gx, 0.1, zc)})
		_vent_glow(Vector3(gx, 0.6, zc))
	# U: cobre o canto do poço (o buraco da tampa fica no piso dele). Sem escoras: embaixo
	# dele passa o T.
	var u := _duct(Vector3(DUCT_U_X0, F2, zc), Vector3(xc, F2, zc), true, inner, shaft_at, Vector3.INF, false,
		{"ext_b": e})
	for gx in DUCT_U_GRATES:
		_grate_frame(Vector3(gx, F2, Z0), true)
		u.grates.append({"room": Vector3(gx, F2 + 0.1, Z0 + 0.9), "duct": Vector3(gx, F2 + 0.1, zc)})
		_vent_glow(Vector3(gx, F2 + 0.6, zc))
	# S: começa colado no U (sem tampa nessa ponta). Boca lateral para o quarto lacrado.
	var s := _duct(Vector3(xc, F2, zc + e), Vector3(xc, F2, -12.5), false, inner, Vector3.INF, Vector3.INF, false,
		{"ext_a": 0.0, "cap_a": false, "side_holes": [LACRADO_GRATE_Z]})
	_shaft(xc, zc)
	for gz in DUCT_S_GRATES:
		_grate_frame(Vector3(X1, F2, gz), false)
		s.grates.append({"room": Vector3(X1 - 0.9, F2 + 0.1, gz), "duct": Vector3(xc, F2 + 0.1, gz)})
		_vent_glow(Vector3(xc, F2 + 0.6, gz))


## Laje do duto (piso ou teto) de a até b (+0,5 m nas pontas), com um buraco de 1,2 m
## em `hole` (se não for INF).
func _split_slab(a: Vector3, b: Vector3, along_x: bool, y: float, width: float, th: float,
		collide: bool, tint: Color, hole: Vector3, ext_a := 0.5, ext_b := 0.5) -> void:
	var ax := 0 if along_x else 2
	var lo := a[ax] - ext_a  # (a sempre antes de b no eixo)
	var hi := b[ax] + ext_b
	var spans := [[lo, hi]]
	if hole != Vector3.INF:
		spans = [[lo, hole[ax] - 0.6], [hole[ax] + 0.6, hi]]
	for sp in spans:
		var l: float = sp[1] - sp[0]
		if l <= 0.01:
			continue
		var mid: float = (sp[0] + sp[1]) / 2.0
		var c := Vector3(mid, y, a.z) if along_x else Vector3(a.x, y, mid)
		var size := Vector3(l, th, width) if along_x else Vector3(width, th, l)
		box(c, size, "metal", collide, 1, tint)


## Poço vertical entre o duto de cima (S) e o de baixo (T), com a tampa parafusada no
## piso do S. Com a chave de fenda: zoom, 4 parafusos, a tampa sai; aí o jogador cai.
var hatch_open := false

func _shaft(xc: float, zc: float) -> void:
	var metal := Color(0.5, 0.5, 0.48)
	var y0 := VENT_H + 0.06
	var h := F2 - 0.06 - y0
	for d in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
		var size := Vector3(0.06, h, 1.32) if d.x != 0.0 else Vector3(1.32, h, 0.06)
		box(Vector3(xc, y0 + h / 2.0, zc) + d * 0.63, size, "metal", true, 1, metal)
	# Tampa: moldura + grade, com colisão (dá para andar por cima até abrir).
	var hatch := Node3D.new()
	add_child(hatch)
	hatch.position = Vector3(xc, F2, zc)
	var col := _solid(hatch, Vector3(0, -0.03, 0), Vector3(1.2, 0.06, 1.2))
	var iron := _iron_mat(Color(0.25, 0.25, 0.25))
	for i in 7:
		_bar(hatch, Vector3(-0.55, 0.01, -0.54 + i * 0.18), Vector3(0.55, 0.01, -0.54 + i * 0.18), 0.012, iron)
	for sx in [-1.0, 1.0]:
		box(Vector3(sx * 0.58, 0.01, 0), Vector3(0.05, 0.03, 1.2), "metal", false, 1, Color(0.25, 0.25, 0.25), hatch)
		box(Vector3(0, 0.01, sx * 0.58), Vector3(1.2, 0.03, 0.05), "metal", false, 1, Color(0.25, 0.25, 0.25), hatch)
		for sz in [-1.0, 1.0]:
			box(Vector3(sx * 0.55, 0.03, sz * 0.55), Vector3(0.03, 0.01, 0.03), "metal", false, 1, Color(0.6, 0.55, 0.4), hatch)  # parafuso
	var it := Interactable.create(self, Vector3(xc, F2 + 0.1, zc), Vector3(1.2, 0.25, 1.2), "Tampa parafusada")
	it.set_meta("passo", "tampa_poco")
	it.prompt_func = func() -> String:
		return "Desparafusar a tampa (chave de fenda)" if Game.holding("chave_fenda") else "Tampa parafusada"
	it.used.connect(func(pl):
		if not Game.holding("chave_fenda"):
			Game.say("Tem quatro parafusos segurando. Com a unha não vai.")
			return
		var p := pl as Player
		p.input_enabled = false
		p.zoom_to(hatch.global_position, 35.0, 0.4)
		await get_tree().create_timer(0.4).timeout
		await p.tool_anim(hatch.global_position, 4)
		it.queue_free()
		col.set_deferred("disabled", true)
		hatch_open = true
		var tw := create_tween().set_trans(Tween.TRANS_SINE)
		tw.tween_property(hatch, "position", hatch.position + Vector3(0, 0.05, 0.62), 0.4)
		tw.parallel().tween_property(hatch, "rotation:x", -1.5, 0.4)
		Sfx.play("arrastar", -2.0)
		Game.say("A tampa soltou. Dá para descer por aqui... mas subir de volta, não.")
		await tw.finished
		p.zoom_reset(0.4)
		p.input_enabled = true)


## Caixa de chapa do duto entre `a` e `b` (piso na altura de a.y). Devolve o Dictionary
## do duto e registra uma Area3D que marca o jogador como "dentro do duto".
var shaft_at := Vector3.INF  ## canto onde o poço liga o duto de cima ao de baixo


## `floor_hole` / `ceil_hole`: ponto da linha do duto onde fica o buraco do poço (1,2 m)
## no piso / no teto. `supports`: escoras até o chão (não no S, que fica sobre a ala).
func _duct(a: Vector3, b: Vector3, along_x: bool, inner: float, floor_hole := Vector3.INF,
		ceil_hole := Vector3.INF, supports := true, opt := {}) -> Dictionary:
	# opt (rodada 16): ext_a/ext_b = quanto a chapa passa das pontas (0,5); cap_a/cap_b =
	# tampa na ponta; out = lado de fora (+1/-1; padrão: T/U ao norte, S a leste);
	# side_holes = posições no eixo onde a chapa de fora tem uma boca (outro cômodo).
	var ext_a: float = opt.get("ext_a", 0.5)
	var ext_b: float = opt.get("ext_b", 0.5)
	var ax := 0 if along_x else 2
	var lo: float = a[ax] - ext_a
	var hi: float = b[ax] + ext_b
	var length := hi - lo
	var mid := (lo + hi) / 2.0
	var c := a
	c[ax] = mid
	var th := 0.06
	var metal := Color(0.55, 0.56, 0.55)
	var axis := Vector3(1, 0, 0) if along_x else Vector3(0, 0, 1)
	var sz_len := axis * length
	var across := Vector3(0, 0, 1) if along_x else Vector3(1, 0, 0)
	# Piso (com colisão: no 2º andar ele fica pendurado), teto e parede de fora.
	if absf(a.y) < 0.5:
		# Térreo: quem segura é o chão do sítio (piso visual 4 cm acima da grama, sem degrau).
		_split_slab(a, b, along_x, 0.06 - th / 2.0, inner + th * 2.0, th, false, metal.darkened(0.3), floor_hole, ext_a, ext_b)
	else:
		_split_slab(a, b, along_x, a.y - th / 2.0, inner + th * 2.0, th, true, metal.darkened(0.3), floor_hole, ext_a, ext_b)
	_split_slab(a, b, along_x, a.y + VENT_H + th / 2.0, inner + th * 2.0, th, true, metal, ceil_hole, ext_a, ext_b)
	var out_sign: float = opt.get("out", -1.0 if along_x else 1.0)  # T/U ao norte (-Z) da casa; S a leste (+X)
	var wall_line := c + across * out_sign * (inner / 2.0 + th / 2.0) + Vector3(0, VENT_H / 2.0, 0)
	var cuts: Array = [lo]
	for hp in opt.get("side_holes", []):
		cuts.append(float(hp) - VENT_W / 2.0)
		cuts.append(float(hp) + VENT_W / 2.0)
	cuts.append(hi)
	for i in range(0, cuts.size(), 2):
		var l0: float = cuts[i]
		var l1: float = cuts[i + 1]
		if l1 - l0 < 0.01:
			continue
		var wc := wall_line
		wc[ax] = (l0 + l1) / 2.0
		box(wc, axis * (l1 - l0) + across * th + Vector3(0, VENT_H, 0), "metal", true, 1, metal)
	# Tampas nas pontas.
	for k in 2:
		if not opt.get("cap_a" if k == 0 else "cap_b", true):
			continue
		var cp := c
		cp[ax] = lo if k == 0 else hi
		box(cp + Vector3(0, VENT_H / 2.0, 0), across * (inner + th * 2.0) + axis * th + Vector3(0, VENT_H, 0), "metal", true, 1, metal)
	# Emendas da chapa (faixas escuras a cada 1,5 m) e suportes (no 2º andar).
	var n := int(length / 1.5)
	for i in n:
		var p := a.lerp(b, float(i) / maxf(n - 1, 1))
		box(p + Vector3(0, VENT_H + th + 0.01, 0), across * (inner + th * 2.0 + 0.02) + (Vector3(0.06, 0.02, 0) if along_x else Vector3(0, 0.02, 0.06)),
			"metal", false, 1, metal.darkened(0.5))
		if supports and a.y > 0.5 and i % 2 == 0:
			box(Vector3(p.x, a.y / 2.0, p.z) + across * out_sign * 0.3, Vector3(0.08, a.y, 0.08), "madeira", true)  # escora
	# Área "dentro do duto".
	var area := Area3D.new()
	area.collision_layer = 0
	area.collision_mask = 2  # jogador
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = sz_len + across * inner + Vector3(0, VENT_H, 0)
	cs.shape = sh
	area.add_child(cs)
	add_child(area)
	area.position = c + Vector3(0, VENT_H / 2.0, 0)
	var v := {"a": a, "b": b, "grates": [], "area": area}
	area.body_entered.connect(func(body):
		if body is Player:
			body.in_vent = v)
	area.body_exited.connect(func(body):
		if body is Player and body.in_vent == v:
			body.in_vent = null
			# Na emenda de dois dutos (U com S) as áreas se sobrepõem: continua no outro.
			for o in vents:
				if o != v and (o.area as Area3D).overlaps_body(body):
					body.in_vent = o)
	vents.append(v)
	return v


## Clarão fraco que entra pela boca (para dar para ver alguma coisa lá dentro).
func _vent_glow(at: Vector3) -> void:
	var l := OmniLight3D.new()
	l.light_color = Color(0.75, 0.7, 0.6)
	l.light_energy = 0.08  # rodada 13: quase nada, a lanterna é obrigatória
	l.omni_range = 2.5
	add_child(l)
	l.position = at


## Moldura da boca do duto (a grade arrancada fica no chão, encostada).
func _grate_frame(c: Vector3, along_x: bool, inside_sign := 1.0) -> void:
	var iron := Color(0.22, 0.22, 0.22)
	var w := VENT_W
	# A moldura fica um pouco PARA DENTRO do vão e é mais funda que a parede (0,34 x 0,25):
	# assim nenhuma face dela coincide com as faces do buraco da parede (antes as duas
	# ficavam no mesmo plano e "brigavam", piscando).
	var d := 0.34
	for side in [-1.0, 1.0]:
		var off := Vector3(side * (w / 2.0 - 0.02), VENT_H / 2.0, 0) if along_x else Vector3(0, VENT_H / 2.0, side * (w / 2.0 - 0.02))
		box(c + off, Vector3(0.08, VENT_H, d) if along_x else Vector3(d, VENT_H, 0.08), "metal", false, 1, iron)
	box(c + Vector3(0, VENT_H - 0.02, 0), Vector3(w + 0.04, 0.08, d) if along_x else Vector3(d, 0.08, w + 0.04), "metal", false, 1, iron)
	# Grade solta no chão, do lado de dentro da casa.
	var inside := (Vector3(0, 0, 0.45) if along_x else Vector3(-0.45, 0, 0)) * inside_sign
	var g := Node3D.new()
	add_child(g)
	g.position = c + inside + Vector3(0.5 if along_x else 0.0, 0.05, 0.0 if along_x else 0.5)
	g.rotation.y = rng.randf_range(-0.4, 0.4) + (0.0 if along_x else PI / 2.0)
	for i in 6:
		_bar(g, Vector3(-0.4, 0, -0.45 + i * 0.18), Vector3(0.4, 0, -0.45 + i * 0.18), 0.012, _iron_mat(iron))


# --- escada --------------------------------------------------------------------------------

func _stairs() -> void:
	var run := STAIR_Z_LOW - STAIR_Z_TOP       # 5,6 m
	var rise := F2                             # 3,2 m
	# Rampa invisível (só colisão): CharacterBody não sobe degrau, mas sobe rampa até 45°.
	# É uma CUNHA maciça até o chão: com uma rampa fina, o navmesh achava chão embaixo
	# dela e o Corpo-Seco se perdia no meio da escada (ia e voltava).
	var ramp := StaticBody3D.new()
	ramp.collision_mask = 0
	var cs := CollisionShape3D.new()
	var sh := ConvexPolygonShape3D.new()
	var xa := STAIR_X0 + 0.08
	var xb := STAIR_X1 - 0.08
	sh.points = PackedVector3Array([
		Vector3(xa, -0.05, STAIR_Z_LOW + 0.1), Vector3(xb, -0.05, STAIR_Z_LOW + 0.1),
		Vector3(xa, -0.05, STAIR_Z_TOP), Vector3(xb, -0.05, STAIR_Z_TOP),
		Vector3(xa, rise, STAIR_Z_TOP), Vector3(xb, rise, STAIR_Z_TOP)])
	cs.shape = sh
	ramp.add_child(cs)
	add_child(ramp)
	var mid := Vector3((STAIR_X0 + STAIR_X1) / 2.0, rise / 2.0, (STAIR_Z_LOW + STAIR_Z_TOP) / 2.0)
	var width := STAIR_X1 - STAIR_X0 - 0.16
	# Degraus (visuais): 16 de 20 cm.
	var steps := 16
	for i in steps:
		var z_front := STAIR_Z_LOW - i * run / steps
		var y_top := (i + 1) * rise / steps
		box(Vector3(mid.x, y_top / 2.0, z_front - run / steps / 2.0), Vector3(width, y_top, run / steps),
			"tabua_escura" if i % 2 == 0 else "madeira", false)
	# Corrimão na parede.
	_bar(self, Vector3(STAIR_X1 - 0.12, 0.95, STAIR_Z_LOW), Vector3(STAIR_X1 - 0.12, F2 + 0.95, STAIR_Z_TOP), 0.025,
		Tex.mat("madeira", Vector2.ONE, Color(0.6, 0.45, 0.3)))


# --- saídas trancadas ----------------------------------------------------------------------

## Porta de fora: folha de madeira numa dobradiça, colisor e um link de navegação (desligado
## até a porta abrir; o navmesh foi assado com ela fechada).
func _exit_door(center: Vector3, width: float, height: float, inside_dir: Vector3) -> Dictionary:
	var hinge := Node3D.new()
	add_child(hinge)
	hinge.position = center + Vector3(-width / 2.0, 0, 0)
	box(Vector3(width / 2.0, height / 2.0, 0), Vector3(width, height, 0.06), "tabua_escura", false, 1, Color(0.9, 0.85, 0.8), hinge)
	box(Vector3(width - 0.12, 1.05, 0.05 * signf(inside_dir.z)), Vector3(0.05, 0.05, 0.05), "metal", false, 1, Color(0.55, 0.5, 0.35), hinge)
	var col := _solid(self, center + Vector3(0, height / 2.0, 0), Vector3(width, height, 0.12))
	_exit_cols.append(col)
	var link := NavigationLink3D.new()
	link.start_position = center + inside_dir * 1.2
	link.end_position = center - inside_dir * 1.2
	link.bidirectional = true
	link.enabled = false
	add_child(link)
	_links.append(link)
	return {"hinge": hinge, "col": col, "link": link}


func _open_exit(d: Dictionary, swing: float) -> void:
	(d.col as CollisionShape3D).set_deferred("disabled", true)
	(d.link as NavigationLink3D).enabled = true
	var tw := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func() -> void: Sfx.play("porta_abre", 0.0))
	tw.tween_property(d.hinge, "rotation:y", swing, 1.2)
	if not opened:
		opened = true
		house_opened.emit()


func _front_door() -> void:
	var c := Vector3(0, 0, Z1)
	var d := _exit_door(c, 1.2, 2.3, Vector3(0, 0, -1))
	var it := Interactable.create(self, c + Vector3(0, 1.1, -0.2), Vector3(1.2, 2.2, 0.3), "Porta da frente")
	it.set_meta("passo", "frente")
	it.prompt_func = func() -> String:
		return "Destrancar a porta da frente" if Game.holding("chave_porta") else "Porta da frente"
	it.used.connect(func(_p):
		if not Game.holding("chave_porta"):
			Game.say("Trancada. A fechadura é grande, de chave antiga.")
			Sfx.play("porta_trancada", -6.0)
			return
		Game.take_item("chave_porta")
		Sfx.play("chaves", -4.0)
		Game.emit_noise(c, 6.0)
		_open_exit(d, -1.7)
		it.queue_free())


func _back_door() -> void:
	var c := Vector3(-4.5, 0, Z0)
	var d := _exit_door(c, 1.0, 2.2, Vector3(0, 0, 1))
	var boards := _boards(c + Vector3(0, 0, 0.2), true, 1.3)
	var it := Interactable.create(self, c + Vector3(0, 1.1, 0.3), Vector3(1.2, 2.2, 0.3), "Tábuas pregadas")
	it.set_meta("passo", "fundos")
	it.prompt_func = func() -> String:
		return "Arrancar as tábuas (faz barulho)" if Game.holding("pe_de_cabra") else "Tábuas pregadas"
	it.used.connect(func(pl):
		if not Game.holding("pe_de_cabra"):
			Game.say("Pregaram a porta por dentro. Na mão não sai.")
			return
		await (pl as Player).tool_anim(c + Vector3(0, 1.1, 0.25), 2)
		Sfx.play("tabua", 3.0)
		Game.emit_noise(c, 22.0)
		Game.say("As tábuas estalam alto. A porta dos fundos abriu.")
		boards.queue_free()
		_open_exit(d, 1.7)
		it.queue_free())


## Quarto pregado (2º andar): tábuas por fora da porta. Lá dentro está o revólver.
func _pregado_door() -> void:
	var c := Vector3(9.0, F2, -26.0)
	var boards := _boards(c + Vector3(0, 0, -0.12), true, 1.2)
	var col := _solid(self, c + Vector3(0, 1.05, 0), Vector3(1.0, 2.1, 0.12))
	_exit_cols.append(col)
	var link := NavigationLink3D.new()
	link.start_position = c + Vector3(0, 0, -1.0)
	link.end_position = c + Vector3(0, 0, 1.0)
	link.bidirectional = true
	link.enabled = false
	add_child(link)
	var it := Interactable.create(self, c + Vector3(0, 1.1, -0.3), Vector3(1.2, 2.2, 0.3), "Porta pregada")
	it.set_meta("passo", "pregado")
	it.prompt_func = func() -> String:
		return "Arrancar as tábuas (faz barulho)" if Game.holding("pe_de_cabra") else "Porta pregada"
	it.used.connect(func(pl):
		if not Game.holding("pe_de_cabra"):
			Game.say("Pregaram essa porta por fora. Alguém não queria que nada saísse daí.")
			return
		await (pl as Player).tool_anim(c + Vector3(0, 1.1, -0.2), 2)
		Sfx.play("tabua", 3.0)
		Game.emit_noise(c, 22.0)
		boards.queue_free()
		col.set_deferred("disabled", true)
		link.enabled = true
		pregado_door.locked_by = ""  # sem as tábuas, a porta de verdade abre normal
		it.queue_free())


## Tábuas atravessadas num vão de porta (com pregos). Devolve o nó para sumir com elas.
func _boards(c: Vector3, along_x: bool, w: float) -> Node3D:
	var n := Node3D.new()
	add_child(n)
	n.position = c
	for i in 4:
		var y := 0.35 + i * 0.5
		var p := box(Vector3(0, y, 0), Vector3(w + 0.3, 0.18, 0.05) if along_x else Vector3(0.05, 0.18, w + 0.3), "madeira", false, 1, Color.WHITE, n)
		p.rotation.z = rng.randf_range(-0.25, 0.25) if along_x else 0.0
		for sx in [-1.0, 1.0]:
			box(Vector3(sx * w * 0.5, y, 0.03), Vector3(0.025, 0.025, 0.02), "metal", false, 1, Color(0.3, 0.3, 0.3), n)
	return n


# --- móveis --------------------------------------------------------------------------------

func _furnish_ground() -> void:
	var y := 0.06  # topo do piso do térreo
	# SALA: sofá rasgado virado para a TV de tubo, poltrona, estante de livros, tapete,
	# cadeira de balanço.
	_sofa(Vector3(-11.42, y, -15.0), PI / 2.0)
	_sofa(Vector3(-9.3, y, -12.6), PI, 1, Color(0.3, 0.32, 0.25))
	_tv_rack(Vector3(-3.3, y, -16.9), -PI / 2.0, atan2(-8.0, 1.9))
	_bookshelf(Vector3(-11.7, y, -12.75), PI / 2.0, 0.8, 2.0, 0.35)
	_rocking_chair(Vector3(-6.0, y, -17.3), PI * 0.8)
	# HALL: aparador com gavetas, cabideiro com casaco, espelho quebrado.
	_dresser(Vector3(-2.875, y, -13.5), PI / 2.0, 1.4, 0.9, 0.4, 2, Color.WHITE, "aparador_hall")
	_coat_rack(Vector3(2.6, y, -12.6))
	# JANTAR: mesa comprida (esconderijo embaixo), cadeiras, cristaleira com louça.
	_table_hide(Vector3(7.5, 0, -15.0))
	for i in 3:
		# Cadeiras só do lado de trás (pela frente se entra embaixo da mesa).
		_chair(Vector3(6.3 + i * 1.2, y, -16.0), 0.0)
	_cristaleira(Vector3(11.625, y, -15.0), -PI / 2.0)
	# CORREDOR: aparador.
	_dresser(Vector3(4.0, y, -19.725), 0.0, 1.4, 0.9, 0.4, 2, Color.WHITE, "aparador_corredor")
	# ESCRITÓRIO: escrivaninha com máquina de escrever e luminária, cadeira, estante,
	# guarda-roupa (esconderijo).
	_table(Vector3(-9.0, y, -27.45), 0.0, 1.8, 0.8, 0.78, true)
	_typewriter(Vector3(-9.4, y + 0.78, -27.5))
	_desk_lamp(Vector3(-8.3, y + 0.78, -27.6))
	_chair(Vector3(-9.0, y, -26.6), PI)
	_bookshelf(Vector3(-11.7, y, -23.0), PI / 2.0, 2.4, 2.2, 0.35)
	_wardrobe(Vector3(-6.6, 0.06, -22.5), PI)
	# LAVANDERIA: tanque de cimento, máquina de lavar velha, varal com panos.
	_washtub(Vector3(-5.925, y, -24.0), PI / 2.0)
	_washing_machine(Vector3(-3.5, y, -21.0), -PI / 2.0)
	_bar(self, Vector3(-5.9, 2.3, -22.0), Vector3(-3.1, 2.3, -22.0), 0.005, _iron_mat(Color(0.5, 0.5, 0.5)))
	for k in 3:
		box(Vector3(-5.3 + k * 0.8, 1.95, -22.0), Vector3(0.45, 0.7, 0.01), "pano", false, 1, [Color(0.5, 0.48, 0.42), Color(0.3, 0.28, 0.35), Color(0.45, 0.2, 0.18)][k])
	# QUARTINHO debaixo da escada: baú (esconderijo), vassoura e balde.
	# O baú fica encostado na parede do fundo (x -0,5), de frente para a porta: antes ele
	# ficava atravessado logo depois da porta e não sobrava espaço para o jogador entrar.
	_chest(self, Vector3(-0.92, 0.06, -27.0), -PI / 2.0)
	_bar(self, Vector3(-2.8, 0.06, -26.2), Vector3(-2.88, 1.3, -26.0), 0.015, Tex.mat("madeira"))
	cyl(self, Vector3(-2.65, y + 0.15, -27.75), 0.15, 0.12, 0.3, "metal", Color(0.5, 0.5, 0.5), 10)
	# DESPENSA: prateleiras com potes, latas e sacos.
	_bookshelf(Vector3(1.25, y, -23.725), 0.0, 2.6, 2.0, 0.4, "pantry")
	_bookshelf(Vector3(-0.225, y, -22.4), PI / 2.0, 2.0, 2.0, 0.4, "pantry")
	# BANHEIRO de baixo: privada (a caixa dela esconde coisas) e pia.
	_toilet(Vector3(2.3, y, -27.875), 0.0, "privada_baixo")
	_sink(Vector3(0.45, y, -27.875), 0.0)
	# COZINHA: fogão a lenha, mesa com cadeiras (uma caída), pia, armário alto (esconderijo).
	_wood_stove(Vector3(11.4, y, -24.0), -PI / 2.0)
	_table(Vector3(7.5, y, -24.5), 0.0, 2.0, 1.1, 0.78)
	_chair(Vector3(6.9, y, -23.6), PI)
	_chair(Vector3(8.1, y, -25.4), 0.0)
	_chair(Vector3(8.7, y, -23.4), 2.0, true)
	_kitchen_counter(Vector3(6.5, y, -27.875), 0.0)
	_wardrobe(Vector3(3.6, 0.06, -24.2), 0.0)
	# O alçapão de verdade (rodada 23) fica em CasaraoSegredos._trapdoor.


func _furnish_upper() -> void:
	var y := F2
	# CASAL: cama de casal (esconderijo embaixo), guarda-roupa, cômoda, criado-mudo.
	# (A cama fica longe da porta do corredor, em x -7,5: antes ela tampava a passagem.)
	_bed_hide(Vector3(-9.9, y, -24.8), 1.8, 2.2, 0.0)
	_dresser(Vector3(-11.5, y, -25.65), 0.0, 0.5, 0.6, 0.45, 2, Color.WHITE, "criado_casal")
	_wardrobe(Vector3(-11.4, y + 0.06, -20.0), 0.0)
	_dresser(Vector3(-3.325, y, -21.0), -PI / 2.0, 1.4, 1.0, 0.5, 3, Color.WHITE, "comoda_casal")
	# COSTURA: mesa com máquina de costura, cadeira, manequim, cesto de panos.
	_table(Vector3(-4.5, y, -17.6), 0.0, 1.2, 0.6, 0.78)
	_sewing_machine(Vector3(-4.8, y + 0.78, -17.65))
	_chair(Vector3(-4.6, y, -16.9), PI)
	_mannequin(Vector3(-1.6, y, -13.2))
	cyl(self, Vector3(-5.4, y + 0.25, -12.7), 0.28, 0.22, 0.5, "palha", Color.WHITE, 10)
	# Cômoda da costura (gavetas de linhas e retalhos), encostada na parede da frente.
	_dresser(Vector3(-3.0, y, -12.35), PI, 1.0, 0.85, 0.45, 3, Color(0.85, 0.75, 0.65), "comoda_costura")
	box(Vector3(-5.35, y + 0.52, -12.7), Vector3(0.3, 0.08, 0.25), "pano", false, 1, Color(0.45, 0.2, 0.2))
	# CRIANÇAS: duas caminhas, baú de brinquedos (esconderijo), boneca no chão.
	_single_bed(Vector3(2.4, y, -24.95), 0.0, Color(0.4, 0.45, 0.55))
	_single_bed(Vector3(5.6, y, -24.95), 0.0, Color(0.55, 0.4, 0.45))
	_chest(self, Vector3(4.0, y + 0.06, -19.7), PI)
	_doll(Vector3(3.2, y + 0.07, -21.5))
	# PREGADO: cama manchada (esconderijo embaixo), criado-mudo (o revólver fica aqui).
	_bed_hide(Vector3(10.0, y, -23.0), 1.2, 2.0, 0.0)
	_dresser(Vector3(8.0, y, -25.0), 0.0, 0.5, 0.6, 0.45, 2, Color.WHITE, "criado_pregado")
	# BANHEIRO de cima: banheira (esconderijo), pia (o ralo esconde coisas), privada.
	_bathtub(Vector3(3.6, y, -12.95))
	_sink(Vector3(5.875, y, -17.0), -PI / 2.0, "ralo_cima")
	_toilet(Vector3(2.0, y, -18.925), 0.0, "privada_cima")
	# DEPÓSITO: piano, poltrona e espelho cobertos com lençol, caixas, baú (esconderijo).
	_covered_piano(Vector3(9.0, y, -18.65), 0.0)
	_covered_armchair(Vector3(11.2, y, -14.6), -PI / 2.0 - 0.3)
	_covered_mirror(Vector3(6.1, y, -16.0), PI / 2.0)
	_carton(Vector3(11.35, y, -18.4), 0.1, Vector3(0.7, 0.7, 0.7))
	_carton(Vector3(11.35, y + 0.7, -18.4), -0.2, Vector3(0.5, 0.45, 0.5), true)
	_carton(Vector3(10.6, y, -18.5), 0.3, Vector3(0.5, 0.5, 0.5))
	_chest(self, Vector3(9.0, y + 0.06, -12.75), PI)
	# CORREDORES de cima: cômoda.
	_dresser(Vector3(-10.0, y, -27.675), 0.0, 1.4, 0.9, 0.4, 3, Color.WHITE, "comoda_corredor")


## Cristaleira trancada (louça atrás do vidro). A chave pequena (de dentro da boneca)
## abre: as portas de vidro giram e o pé de cabra está na prateleira de baixo.
func _cristaleira(at: Vector3, yaw: float) -> void:
	var n := _bookshelf(at, yaw, 1.6, 2.0, 0.5, "china")
	var doors: Array = n.get_meta("doors", [])
	var it := Interactable.create(self, n.to_global(Vector3(0, 1.0, 0.3)), Vector3(1.6, 1.9, 0.3), "Cristaleira trancada")
	it.set_meta("passo", "cristaleira")
	it.prompt_func = func() -> String:
		return "Abrir a cristaleira (chave pequena)" if Game.holding("chave_pequena") else "Cristaleira trancada"
	it.used.connect(func(_p):
		if not Game.holding("chave_pequena"):
			Game.say("Trancada. A fechadura é minúscula, de chave de brinquedo.")
			return
		Game.take_item("chave_pequena")
		Sfx.play("clique", -4.0)
		it.queue_free()
		for k in doors.size():
			var d: Node3D = doors[k]
			var tw := create_tween().set_trans(Tween.TRANS_SINE)
			tw.tween_property(d, "rotation:y", (-1.0 if k == 0 else 1.0) * 1.7, 0.8)
		Game.say("Destrancou. Tem um pé de cabra escondido atrás da louça.")
		# O pé de cabra na prateleira de baixo (vira um item normal).
		cristaleira_spot = n.to_global(Vector3(0, 0.115, 0.05))
		cristaleira_opened.emit())


signal cristaleira_opened
var cristaleira_spot := Vector3.ZERO


# --- peças específicas da casa -------------------------------------------------------------

func _rocking_chair(at: Vector3, yaw: float) -> void:
	_chair(at + Vector3(0, 0.06, 0), yaw)
	var n := _node(at, yaw)
	for sx in [-0.2, 0.2]:
		var r := box(Vector3(sx, 0.04, 0), Vector3(0.04, 0.04, 0.8), "madeira", false, 1, Color.WHITE, n)
		r.rotation.x = 0.08


func _coat_rack(at: Vector3) -> void:
	var n := _node(at, 0.0)
	_bar(n, Vector3(0, 0, 0), Vector3(0, 1.8, 0), 0.025, Tex.mat("madeira"))
	for k in 3:
		var a := k * TAU / 3.0
		_bar(n, Vector3(0, 0.02, 0), Vector3(cos(a) * 0.3, 0.02, sin(a) * 0.3), 0.02, Tex.mat("madeira"))
		_bar(n, Vector3(0, 1.65, 0), Vector3(cos(a) * 0.15, 1.75, sin(a) * 0.15), 0.01, Tex.mat("madeira"))
	box(Vector3(0.12, 1.2, 0), Vector3(0.12, 0.8, 0.45), "pano", false, 1, Color(0.2, 0.18, 0.15), n)  # casaco
	cyl(n, Vector3(0, 1.85, 0), 0.16, 0.18, 0.02, "pano", Color(0.25, 0.2, 0.14), 10)                  # chapéu
	cyl(n, Vector3(0, 1.91, 0), 0.1, 0.1, 0.1, "pano", Color(0.25, 0.2, 0.14), 10)


func _typewriter(at: Vector3) -> void:
	var n := _node(at, 0.0)
	var k := Color(0.1, 0.1, 0.1)
	box(Vector3(0, 0.05, 0), Vector3(0.36, 0.1, 0.3), "metal", false, 1, k, n)
	var keys := box(Vector3(0, 0.08, 0.1), Vector3(0.32, 0.04, 0.12), "metal", false, 1, k, n)
	keys.rotation.x = 0.3
	cyl(n, Vector3(0, 0.14, -0.08), 0.035, 0.035, 0.42, "liso", Color(0.05, 0.05, 0.05), 8).rotation.z = PI / 2.0
	var paper := box(Vector3(0, 0.22, -0.1), Vector3(0.22, 0.16, 0.004), "liso", false, 1, Color(0.7, 0.68, 0.6), n)
	paper.rotation.x = -0.2


func _desk_lamp(at: Vector3) -> void:
	var n := _node(at, 0.4)
	var m := _iron_mat(Color(0.15, 0.25, 0.18))
	cyl(n, Vector3(0, 0.015, 0), 0.08, 0.09, 0.03, "metal", Color(0.15, 0.25, 0.18), 8)
	_bar(n, Vector3(0, 0.03, 0), Vector3(0.05, 0.3, 0), 0.01, m)
	_bar(n, Vector3(0.05, 0.3, 0), Vector3(-0.08, 0.38, 0), 0.01, m)
	cyl(n, Vector3(-0.1, 0.34, 0), 0.03, 0.08, 0.1, "metal", Color(0.15, 0.25, 0.18), 8)


func _sewing_machine(at: Vector3) -> void:
	var n := _node(at, 0.0)
	var k := Color(0.06, 0.06, 0.06)
	box(Vector3(0, 0.02, 0), Vector3(0.42, 0.04, 0.2), "metal", false, 1, k, n)        # base
	box(Vector3(0.15, 0.14, 0), Vector3(0.09, 0.22, 0.12), "metal", false, 1, k, n)    # coluna
	box(Vector3(-0.02, 0.24, 0), Vector3(0.4, 0.08, 0.1), "metal", false, 1, k, n)     # braço
	box(Vector3(-0.17, 0.15, 0), Vector3(0.07, 0.12, 0.08), "metal", false, 1, k, n)   # cabeça
	_bar(n, Vector3(-0.17, 0.09, 0), Vector3(-0.17, 0.04, 0), 0.004, _iron_mat(Color(0.7, 0.7, 0.7)))  # agulha
	cyl(n, Vector3(0.21, 0.2, 0), 0.06, 0.06, 0.03, "metal", Color(0.4, 0.4, 0.4), 10).rotation.z = PI / 2.0  # volante
	box(Vector3(-0.02, 0.25, 0.052), Vector3(0.2, 0.02, 0.003), "liso", false, 1, Color(0.6, 0.5, 0.2), n)   # filete dourado
	# Retalho manchado embaixo da agulha.
	box(Vector3(-0.15, 0.045, 0.02), Vector3(0.2, 0.005, 0.16), "pano", false, 1, Color(0.5, 0.12, 0.1), n)


func _washtub(at: Vector3, yaw: float) -> void:
	var n := _node(at, yaw)
	var c := Color(0.55, 0.55, 0.52)
	box(Vector3(0, 0.4, 0.3), Vector3(0.9, 0.8, 0.6), "pedra", false, 1, c, n)
	box(Vector3(0, 0.801, 0.32), Vector3(0.7, 0.004, 0.42), "liso", false, 1, Color(0.12, 0.12, 0.1), n)  # cuba
	for k in 6:
		box(Vector3(0.3, 0.802, 0.16 + k * 0.05), Vector3(0.25, 0.004, 0.02), "pedra", false, 1, c.darkened(0.2), n)  # esfregador
	_bar(n, Vector3(0, 0.8, 0.02), Vector3(0, 1.1, 0.02), 0.013, _iron_mat(Color(0.5, 0.5, 0.5)))
	_bar(n, Vector3(0, 1.1, 0.02), Vector3(0, 1.08, 0.15), 0.012, _iron_mat(Color(0.5, 0.5, 0.5)))
	_solid(n, Vector3(0, 0.4, 0.3), Vector3(0.9, 0.8, 0.6))


func _washing_machine(at: Vector3, yaw: float) -> void:
	var n := _node(at, yaw)
	var c := Color(0.62, 0.62, 0.58)
	box(Vector3(0, 0.43, 0), Vector3(0.62, 0.85, 0.62), "metal", false, 1, c, n)
	cyl(n, Vector3(0, 0.86, 0.05), 0.22, 0.22, 0.02, "metal", c.darkened(0.25), 12)   # tampa redonda
	box(Vector3(0, 0.95, -0.27), Vector3(0.62, 0.2, 0.08), "metal", false, 1, c, n)    # painel
	for k in 2:
		cyl(n, Vector3(-0.15 + k * 0.3, 0.96, -0.225), 0.035, 0.035, 0.03, "liso", Color(0.1, 0.1, 0.1), 8).rotation.x = PI / 2.0
	box(Vector3(0.2, 0.3, 0.312), Vector3(0.15, 0.3, 0.004), "ferrugem", false, 1, Color.WHITE, n)  # ferrugem
	_solid(n, Vector3(0, 0.45, 0), Vector3(0.62, 0.9, 0.62))


## Fogão a lenha de tijolo com chapa de ferro, bocas e a portinha da fornalha, que abre
## com um clique (esconderijo "forno": dentro, nas cinzas). O tijolo da frente é montado
## em volta do buraco da fornalha para dar para ver lá dentro.
func _wood_stove(at: Vector3, yaw: float) -> void:
	var n := _node(at, yaw)
	var brick := Color.WHITE
	box(Vector3(0, 0.42, 0.3), Vector3(2.4, 0.84, 0.6), "tijolo", false, 1, brick, n)                 # parte de trás
	# Frente (z 0,6..0,9) em volta do buraco x -0,5..-0,1, y 0,3..0,6.
	box(Vector3(-0.85, 0.42, 0.75), Vector3(0.7, 0.84, 0.3), "tijolo", false, 1, brick, n)
	box(Vector3(0.55, 0.42, 0.75), Vector3(1.3, 0.84, 0.3), "tijolo", false, 1, brick, n)
	box(Vector3(-0.3, 0.15, 0.75), Vector3(0.4, 0.3, 0.3), "tijolo", false, 1, brick, n)
	box(Vector3(-0.3, 0.72, 0.75), Vector3(0.4, 0.24, 0.3), "tijolo", false, 1, brick, n)
	box(Vector3(-0.3, 0.45, 0.605), Vector3(0.4, 0.3, 0.01), "liso", false, 1, Color(0.04, 0.03, 0.03), n)  # fuligem
	box(Vector3(-0.3, 0.305, 0.75), Vector3(0.38, 0.01, 0.28), "liso", false, 1, Color(0.25, 0.24, 0.22), n)  # cinzas
	box(Vector3(0.2, 0.86, 0.45), Vector3(1.6, 0.04, 0.8), "metal", false, 1, Color(0.12, 0.11, 0.1), n)
	for k in 2:
		torus(n, Vector3(-0.2 + k * 0.6, 0.885, 0.45), 0.08, 0.13, "metal", Color(0.2, 0.18, 0.16))
	box(Vector3(0.5, 0.2, 0.902), Vector3(0.5, 0.1, 0.01), "liso", false, 1, Color(0.05, 0.04, 0.03), n)    # cinzeiro
	box(Vector3(0.9, 1.9, 0.25), Vector3(0.5, 2.0, 0.5), "tijolo", false, 1, Color.WHITE, n)              # chaminé
	# Panela de ferro em cima.
	cyl(n, Vector3(0.4, 0.96, 0.45), 0.15, 0.13, 0.16, "metal", Color(0.12, 0.12, 0.12), 10)
	_solid(n, Vector3(0, 0.45, 0.45), Vector3(2.4, 0.9, 0.9))
	# Portinha da fornalha (dobradiça à esquerda).
	var door := Node3D.new()
	n.add_child(door)
	door.position = Vector3(-0.5, 0.45, 0.91)
	box(Vector3(0.2, 0, 0), Vector3(0.4, 0.3, 0.02), "metal", false, 1, Color(0.1, 0.1, 0.1), door)
	box(Vector3(0.34, 0, 0.015), Vector3(0.06, 0.03, 0.02), "metal", false, 1, Color(0.4, 0.35, 0.2), door)
	var st := _new_stash("forno")
	var it := Interactable.create(door, door.to_global(Vector3(0.2, 0, 0.03)), Vector3(0.45, 0.35, 0.08), "")
	it.click_only = true
	it.set_meta("kind", "forno")
	var state := {"open": false, "busy": false}
	it.used.connect(func(_p):
		if state.busy:
			return
		state.busy = true
		state.open = not state.open
		Sfx.play("metal", -18.0, 0.2)
		if state.open:
			_reveal(st, n, Vector3(-0.3, 0.31, 0.84))
		var tw := create_tween().set_trans(Tween.TRANS_SINE)
		tw.tween_property(door, "rotation:y", -1.8 if state.open else 0.0, 0.35)
		tw.tween_callback(func(): state.busy = false))


## Bancada da pia da cozinha: armário com portas, tampo de azulejo, cuba e torneira.
func _kitchen_counter(at: Vector3, yaw: float) -> void:
	var n := _node(at, yaw)
	var W := 2.4
	var D := 0.6
	box(Vector3(0, 0.43, D / 2.0), Vector3(W, 0.86, D), "madeira", false, 1, Color(0.8, 0.75, 0.65), n)
	box(Vector3(0, 0.88, D / 2.0), Vector3(W + 0.04, 0.04, D + 0.03), "azulejo", false, 1, Color.WHITE, n)
	for k in 4:
		box(Vector3(-W / 2.0 + 0.3 + k * 0.6, 0.45, D + 0.006), Vector3(0.55, 0.7, 0.012), "madeira", false, 1, Color(0.65, 0.6, 0.5), n)
		box(Vector3(-W / 2.0 + 0.5 + k * 0.6, 0.62, D + 0.02), Vector3(0.015, 0.08, 0.015), "metal", false, 1, Color(0.5, 0.45, 0.3), n)
	box(Vector3(-0.4, 0.902, D / 2.0 + 0.02), Vector3(0.6, 0.004, 0.4), "metal", false, 1, Color(0.35, 0.35, 0.35), n)  # cuba
	_bar(n, Vector3(-0.4, 0.9, 0.06), Vector3(-0.4, 1.15, 0.06), 0.014, _iron_mat(Color(0.55, 0.55, 0.5)))
	_bar(n, Vector3(-0.4, 1.14, 0.06), Vector3(-0.4, 1.08, 0.25), 0.012, _iron_mat(Color(0.55, 0.55, 0.5)))
	# Pratos sujos empilhados e uma faca.
	for k in 3:
		cyl(n, Vector3(0.5, 0.91 + k * 0.015, 0.3), 0.12, 0.1, 0.012, "liso", PORCELANA.darkened(0.2), 10)
	box(Vector3(0.9, 0.905, 0.35), Vector3(0.2, 0.004, 0.025), "metal", false, 1, Color(0.6, 0.6, 0.6), n)
	_solid(n, Vector3(0, 0.45, D / 2.0), Vector3(W, 0.9, D))


## Mesa com toalha comprida: agachado embaixo dela, a visão é pela barra da toalha.
## Mesa de jantar alta (pedido do Nick, 22/12): agachado, você cabe embaixo e fica
## escondido SEM apertar nada. Se ele te viu entrar, levanta a mesa e golpeia
## (CorpoSeco._table_strike). Se ouviu barulho na sala, ele se abaixa e olha embaixo.
const DINING_TOP := 1.12
var dining_lid: Node3D  ## tampo + toalha + pratos: é o que ele levanta


func _table_hide(c: Vector3) -> void:
	var L := 3.4
	var W := 1.2
	var top := DINING_TOP
	var lid := Node3D.new()
	add_child(lid)
	lid.position = c + Vector3(0, top, 0)
	dining_lid = lid
	box(Vector3.ZERO, Vector3(L, 0.06, W), "madeira", false, 1, Color.WHITE, lid)
	_solid(lid, Vector3.ZERO, Vector3(L, 0.06, W))  # tampo: ninguém levanta embaixo dele
	# Toalha caindo dos lados compridos até ~45 cm do chão (pano: dá para passar por baixo).
	for sz in [-1.0, 1.0]:
		box(Vector3(0, -0.33, sz * (W / 2.0 + 0.01)), Vector3(L, 0.6, 0.02), "pano", false, 1, Color(0.6, 0.55, 0.45), lid)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var leg := c + Vector3(sx * (L / 2.0 - 0.1), top / 2.0, sz * (W / 2.0 - 0.1))
			box(leg, Vector3(0.09, top, 0.09), "madeira", false)
			_solid(self, leg, Vector3(0.09, top, 0.09))
	# Embaixo: área que esconde quem estiver agachado ali.
	var area := Area3D.new()
	area.collision_layer = 0
	area.collision_mask = 2  # jogador
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(L - 0.25, 1.0, W - 0.15)
	cs.shape = sh
	area.add_child(cs)
	add_child(area)
	area.position = c + Vector3(0, 0.5, 0)
	area.add_to_group("mesa_esconderijo")
	area.set_meta("lid", lid)
	area.set_meta("center", c)
	area.set_meta("front", c + Vector3(0, 0, W / 2.0 + 0.75))  # lado sem cadeiras
	area.body_entered.connect(func(b):
		if b is Player:
			b.under_table = area
			b.under_table_seen = Time.get_ticks_msec() - b.last_seen_by_enemy < HideSpot.SEEN_GRACE_MS)
	area.body_exited.connect(func(b):
		if b is Player and b.under_table == area:
			b.under_table = null
			b.under_table_seen = false
			if b.table_exit.is_valid():  # saiu andando (ou foi puxado): solta o agachado
				b.table_exit = Callable()
				b.force_crouch = false)
	# Rodada 24 (Nick): entrar e sair por animação. Interagir na barra da toalha (lado sem
	# cadeiras) desliza o jogador agachado até o meio; [E] de novo sai pela frente.
	var front: Vector3 = area.get_meta("front")
	var it := Interactable.create(self, c + Vector3(0, 0.55, W / 2.0 + 0.05), Vector3(L - 0.3, 0.9, 0.3), "Mesa")
	it.prompt_func = func() -> String:
		var pl := get_tree().get_first_node_in_group("player") as Player
		return "Sair de baixo da mesa" if pl and pl.under_table == area else "Entrar embaixo da mesa"
	it.used.connect(func(pl):
		var p := pl as Player
		if p.under_table == area:
			p.table_exit.call()
		else:
			_table_enter(p, area, c, front))


## Desliza agachado para baixo da mesa (0,8 s) e deixa o [E] pronto para sair.
func _table_enter(p: Player, area: Area3D, c: Vector3, front: Vector3) -> void:
	if not p.input_enabled:
		return
	p.input_enabled = false
	p.force_crouch = true
	Sfx.play("pano", -10.0)
	var to := Vector3(clampf(p.global_position.x, c.x - 1.2, c.x + 1.2), p.global_position.y, c.z)
	var yaw := atan2(-(front.x - to.x), -(front.z - to.z))  # olhando para fora, pela toalha
	var tw := create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
	tw.tween_property(p, "global_position", to, 0.8)
	tw.tween_method(func(k: float): p.rotation.y = lerp_angle(p.rotation.y, yaw, k), 0.0, 1.0, 0.8)
	await tw.finished
	p.velocity = Vector3.ZERO
	p.input_enabled = true
	p.table_exit = func(): _table_leave(p, area, front)


func _table_leave(p: Player, area: Area3D, front: Vector3) -> void:
	if not p.input_enabled:
		return
	p.input_enabled = false
	p.table_exit = Callable()
	Sfx.play("pano", -10.0)
	var tw := create_tween().set_trans(Tween.TRANS_SINE)
	tw.tween_property(p, "global_position", Vector3(p.global_position.x, p.global_position.y, front.z), 0.7)
	await tw.finished
	p.velocity = Vector3.ZERO
	p.force_crouch = false
	p.input_enabled = true


## Cama com espaço embaixo (esconderijo: deitado, vendo pela fresta do lençol).
func _bed_hide(c: Vector3, w: float, l: float, yaw: float) -> void:
	var n := Node3D.new()
	add_child(n)
	n.position = c
	n.rotation.y = yaw
	box(Vector3(0, 0.5, 0), Vector3(w, 0.22, l), "pano", false, 1, Color(0.55, 0.5, 0.45), n)        # colchão
	box(Vector3(0, 0.36, 0), Vector3(w + 0.06, 0.06, l + 0.06), "madeira", false, 1, Color.WHITE, n)  # estrado
	box(Vector3(0, 0.9, -l / 2.0), Vector3(w + 0.1, 0.9, 0.08), "madeira", false, 1, Color.WHITE, n)  # cabeceira
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			box(Vector3(sx * (w / 2.0 - 0.05), 0.17, sz * (l / 2.0 - 0.05)), Vector3(0.07, 0.34, 0.07), "madeira", false, 1, Color.WHITE, n)
	# Lençol caindo pelo lado (+X), deixando uma fresta embaixo.
	box(Vector3(w / 2.0 + 0.01, 0.42, 0), Vector3(0.02, 0.36, l), "pano", false, 1, Color(0.5, 0.46, 0.42), n)
	_solid(n, Vector3(0, 0.33, 0), Vector3(w, 0.66, l))
	var hs := HideSpot.make(n, n.to_global(Vector3(w / 2.0 + 0.15, 0.3, 0)), Vector3(0.3, 0.6, l),
		n.to_global(Vector3(0, 0.02, 0)), n.to_global(Vector3(w / 2.0 + 0.7, 0.1, 0)), "Esconder embaixo da cama")
	hs.eye_height = 0.2
	var f := n.global_basis.x
	hs.look_yaw = atan2(-f.x, -f.z)


## Manequim de costura num nó só (casa.manequim): origem nos pés, frente em +Z.
var manequim: Node3D

func _mannequin(at: Vector3) -> void:
	var n := _node(at, 0.0)
	manequim = n
	var wood := Tex.mat("madeira_lisa", Vector2.ONE, Color(0.7, 0.55, 0.45))
	# Tripé torneado e haste.
	for k in 3:
		var a := k * TAU / 3.0 + PI / 2.0
		_bar(n, Vector3(0, 0.22, 0), Vector3(cos(a) * 0.26, 0.02, sin(a) * 0.26), 0.018, wood)
	_bar(n, Vector3(0, 0.18, 0), Vector3(0, 0.92, 0), 0.02, wood)
	# Busto de tecido: quadril, cintura fina, peito, ombros e o toco do pescoço.
	var cloth := Tex.mat("pano", Vector2(3, 3), Color(1.5, 1.25, 0.95))
	Loft.add(n, Loft.tube([
		[Vector3(0, 0.88, 0), 0.10, 0.08, 0.5], [Vector3(0, 0.92, 0), 0.17, 0.125, 0.7], [Vector3(0, 1.02, 0), 0.175, 0.125, 0.9],
		[Vector3(0, 1.18, 0), 0.115, 0.09, 0.85], [Vector3(0, 1.32, 0.012), 0.15, 0.115], [Vector3(0, 1.42, 0.015), 0.165, 0.12],
		[Vector3(0, 1.52, 0), 0.185, 0.085], [Vector3(0, 1.57, 0), 0.10, 0.06], [Vector3(0, 1.60, 0), 0.05, 0.05], [Vector3(0, 1.68, 0), 0.047, 0.047]], 10), cloth)
	_bar(n, Vector3(0, 1.68, 0), Vector3(0, 1.72, 0), 0.05, wood)
	# Costura do meio, alfinetes e o vestido inacabado (só a saia), manchado.
	_bar(n, Vector3(0, 0.95, 0.128), Vector3(0, 1.5, 0.09), 0.003, Tex.mat("liso", Vector2.ONE, Color(0.12, 0.05, 0.04)))
	for k in 5:
		_ball_at(n, Vector3(-0.06 + k * 0.03, 1.36 - (k % 2) * 0.05, 0.128), 0.008, Color(0.6, 0.12, 0.1))
	Loft.add(n, Loft.tube([
		[Vector3(0, 1.17, 0), 0.125, 0.10], [Vector3(0, 0.98, 0), 0.20, 0.15], [Vector3(0, 0.62, 0), 0.25, 0.20, 0.8], [Vector3(0, 0.36, 0), 0.29, 0.24, 0.6]],
		12, Vector2(2, 1), 0.999), Tex.mat("mortalha", Vector2.ONE, Color(0.95, 0.75, 0.7)))
	_solid(n, Vector3(0, 0.85, 0), Vector3(0.42, 1.7, 0.3))


func _ball_at(parent: Node3D, at: Vector3, r: float, col: Color) -> void:
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = 6
	sm.rings = 3
	Loft.add(parent, sm, Tex.mat("liso", Vector2.ONE, col), at)


## Boneca de pano sentada: cabeça de porcelana trincada, um olho faltando, cabelo de lã.
func _doll(at: Vector3) -> void:
	var n := _node(at, 0.35)
	var dress := Tex.mat("chita", Vector2(1.5, 0.6), Color(1.5, 0.55, 0.5))
	var skin := Tex.mat("liso", Vector2.ONE, Color(0.72, 0.66, 0.57))
	Loft.add(n, Loft.tube([[Vector3(0, 0, 0), 0.11, 0.10, 0.5], [Vector3(0, 0.05, 0), 0.10, 0.09], [Vector3(0, 0.13, 0), 0.05, 0.04],
		[Vector3(0, 0.18, 0), 0.055, 0.035], [Vector3(0, 0.205, 0), 0.02, 0.02]], 9), dress)
	for sx in [-1.0, 1.0]:
		Loft.add(n, Loft.tube([[Vector3(sx * 0.05, 0.03, 0.05), 0.02, 0.02], [Vector3(sx * 0.06, 0.02, 0.19), 0.014, 0.014], [Vector3(sx * 0.06, 0.045, 0.205), 0.016, 0.012]], 6), skin)
		Loft.add(n, Loft.tube([[Vector3(sx * 0.05, 0.185, 0), 0.016, 0.016], [Vector3(sx * 0.10, 0.11, 0.03), 0.012, 0.012], [Vector3(sx * 0.09, 0.05, 0.08), 0.014, 0.01]], 6), skin)
	var head := _node(Vector3(0, 0.255, 0.005), 0.0, n)
	head.rotation.z = 0.28  # pescoço mole
	Loft.add(head, Loft.tube([[Vector3(0, -0.055, 0), 0.02, 0.02], [Vector3(0, -0.035, 0), 0.042, 0.04], [Vector3(0, 0, 0), 0.054, 0.05],
		[Vector3(0, 0.035, 0), 0.045, 0.044], [Vector3(0, 0.055, 0), 0.015, 0.015]], 9), skin)
	Loft.add(head, Loft.tube([[Vector3(0, 0.062, -0.004), 0.012, 0.012], [Vector3(0, 0.04, -0.006), 0.054, 0.053], [Vector3(0, 0, -0.008), 0.064, 0.056],
		[Vector3(0, -0.08, -0.012), 0.066, 0.05]], 10, Vector2(3, 1), 0.72), Tex.mat("cabelo", Vector2.ONE, Color(2.2, 1.3, 0.7))).rotation.y = PI
	_ball_at(head, Vector3(-0.02, 0.006, 0.047), 0.009, Color(0.02, 0.02, 0.02))
	_ball_at(head, Vector3(0.02, 0.006, 0.047), 0.011, Color(0.1, 0.03, 0.03))   # órbita vazia
	var tear := box(Vector3(0.021, -0.016, 0.0475), Vector3(0.004, 0.03, 0.002), "liso", false, 1, Color(0.18, 0.03, 0.03), head)
	tear.rotation.x = 0.15
	box(Vector3(0, -0.026, 0.044), Vector3(0.024, 0.004, 0.003), "liso", false, 1, Color(0.35, 0.06, 0.05), head)
	# Puzzle: tem uma chave pequena costurada dentro. Com a tesoura (costura) abre a
	# barriga dela; a chave pequena abre a cristaleira da sala de jantar (pé de cabra).
	var it := Interactable.create(self, at + Vector3(0, 0.15, 0), Vector3(0.3, 0.35, 0.3), "Boneca")
	it.set_meta("passo", "boneca")
	it.prompt_func = func() -> String:
		return "Abrir a boneca com a tesoura" if Game.holding("tesoura") else "Boneca"
	it.used.connect(func(_p):
		if not Game.holding("tesoura"):
			Game.say("Que coisa feia.")
			return
		Game.take_item("tesoura")
		if not Game.give_item("chave_pequena"):
			Game.give_item("tesoura")
			return
		Sfx.play("tesoura", -8.0)
		Game.say("Cortei a costura da barriga. Tinha uma chavinha lá dentro.")
		box(at + Vector3(0, 0.1, 0.05), Vector3(0.06, 0.04, 0.01), "liso", false, 1, Color(0.75, 0.7, 0.55))  # enchimento saindo
		it.queue_free())


# --- luz e sujeira -------------------------------------------------------------------------

func _lights() -> void:
	# Só alguns cômodos têm lâmpada; o resto é breu (lanterna).
	hanging_bulb(Vector3(-7.5, H1 - 0.05, -15.0), 0.55, 0.5)          # sala
	hanging_bulb(Vector3(0, H1 - 0.05, -15.0), 0.45, 0.6)             # hall
	hanging_bulb(Vector3(-4.0, H1 - 0.05, -19.0), 0.35, 0.3)          # corredor de baixo
	hanging_bulb(Vector3(7.5, H1 - 0.05, -24.0), 0.6, 0.6)            # cozinha
	hanging_bulb(Vector3(1.2, H1 - 0.05, -26.0), 0.25, 0.3, Color(0.8, 0.9, 1.0))  # banheiro de baixo
	hanging_bulb(Vector3(4.0, F2 + H2 - 0.05, -27.0), 0.35, 0.3)       # corredor dos fundos
	hanging_bulb(Vector3(0.5, F2 + H2 - 0.05, -16.5), 0.3, 0.3)        # corredor NS
	hanging_bulb(Vector3(-3.0, F2 + H2 - 0.05, -15.0), 0.4, 0.5, Color(1.0, 0.45, 0.35))  # costura (vermelha)
	hanging_bulb(Vector3(3.7, F2 + H2 - 0.05, -15.5), 0.3, 0.4, Color(0.8, 0.9, 1.0))     # banheiro de cima


## Uma mancha no chão: sangue seco ou sujeira.
func _stain(at: Vector3, blood: bool) -> void:
	var k := ("sangue_%d" % (rng.randi() % 3)) if blood else ("sujeira_%d" % (rng.randi() % 2))
	var sz := rng.randf_range(0.5, 1.2) if blood else rng.randf_range(0.9, 2.0)
	decal(at, Vector2(sz, sz * rng.randf_range(0.7, 1.0)), k, Vector3.UP, rng.randf() * TAU, Color(0.8, 0.75, 0.75) if blood else Color.WHITE)


## Teias de aranha em um ou dois cantos do teto do cômodo.
func _cobwebs(rc: Rect2, top: float) -> void:
	for k in 4:
		if rng.randf() > 0.45:
			continue
		var sx := -1.0 if k % 2 == 0 else 1.0
		var sz := -1.0 if k < 2 else 1.0
		var c := Vector2(rc.get_center().x + sx * (rc.size.x / 2.0 - 0.13), rc.get_center().y + sz * (rc.size.y / 2.0 - 0.13))
		var s := rng.randf_range(0.5, 0.9)
		# Quad na diagonal do canto; a textura tem o canto em cima à esquerda.
		var n := Vector3(-sx, 0, -sz).normalized()
		var side := Vector3(-sx, 0, sz).normalized()
		var m := decal(Vector3(c.x, top - s / 2.0, c.y) + n * 0.12, Vector2(s, s), "teia", n)
		m.position += side * 0.0


## Sujeira e sangue velho (low-fi): manchas no chão, respingos e marcas de arrasto.
func _grime() -> void:
	var floors := GROUND_ROOMS.map(func(r): return [r[0], 0.065]) + UPPER_ROOMS.map(func(r): return [r[0], F2 + 0.005])
	for f in floors:
		var rc: Rect2 = f[0]
		var y: float = f[1]
		var n := int(rc.get_area() / 10.0) + 1
		for _i in n:
			var p := Vector2(rng.randf_range(rc.position.x + 0.4, rc.end.x - 0.4), rng.randf_range(rc.position.y + 0.4, rc.end.y - 0.4))
			var blood := rng.randf() < 0.35
			_stain(Vector3(p.x, y, p.y), blood)
		_cobwebs(rc, y - 0.065 + H1 if y < 1.0 else F2 + H2)
	# Rastro de arrasto do corredor até a cozinha.
	decal(Vector3(7.5, 0.066, -21.0), Vector2(0.75, 4.4), "arrasto", Vector3.UP, 0.05)
	decal(Vector3(7.7, 0.067, -23.3), Vector2(1.5, 1.5), "sangue_1")
	# Marcas de mão na parede da escada.
	for i in 4:
		decal(Vector3(STAIR_X1 - 0.08, 1.05 + i * 0.57, STAIR_Z_LOW - 0.8 - i * 1.0), Vector2(0.3, 0.3), "mao", Vector3.LEFT, rng.randf_range(-0.5, 0.2))
