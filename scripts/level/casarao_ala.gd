class_name CasaraoAla
extends Props
## Ampliação do casarão (rodada 10): ALA DE SERVIÇO no térreo, colada no lado leste, e o
## PORÃO embaixo dela e da cozinha, com a escada descendo da ala.
##
##   ALA (térreo, x 12..22, z -28..-16)          PORÃO (piso -3,6, teto -1,0)
##   z-28 +----+----------------+                z-28 +------+------+----+------+
##        |COR-|    OFICINA     |                     |ADEGA | COFRE|COR.|CALDEI|
##        |RE- |                |                     |      |      |    |  RA  |
##   z-23 |DOR +-----+----------+                z-22 +------+------+-ES-+------+
##        |    |ESCA-| QUARTO DA|                     |CARNES|       CADA
##        |    | DA  | EMPREGADA|                z-16 +------+
##   z-16 +----+-----+----------+                    x 2    8     14   17    22
##       x 12  14    17         22
##
## Porta da cozinha (x 12, z -21) e da sala de jantar (x 12, z -17) para o corredor da ala.
## A escada do porão desce do patamar (z -16,6) até z -22 no porão. O duto de baixo (T)
## ganha uma boca na oficina. Puzzles daqui: cofre com segredo (CodeLock; os 3 números
## estão pintados em 3 paredes da casa, com I, II e III), chave de fenda na oficina
## (abre a tampa do poço entre os dutos).

const BF := -3.6      ## piso do porão
const BC := -1.0      ## teto do porão (= fundo da laje de terra do sítio)
const BH := 2.6       ## pé-direito do porão
const WX0 := 12.0
const WX1 := 22.0
const WZ0 := -28.0
const WZ1 := -16.0
const H1 := 3.0
## Buraco no chão do sítio por onde passa a escada do porão (o SitioBuilder recorta).
const STAIR_HOLE := Rect2(14.7, -22.6, 1.6, 5.0)
const STAIR_TOP_Z := -17.6  # patamar de 1,5 m até a parede (passagem do corredor)
const STAIR_BOT_Z := -22.6

const WING_ROOMS := [
	[Rect2(12, -28, 2, 12), "piso_sujo"],     # corredor de serviço
	[Rect2(14, -28, 8, 5), "chao_porao"],     # oficina
	[Rect2(14, -23, 3, 7), "tabua_escura"],   # escada do porão
	[Rect2(17, -23, 5, 7), "piso_sujo"],      # quarto da empregada
]
const BASEMENT_ROOMS := [
	[Rect2(14, -28, 3, 6), "chao_porao"],     # corredor do porão (pé da escada)
	[Rect2(17, -28, 5, 6), "chao_porao"],     # caldeira
	[Rect2(8, -28, 6, 6), "chao_porao"],      # sala do cofre
	[Rect2(2, -28, 6, 6), "chao_porao"],      # adega
	[Rect2(2, -22, 6, 6), "chao_porao"],      # carnes
]

var casa: Casarao
var bs: Node3D           ## nó do porão (y = BF): paredes do porão em coordenadas locais dele
var code: Array = []     ## segredo do cofre
var safe_opened := false
signal safe_open(key_at: Vector3, ammo_at: Vector3)


func build(c: Casarao) -> void:
	casa = c
	stashes = c.stashes  # mesmo dicionário: o SitioBuilder põe itens nos esconderijos daqui também
	rng.seed = c.rng.randi()
	bs = Node3D.new()
	add_child(bs)
	bs.position.y = BF
	code = [rng.randi_range(0, 9), rng.randi_range(0, 9), rng.randi_range(0, 9), rng.randi_range(0, 9)]
	_wing_floors()
	_wing_walls()
	_basement_stairs()
	_basement()
	_ala_doors()
	_furnish_wing()
	_furnish_basement()
	_code_marks()
	_ala_lights()
	_ala_grime()
	# Mais pontos de patrulha (ala e porão).
	for p in [Vector3(13, 0, -22), Vector3(13, 0, -26.5), Vector3(18, 0, -25.5), Vector3(19.5, 0, -19.5),
			Vector3(15.5, 0, -16.6), Vector3(15.5, BF, -25), Vector3(19.5, BF, -25), Vector3(11, BF, -25),
			Vector3(5, BF, -25), Vector3(5, BF, -19)]:
		c.patrol_points.append(p)


# --- ala de serviço ------------------------------------------------------------------------

func _wing_floors() -> void:
	for r in WING_ROOMS:
		var rc: Rect2 = r[0]
		if rc.has_point(STAIR_HOLE.get_center()):
			# Piso da sala da escada com o vão da escada recortado.
			for piece in _minus(rc, STAIR_HOLE):
				var pc := (piece as Rect2).get_center()
				box(Vector3(pc.x, 0.03, pc.y), Vector3(piece.size.x, 0.06, piece.size.y), r[1], false)
			continue
		var c := rc.get_center()
		box(Vector3(c.x, 0.03, c.y), Vector3(rc.size.x, 0.06, rc.size.y), r[1], false)
	# Laje (teto da ala). O topo fica 7 cm abaixo do piso do duto de cima, que corre por
	# cima dela (se ficassem no mesmo plano, piscavam).
	box(Vector3((WX0 + WX1) / 2.0 + 0.06, (H1 + Casarao.F2 - 0.07) / 2.0, (WZ0 + WZ1) / 2.0),
		Vector3(WX1 - WX0 + 0.25, Casarao.F2 - 0.07 - H1, WZ1 - WZ0 + 0.25), "reboco_sujo")
	# Mureta em volta da laje.
	box(Vector3((WX0 + WX1) / 2.0 + 1.0, Casarao.F2 + 0.2, WZ1 + 0.06), Vector3(WX1 - WX0 - 1.5, 0.5, 0.12), "reboco_sujo", false)
	box(Vector3(WX1 + 0.06, Casarao.F2 + 0.2, (WZ0 + WZ1) / 2.0), Vector3(0.12, 0.5, WZ1 - WZ0), "reboco_sujo", false)


## Retângulo `r` menos o buraco `h` (devolve até 4 pedaços).
static func _minus(r: Rect2, h: Rect2) -> Array:
	var out := []
	if h.position.x > r.position.x:
		out.append(Rect2(r.position.x, r.position.y, h.position.x - r.position.x, r.size.y))
	if h.end.x < r.end.x:
		out.append(Rect2(h.end.x, r.position.y, r.end.x - h.end.x, r.size.y))
	var x0 := maxf(r.position.x, h.position.x)
	var x1 := minf(r.end.x, h.end.x)
	if h.position.y > r.position.y:
		out.append(Rect2(x0, r.position.y, x1 - x0, h.position.y - r.position.y))
	if h.end.y < r.end.y:
		out.append(Rect2(x0, h.end.y, x1 - x0, r.end.y - h.end.y))
	return out


func _hole(center: float, w := 1.0, top := Casarao.DOOR_H) -> Array:
	return [center, w, 0.0, top]


func _wing_walls() -> void:
	var k := "reboco_sujo"
	var pp := "papel_parede"
	var t := 0.25
	var F2 := Casarao.F2
	# Externas (até a laje). Fundos: boca do duto T na oficina (x 19,5).
	wall_x(WZ0, WX0 + 0.125, WX1, F2 - 0.07, k, [[19.5, Casarao.VENT_W, 0.0, Casarao.VENT_H]], t)
	wall_z(WX1, WZ0, WZ1, F2 - 0.07, k, [], t)
	wall_x(WZ1, WX0 + 0.125, WX1, F2 - 0.07, k, [], t)
	casa._boarded_window(Vector3(WX1, 1.0, -19.5), false)
	casa._boarded_window(Vector3(WX1, 1.0, -25.5), false)
	casa._boarded_window(Vector3(19.5, 1.0, WZ1), true)
	# Internas.
	wall_z(14, WZ0, WZ1, H1, pp, [_hole(-25.5), _hole(-16.6)], 0.15)    # corredor x oficina/escada
	wall_x(-23, 14, WX1, H1, "reboco_sujo", [_hole(19.5)], 0.15)       # oficina x escada/quarto
	wall_z(17, -23, WZ1, H1, pp, [], 0.15)                              # escada x quarto
	# Boca do duto na oficina, ligada ao duto T.
	var t_duct: Dictionary = casa.vents[0]
	var zc: float = (t_duct.a as Vector3).z
	casa._grate_frame(Vector3(19.5, 0.0, WZ0), true)
	t_duct.grates.append({"room": Vector3(19.5, 0.1, WZ0 + 0.9), "duct": Vector3(19.5, 0.1, zc)})
	casa._vent_glow(Vector3(19.5, 0.6, zc))


func _ala_doors() -> void:
	casa._door(Vector3(14.0, 0, -25.5), false)          # corredor x oficina
	casa._door(Vector3(19.5, 0, -23.0), true)           # oficina x quarto da empregada
	casa._door(Vector3(14.0, BF, -26.5), false, 1.0, 2.2)   # porão: corredor x cofre
	casa._door(Vector3(17.0, BF, -25.0), false, 1.0, 2.2)   # corredor x caldeira
	casa._door(Vector3(8.0, BF, -25.0), false, 1.0, 2.2)    # cofre x adega
	casa._door(Vector3(5.0, BF, -22.0), true, 1.0, 2.2)     # adega x carnes


# --- escada do porão -----------------------------------------------------------------------

func _basement_stairs() -> void:
	var x0 := STAIR_HOLE.position.x
	var x1 := STAIR_HOLE.end.x
	var run := STAIR_TOP_Z - STAIR_BOT_Z   # 5 m
	# Cunha maciça (colisão): o CharacterBody não sobe degrau, sobe rampa (ver escada principal).
	var ramp := StaticBody3D.new()
	ramp.collision_mask = 0
	var cs := CollisionShape3D.new()
	var sh := ConvexPolygonShape3D.new()
	var xa := x0 + 0.05
	var xb := x1 - 0.05
	sh.points = PackedVector3Array([
		Vector3(xa, 0.0, STAIR_TOP_Z), Vector3(xb, 0.0, STAIR_TOP_Z),
		Vector3(xa, BF, STAIR_BOT_Z), Vector3(xb, BF, STAIR_BOT_Z),
		Vector3(xa, BF, STAIR_TOP_Z), Vector3(xb, BF, STAIR_TOP_Z),
		# Lábio plano de 30 cm no patamar: sem ele o jogador empacava na quina lá em cima
		# (a cápsula batia na borda da parede do poço e não terminava de subir).
		Vector3(xa, 0.0, STAIR_TOP_Z + 0.3), Vector3(xb, 0.0, STAIR_TOP_Z + 0.3),
		Vector3(xa, BF, STAIR_TOP_Z + 0.3), Vector3(xb, BF, STAIR_TOP_Z + 0.3),
	])
	cs.shape = sh
	ramp.add_child(cs)
	add_child(ramp)
	# Degraus visuais.
	var steps := 14
	for i in steps:
		var z := STAIR_TOP_Z - (i + 0.5) * run / steps
		var y := -(i + 1) * -BF / steps
		box(Vector3((x0 + x1) / 2.0, y + 0.05, z), Vector3(x1 - x0 - 0.1, 0.1, run / steps + 0.02), "tabua_escura", false)
		box(Vector3((x0 + x1) / 2.0, y - 0.1, z + run / steps / 2.0 - 0.01), Vector3(x1 - x0 - 0.1, 0.22, 0.02), "madeira", false)
	# Paredes do poço da escada (da laje de terra até o piso do porão) e a borda do vão.
	# Pedra escura (a clara refletia a lanterna e parecia um bloco cinza sem sentido).
	var stone := Color(0.42, 0.38, 0.34)
	for x in [x0 - 0.075, x1 + 0.075]:
		box(Vector3(x, BF / 2.0, (STAIR_TOP_Z + STAIR_BOT_Z) / 2.0 + 0.3), Vector3(0.15, -BF, run + 0.6), "pedra", true, 1, stone)
	# Topo rente ao chão (y 0), sem degrau.
	box(Vector3((x0 + x1) / 2.0, BF / 2.0, STAIR_TOP_Z + 0.075), Vector3(x1 - x0 + 0.3, -BF, 0.15), "pedra", true, 1, stone)
	# Verga em cima da passagem para o porão (z -22): entre o forro do porão (-1,0) e o
	# piso do térreo (0) ficava um vão aberto para o escuro embaixo da casa.
	# Fina e recuada para o lado do porão (z -22,1): grossa, a cabeça do Corpo-Seco
	# (cápsula de 2 m subindo a rampa) batia na quina de baixo e ele travava.
	box(Vector3((x0 + x1) / 2.0, -0.5, -22.1), Vector3(x1 - x0 + 0.5, 1.0, 0.1), "pedra", true, 1, stone)
	# Guarda-corpo de madeira em volta do vão (lá em cima), deixando a entrada pelo
	# patamar: balaústres finos + corrimão (antes eram duas tábuas maciças de 1 m, feias).
	# A colisão é uma caixa invisível no lugar.
	var wood := Tex.mat("madeira", Vector2.ONE, Color(0.55, 0.4, 0.28))
	var rails := [[Vector3(x0 - 0.075, 0, STAIR_BOT_Z), Vector3(x0 - 0.075, 0, STAIR_TOP_Z)],
		[Vector3(x1 + 0.075, 0, STAIR_BOT_Z), Vector3(x1 + 0.075, 0, STAIR_TOP_Z)],
		[Vector3(x0 - 0.075, 0, STAIR_BOT_Z - 0.04), Vector3(x1 + 0.075, 0, STAIR_BOT_Z - 0.04)]]
	for r in rails:
		var a: Vector3 = r[0]
		var b: Vector3 = r[1]
		var n := int(ceilf(a.distance_to(b) / 0.14))
		for i in n + 1:
			var pt := a.lerp(b, float(i) / n)
			var thick := 0.035 if i % 6 != 0 else 0.07  # um pilar mais grosso a cada 6
			box(pt + Vector3(0, 0.45, 0), Vector3(thick, 0.9, thick), "madeira", false, 1, Color(0.55, 0.4, 0.28))
		_bar(self, a + Vector3(0, 0.93, 0), b + Vector3(0, 0.93, 0), 0.035, wood)   # corrimão
		_bar(self, a + Vector3(0, 0.06, 0), b + Vector3(0, 0.06, 0), 0.025, wood)   # rodapé
		var c := (a + b) / 2.0
		var sz := (b - a).abs() + Vector3(0.08, 0, 0.08)
		_solid(self, c + Vector3(0, 0.5, 0), Vector3(sz.x, 1.0, sz.z))


# --- porão ---------------------------------------------------------------------------------

func _basement() -> void:
	for r in BASEMENT_ROOMS:
		var rc: Rect2 = r[0]
		var c := rc.get_center()
		box(Vector3(c.x, BF - 0.1, c.y), Vector3(rc.size.x, 0.2, rc.size.y), r[1], true)        # piso
		# Teto (tábuas); a sala de carnes tem o buraco do alçapão da cozinha (rodada 23).
		for pc in (_minus(rc, CasaraoSegredos.TRAP_HOLE) if rc.encloses(CasaraoSegredos.TRAP_HOLE) else [rc]):
			var pr: Rect2 = pc
			box(Vector3(pr.get_center().x, BC + 0.05, pr.get_center().y), Vector3(pr.size.x, 0.1, pr.size.y), "tabua_escura", false)
		for k in int(rc.size.x / 1.5):
			box(Vector3(rc.position.x + 0.75 + k * 1.5, BC - 0.08, c.y), Vector3(0.14, 0.16, rc.size.y), "madeira", false)
	var k := "pedra"
	var t := 0.3
	var h := BH
	# Externas (pedra).
	wall_x(-28, 2, 22, h, k, [], t, bs)
	wall_x(-16, 2, 8, h, k, [], t, bs)
	wall_z(2, -28, -16, h, k, [], t, bs)
	wall_z(22, -28, -22, h, k, [], t, bs)
	wall_x(-22, 8, 14.6, h, k, [], t, bs)       # frente do cofre
	wall_x(-22, 16.4, 22, h, k, [], t, bs)      # frente da caldeira (deixa o pé da escada)
	wall_z(8, -22, -16, h, k, [], t, bs)        # lado das carnes
	# Internas.
	wall_z(14, -28, -22, h, k, [_hole(-26.5, 1.0, 2.2)], 0.25, bs)   # corredor x cofre
	wall_z(17, -28, -22, h, k, [_hole(-25.0, 1.0, 2.2)], 0.25, bs)   # corredor x caldeira
	wall_z(8, -28, -22, h, k, [_hole(-25.0, 1.0, 2.2)], 0.25, bs)    # cofre x adega
	wall_x(-22, 2, 8, h, k, [_hole(5.0, 1.0, 2.2)], 0.25, bs)        # adega x carnes


# --- móveis --------------------------------------------------------------------------------

func _furnish_wing() -> void:
	var y := 0.06
	# CORREDOR DE SERVIÇO: botas, vassoura, ganchos com capas de chuva.
	for k in 2:
		box(Vector3(12.35, 0.12, -27.4 + k * 0.25), Vector3(0.12, 0.24, 0.28), "pele", false, 1, Color(0.3, 0.25, 0.2))
	_bar(self, Vector3(13.8, 0.06, -27.7), Vector3(13.85, 1.4, -27.55), 0.015, Tex.mat("madeira"))
	for k in 3:
		box(Vector3(12.3, 1.3, -18.8 - k * 0.6), Vector3(0.1, 0.9, 0.45), "pano", false, 1, [Color(0.2, 0.25, 0.18), Color(0.35, 0.3, 0.15), Color(0.15, 0.15, 0.2)][k])
	# OFICINA: bancada com morsa, painel de ferramentas, cavalete, caixas, baú (esconderijo).
	_workbench(Vector3(17.0, y, -27.8), 0.0)
	_pegboard(Vector3(17.0, 1.55, -27.86))
	_table(Vector3(20.8, y, -24.0), PI / 2.0, 1.2, 0.5, 0.75)    # cavalete
	_carton(Vector3(21.4, y, -27.4), 0.2, Vector3(0.6, 0.5, 0.5))
	_carton(Vector3(21.4, y + 0.5, -27.4), -0.3, Vector3(0.45, 0.4, 0.45), true)
	_chest(self, Vector3(15.5, y, -23.6), PI)
	# QUARTO DA EMPREGADA: cama de solteiro, guarda-roupa (esconderijo), criado-mudo,
	# oratório com santo e vela, crucifixo.
	_single_bed(Vector3(20.9, y, -19.8), -PI / 2.0, Color(0.5, 0.45, 0.35))
	_wardrobe(Vector3(17.6, 0.06, -18.0), 0.0)
	_dresser(Vector3(21.6, y, -22.4), -PI / 2.0, 0.5, 0.6, 0.45, 2, Color.WHITE, "criado_empregada")
	_oratorio(Vector3(19.5, y, -16.35), PI)
	box(Vector3(21.86, 1.9, -19.8), Vector3(0.02, 0.35, 0.05), "madeira", false)
	box(Vector3(21.86, 1.98, -19.8), Vector3(0.02, 0.05, 0.22), "madeira", false)


func _furnish_basement() -> void:
	var y := BF
	# CORREDOR DO PORÃO: prateleira velha, lampião quebrado.
	_bookshelf(Vector3(16.6, y, -26.5), -PI / 2.0, 1.4, 1.8, 0.35, "pantry")
	# CALDEIRA: caldeira de ferro com a fornalha acesa, canos, monte de carvão,
	# armário de ferro (esconderijo).
	_boiler(Vector3(20.0, y, -27.0))
	for k in 6:
		box(Vector3(18.2 + k * 0.18, y + 0.12 - absf(k - 2.5) * 0.03, -23.0), Vector3(0.35, 0.3 - absf(k - 2.5) * 0.06, 0.6), "chao_porao", false, 1, Color(0.4, 0.4, 0.4))
	_wardrobe(Vector3(21.4, y, -24.0), PI)  # fundo na parede leste, porta para o cômodo
	# SALA DO COFRE: o cofre, escrivaninha com livro-caixa, arquivo de aço.
	_safe(Vector3(11.0, y, -27.85), 0.0)
	_table(Vector3(9.0, y, -23.0), PI, 1.4, 0.7, 0.78, true)
	_chair(Vector3(9.0, y, -23.7), 0.0)
	_dresser(Vector3(13.6, y, -24.0), -PI / 2.0, 0.5, 1.3, 0.6, 4, Color(0.55, 0.58, 0.55), "arquivo")
	# ADEGA: estantes de garrafas e barris, mesa (os números do cofre estão aqui também).
	_wine_rack(Vector3(5.0, y, -27.8), 0.0)
	_barrel(Vector3(2.6, y, -23.0))
	_barrel(Vector3(3.3, y, -22.7))
	_barrel(Vector3(7.4, y, -22.6))
	_chest(self, Vector3(2.45, y, -24.3), PI / 2.0)  # encostado na parede oeste (antes ficava no meio)
	# CARNES: ganchos com carcaças embrulhadas em pano, mesa de açougue, ralo.
	_bar(self, Vector3(2.4, BC - 0.25, -19.0), Vector3(7.6, BC - 0.25, -19.0), 0.03, _iron_mat())
	for k in 4:
		_carcass(Vector3(3.0 + k * 1.3, BC - 0.25, -19.0), k)
	_table(Vector3(5.0, y, -16.65), 0.0, 1.8, 0.7, 0.85, false, Color(0.7, 0.55, 0.45))
	cyl(self, Vector3(5.0, y + 0.004, -20.6), 0.12, 0.12, 0.006, "metal", Color(0.15, 0.15, 0.15), 8)
	decal(Vector3(5.3, y + 0.003, -20.3), Vector2(1.9, 1.6), "sangue_0", Vector3.UP, 0.4)
	decal(Vector3(4.1, y + 0.003, -18.9), Vector2(1.2, 1.2), "sangue_2", Vector3.UP, 1.4)


func _workbench(at: Vector3, yaw: float) -> void:
	var n := _node(at, yaw)
	box(Vector3(0, 0.88, 0.35), Vector3(2.4, 0.08, 0.7), "madeira", false, 1, Color.WHITE, n)
	for sx in [-1.0, 1.0]:
		for sz in [0.06, 0.64]:
			box(Vector3(sx * 1.12, 0.42, sz), Vector3(0.08, 0.84, 0.08), "madeira", false, 1, Color.WHITE, n)
	box(Vector3(0, 0.18, 0.35), Vector3(2.3, 0.03, 0.6), "madeira", false, 1, Color.WHITE, n)
	# Morsa de ferro na ponta.
	var m := Color(0.3, 0.35, 0.4)
	box(Vector3(0.95, 0.98, 0.62), Vector3(0.18, 0.12, 0.14), "metal", false, 1, m, n)
	box(Vector3(0.95, 1.01, 0.72), Vector3(0.16, 0.08, 0.04), "metal", false, 1, m, n)
	_bar(n, Vector3(0.95, 0.97, 0.75), Vector3(0.95, 0.97, 0.9), 0.012, _iron_mat(m))
	# Latas de tinta e pregos.
	cyl(n, Vector3(-0.8, 1.0, 0.3), 0.08, 0.08, 0.16, "metal", Color(0.5, 0.2, 0.15), 8)
	cyl(n, Vector3(-0.6, 0.98, 0.45), 0.06, 0.06, 0.12, "ferrugem", Color.WHITE, 8)
	_solid(n, Vector3(0, 0.46, 0.35), Vector3(2.4, 0.92, 0.7))


## Painel de ferramentas pendurado (silhuetas: serrote, martelo, alicate, chaves).
func _pegboard(at: Vector3) -> void:
	box(at, Vector3(2.0, 0.9, 0.03), "madeira", false, 1, Color(0.75, 0.65, 0.5))
	var dark := Color(0.15, 0.15, 0.16)
	# Serrote.
	var saw := box(at + Vector3(-0.7, 0.0, 0.03), Vector3(0.5, 0.15, 0.01), "metal", false, 1, Color(0.6, 0.6, 0.6))
	saw.rotation.z = 0.1
	box(at + Vector3(-0.42, 0.02, 0.035), Vector3(0.1, 0.12, 0.02), "madeira", false, 1, Color(0.6, 0.35, 0.2))
	# Martelo.
	box(at + Vector3(-0.15, -0.05, 0.03), Vector3(0.03, 0.32, 0.02), "madeira", false, 1, Color(0.7, 0.5, 0.3))
	box(at + Vector3(-0.15, 0.12, 0.035), Vector3(0.12, 0.05, 0.04), "metal", false, 1, dark)
	# Chaves de boca em fila (uma faltando: o contorno pintado).
	for k in 5:
		if k == 2:
			box(at + Vector3(0.2 + k * 0.09, 0.0, 0.017), Vector3(0.025, 0.25, 0.002), "liso", false, 1, Color(0.1, 0.1, 0.1))
			continue
		box(at + Vector3(0.2 + k * 0.09, 0.0, 0.03), Vector3(0.025, 0.22 - k * 0.02, 0.01), "metal", false, 1, Color(0.55, 0.55, 0.55))
	# Arco de serra.
	box(at + Vector3(0.75, 0.15, 0.03), Vector3(0.35, 0.02, 0.01), "metal", false, 1, dark)
	box(at + Vector3(0.6, 0.05, 0.03), Vector3(0.02, 0.2, 0.01), "metal", false, 1, dark)
	box(at + Vector3(0.9, 0.05, 0.03), Vector3(0.02, 0.2, 0.01), "metal", false, 1, dark)


## Oratório de madeira com um santo e uma vela acesa (luz fraca e tremida).
func _oratorio(at: Vector3, yaw: float) -> void:
	var n := _node(at, yaw)
	_table(at, yaw, 0.6, 0.35, 0.8)
	box(Vector3(0, 1.05, 0), Vector3(0.4, 0.5, 0.25), "madeira", false, 1, Color(0.55, 0.35, 0.2), n)
	box(Vector3(0, 1.05, 0.12), Vector3(0.3, 0.4, 0.01), "liso", false, 1, Color(0.1, 0.05, 0.05), n)
	box(Vector3(0, 0.98, 0.08), Vector3(0.06, 0.2, 0.05), "liso", false, 1, Color(0.6, 0.55, 0.5), n)  # santo
	box(Vector3(0, 1.1, 0.08), Vector3(0.04, 0.04, 0.04), "liso", false, 1, Color(0.65, 0.55, 0.45), n)
	cyl(n, Vector3(0.12, 0.85, 0.1), 0.015, 0.015, 0.1, "liso", Color(0.85, 0.82, 0.7), 6)
	var flame := cyl(n, Vector3(0.12, 0.91, 0.1), 0.006, 0.01, 0.025, "liso", Color(1, 0.8, 0.4), 5, 1.0, 3.0)
	flame.name = "chama"
	glow_light(n.to_global(Vector3(0.12, 1.0, 0.15)), 0.35, Color(1.0, 0.6, 0.3), 3.5)


## Caldeira a lenha/carvão: tanque de ferro deitado, porta da fornalha em brasa, canos.
func _boiler(at: Vector3) -> void:
	var n := _node(at, 0.0)
	var iron := Color(0.2, 0.18, 0.16)
	var body := cyl(n, Vector3(0, 1.0, 0.4), 0.7, 0.7, 2.2, "metal", iron, 12)
	body.rotation.z = PI / 2.0
	box(Vector3(0, 0.3, 0.4), Vector3(2.0, 0.6, 1.2), "tijolo", false, 1, Color.WHITE, n)
	box(Vector3(-0.6, 0.35, 1.01), Vector3(0.4, 0.3, 0.02), "metal", false, 1, Color(0.1, 0.1, 0.1), n)
	box(Vector3(-0.6, 0.35, 1.0), Vector3(0.3, 0.2, 0.02), "liso", false, 1, Color.WHITE, n) \
		.material_override = Tex.mat("liso", Vector2.ONE, Color(1.0, 0.35, 0.1), 2.5)  # brasa
	for x in [-0.6, 0.5]:
		_bar(n, Vector3(x, 1.65, 0.4), Vector3(x, 2.55, 0.4), 0.09, _iron_mat(iron))
	_bar(n, Vector3(0.5, 2.4, 0.4), Vector3(0.5, 2.4, -0.1), 0.09, _iron_mat(iron))
	cyl(n, Vector3(0.7, 1.0, 1.11), 0.1, 0.1, 0.04, "liso", Color(0.8, 0.8, 0.7), 10).rotation.x = PI / 2.0  # manômetro
	_solid(n, Vector3(0, 0.85, 0.4), Vector3(2.3, 1.7, 1.4))
	glow_light(n.to_global(Vector3(-0.6, 0.4, 1.4)), 0.6, Color(1.0, 0.4, 0.15), 4.5)


## Estante de vinhos: grade de madeira com garrafas deitadas (algumas faltando).
func _wine_rack(at: Vector3, yaw: float) -> void:
	var n := _node(at, yaw)
	var w := 2.6
	var h := 2.0
	box(Vector3(0, h / 2.0, 0.02), Vector3(w, h, 0.04), "tabua_escura", false, 1, Color.WHITE, n)
	for r in 6:
		var yy := 0.15 + r * 0.32
		box(Vector3(0, yy - 0.07, 0.2), Vector3(w, 0.03, 0.4), "madeira", false, 1, Color.WHITE, n)
		for cidx in 10:
			if rng.randf() < 0.3:
				continue
			var x := -w / 2.0 + 0.15 + cidx * 0.255
			var b := cyl(n, Vector3(x, yy, 0.22), 0.04, 0.04, 0.3, "liso", Color(0.08, 0.15, 0.08), 6, 1.0, 0.05)
			b.rotation.x = PI / 2.0
			cyl(n, Vector3(x, yy, 0.42), 0.015, 0.02, 0.1, "liso", Color(0.08, 0.15, 0.08), 6).rotation.x = PI / 2.0
	_solid(n, Vector3(0, h / 2.0, 0.2), Vector3(w, h, 0.4))


## Carcaça pendurada num gancho, embrulhada em pano manchado (sem gore explícito).
func _carcass(hook: Vector3, k: int) -> void:
	var n := _node(hook, k * 0.7)
	_bar(n, Vector3.ZERO, Vector3(0, -0.3, 0), 0.01, _iron_mat(Color(0.4, 0.4, 0.4)))
	var b := cyl(n, Vector3(0, -0.85, 0), 0.18, 0.12, 1.1, "pano", Color(0.55, 0.5, 0.42), 8)
	b.rotation.z = 0.05 * (k - 1.5)
	box(Vector3(0.05, -0.8, 0.13), Vector3(0.18, 0.3, 0.01), "liso", false, 1, Color(0.35, 0.05, 0.03), n)


## Cofre de ferro grande com segredo de 4 números. Abre com o CodeLock; dentro estão a
## chave da porta da frente e uma caixa de balas.
func _safe(at: Vector3, yaw: float) -> void:
	var n := _node(at, yaw)
	var green := Color(0.16, 0.22, 0.18)
	var W := 0.9
	var H := 1.25
	var D := 0.75
	# Corpo oco (para ver dentro quando abrir).
	box(Vector3(0, H / 2.0, 0.03), Vector3(W, H, 0.06), "metal", false, 1, green, n)
	for sx in [-1.0, 1.0]:
		box(Vector3(sx * (W / 2.0 - 0.04), H / 2.0, D / 2.0), Vector3(0.08, H, D), "metal", false, 1, green, n)
	box(Vector3(0, H - 0.04, D / 2.0), Vector3(W, 0.08, D), "metal", false, 1, green, n)
	box(Vector3(0, 0.04, D / 2.0), Vector3(W, 0.08, D), "metal", false, 1, green, n)
	box(Vector3(0, 0.6, D / 2.0), Vector3(W - 0.16, 0.03, D - 0.1), "metal", false, 1, green.darkened(0.3), n)  # prateleira
	# Pés e a porta grossa com dobradiça à esquerda, segredo e manopla.
	var hinge := Node3D.new()
	n.add_child(hinge)
	hinge.position = Vector3(-W / 2.0, 0, D)
	box(Vector3(W / 2.0, H / 2.0, 0.06), Vector3(W, H, 0.12), "metal", false, 1, green.lightened(0.05), hinge)
	box(Vector3(W / 2.0, H / 2.0, 0.125), Vector3(W - 0.12, H - 0.12, 0.01), "liso", false, 1, Color(0.45, 0.35, 0.15), hinge)  # filete dourado
	box(Vector3(W / 2.0, H / 2.0, 0.13), Vector3(W - 0.16, H - 0.16, 0.01), "metal", false, 1, green, hinge)
	for k in 3:
		cyl(hinge, Vector3(W / 2.0 - 0.14 + k * 0.14, 0.8, 0.15), 0.05, 0.05, 0.04, "metal", Color(0.7, 0.68, 0.6), 12).rotation.x = PI / 2.0
	_bar(hinge, Vector3(W / 2.0, 0.5, 0.14), Vector3(W / 2.0, 0.5, 0.26), 0.02, _iron_mat(Color(0.6, 0.6, 0.55)))
	for a in 3:
		var ang := a * TAU / 3.0
		_bar(hinge, Vector3(W / 2.0, 0.5, 0.26), Vector3(W / 2.0 + cos(ang) * 0.13, 0.5 + sin(ang) * 0.13, 0.26), 0.012, _iron_mat(Color(0.6, 0.6, 0.55)))
	var col := _solid(n, Vector3(0, H / 2.0, D / 2.0 + 0.06), Vector3(W, H, D + 0.12))
	var it := Interactable.create(self, n.to_global(Vector3(0, 0.75, D + 0.2)), Vector3(W, 1.0, 0.3), "Cofre")
	it.click_only = false
	it.set_meta("passo", "cofre")
	it.prompt_func = func() -> String:
		return "Cofre (segredo de 4 números)"
	it.used.connect(func(pl):
		var p := pl as Player
		p.zoom_to(n.to_global(Vector3(W / 2.0 - 0.45, 0.8, D + 0.15)), 30.0, 0.4)
		var cl := CodeLock.open(get_tree().root, p, code)
		cl.opened.connect(func():
			it.queue_free()
			safe_opened = true
			Sfx.play("porca", -2.0)
			Game.say("Abriu! A chave da porta da frente... e balas.")
			var tw := create_tween().set_trans(Tween.TRANS_SINE)
			tw.tween_property(hinge, "rotation:y", -1.9, 1.2)
			col.set_deferred("disabled", true)
			# Só as paredes do cofre (antes era um bloco cheio: tampava a chave e as balas e
			# não dava para pegar). O miolo fica livre para o [E] alcançar os itens.
			_solid(n, Vector3(0, H / 2.0, 0.03), Vector3(W, H, 0.06))
			for sx in [-1.0, 1.0]:
				_solid(n, Vector3(sx * (W / 2.0 - 0.04), H / 2.0, D / 2.0), Vector3(0.08, H, D))
			_solid(n, Vector3(0, H - 0.04, D / 2.0), Vector3(W, 0.08, D))
			_solid(n, Vector3(0, 0.04, D / 2.0), Vector3(W, 0.08, D))
			safe_open.emit(n.to_global(Vector3(-0.15, 0.08, D / 2.0)), n.to_global(Vector3(0.2, 0.08, D / 2.0)))))


# --- números do cofre ----------------------------------------------------------------------
# Pintados a dedo com sangue em 4 paredes: o número grande; em 2 deles, a ordem em cima (I-IV).

func _code_marks() -> void:
	var F2 := Casarao.F2
	var spots := [
		CasaraoOeste.CODE_MARK,                         # rodada 16: quarto do bebê (ala oeste, trancado)
		CasaraoDutos.GALERIA_MARK,                      # rodada 16: galeria depois do exaustor
		[Vector3(2.16, BF + 1.4, -25.2), PI / 2.0],     # adega (porão), parede oeste
		# Rodada 19: o do quartinho virou TINTA INVISÍVEL na parede oeste da sala do cofre:
		# só aparece com a luz negra (fusível do relógio → quadro de luz). CasaraoPuzzles.
		[UV_MARK_AT, PI / 2.0],
	]
	# Rodada 14 (Nick): 2 números com a posição pintada em cima (I-IV) e 2 sem; quais
	# mudam a cada partida, assim como os números. Os 4 lugares são fixos.
	var order := [0, 1, 2, 3]
	SaveGame.shuffle(order, rng)
	var marked := order.slice(0, 2)
	for i in code.size():
		var l := Label3D.new()
		l.text = str(code[i])
		l.font_size = 140
		l.outline_size = 0
		l.pixel_size = 0.0045
		l.modulate = Color(0.42, 0.03, 0.02)
		l.shaded = true
		l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		add_child(l)
		l.global_position = spots[i][0]
		l.rotation.y = spots[i][1]
		var uv := i == 3
		if uv:
			_uv_ink(l)
		if i in marked:
			var pos_l := Label3D.new()
			pos_l.text = ["I", "II", "III", "IV"][i]
			pos_l.font_size = 70
			pos_l.outline_size = 0
			pos_l.pixel_size = 0.0045
			pos_l.modulate = Color(0.38, 0.03, 0.02)
			pos_l.shaded = true
			pos_l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
			add_child(pos_l)
			pos_l.global_position = spots[i][0] + Vector3(0, 0.42, 0)
			pos_l.rotation.y = spots[i][1]
			if uv:
				_uv_ink(pos_l)
		if uv:
			continue  # tinta invisível não escorre
		# Escorridos embaixo do número.
		for k in 3:
			var d := box(Vector3.ZERO, Vector3(0.025, rng.randf_range(0.12, 0.3), 0.004), "liso", false, 1, Color(0.35, 0.03, 0.02))
			d.global_position = l.global_position + l.global_basis.x * rng.randf_range(-0.12, 0.12) + Vector3(0, -0.25, 0) + l.global_basis.z * 0.003
			d.rotation.y = spots[i][1]


const UV_MARK_AT := Vector3(8.14, BF + 1.5, -27.0)
## Números escritos com tinta que só brilha na luz negra (CasaraoPuzzles liga/desliga).
var uv_ink: Array[Node3D] = []


func _uv_ink(l: Label3D) -> void:
	l.modulate = Color(0.75, 1.0, 0.55)
	l.shaded = false
	l.visible = false
	uv_ink.append(l)


# --- luz e sujeira -------------------------------------------------------------------------

func _ala_lights() -> void:
	hanging_bulb(Vector3(13.0, H1 - 0.05, -23.0), 0.3, 0.3)                 # corredor da ala
	hanging_bulb(Vector3(18.0, H1 - 0.05, -25.5), 0.5, 0.5)                 # oficina
	hanging_bulb(Vector3(15.5, H1 - 0.05, -16.8), 0.3, 0.3)                 # patamar da escada
	hanging_bulb(Vector3(15.5, BC - 0.05, -24.5), 0.4, 0.3)                 # pé da escada
	# Sala do cofre: sem lâmpada comum (rodada 19). Só a luz negra do CasaraoPuzzles, que
	# depende do fusível que falta no quadro.
	hanging_bulb(Vector3(5.0, BC - 0.05, -19.5), 0.3, 0.3, Color(1.0, 0.5, 0.4))    # carnes (vermelha)


func _ala_grime() -> void:
	for r in BASEMENT_ROOMS:
		var rc: Rect2 = r[0]
		for _i in int(rc.get_area() / 8.0) + 1:
			var p := Vector2(rng.randf_range(rc.position.x + 0.4, rc.end.x - 0.4), rng.randf_range(rc.position.y + 0.4, rc.end.y - 0.4))
			casa._stain(Vector3(p.x, BF + 0.004, p.y), rng.randf() < 0.4)
		casa._cobwebs(rc, BC)
