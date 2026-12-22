class_name RoadIntro
extends LevelKit
## Introdução jogável: Caio dirige à noite até o Sítio São Bento.
##
## A estrada é uma curva no chão (polilinha com 1 ponto por metro). Tudo é posicionado
## pela DISTÂNCIA percorrida `s` e pelo deslocamento lateral (+ = direita da pista):
##   s = 0      → começa dirigindo. W acelera, S freia, A/D muda de faixa, mouse olha.
##   curvas     → mata dos dois lados, postes (alguns queimados), placas.
##   s ≈ 400    → casinha à direita: uma senhora na calçada. O carro para e Caio pergunta
##                da lenda. Ela se assusta, conta a história e manda ele voltar.
##   s ≈ 650    → tábua de pregos na pista: o pneu fura. Parte a pé (ver on_foot.gd): voltar
##                até a borracharia abandonada (s ≈ 545), achar macaco e chave, trocar o pneu.
##   s ≈ 790    → a chácara aparece à direita, com uma janela acesa.
##   s ≈ 818    → o Corpo-Seco está parado no meio da pista. O carro freia sozinho.
##   [E]        → Caio abaixa para pegar a câmera no banco do passageiro (começa a gravar).
##   volta      → a estrada está vazia. O motor morre. Silêncio.
##   ataque     → ele quebra a janela do motorista e puxa Caio. Corte para o cativeiro.

signal attacked   ## o main dispara sangue/flash
signal finished   ## o main troca para o jogo (cativeiro)
signal recording_started
signal prompt_changed(text: String)   ## prompt "[E] ..." da parte a pé

enum Phase { DRIVE, APPROACH, TALK, FLAT, ON_FOOT, STOPPING, WAIT_CAMERA, LOOK_DOWN, EMPTY, ATTACK, DONE }

const ROAD_LEN := 1200.0
const MAX_SPEED := 13.0
const LANE := 1.6             # faixa da direita
const S_WOMAN := 400.0        # casa da senhora
const S_WOMAN_STOP := 395.0   # onde o carro para (ela fica à frente, à direita, visível pelo para-brisa)
const S_NAILS := 650.0        # tábua de pregos (pneu fura)
const S_REVEAL := 1058.0      # onde ele aparece (19 m à frente do carro)
const S_CHACARA := 1088.0     # referência da chácara (porteira em s ≈ 1070)
const LOOK_YAW := 1.6         # limites para olhar em volta dentro do carro
const LOOK_PITCH := 0.9

## Curvas da estrada: [s inicial, s final, quanto vira (rad, + = esquerda)].
## O ângulo entra suave (smoothstep), então não há "quinas" na pista.
const CURVES := [
	[70.0, 150.0, 0.6],
	[200.0, 260.0, -0.9],
	[300.0, 345.0, 0.5],
	[440.0, 520.0, 0.7],
	[580.0, 640.0, -1.0],
	[690.0, 730.0, 0.4],
	# Trecho depois do pneu (pedido do Nick: mais estrada até a chácara).
	[800.0, 860.0, -0.7],
	[910.0, 970.0, 0.6],
]

## Conversa com a senhora: [quem fala, texto, ação opcional].
const TALK_LINES := [
	["CAIO", "Boa noite! A senhora sabe se o Sítio São Bento é por aqui?", ""],
	["SENHORA", "...São Bento? Que que cê quer naquele lugar, menino?", "olha"],
	["CAIO", "Eu gravo vídeo de lugar abandonado.\nDizem que lá aparece o Corpo-Seco.", ""],
	["SENHORA", "Shhh! Não fala esse nome alto, criatura!", "recua"],
	["SENHORA", "O seu Bento batia na própria mãe.\nQuando morreu, nem a terra quis ele. Cuspiu de volta.", ""],
	["SENHORA", "Desde então ele anda pela mata, seco feito galho...\ne leva quem passa da porteira.", ""],
	["CAIO", "É só lenda, dona. Eu volto antes da meia-noite.", ""],
	["SENHORA", "Volta pra cidade. Pelo amor de Deus,\nnão segue essa estrada.", "aponta"],
	["SENHORA", "E se ver ele no caminho... não para o carro.", "entra"],
]

var phase: Phase = Phase.DRIVE
var input_enabled := true
var car: Node3D
var cam: Camera3D
var wheel: Node3D
var wheel_spin: Node3D
var driver_glass: MeshInstance3D
var camcorder: Node3D
var creature: CorpoSeco
var speed := 0.0
var dist := 0.0               ## quanto o carro já andou na estrada (m)
var lane := LANE              ## deslocamento lateral do carro (m)
var talked := false           ## já conversou com a senhora
var talk_index := -1
var flat_done := false        ## já passou pela parte do pneu
var tension := false          ## o main toca o coração quando true
var on_foot: OnFootSection
var flat_wheel: Node3D
var _roll := 0.0
var lift := 0.0   ## quanto o macaco ergueu o carro (m); a inclinação vem junto
var _exit_ready := false

var woman: Node3D
var woman_head: Node3D
var woman_arm_l: Node3D
var woman_arm_r: Node3D
var _woman_lights: Array[OmniLight3D] = []
var _woman_home: Vector3      ## porta da casa (coordenadas globais)

var _pts := PackedVector3Array()   # ponto central da pista a cada metro
var _hdg := PackedFloat32Array()   # direção (ângulo em Y) a cada metro
var _yaw := 0.0
var _pitch := 0.0
var _car_yaw := 0.0
var _engine: AudioStreamPlayer
var _amb: AudioStreamPlayer
var _wait := 0.0
var _talk_t := 0.0
var _said := {}
var _shake := 0.0
var _shards: Array = []


func build() -> void:
	_build_path()
	_road()
	_forest()
	_lampposts()
	_signs()
	_woman_house()
	_chacara()
	_nail_board()
	_build_car()
	_car_exterior()
	_place_car()
	on_foot = OnFootSection.new()
	add_child(on_foot)
	on_foot.build(self)
	on_foot.prompt_changed.connect(func(t): prompt_changed.emit(t))
	on_foot.finished.connect(_enter_car)
	creature = CorpoSeco.new()
	add_child(creature)
	creature.stop()
	# A estrada não tem colisão: sem isso a gravidade dele o faria cair no vazio.
	# Aqui ele é só um "boneco" movido pelo roteiro.
	creature.set_physics_process(false)
	creature.visible = false
	creature.global_position = Vector3(0, -100, 0)  # escondido até a hora certa

	_engine = AudioStreamPlayer.new()
	_engine.stream = Sfx.streams["motor_loop"]
	_engine.volume_db = 0.0  # mais forte (antes -10)
	_engine.bus = &"Mundo"
	add_child(_engine)
	_engine.play()
	_amb = AudioStreamPlayer.new()
	_amb.stream = Sfx.streams["amb_externo"]
	_amb.volume_db = -20.0  # abafado: vidro fechado
	_amb.bus = &"Mundo"
	add_child(_amb)
	_amb.play()


# --- traçado da estrada ------------------------------------------------------------------
# Heading θ: o carro anda na direção (-sin θ, 0, -cos θ). Com θ = 0 isso é -Z, como antes.
# Basis(UP, θ) leva o -Z local para essa direção, então qualquer coisa montada "olhando
# para -Z" e girada por θ fica alinhada com a pista (+X local = lado direito da pista).

func _heading_at(s: float) -> float:
	var th := 0.0
	for c in CURVES:
		th += c[2] * smoothstep(c[0], c[1], s)
	return th


func _build_path() -> void:
	var p := Vector3.ZERO
	for i in int(ROAD_LEN) + 1:
		_pts.append(p)
		_hdg.append(_heading_at(float(i)))
		var th := _heading_at(float(i) + 0.5)  # meio do passo: integra melhor a curva
		p += Vector3(-sin(th), 0.0, -cos(th))


## Ponto central da pista na distância `s`. Antes do início/depois do fim, segue reto.
func road_point(s: float) -> Vector3:
	if s <= 0.0:
		return _pts[0] + road_dir(0.0) * s
	var last := _pts.size() - 1
	if s >= float(last):
		return _pts[last] + road_dir(float(last)) * (s - float(last))
	var i := int(s)
	return _pts[i].lerp(_pts[i + 1], s - float(i))


func road_heading(s: float) -> float:
	var last := _hdg.size() - 1
	var c := clampf(s, 0.0, float(last))
	var i := mini(int(c), last - 1)
	return lerpf(_hdg[i], _hdg[i + 1], c - float(i))


func road_dir(s: float) -> Vector3:
	var th := road_heading(s)
	return Vector3(-sin(th), 0.0, -cos(th))


func road_right(s: float) -> Vector3:
	var th := road_heading(s)
	return Vector3(cos(th), 0.0, -sin(th))


## Transform alinhado com a pista: origem no ponto (s, lateral), -Z local = para frente.
func road_xform(s: float, lateral: float, y := 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, road_heading(s)), road_point(s) + road_right(s) * lateral + Vector3(0, y, 0))


## Nó-âncora alinhado com a pista; os filhos usam coordenadas locais (x = lateral).
func _anchor(s: float, lateral := 0.0) -> Node3D:
	var n := Node3D.new()
	add_child(n)
	n.transform = road_xform(s, lateral)
	return n


## Curvatura (rad/m): quanto a pista vira por metro. Usada para girar o volante.
func curvature(s: float) -> float:
	return (road_heading(s + 1.0) - road_heading(s - 1.0)) / 2.0


## Coloca o carro na estrada a partir de `dist`/`lane`.
func _place_car() -> void:
	car.position = road_point(dist) + road_right(dist) * lane + Vector3.UP * lift * 0.5
	# Macaco do lado direito: o lado direito sobe mais (o carro inclina para a esquerda).
	car.rotation = Vector3(0, road_heading(dist) + _car_yaw, _roll + lift * 0.5)


## Usado pelos testes/prints: teleporta o carro para a distância `s`.
func place_car(s: float, lateral := LANE) -> void:
	dist = s
	lane = lateral
	_place_car()


# --- cenário --------------------------------------------------------------------------

func _road() -> void:
	# Chão: blocos de grama de 40x40 m só onde a estrada passa perto. Blocos separados
	# (e não um plano gigante) porque no renderer Compatibility cada objeto aceita no
	# máximo 16 luzes: um plano único "veria" todos os postes ao mesmo tempo.
	const TILE := 40.0
	var tiles := {}
	var s := -60.0
	while s < ROAD_LEN + 60.0:
		var p := road_point(s)
		for dx in range(-2, 3):
			for dz in range(-2, 3):
				var k := Vector2i(floori(p.x / TILE) + dx, floori(p.z / TILE) + dz)
				tiles[k] = true
		s += 10.0
	var pm := PlaneMesh.new()
	pm.size = Vector2(TILE, TILE)
	pm.subdivide_width = 16
	pm.subdivide_depth = 16
	var gmat := Tex.mat("grama", Vector2(TILE / 2.0, TILE / 2.0))
	for k in tiles:
		var g := MeshInstance3D.new()
		g.mesh = pm
		g.material_override = gmat
		add_child(g)
		g.position = Vector3((k.x + 0.5) * TILE, 0, (k.y + 0.5) * TILE)

	# Asfalto: faixa de 7 m que acompanha a curva, em pedaços de 40 m (mesmo motivo das
	# luzes). Quadrados de ~1 m e 6 cm acima da grama: com o "tremor" de vértices do PS1,
	# polígonos grandes tremem mais que a grama em volta e a borda piscava.
	var amat := Tex.mat("asfalto")
	var cols := 6
	var c0 := -20.0
	while c0 < ROAD_LEN:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var s0 := c0
		while s0 < minf(c0 + 40.0, ROAD_LEN):
			var s1 := s0 + 1.0
			for c in cols:
				var la := -3.5 + 7.0 * c / cols
				var lb := -3.5 + 7.0 * (c + 1) / cols
				var a := _road_vertex(s0, la)
				var b := _road_vertex(s0, lb)
				var d := _road_vertex(s1, la)
				var e := _road_vertex(s1, lb)
				# As duas ordens de vértice: assim a face de cima aparece qualquer que seja
				# a convenção de "frente" do shader.
				for tri in [[a, b, d], [b, e, d], [a, d, b], [b, d, e]]:
					for v in tri:
						st.set_normal(Vector3.UP)
						st.set_uv(v[1])
						st.add_vertex(v[0])
			s0 = s1
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = amat
		add_child(mi)
		c0 += 40.0

	# Faixa amarela tracejada: uma MultiMesh por trecho, girada com a pista.
	var dash := BoxMesh.new()
	dash.size = Vector3(0.15, 0.01, 2.0)
	var dmat := Tex.mat("liso", Vector2.ONE, Color(0.75, 0.65, 0.3))
	var chunk: Array[Transform3D] = []
	var ds := 0.0
	while ds < ROAD_LEN:
		chunk.append(road_xform(ds, 0.0, 0.08))
		if chunk.size() == 10:
			_multimesh(dash, chunk, dmat)
			chunk = []
		ds += 6.0
	if not chunk.is_empty():
		_multimesh(dash, chunk, dmat)


func _road_vertex(s: float, lateral: float) -> Array:
	var p := road_point(s) + road_right(s) * lateral + Vector3(0, 0.06, 0)
	# Textura repete a cada 2 m nos dois sentidos (igual ao plano antigo).
	return [p, Vector2((lateral + 3.5) / 2.0, s / 2.0)]


## Distância horizontal até o trecho de pista perto de `s` (usado para não plantar árvore
## no asfalto do lado de dentro das curvas).
func _dist_to_road(p: Vector3, s: float) -> float:
	var best := INF
	var t := s - 90.0
	while t <= s + 90.0:
		var q := road_point(t)
		best = minf(best, Vector2(p.x - q.x, p.z - q.z).length())
		t += 3.0
	return best


func _forest() -> void:
	# Centenas de árvores com MultiMesh, agrupadas por trecho de 80 m (limite de luzes).
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.18
	trunk.bottom_radius = 0.25
	trunk.height = 1.0
	trunk.radial_segments = 5
	var crown := LevelKit.tree_mesh()
	var groups := {}
	for i in 1190:  # ~1 árvore/m de estrada
		var s := rng.randf_range(-20.0, ROAD_LEN + 20.0)
		var side := -1.0 if i % 2 == 0 else 1.0
		var lat := side * rng.randf_range(6.5, 38.0)
		# Clareiras: casa da senhora e chácara (as duas à direita).
		if lat > 0.0 and lat < 24.0 and absf(s - S_WOMAN) < 20.0:
			continue
		if lat > 6.0 and s > S_CHACARA - 40.0 and s < S_CHACARA + 30.0:
			continue
		if lat > 0.0 and lat < 22.0 and absf(s - OnFootSection.S_BORR) < 24.0:
			continue  # borracharia
		var p := road_point(s) + road_right(s) * lat
		if _dist_to_road(p, s) < 6.0:
			continue
		var h := rng.randf_range(4.0, 8.0)
		var r := rng.randf_range(1.6, 3.0)
		var g := int((s + 20.0) / 80.0)
		if not groups.has(g):
			groups[g] = [[] as Array[Transform3D], [] as Array[Transform3D]]
		groups[g][0].append(Transform3D(Basis().scaled(Vector3(1, h, 1)), p + Vector3(0, h / 2.0, 0)))
		groups[g][1].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(r * 2.2, r * 2.0, r * 2.2)), p + Vector3(0, h - r * 0.75, 0)))
		# Na área da parte a pé, os troncos têm colisão (para não atravessar árvore).
		if s > OnFootSection.S_BORR - 25.0 and s < S_NAILS + 45.0:
			_trunk_collider(p)
	var tmat := Tex.mat("madeira")
	var cmat := Tex.mat("copa", Vector2.ONE, Color(0.85, 0.85, 0.85))
	for g in groups:
		_multimesh(trunk, groups[g][0], tmat)
		_multimesh(crown, groups[g][1], cmat)


func _trunk_collider(p: Vector3) -> void:
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	sb.collision_mask = 0
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = 0.3
	sh.height = 4.0
	cs.shape = sh
	sb.add_child(cs)
	add_child(sb)
	sb.position = p + Vector3(0, 2.0, 0)


func _multimesh(mesh: Mesh, xforms: Array[Transform3D], mat: Material) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	add_child(mmi)


func _lampposts() -> void:
	# Postes do lado esquerdo, cada vez mais espaçados; alguns queimados.
	var s := 30.0
	var i := 0
	while s < 1030.0:
		var a := _anchor(s, -4.6)
		box(Vector3(0, 3.0, 0), Vector3(0.15, 6.0, 0.15), "metal", false, 1, Color.WHITE, a)
		box(Vector3(0.6, 5.95, 0), Vector3(1.3, 0.1, 0.1), "metal", false, 1, Color.WHITE, a)
		var l := bulb(Vector3(1.1, 5.7, 0), 1.6, Color(1.0, 0.72, 0.4), 13.0, a)
		l.set_meta("sound", false)  # na estrada, dentro do carro, só o motor
		if i % 3 == 2 or s > 600.0:
			l.set_meta("base", 0.0)  # poste queimado: só um clarão de vez em quando
			l.light_energy = 0.0
		s += 36.0 + i * 2.5
		i += 1


func _sign(s: float, text: String, plate: Color, text_color: Color) -> void:
	# Placa à direita da pista, de frente para quem vem (+Z local = de volta para o carro).
	# Mede o texto com a fonte do Label3D e faz a placa do tamanho dele (+ margem),
	# assim o texto nunca vaza para fora da placa.
	const FONT_SIZE := 48
	const PIXEL := 0.0055
	var a := _anchor(s, 4.4)
	var pos := Vector3(0, 2.0, 0)
	var font := ThemeDB.fallback_font
	var tsize := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, FONT_SIZE) * PIXEL
	var bsize := Vector3(tsize.x + 0.3, tsize.y + 0.2, 0.05)
	var post_h := pos.y - bsize.y / 2.0 + 0.2  # do chão até um pouco acima da base da placa
	box(Vector3(0, post_h / 2.0, -0.06), Vector3(0.1, post_h, 0.1), "madeira", false, 1, Color.WHITE, a)
	var board := box(pos, bsize, "liso", false, 1, plate, a)
	box(Vector3(0, 0, -0.005), bsize + Vector3(0.06, 0.06, 0.0), "liso", false, 1, plate.darkened(0.5), board)  # borda
	var lbl := Label3D.new()
	lbl.text = text
	lbl.font = font
	lbl.font_size = FONT_SIZE
	lbl.pixel_size = PIXEL
	lbl.modulate = text_color
	lbl.outline_size = 0
	lbl.double_sided = false
	lbl.shaded = true  # só aparece quando o farol ilumina
	lbl.position = Vector3(0, 0, 0.03)
	board.add_child(lbl)


func _signs() -> void:
	var y := Color(0.8, 0.65, 0.1)
	_sign(60.0, "CUIDADO\nANIMAIS NA PISTA", y, Color(0.05, 0.05, 0.05))
	_sign(230.0, "S. BENTO  4 km", Color(0.1, 0.35, 0.15), Color(0.9, 0.9, 0.85))
	_sign(560.0, "NÃO PARE\nÀ NOITE", Color(0.55, 0.53, 0.5), Color(0.45, 0.02, 0.02))
	_sign(1020.0, "SÍTIO\nSÃO BENTO  →", Color(0.3, 0.2, 0.1), Color(0.85, 0.8, 0.7))


func _woman_house() -> void:
	# Casinha de beira de estrada à direita: calçada, muro baixo com portão, luz da varanda.
	# Coordenadas locais da âncora: x = lateral (direita +), -z = sentido do carro.
	var a := _anchor(S_WOMAN)
	box(Vector3(4.5, 0.05, -1.0), Vector3(1.9, 0.1, 18.0), "chao_porao", false, 1, Color(0.8, 0.8, 0.75), a)  # calçada
	# Muro baixo de tijolo com o vão do portão em z = -1.3.
	box(Vector3(5.6, 0.45, -5.8), Vector3(0.2, 0.9, 8.0), "tijolo", false, 1, Color.WHITE, a)
	box(Vector3(5.6, 0.45, 3.0), Vector3(0.2, 0.9, 8.2), "tijolo", false, 1, Color.WHITE, a)
	for z in [-1.9, -0.7]:
		box(Vector3(5.6, 0.6, z), Vector3(0.3, 1.2, 0.3), "parede", false, 1, Color.WHITE, a)  # pilares
	# Casa.
	var h := Vector3(11.0, 0, -1.5)
	box(h + Vector3(0, 1.35, 0), Vector3(6.5, 2.7, 7.0), "parede", false, 1, Color(0.9, 0.85, 0.75), a)
	var roof_mi := MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.size = Vector3(7.5, 1.6, 8.0)
	roof_mi.mesh = pm
	roof_mi.material_override = Tex.mat("telha", Vector2(4, 4))
	a.add_child(roof_mi)
	roof_mi.position = h + Vector3(0, 3.5, 0)
	roof_mi.rotation.y = PI / 2.0
	box(Vector3(7.74, 1.0, -1.3), Vector3(0.05, 2.0, 0.9), "madeira", false, 1, Color(0.6, 0.45, 0.35), a)  # porta
	var win := box(Vector3(7.74, 1.5, 1.4), Vector3(0.02, 0.7, 0.8), "liso", false, 1, Color.WHITE, a)
	win.material_override = Tex.mat("liso", Vector2.ONE, Color(0.9, 0.6, 0.35), 1.8)  # cortina acesa
	box(Vector3(7.72, 1.5, 1.4), Vector3(0.02, 0.06, 0.9), "madeira", false, 1, Color.WHITE, a)  # travessa
	# Luzes: varanda (em cima da porta) e uma lâmpada no pilar do portão para ver o rosto dela.
	_woman_lights.append(bulb(Vector3(7.4, 2.35, -1.3), 1.5, Color(1.0, 0.75, 0.45), 8.0, a))
	# Poste de luz na calçada, um pouco à frente dela: ilumina o rosto de quem vem de carro.
	box(Vector3(3.9, 2.1, -3.6), Vector3(0.14, 4.2, 0.14), "metal", false, 1, Color.WHITE, a)
	box(Vector3(4.2, 4.15, -3.6), Vector3(0.7, 0.08, 0.08), "metal", false, 1, Color.WHITE, a)
	_woman_lights.append(bulb(Vector3(4.5, 3.9, -3.3), 1.8, Color(1.0, 0.8, 0.55), 8.0, a))
	_woman_home = a.to_global(Vector3(7.3, 0.1, -1.3))

	woman = _build_woman()
	a.add_child(woman)
	woman.position = Vector3(4.9, 0.1, -1.4)
	woman.rotation.y = PI / 2.0  # de frente para a rua (-X local)


func _build_woman() -> Node3D:
	# Senhora de chinelo, vestido comprido de chita e xale, cabelo branco preso em coque.
	# Malhas contínuas (Loft) e rosto pintado, como o Corpo-Seco. Frente = -Z local.
	var w := Node3D.new()
	var skin := Tex.mat("liso", Vector2.ONE, Color(0.52, 0.37, 0.28))
	var dress := Tex.mat("chita", Vector2(5, 4), Color(1.35, 1.35, 1.35))
	var shawl := Tex.mat("pano", Vector2(5, 3), Color(1.9, 0.95, 0.8))
	var hair := Tex.mat("pano", Vector2(2, 2), Color(2.3, 2.3, 2.2))
	for sx in [-0.075, 0.075]:
		Loft.add(w, Loft.tube([[Vector3(sx, 0.0, -0.06), 0.045, 0.10, 0.6], [Vector3(sx, 0.03, -0.06), 0.045, 0.10], [Vector3(sx, 0.055, -0.03), 0.034, 0.055]], 8), Tex.mat("liso", Vector2.ONE, Color(0.16, 0.10, 0.07)))
		Loft.add(w, Loft.tube([[Vector3(sx, 0.05, 0), 0.032, 0.036, 0.8], [Vector3(sx, 0.4, 0), 0.05, 0.05, 0.5]], 7), skin)
	# Vestido: barra rodada, cintura, busto.
	Loft.add(w, Loft.tube([[Vector3(0, 0.95, 0), 0.165, 0.125], [Vector3(0, 0.80, 0), 0.205, 0.165], [Vector3(0, 0.45, 0), 0.225, 0.185, 0.85], [Vector3(0, 0.20, 0), 0.265, 0.215, 0.65]],
		14, Vector2(1, 1), 0.999, Vector3.ZERO, -1.0, 0.13), dress)
	Loft.add(w, Loft.tube([[Vector3(0, 0.92, 0), 0.165, 0.125, 0.8], [Vector3(0, 1.10, -0.012), 0.178, 0.135], [Vector3(0, 1.26, 0), 0.175, 0.095], [Vector3(0, 1.33, 0), 0.07, 0.06]], 12), dress)
	# Avental e xale nos ombros, aberto na frente.
	box(Vector3(0, 0.66, -0.195), Vector3(0.22, 0.46, 0.008), "pano", false, 1, Color(1.7, 1.65, 1.5), w).rotation.x = 0.07
	Loft.add(w, Loft.tube([[Vector3(0, 1.36, 0.01), 0.085, 0.075, 0.8], [Vector3(0, 1.30, 0.005), 0.20, 0.115], [Vector3(0, 1.12, 0.01), 0.235, 0.165, 0.95], [Vector3(0, 0.90, 0.03), 0.245, 0.185, 0.75]],
		14, Vector2(1, 1), 0.82, Vector3.ZERO, -1.0, 0.10), Tex.mat("mortalha", Vector2(1, 0.62), Color(1.25, 0.62, 0.52)))
	Loft.add(w, Loft.tube([[Vector3(0, 1.30, 0), 0.05, 0.05, 0.7], [Vector3(0, 1.40, -0.01), 0.043, 0.045]], 8), skin)
	woman_head = Node3D.new()
	woman_head.position = Vector3(0, 1.36, 0)
	w.add_child(woman_head)
	Loft.add(woman_head, Loft.tube([[Vector3(0, 0.0, -0.045), 0.015, 0.015, 0.8], [Vector3(0, 0.012, -0.040), 0.048, 0.050], [Vector3(0, 0.055, -0.025), 0.070, 0.078],
		[Vector3(0, 0.115, -0.010), 0.083, 0.092], [Vector3(0, 0.165, -0.004), 0.082, 0.094], [Vector3(0, 0.21, 0.0), 0.066, 0.078], [Vector3(0, 0.235, 0.004), 0.02, 0.025]],
		12, Vector2.ONE, 1.0, Vector3(0.18, -0.01, 0.255)), Tex.mat("senhora_rosto"))
	Loft.add(woman_head, Loft.tube([[Vector3(0, 0.092, -0.092), 0.018, 0.016, 0.8], [Vector3(0, 0.105, -0.095), 0.016, 0.018], [Vector3(0, 0.15, -0.088), 0.007, 0.008]], 6), skin)  # nariz
	Loft.add(woman_head, Loft.tube([[Vector3(0, 0.247, 0.006), 0.02, 0.02], [Vector3(0, 0.225, 0.003), 0.070, 0.082], [Vector3(0, 0.17, 0.006), 0.090, 0.098], [Vector3(0, 0.10, 0.012), 0.089, 0.092, 0.9], [Vector3(0, 0.04, 0.02), 0.066, 0.066, 0.7]],
		12, Vector2(1, 1), 0.70), hair)
	_wball(woman_head, Vector3(0, 0.185, 0.105), Vector3(0.10, 0.09, 0.075), hair)  # coque
	_wball(woman_head, Vector3(0.088, 0.105, 0.0), Vector3(0.016, 0.03, 0.02), Tex.mat("liso", Vector2.ONE, Color(0.6, 0.5, 0.25)))  # brinco
	_wball(woman_head, Vector3(-0.088, 0.105, 0.0), Vector3(0.016, 0.03, 0.02), Tex.mat("liso", Vector2.ONE, Color(0.6, 0.5, 0.25)))
	# Braços com pivô no ombro (girar X = para frente, Z = para o lado).
	var arms: Array[Node3D] = []
	for sx in [-0.21, 0.21]:
		var arm := Node3D.new()
		arm.position = Vector3(sx, 1.26, 0)
		w.add_child(arm)
		Loft.add(arm, Loft.tube([[Vector3(0, 0.03, 0), 0.045, 0.045, 0.8], [Vector3(0, -0.10, 0), 0.055, 0.055], [Vector3(0, -0.28, 0), 0.050, 0.052, 0.8]], 8), shawl)
		Loft.add(arm, Loft.tube([[Vector3(0, -0.24, 0), 0.032, 0.032, 0.6], [Vector3(0, -0.48, 0), 0.023, 0.025], [Vector3(0, -0.53, 0), 0.033, 0.020], [Vector3(0, -0.60, -0.01), 0.022, 0.012, 0.8]], 7), skin)
		arms.append(arm)
	woman_arm_l = arms[0]
	woman_arm_r = arms[1]
	# Braços cruzados no começo (está esperando, olhando a rua).
	woman_arm_l.rotation = Vector3(1.1, 0, -0.5)
	woman_arm_r.rotation = Vector3(1.1, 0, 0.5)
	return w


func _wball(parent: Node3D, at: Vector3, size: Vector3, mat: Material) -> void:
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	sm.radial_segments = 8
	sm.rings = 4
	Loft.add(parent, sm, mat, at).scale = size


func _chacara() -> void:
	# Cerca, porteira e a casa ao longe à direita, com uma janela acesa.
	# Âncora em S_CHACARA: o z local é o antigo z + 318 (a estrada era reta antes).
	var a := _anchor(S_CHACARA)
	var z := 36.0
	while z > -27.0:
		if absf(z - 18.0) > 2.5:  # vão da porteira em z = +18 (s ≈ 830)
			box(Vector3(7.5, 0.7, z), Vector3(0.12, 1.4, 0.12), "madeira", false, 1, Color.WHITE, a)
		z -= 2.5
	box(Vector3(7.5, 1.0, 4.5), Vector3(0.06, 0.08, 63.0), "madeira", false, 1, Color.WHITE, a)
	box(Vector3(7.5, 0.5, 4.5), Vector3(0.06, 0.08, 63.0), "madeira", false, 1, Color.WHITE, a)
	var h := Vector3(28, 0, 0)
	box(h + Vector3(0, 1.4, 0), Vector3(12, 2.8, 8), "parede", false, 1, Color.WHITE, a)
	var roof_mi := MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.size = Vector3(13, 2.0, 9)
	roof_mi.mesh = pm
	roof_mi.material_override = Tex.mat("telha", Vector2(6, 4))
	a.add_child(roof_mi)
	roof_mi.position = h + Vector3(0, 3.8, 0)
	roof_mi.rotation.y = PI / 2.0
	var win := box(h + Vector3(-6.02, 1.5, 1.5), Vector3(0.02, 0.8, 0.9), "liso", false, 1, Color(1, 0.7, 0.35), a)
	win.material_override = Tex.mat("liso", Vector2.ONE, Color(1.0, 0.65, 0.3), 2.5)
	bulb(h + Vector3(-7.0, 1.5, 1.5), 0.8, Color(1.0, 0.6, 0.3), 9.0, a)


func _nail_board() -> void:
	# Tábua cheia de pregos atravessada na pista. Escura: dá para ver só em cima da hora.
	var a := _anchor(S_NAILS)
	box(Vector3(0, 0.1, 0), Vector3(6.8, 0.05, 0.25), "tabua_escura", false, 1, Color.WHITE, a)
	for i in 34:
		box(Vector3(-3.3 + i * 0.2, 0.15, randf_range(-0.08, 0.08)), Vector3(0.02, 0.06, 0.02), "metal", false, 1, Color(0.6, 0.6, 0.6), a)
	var it := Interactable.create(a, a.to_global(Vector3(0, 0.3, 0)), Vector3(6.8, 0.6, 0.6), "Examinar tábua")
	it.used.connect(func(_p):
		Game.say("Tábua cheia de prego, atravessada certinho na pista.\nIsso não caiu de caminhão nenhum."))


func _car_exterior() -> void:
	# O que só aparece de fora: rodas, para-choques, grade, lanternas e chassi.
	var black := Color(0.06, 0.06, 0.06)
	box(Vector3(0, 0.27, 0.2), Vector3(1.7, 0.16, 5.6), "metal", false, 1, black, car)          # chassi
	box(Vector3(0, 0.62, -2.71), Vector3(1.76, 0.5, 0.06), "metal", false, 1, Color(0.2, 0.2, 0.2), car)  # grade
	box(Vector3(0, 0.36, -2.78), Vector3(1.86, 0.14, 0.14), "metal", false, 1, Color(0.5, 0.5, 0.5), car)  # para-choque
	box(Vector3(0, 0.5, 3.17), Vector3(1.86, 0.14, 0.12), "metal", false, 1, Color(0.5, 0.5, 0.5), car)
	for hx in [-0.6, 0.6]:
		box(Vector3(hx, 0.74, -2.75), Vector3(0.32, 0.16, 0.04), "liso", false, 1, Color.WHITE, car) \
			.material_override = Tex.mat("liso", Vector2.ONE, Color(1.0, 0.95, 0.8), 2.0)
	for tx in [-0.75, 0.75]:
		box(Vector3(tx, 0.85, 3.15), Vector3(0.14, 0.2, 0.04), "liso", false, 1, Color.WHITE, car) \
			.material_override = Tex.mat("liso", Vector2.ONE, Color(0.8, 0.05, 0.03), 1.5)
	for wx in [-0.95, 0.95]:
		for wz in [-1.75, 2.0]:
			var w := make_wheel(Color(0.55, 0.55, 0.55), signf(wx))
			w.position = Vector3(wx, 0.38, wz)
			car.add_child(w)
			if wx > 0.0 and wz < 0.0:
				flat_wheel = w  # dianteira direita: a que fura


## Uma roda: pneu (cilindro deitado no eixo X), calota e 4 porcas sextavadas.
## `side` = +1 para rodas do lado direito (calota virada para +X), -1 para o esquerdo.
## As porcas se chamam "porca0".."porca3" para a animação da troca achá-las.
func make_wheel(hub_color: Color, side := 1.0) -> Node3D:
	var w := Node3D.new()
	var tire := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.38
	cm.bottom_radius = 0.38
	cm.height = 0.24
	cm.radial_segments = 10
	cm.rings = 1
	tire.mesh = cm
	tire.material_override = Tex.mat("liso", Vector2.ONE, Color(0.05, 0.05, 0.05))
	tire.rotation.z = PI / 2.0
	w.add_child(tire)
	# Roda de aço (aro) + calota redonda no meio.
	for part in [[0.25, 0.02, 0.118, hub_color.darkened(0.45)], [0.15, 0.02, 0.128, hub_color]]:
		var hm := CylinderMesh.new()
		hm.top_radius = part[0]
		hm.bottom_radius = part[0]
		hm.height = part[1]
		hm.radial_segments = 10
		hm.rings = 1
		var hub := MeshInstance3D.new()
		hub.mesh = hm
		hub.material_override = Tex.mat("metal", Vector2.ONE, part[3])
		hub.rotation.z = PI / 2.0
		hub.position.x = side * part[2]
		w.add_child(hub)
	var nut_mesh := CylinderMesh.new()
	nut_mesh.top_radius = 0.022
	nut_mesh.bottom_radius = 0.022
	nut_mesh.height = 0.03
	nut_mesh.radial_segments = 6
	nut_mesh.rings = 1
	var nut_mat := Tex.mat("metal", Vector2.ONE, Color(0.75, 0.75, 0.72))
	for i in 4:
		var a := TAU * i / 4.0 + PI / 4.0
		var nut := MeshInstance3D.new()
		nut.name = "porca%d" % i
		nut.mesh = nut_mesh
		nut.material_override = nut_mat
		nut.rotation.z = PI / 2.0
		nut.position = Vector3(side * 0.145, cos(a) * 0.08, sin(a) * 0.08)
		w.add_child(nut)
	return w


func _build_car() -> void:
	car = Node3D.new()
	add_child(car)
	car.position = Vector3(1.6, 0, 0)
	# Caminhonete de cabine simples, montada com caixas. Eixos locais: frente = -Z,
	# direita = +X. Cabine de z = -0.75 (painel) a z = +0.78 (parede de trás).
	var red := Color(0.5, 0.17, 0.12)
	var trim := Color(0.16, 0.14, 0.12)   # forro interno
	var seat := Color(0.28, 0.21, 0.17)
	var black := Color(0.06, 0.06, 0.06)
	var B := func(pos: Vector3, size: Vector3, kind: String, col: Color) -> MeshInstance3D:
		return box(pos, size, kind, false, 1, col, car)

	# Piso, painel e console.
	B.call(Vector3(0, 0.3, 0), Vector3(1.7, 0.06, 1.6), "pano", black)
	B.call(Vector3(0, 0.78, -0.72), Vector3(1.66, 0.36, 0.42), "pano", trim)          # painel
	B.call(Vector3(-0.4, 1.0, -0.6), Vector3(0.46, 0.1, 0.18), "liso", black)          # cluster de instrumentos
	B.call(Vector3(0, 0.45, -0.2), Vector3(0.22, 0.25, 0.6), "pano", trim)            # console central
	B.call(Vector3(0, 0.66, -0.2), Vector3(0.03, 0.2, 0.03), "liso", black)            # alavanca de câmbio
	# Capô, para-lamas e grade (vistos pelo para-brisa).
	B.call(Vector3(0, 0.86, -1.8), Vector3(1.76, 0.08, 1.8), "metal", red)
	for sx in [-0.88, 0.88]:
		B.call(Vector3(sx, 0.62, -1.8), Vector3(0.08, 0.5, 1.8), "metal", red)
	# Colunas do para-brisa (A): inclinadas para trás, do painel até o teto.
	for sx in [-0.83, 0.83]:
		var pillar: MeshInstance3D = B.call(Vector3(sx, 1.34, -0.675), Vector3(0.07, 0.9, 0.07), "metal", red)
		pillar.rotation.x = 0.53  # topo inclinado para trás (+Z)
	# Teto com forro e retrovisor interno.
	B.call(Vector3(0, 1.75, 0.15), Vector3(1.74, 0.05, 1.3), "pano", trim)
	B.call(Vector3(0, 1.78, 0.15), Vector3(1.76, 0.03, 1.34), "metal", red)
	# Retrovisor interno pendurado por uma haste presa no teto (borda da frente: z = -0.5).
	B.call(Vector3(0, 1.69, -0.47), Vector3(0.03, 0.1, 0.03), "liso", black)
	B.call(Vector3(0, 1.62, -0.45), Vector3(0.26, 0.07, 0.03), "liso", Color(0.07, 0.08, 0.09))
	# Portas: painel de baixo (lataria + forro interno com apoio de braço), batente de cima
	# e coluna B. A janela fica aberta, exceto o vidro do motorista (quebra no ataque).
	for sx in [-0.86, 0.86]:
		var inner: float = sx - signf(sx) * 0.04
		B.call(Vector3(sx, 0.64, 0.0), Vector3(0.04, 0.68, 1.5), "metal", red)
		B.call(Vector3(inner, 0.64, 0.0), Vector3(0.04, 0.66, 1.46), "pano", trim)
		B.call(Vector3(inner - signf(sx) * 0.04, 0.88, 0.05), Vector3(0.06, 0.05, 0.5), "pano", seat)
		B.call(Vector3(sx, 1.72, 0.15), Vector3(0.06, 0.06, 1.3), "metal", red)
		B.call(Vector3(sx, 1.35, 0.74), Vector3(0.06, 0.8, 0.08), "metal", red)
		# Retrovisor externo: braço saindo da porta + a caixa do espelho encostada nele.
		B.call(Vector3(sx + signf(sx) * 0.07, 1.02, -0.62), Vector3(0.14, 0.04, 0.04), "metal", red)
		B.call(Vector3(sx + signf(sx) * 0.16, 1.08, -0.62), Vector3(0.1, 0.14, 0.05), "liso", black)
	# Parede de trás da cabine com o vidro traseiro (buraco no meio).
	B.call(Vector3(0, 0.675, 0.78), Vector3(1.72, 0.75, 0.06), "metal", red)
	B.call(Vector3(0, 1.62, 0.78), Vector3(1.72, 0.22, 0.06), "metal", red)
	for sx in [-0.67, 0.67]:
		B.call(Vector3(sx, 1.28, 0.78), Vector3(0.38, 0.46, 0.06), "metal", red)
	# Caçamba (aparece pelo vidro de trás).
	B.call(Vector3(0, 0.6, 1.95), Vector3(1.76, 0.06, 2.3), "metal", red.darkened(0.3))
	for sx in [-0.88, 0.88]:
		B.call(Vector3(sx, 0.85, 1.95), Vector3(0.06, 0.5, 2.3), "metal", red)
	B.call(Vector3(0, 0.85, 3.1), Vector3(1.76, 0.5, 0.06), "metal", red)
	# Bancos (motorista e passageiro) com encosto e apoio de cabeça.
	for sx in [-0.4, 0.4]:
		B.call(Vector3(sx, 0.48, 0.3), Vector3(0.58, 0.16, 0.6), "pano", seat)
		B.call(Vector3(sx, 0.92, 0.66), Vector3(0.58, 0.74, 0.12), "pano", seat)
		B.call(Vector3(sx, 1.4, 0.68), Vector3(0.3, 0.2, 0.1), "pano", seat)
	# Vidros: para-brisa e janela do motorista, quase transparentes.
	var glass := StandardMaterial3D.new()
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	# Com iluminação (não "unshaded"): à noite o vidro some e só reflete quando
	# uma luz bate nele. Unshaded deixava tudo cinza e enevoado.
	glass.albedo_color = Color(0.2, 0.25, 0.28, 0.12)
	glass.roughness = 1.0
	glass.metallic_specular = 0.0  # sem brilho (o reflexo virava um ponto no meio do vidro)
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	var ws: MeshInstance3D = B.call(Vector3(0, 1.34, -0.675), Vector3(1.6, 0.9, 0.01), "liso", Color.WHITE)
	ws.rotation.x = 0.53
	ws.material_override = glass
	driver_glass = B.call(Vector3(-0.86, 1.34, 0.0), Vector3(0.01, 0.72, 1.4), "liso", Color.WHITE)
	driver_glass.material_override = glass
	# Luz fraca de cabine para o interior não virar um buraco preto.
	var cabin := OmniLight3D.new()
	cabin.position = Vector3(0, 1.6, 0.1)
	cabin.omni_range = 2.2
	cabin.light_energy = 0.35
	cabin.light_color = Color(1.0, 0.8, 0.6)
	car.add_child(cabin)

	# Volante. Estrutura em dois nós para girar certo:
	#   wheel  → inclina a coluna de direção (só rotação X, fixa)
	#   spin   → gira em torno do próprio eixo do aro (Y local do toro)
	# O TorusMesh fica deitado no plano XZ, com o eixo em Y; por isso o giro é em Y.
	wheel = Node3D.new()
	wheel.position = Vector3(-0.4, 1.05, -0.45)
	wheel.rotation.x = 1.0
	car.add_child(wheel)
	wheel_spin = Node3D.new()
	wheel.add_child(wheel_spin)
	var tm := TorusMesh.new()
	tm.inner_radius = 0.15
	tm.outer_radius = 0.185
	tm.rings = 14
	tm.ring_segments = 5
	var wmi := MeshInstance3D.new()
	wmi.mesh = tm
	wmi.material_override = Tex.mat("liso", Vector2.ONE, Color(0.08, 0.08, 0.08))
	wheel_spin.add_child(wmi)
	box(Vector3.ZERO, Vector3(0.31, 0.03, 0.04), "liso", false, 1, Color(0.08, 0.08, 0.08), wheel_spin)  # raio
	box(Vector3(0, 0, 0.08), Vector3(0.04, 0.03, 0.16), "liso", false, 1, Color(0.08, 0.08, 0.08), wheel_spin)
	box(Vector3.ZERO, Vector3(0.09, 0.05, 0.09), "liso", false, 1, Color(0.12, 0.12, 0.12), wheel_spin)   # buzina
	box(Vector3(0, -0.2, 0), Vector3(0.06, 0.4, 0.06), "liso", false, 1, black, wheel)                 # coluna
	# Câmera VHS no banco do passageiro.
	camcorder = Node3D.new()
	camcorder.position = Vector3(0.4, 0.63, 0.25)
	camcorder.rotation.y = 0.4
	car.add_child(camcorder)
	box(Vector3.ZERO, Vector3(0.14, 0.14, 0.3), "liso", false, 1, Color(0.1, 0.1, 0.1), camcorder)
	box(Vector3(0, 0.0, -0.19), Vector3(0.09, 0.09, 0.08), "liso", false, 1, Color(0.02, 0.02, 0.03), camcorder)
	box(Vector3(0.05, 0.05, 0.1), Vector3(0.02, 0.02, 0.02), "liso", false, 1, Color(0.8, 0.05, 0.05), camcorder) \
		.material_override = Tex.mat("liso", Vector2.ONE, Color(0.9, 0.05, 0.05), 3.0)
	# Faróis.
	for hx in [-0.6, 0.6]:
		var hl := SpotLight3D.new()
		hl.position = Vector3(hx, 0.75, -2.8)
		hl.spot_range = 45.0
		hl.spot_angle = 30.0
		hl.spot_attenuation = 0.5
		hl.light_energy = 11.0
		hl.light_color = Color(1.0, 0.95, 0.8)
		hl.rotation.x = -0.04
		car.add_child(hl)
	var dash := OmniLight3D.new()
	dash.position = Vector3(-0.3, 0.98, -0.7)
	dash.omni_range = 0.8
	dash.light_energy = 0.5
	dash.light_color = Color(0.3, 0.9, 0.5)
	car.add_child(dash)
	cam = Camera3D.new()
	cam.fov = 70.0
	cam.near = 0.05
	cam.far = 140.0
	cam.position = Vector3(-0.4, 1.4, 0.15)
	car.add_child(cam)
	cam.current = true


# --- entrada ------------------------------------------------------------------------------

const _LOOK_PHASES := [Phase.DRIVE, Phase.APPROACH, Phase.TALK, Phase.FLAT, Phase.STOPPING, Phase.WAIT_CAMERA, Phase.EMPTY]

func handle_input(event: InputEvent) -> void:
	if not input_enabled:
		return
	if phase == Phase.ON_FOOT:
		on_foot.handle_input(event)
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and phase in _LOOK_PHASES:
		var s: float = Game.settings.sensitivity
		_yaw = clampf(_yaw - event.relative.x * s, -LOOK_YAW, LOOK_YAW)
		_pitch = clampf(_pitch - event.relative.y * s, -LOOK_PITCH, LOOK_PITCH)
	elif event.is_action_pressed("interagir"):
		if phase == Phase.WAIT_CAMERA:
			_grab_camera()
		elif phase == Phase.FLAT and _exit_ready:
			_exit_car()
		elif phase == Phase.TALK and _talk_t > 0.3 and talk_index < TALK_LINES.size():
			_next_line()  # E adianta a conversa


# --- roteiro --------------------------------------------------------------------------------

var _line_time := 4.0

func _physics_process(delta: float) -> void:
	if phase == Phase.DONE:
		return
	var steer := 0.0
	if input_enabled and phase in [Phase.DRIVE, Phase.APPROACH]:
		steer = Input.get_axis("esquerda", "direita")
	match phase:
		Phase.DRIVE:
			_pedals(delta)
			_lines()
			if not talked and dist > S_WOMAN - 45.0 and dist < S_WOMAN_STOP:
				_start_approach()
			elif not flat_done and dist > S_NAILS - 1.5 and dist < S_NAILS + 20.0:
				_hit_nails()
			elif dist > S_REVEAL:
				_reveal_creature()
		Phase.APPROACH:
			# Encosta sozinho perto da senhora: a velocidade máxima é a que ainda dá
			# para parar no ponto certo freando a 2,5 m/s² (v = √(2·a·d)).
			_pedals(delta)
			var rem := S_WOMAN_STOP - dist
			var cap := sqrt(2.0 * 2.5 * maxf(rem, 0.0))
			speed = minf(maxf(speed, minf(2.0, cap)), cap)
			lane = move_toward(lane, 2.0, delta * 0.8)  # chega perto da calçada
			if rem <= 0.05:
				speed = 0.0
				dist = S_WOMAN_STOP
				_start_talk()
		Phase.FLAT:
			# Pneu estourado: o carro puxa para a direita, trepida e para no acostamento.
			speed = move_toward(speed, 0.0, 5.0 * delta)
			lane = move_toward(lane, 2.9, delta * 0.9 * minf(speed, 3.0))
			_roll = lerpf(_roll, -0.035, delta * 4.0)
			_shake = maxf(_shake, 0.25 * minf(speed / 6.0, 1.0))
			if speed <= 0.01 and not _exit_ready:
				_exit_ready = true
				_engine.stop()
				Game.say("Merda... merda! Furou o pneu.\n[E] Descer do carro")
		Phase.TALK:
			_talk_t += delta
			if talk_index < TALK_LINES.size() and _talk_t > _line_time:
				_next_line()
		Phase.STOPPING:
			# Freada forçada: quem dirige é o susto, não o jogador.
			speed = move_toward(speed, 0.0, 10.0 * delta)
			if speed <= 0.01:
				phase = Phase.WAIT_CAMERA
				_wait = 0.0
				Game.say("...que porra é aquela?\n[E] Pegar a câmera")
		Phase.WAIT_CAMERA:
			_wait += delta
			# Ele dá passos lentos em direção ao carro enquanto você hesita.
			var goal := car.global_position + road_dir(dist) * 7.0
			goal.y = 0.0
			creature.global_position = creature.global_position.move_toward(goal, delta * 0.4)
			creature._animate(delta, 0.4)
			if _wait > 15.0:
				_grab_camera()  # não deixa ninguém preso aqui
	dist += speed * delta
	if phase in [Phase.DRIVE, Phase.APPROACH]:
		lane = clampf(lane + steer * minf(speed, 7.0) * 0.5 * delta, -2.6, 2.6)
	_car_yaw = lerpf(_car_yaw, -steer * 0.08 * minf(speed / 5.0, 1.0), delta * 4.0)
	_place_car()
	# Volante: acompanha a curva da pista (curvatura) + a troca de faixa do jogador.
	var wheel_target := 0.0
	if phase in [Phase.DRIVE, Phase.APPROACH, Phase.FLAT]:
		wheel_target = clampf(curvature(dist) * 28.0, -0.9, 0.9) - steer * 0.5
	wheel_spin.rotation.y = lerpf(wheel_spin.rotation.y, wheel_target, delta * 6.0)
	_engine.pitch_scale = 0.7 + speed / MAX_SPEED * 0.9
	_engine.volume_db = lerpf(-7.0, 0.0, speed / MAX_SPEED)  # em marcha lenta fica mais baixo (dá para ouvir a conversa)
	if in_car_quiet():
		_amb.volume_db = -80.0
	# Olhar: o jogador controla, exceto quando o roteiro assume a câmera (tweens).
	if phase in _LOOK_PHASES:
		cam.rotation = Vector3(_pitch, _yaw, 0)
	_shake = move_toward(_shake, 0.0, delta * 1.5)
	cam.position = Vector3(-0.4, 1.4, 0.15) + Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * _shake * 0.05
	_update_shards(delta)
	_animate_woman(delta)


# --- pneu furado ------------------------------------------------------------------------------

func _hit_nails() -> void:
	phase = Phase.FLAT
	flat_done = true
	_exit_ready = false
	_shake = 0.8
	flat_wheel.scale = Vector3(1.0, 0.75, 1.0)  # pneu murcho (achatado)
	flat_wheel.position.y = 0.3
	Sfx.play("pneu", 0.0, 0.0)  # estouro + chiado + o pneu batendo no asfalto
	Game.say("")


func _exit_car() -> void:
	phase = Phase.ON_FOOT
	_exit_ready = false
	Game.say("[F] Lanterna")
	Sfx.play("baque", -10.0)  # porta
	_amb.volume_db = -6.0       # fora do carro: o mato inteiro
	on_foot.setup_car(dist)
	var spawn := car.to_global(Vector3(-1.5, 0, 0.3))
	spawn.y = 0.05
	on_foot.start(spawn, car.rotation.y + PI * 0.75)  # meio virado para a roda furada


func fix_tire() -> void:
	flat_wheel.scale = Vector3.ONE
	flat_wheel.position.y = 0.38
	_roll = 0.0
	car.rotation.z = 0.0


func _enter_car() -> void:
	cam.current = true
	_yaw = 0.0
	_pitch = 0.0
	_amb.volume_db = -80.0
	_engine.play()
	phase = Phase.DRIVE
	Game.say("Bora. Antes que eu desista.")


## Dentro do carro, por enquanto, só o motor toca (pedido do Nick para isolar um
## estalo): sem ambiente e música enquanto dirige/conversa/fura o pneu. Os sons da
## conversa com a senhora (vozes, susto, porta) voltaram.
## Os sustos do final (bicho na pista, vidro quebrando) continuam.
func in_car_quiet() -> bool:
	return phase in [Phase.DRIVE, Phase.APPROACH, Phase.TALK, Phase.FLAT]


func _pedals(delta: float) -> void:
	var accel := Input.is_action_pressed("frente") if input_enabled else false
	var brake := Input.is_action_pressed("tras") if input_enabled else false
	if accel:
		speed = move_toward(speed, MAX_SPEED, 3.0 * delta)
	elif brake:
		speed = move_toward(speed, 0.0, 8.0 * delta)
	else:
		speed = move_toward(speed, 0.0, 0.8 * delta)


func _lines() -> void:
	# Falas de Caio em pontos da estrada (uma vez cada). 3º campo: só depois da conversa.
	var lines := [
		[0.1, "W acelera · S freia · A/D vira · mouse olha", false],
		[90.0, "O GPS morreu faz uns dez quilômetros...\nDeve ser por aqui ainda.", false],
		[290.0, "Nem uma alma nessa estrada.", false],
		[470.0, "\"Volta pra cidade\"... claro, dona. Depois do vídeo.", true],
		[566.0, "\"Não pare à noite\"... que beleza.", false],
		[880.0, "Tábua cheia de prego no meio da estrada...\nAquilo foi de propósito.", false],
		[1030.0, "Ali. Sítio São Bento. Vou estacionar e filmar a casa de longe.", false],
	]
	for l in lines:
		if dist > l[0] and not _said.has(l[0]):
			_said[l[0]] = true
			if l[2] and not talked:
				continue
			Game.say(l[1])


# --- a senhora ---------------------------------------------------------------------------

func _start_approach() -> void:
	phase = Phase.APPROACH
	Game.say("Uma senhora na calçada... vou perguntar o caminho.")


func _start_talk() -> void:
	phase = Phase.TALK
	talk_index = -1
	# Vira o rosto para ela (ela fica à frente e à direita, pela janela do passageiro).
	var tw := create_tween().set_trans(Tween.TRANS_SINE)
	tw.tween_property(self, "_yaw", -0.45, 1.0)
	tw.parallel().tween_property(self, "_pitch", 0.0, 1.0)
	_next_line()


func _next_line() -> void:
	talk_index += 1
	_talk_t = 0.0
	if talk_index >= TALK_LINES.size():
		_woman_goes_inside()
		return
	var line: Array = TALK_LINES[talk_index]
	var text: String = line[1]
	Game.say("%s: %s   [E]" % [line[0], text])
	# Tempo de leitura: cresce com o tamanho da fala. A legenda fica na tela pelo menos
	# esse tempo (ver main._show_msg), então a próxima fala entra antes de ela sumir.
	_line_time = clampf(2.8 + text.length() * 0.035, 3.6, 5.3)
	var her: bool = line[0] == "SENHORA"
	var v := Sfx.play("voz%d" % (randi() % 3), -1.0 if her else -3.0, 0.0)
	v.pitch_scale = 1.45 if her else 0.92  # mesma "voz" sintetizada, aguda para ela
	if line[2] == "":
		return
	var tw := create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
	match line[2]:
		"olha":
			# Descruza os braços e encara o carro.
			tw.tween_property(woman_arm_l, "rotation", Vector3(0.1, 0, -0.08), 0.6)
			tw.tween_property(woman_arm_r, "rotation", Vector3(0.1, 0, 0.08), 0.6)
		"recua":
			# Susto: um passo para trás e a mão no peito.
			tw.tween_property(woman, "position:x", woman.position.x + 0.4, 0.35)
			tw.tween_property(woman_arm_r, "rotation", Vector3(1.5, 0, -0.6), 0.25)
			Sfx.play("susto", -6.0, 0.0)
		"aponta":
			# Aponta de volta para a cidade (de onde o carro veio).
			tw.tween_property(woman_arm_l, "rotation", Vector3(0.15, 0, -1.35), 0.4)
			tw.tween_property(woman_arm_r, "rotation", Vector3(0.1, 0, 0.08), 0.5)
		"entra":
			tw.tween_property(woman_arm_l, "rotation", Vector3(0.1, 0, -0.08), 0.5)


func _woman_goes_inside() -> void:
	Game.say("")
	# Ela dá as costas, entra e apaga a luz. Caio fica sozinho de novo.
	var door_local: Vector3 = (woman.get_parent() as Node3D).to_local(_woman_home)
	var tw := create_tween().set_trans(Tween.TRANS_SINE)
	tw.tween_property(woman, "rotation:y", -PI / 2.0, 0.6)
	tw.tween_property(woman, "position", door_local, 2.4)
	await tw.finished
	woman.visible = false
	Sfx.play("baque", -14.0)  # porta batendo
	await get_tree().create_timer(0.7).timeout
	for l in _woman_lights:
		l.set_meta("base", 0.0)
		l.light_energy = 0.0
	Sfx.play("clique", -8.0)  # interruptor
	await get_tree().create_timer(0.8).timeout
	if phase != Phase.TALK:
		return  # pulou a introdução no meio
	talked = true
	phase = Phase.DRIVE
	Game.say("...Valeu, dona.")
	create_tween().set_trans(Tween.TRANS_SINE).tween_property(self, "_yaw", 0.0, 1.2)


func _animate_woman(delta: float) -> void:
	# Enquanto o carro está perto, ela acompanha o carro com a cabeça (e o corpo, de leve).
	if not woman.visible or absf(dist - S_WOMAN) > 80.0:
		return
	var local := woman.to_local(cam.global_position)
	var yaw := clampf(atan2(-local.x, -local.z), -1.1, 1.1)
	woman_head.rotation.y = lerpf(woman_head.rotation.y, yaw, delta * 3.0)
	woman_head.rotation.x = lerpf(woman_head.rotation.x, -0.08, delta * 3.0)


# --- o Corpo-Seco ----------------------------------------------------------------------------

func _reveal_creature() -> void:
	phase = Phase.STOPPING
	creature.visible = true
	creature.global_position = road_point(dist + 19.0) + road_right(dist + 19.0) * (lane - 0.3)
	var to_car := car.global_position - creature.global_position
	creature.rotation.y = atan2(-to_car.x, -to_car.z)
	Sfx.play("susto", 0.0, 0.0)
	Sfx.play("passo_forte", 2.0)  # pneu travando (aproximação lo-fi)


func _grab_camera() -> void:
	if phase != Phase.WAIT_CAMERA:
		return
	phase = Phase.LOOK_DOWN
	Game.say("")
	var tw := create_tween()
	# Abaixa e vira para o banco do passageiro.
	tw.tween_property(cam, "rotation", Vector3(-0.85, -0.95, 0.0), 0.9).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(func():
		camcorder.visible = false
		creature.visible = false  # some enquanto você não está olhando
		creature.global_position = Vector3(0, -100, 0)
		Sfx.play("clique", -2.0)
		recording_started.emit())
	tw.tween_interval(0.5)
	tw.tween_property(cam, "rotation", Vector3(0.0, 0.0, 0.0), 1.1).set_trans(Tween.TRANS_SINE)
	await tw.finished
	_yaw = 0.0
	_pitch = 0.0
	phase = Phase.EMPTY
	# O motor morre. Só fica o coração e o mato.
	_engine.stop()
	Sfx.play("baque", -12.0)
	await get_tree().create_timer(1.2).timeout
	Game.say("...cadê?")
	await get_tree().create_timer(3.0).timeout
	_attack()


func _attack() -> void:
	if phase != Phase.EMPTY:
		return
	phase = Phase.ATTACK
	input_enabled = false
	# Ele está do lado de fora da janela do motorista (esquerda), virado para dentro.
	creature.visible = true
	creature.global_position = car.to_global(Vector3(-1.25, -0.15, 0.25))
	creature.rotation.y = car.rotation.y - PI / 2.0  # olha para +X local (para dentro do carro)
	creature.arm_l.rotation.x = 1.4
	creature.arm_r.rotation.x = 1.2
	Sfx.play("vidro_quebra", 4.0, 0.0)
	Sfx.play("jumpscare", 4.0, 0.0)
	driver_glass.visible = false
	_spawn_shards()
	_shake = 1.0
	var tw := create_tween()
	tw.tween_property(cam, "rotation", Vector3(0.05, 1.35, 0.0), 0.18)
	tw.tween_interval(0.9)
	tw.tween_callback(func():
		attacked.emit()
		Sfx.play("baque", 4.0))
	tw.tween_property(cam, "rotation", Vector3(0.6, 1.6, 0.5), 0.3)  # puxado pela janela
	tw.tween_interval(1.6)
	await tw.finished
	phase = Phase.DONE
	_amb.stop()
	finished.emit()


func _spawn_shards() -> void:
	for i in 30:
		var s := box(Vector3(-0.8, randf_range(1.0, 1.5), randf_range(-0.6, 0.6)), Vector3(0.04, 0.04, 0.01),
			"liso", false, 1, Color(0.7, 0.8, 0.8), car)
		s.material_override = Tex.mat("liso", Vector2.ONE, Color(0.7, 0.85, 0.85), 0.8)
		_shards.append({"n": s, "v": Vector3(randf_range(0.5, 2.5), randf_range(-0.5, 1.5), randf_range(-1, 1)), "life": 1.5})


func _update_shards(delta: float) -> void:
	for s in _shards.duplicate():
		s.v.y -= 6.0 * delta
		s.n.position += s.v * delta
		s.n.rotation += Vector3(7, 5, 3) * delta
		s.life -= delta
		if s.life <= 0.0:
			s.n.queue_free()
			_shards.erase(s)


## Usado pelo menu de pausa ("Pular introdução") e pelos testes.
func skip() -> void:
	if phase == Phase.DONE:
		return
	phase = Phase.DONE
	recording_started.emit()
	finished.emit()
