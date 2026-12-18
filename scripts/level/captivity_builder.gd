class_name CaptivityBuilder
extends LevelKit
## Os 4 cativeiros. Ficam longe do sítio (x = 400+) e não fazem parte do navmesh.
## Cada um é uma sala fechada com: um item escondido (posição sorteada) e uma saída
## que só abre com esse item. Ao sair, o jogador volta para um ponto do sítio.

## Emitido quando o jogador escapa: posição e direção onde ele reaparece no sítio,
## e o raio de barulho que a fuga fez (o Corpo-Seco pode ouvir).
signal escaped(spawn: Vector3, yaw: float, noise: float)
## A porta do porão abriu (ele está dentro da casa: sem teletransporte).
signal porao_escaped

const DATA := [
	{
		"nome": "Porão",
		"intro": "Você acorda num porão úmido. Uma grade com cadeado bloqueia a escada.",
		"parede": "reboco_sujo", "chao": "chao_porao",
		"item": "grampo", "item_cor": Color(0.3, 0.3, 0.3), "item_tam": Vector3(0.06, 0.01, 0.02),
		"saida": "Grade com cadeado", "saida_tex": "grade",
		"usar": "Abrir o cadeado com o grampo",
		"fala_sem": "Um cadeado velho. Com algo fino dá pra forçar.",
		"fala_ok": "Click. Você sobe a escada e sai pela despensa.",
		"som": "metal", "barulho": 6.0,
		"volta": Vector3(-4.5, 0.1, -17.0), "volta_yaw": 0.0,
	},
	{
		"nome": "Chiqueiro fechado",
		"intro": "Cheiro de lama e coisa podre. As tábuas da porta foram pregadas por fora.",
		"parede": "tabua_escura", "chao": "lama",
		"item": "pe_de_cabra", "item_cor": Color(0.5, 0.15, 0.1), "item_tam": Vector3(0.7, 0.04, 0.04),
		"saida": "Tábuas pregadas", "saida_tex": "madeira",
		"usar": "Arrancar as tábuas com o pé de cabra",
		"fala_sem": "Pregadas firme. Na mão não vai.",
		"fala_ok": "As tábuas estalam alto. Corra.",
		"som": "madeira", "barulho": 25.0,
		"volta": Vector3(-26.5, 0.1, 1.5), "volta_yaw": -PI / 2.0,
	},
	{
		"nome": "Cisterna seca",
		"intro": "Fundo de uma cisterna. O alçapão lá em cima está aberto, mas alto demais.",
		"parede": "pedra", "chao": "lama",
		"item": "corda", "item_cor": Color(0.55, 0.45, 0.25), "item_tam": Vector3(0.3, 0.1, 0.3),
		"saida": "Alçapão no teto", "saida_tex": "tabua_escura",
		"usar": "Laçar o gancho com a corda e subir",
		"fala_sem": "Alto demais. Se eu tivesse uma corda...",
		"fala_ok": "Você sobe, a corda rangendo, e sai perto do poço.",
		"som": "madeira", "barulho": 8.0,
		"volta": Vector3(10.0, 0.1, 7.5), "volta_yaw": PI,
	},
	{
		"nome": "Cripta da capela",
		"intro": "Ossos e terra. Um portão de ferro enferrujado separa você da escada.",
		"parede": "tijolo", "chao": "pedra",
		"item": "chave_ferrugem", "item_cor": Color(0.45, 0.25, 0.1), "item_tam": Vector3(0.12, 0.02, 0.05),
		"saida": "Portão de ferro", "saida_tex": "grade",
		"usar": "Destrancar com a chave enferrujada",
		"fala_sem": "Trancado. A fechadura parece antiga.",
		"fala_ok": "O portão geme. Você sai pela capela.",
		"som": "metal", "barulho": 12.0,
		"volta": Vector3(-30.0, 0.1, -30.0), "volta_yaw": 0.0,
	},
]

var spawns: Array[Vector3] = []
var spawn_yaws: Array[float] = []   ## para onde ele está virado ao acordar
var cage_latch: CageLatch           ## trinco da jaula do porão (noite 1)


func build() -> void:
	for i in DATA.size():
		if i == 0:
			_porao(PORAO_AT)
		else:
			_room(i, Vector3(400 + i * 30, 0, 0))


func _room(i: int, o: Vector3) -> void:
	var d: Dictionary = DATA[i]
	var w := 6.0
	var h := 2.6 if i != 2 else 5.0  # cisterna é alta
	box(o + Vector3(0, -0.05, 0), Vector3(w, 0.1, w), d.chao)
	box(o + Vector3(0, h + 0.05, 0), Vector3(w, 0.1, w), d.parede)
	wall_x(o.z - w / 2.0, o.x - w / 2.0, o.x + w / 2.0, h, d.parede, [], 0.3, self)
	wall_x(o.z + w / 2.0, o.x - w / 2.0, o.x + w / 2.0, h, d.parede, [], 0.3, self)
	wall_z(o.x - w / 2.0, o.z - w / 2.0, o.z + w / 2.0, h, d.parede, [], 0.3, self)
	wall_z(o.x + w / 2.0, o.z - w / 2.0, o.z + w / 2.0, h, d.parede, [], 0.3, self)
	bulb(o + Vector3(0.5, h - 0.4, 0.5), 0.55, Color(1.0, 0.7, 0.4), 6.0)
	spawns.append(o + Vector3(-1.8, 0.1, 1.8))
	spawn_yaws.append(PI)

	# Decoração comum: colchão sujo (rente ao chão: dá para subir e descer), caixotes, balde.
	box(o + Vector3(-1.8, 0.02, 1.8), Vector3(1.0, 0.04, 1.9), "pano", false, 1, Color(0.45, 0.4, 0.3))
	box(o + Vector3(2.2, 0.4, -2.2), Vector3(0.8, 0.8, 0.8), "madeira")
	box(o + Vector3(1.4, 0.3, -2.4), Vector3(0.6, 0.6, 0.6), "madeira")
	box(o + Vector3(2.4, 0.25, 1.0), Vector3(0.4, 0.5, 0.4), "metal", true, 1, Color(0.5, 0.5, 0.45))
	# Manchas escuras no chão (sangue velho, sem gore).
	for _k in 3:
		box(o + Vector3(randf_range(-2, 2), 0.01, randf_range(-2, 2)), Vector3(0.6, 0.01, 0.4), "liso", false, 1, Color(0.12, 0.02, 0.02))

	# Item escondido em uma de 3 posições.
	var spots := [o + Vector3(2.2, 0.85, -2.2), o + Vector3(2.4, 0.55, 1.0), o + Vector3(-2.5, 0.1, -2.4)]
	var pos: Vector3 = spots[randi() % spots.size()]
	var item_id: String = d.item
	var it := Interactable.create(self, pos, d.item_tam + Vector3(0.25, 0.25, 0.25), "Pegar " + Game.ITEM_NAMES[item_id].to_lower())
	if item_id == "grampo":
		_hairpin(it)
	else:
		box(Vector3.ZERO, d.item_tam, "liso", false, 1, d.item_cor, it).material_override = Tex.mat("liso", Vector2.ONE, d.item_cor, 0.4)
	it.used.connect(func(_p):
		if not Game.give_item(item_id):
			return
		Sfx.play("pegar", -6.0)
		it.queue_free())

	# Saída.
	var exit_pos: Vector3
	var exit_size: Vector3
	if i == 2:
		exit_pos = o + Vector3(0, h - 0.1, -1.0)  # alçapão no teto
		exit_size = Vector3(1.2, 0.1, 1.2)
		# Gancho e luz fraca vindo de cima.
		box(exit_pos + Vector3(0, -0.02, 0), exit_size, d.saida_tex, false)
	else:
		exit_pos = o + Vector3(0, 1.1, -w / 2.0 + 0.2)
		exit_size = Vector3(1.4, 2.2, 0.1)
		if d.saida_tex == "grade":
			_gate(exit_pos, exit_size, i == 0)  # grade de verdade (barras 3D), não textura
		else:
			box(exit_pos, exit_size, d.saida_tex, false)
	var ex := Interactable.create(self, exit_pos if i != 2 else o + Vector3(0, 1.5, -1.0),
		exit_size + Vector3(0.2, 0.2, 0.4) if i != 2 else Vector3(1.2, 3.0, 1.2), d.saida)
	ex.prompt_func = func():
		return d.usar if Game.has_item(item_id) else d.saida
	ex.used.connect(func(_p):
		if not Game.has_item(item_id):
			Game.say(d.fala_sem)
			return
		Game.take_item(item_id)
		Sfx.play(d.som, 0.0)
		Game.say(d.fala_ok)
		escaped.emit(d.volta, d.volta_yaw, d.barulho))


func intro_text(i: int) -> String:
	return DATA[i].intro


# --- peças 3D ------------------------------------------------------------------------------

func _iron_mat(col := Color(0.28, 0.24, 0.21)) -> Material:
	return Tex.mat("metal", Vector2.ONE, col)


## Barra cilíndrica de `a` até `b` (pode ser em qualquer direção).
func _bar(parent: Node3D, a: Vector3, b: Vector3, r: float, mat: Material) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = a.distance_to(b)
	cm.radial_segments = 6
	cm.rings = 1
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	mi.material_override = mat
	parent.add_child(mi)
	mi.position = (a + b) / 2.0
	var dir := (b - a).normalized()
	if absf(dir.dot(Vector3.UP)) < 0.999:
		mi.basis = Basis(Quaternion(Vector3.UP, dir))
	return mi


func _solid(parent: Node3D, center: Vector3, size: Vector3) -> CollisionShape3D:
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	sb.collision_mask = 0
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	sb.add_child(cs)
	parent.add_child(sb)
	sb.position = center
	return cs


## Grade de saída: vão escuro (a escada sumindo no breu) + moldura, barras e cadeado.
## Antes era só uma textura vazada em cima da parede e se misturava com o tijolo.
func _gate(c: Vector3, size: Vector3, padlock: bool) -> void:
	var n := Node3D.new()
	add_child(n)
	n.position = c
	# Vão escuro atrás das barras.
	var dark := StandardMaterial3D.new()
	dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dark.albedo_color = Color(0.01, 0.01, 0.012)
	var hole := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(size.x, size.y)
	hole.mesh = qm
	hole.material_override = dark
	hole.position = Vector3(0, 0, -0.045)
	n.add_child(hole)
	# Primeiros degraus aparecendo lá no fundo (só a borda, clarinha).
	for k in 3:
		box(Vector3(0, -size.y / 2.0 + 0.1 + k * 0.22, -0.04), Vector3(size.x - 0.1, 0.02, 0.005), "liso", false, 1,
			Color(0.16, 0.14, 0.12).darkened(k * 0.3), n)
	# Batente de madeira em volta do vão (separa a grade da parede).
	var wood := Color(0.3, 0.2, 0.12)
	box(Vector3(-size.x / 2.0 - 0.06, 0, 0), Vector3(0.12, size.y + 0.12, 0.12), "madeira", false, 1, wood, n)
	box(Vector3(size.x / 2.0 + 0.06, 0, 0), Vector3(0.12, size.y + 0.12, 0.12), "madeira", false, 1, wood, n)
	box(Vector3(0, size.y / 2.0 + 0.06, 0), Vector3(size.x + 0.24, 0.12, 0.12), "madeira", false, 1, wood, n)
	# Grade: moldura + barras verticais + 2 travessas.
	var iron := _iron_mat()
	var hx := size.x / 2.0 - 0.03
	var hy := size.y / 2.0 - 0.03
	for y in [-hy, hy, -0.35, 0.45]:
		_bar(n, Vector3(-hx, y, 0.02), Vector3(hx, y, 0.02), 0.018, iron)
	for x in [-hx, hx]:
		_bar(n, Vector3(x, -hy, 0.02), Vector3(x, hy, 0.02), 0.022, iron)
	var nb := 9
	for k in nb:
		var x := lerpf(-hx, hx, (k + 1.0) / (nb + 1.0))
		_bar(n, Vector3(x, -hy, 0.02), Vector3(x, hy, 0.02), 0.012, iron)
	if padlock:
		# Corrente passando pela grade e o cadeado pendurado (latão).
		var brass := Tex.mat("metal", Vector2.ONE, Color(0.62, 0.48, 0.2), 0.15)
		var lock := MeshInstance3D.new()
		var lb := BoxMesh.new()
		lb.size = Vector3(0.09, 0.1, 0.035)
		lock.mesh = lb
		lock.material_override = brass
		lock.position = Vector3(hx - 0.12, -0.05, 0.07)
		n.add_child(lock)
		var shackle := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.022
		tm.outer_radius = 0.032
		tm.rings = 8
		tm.ring_segments = 4
		shackle.mesh = tm
		shackle.material_override = _iron_mat(Color(0.55, 0.55, 0.55))
		shackle.rotation.x = PI / 2.0
		shackle.position = lock.position + Vector3(0, 0.07, 0)
		n.add_child(shackle)
		var chain := _iron_mat(Color(0.4, 0.38, 0.36))
		for k in 5:
			var link := MeshInstance3D.new()
			var lt := TorusMesh.new()
			lt.inner_radius = 0.012
			lt.outer_radius = 0.022
			lt.rings = 6
			lt.ring_segments = 4
			link.mesh = lt
			link.material_override = chain
			link.position = Vector3(hx - 0.12, 0.12 - k * 0.035 + 0.17, 0.05)
			link.rotation = Vector3(PI / 2.0 if k % 2 == 0 else 0.0, 0, PI / 2.0)
			n.add_child(link)


## Grampo de cabelo (o "clipe"): perna reta + perna ondulada, unidas pela dobra,
## com as pontinhas de plástico. Aço claro com brilho próprio para achar no breu.
func _hairpin(parent: Node3D) -> void:
	var n := Node3D.new()
	parent.add_child(n)
	n.rotation.y = randf() * TAU
	n.scale = Vector3.ONE * 1.8  # maior que um grampo de verdade: na resolução baixa some
	n.position.y = 0.004
	var steel := Tex.mat("liso", Vector2.ONE, Color(0.78, 0.76, 0.72), 1.1)  # brilha na lanterna
	var tip := Tex.mat("liso", Vector2.ONE, Color(0.05, 0.05, 0.05))
	var L := 0.065
	var y := -0.004
	# Perna reta.
	_bar(n, Vector3(-L / 2.0, y, -0.004), Vector3(L / 2.0, y, -0.004), 0.0026, steel)
	# Perna ondulada: zigue-zague de 4 pedacinhos.
	var pts := [Vector3(-L / 2.0, y, 0.004), Vector3(-L / 4.0, y, 0.0065), Vector3(0, y, 0.0035),
		Vector3(L / 4.0, y, 0.0065), Vector3(L / 2.0 - 0.004, y, 0.003)]
	for k in pts.size() - 1:
		_bar(n, pts[k], pts[k + 1], 0.0026, steel)
	# Dobra (ponta fechada) e pontinhas de plástico nas pontas abertas.
	_bar(n, Vector3(-L / 2.0, y, -0.004), Vector3(-L / 2.0 - 0.003, y, 0.0), 0.0028, steel)
	_bar(n, Vector3(-L / 2.0 - 0.003, y, 0.0), Vector3(-L / 2.0, y, 0.004), 0.0028, steel)
	for z in [-0.004, 0.003]:
		var b := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.0028
		sm.height = 0.0056
		sm.radial_segments = 6
		sm.rings = 3
		b.mesh = sm
		b.material_override = tip
		b.position = Vector3(L / 2.0 if z < 0.0 else L / 2.0 - 0.004, y, z)
		n.add_child(b)


## Jaula no canto do porão (onde fica o colchão), com porta e trinco por fora.
## Lados: ao longo de X em z = 0,5 e ao longo de Z em x = -0,5 (porta de z 1,0 a 1,8).
func _cage(o: Vector3, parent: Node3D = self) -> void:
	var n := Node3D.new()
	parent.add_child(n)
	n.position = o
	var iron := _iron_mat()
	var H := 2.0
	var x0 := -2.85
	var z1 := 2.85
	var cx := -0.5   # lado da porta
	var cz := 0.5    # lado da frente
	var step := 0.14
	# Lado ao longo de X (z = cz).
	var x := x0 + 0.05
	while x < cx:
		_bar(n, Vector3(x, 0, cz), Vector3(x, H, cz), 0.012, iron)
		x += step
	# Lado ao longo de Z (x = cx), sem o vão da porta.
	var z := cz
	while z <= z1:
		if z < 0.98 or z > 1.82:
			_bar(n, Vector3(cx, 0, z), Vector3(cx, H, z), 0.012, iron)
		z += step
	# Cantoneiras, travessas e o teto de barras.
	_bar(n, Vector3(cx, 0, cz), Vector3(cx, H, cz), 0.025, iron)
	for y in [0.03, 1.0, H]:
		_bar(n, Vector3(x0, y, cz), Vector3(cx, y, cz), 0.016, iron)
		# Lado da porta: as travessas param no vão (só a de cima atravessa, acima da porta).
		if y >= H:
			_bar(n, Vector3(cx, y, cz), Vector3(cx, y, z1), 0.016, iron)
		else:
			_bar(n, Vector3(cx, y, cz), Vector3(cx, y, 0.98), 0.016, iron)
			_bar(n, Vector3(cx, y, 1.82), Vector3(cx, y, z1), 0.016, iron)
	x = x0 + 0.3
	while x < cx:
		_bar(n, Vector3(x, H, cz), Vector3(x, H, z1), 0.01, iron)
		x += 0.3
	# Batentes da porta (o da direita tem o gancho onde o trinco apoia).
	for zz in [0.98, 1.82]:
		_bar(n, Vector3(cx, 0, zz), Vector3(cx, H, zz), 0.022, iron)
	var hook := Node3D.new()
	n.add_child(hook)
	hook.position = Vector3(cx + 0.05, 1.0, 1.85)
	_bar(hook, Vector3(-0.04, 0, 0), Vector3(0.0, 0, 0), 0.01, iron)
	_bar(hook, Vector3(0.0, -0.03, 0), Vector3(0.0, 0.05, 0), 0.01, iron)  # gancho em U
	_bar(hook, Vector3(0.0, -0.03, 0.035), Vector3(0.0, 0.05, 0.035), 0.01, iron)
	_bar(hook, Vector3(0.0, -0.03, 0), Vector3(0.0, -0.03, 0.035), 0.01, iron)
	# Paredes de colisão da jaula (fininhas, só o corpo bate; a mão passa pelo vão).
	_solid(n, Vector3((x0 + cx) / 2.0, H / 2.0, cz), Vector3(cx - x0, H, 0.06))
	_solid(n, Vector3(cx, H / 2.0, (cz + 0.98) / 2.0), Vector3(0.06, H, 0.98 - cz))
	_solid(n, Vector3(cx, H / 2.0, (1.82 + z1) / 2.0), Vector3(0.06, H, z1 - 1.82))
	_solid(n, Vector3((x0 + cx) / 2.0, H + 0.03, (cz + z1) / 2.0), Vector3(cx - x0, 0.06, z1 - cz))

	# Porta: dobradiça em z = 1,0; a folha vai até z = 1,8.
	var hinge := Node3D.new()
	n.add_child(hinge)
	hinge.position = Vector3(cx, 0, 1.0)
	var DW := 0.8
	for zz in [0.03, 0.17, 0.31, 0.45, 0.59, 0.73]:
		_bar(hinge, Vector3(0, 0.05, zz), Vector3(0, H - 0.05, zz), 0.012, iron)
	for y in [0.05, 1.0, H - 0.05]:
		_bar(hinge, Vector3(0, y, 0), Vector3(0, y, DW), 0.016, iron)
	var door_col := _solid(hinge, Vector3(0, H / 2.0, DW / 2.0), Vector3(0.06, H, DW))

	# Trinco: lingueta chata do lado de fora, pivô na porta, apoiada no gancho.
	var latch := CageLatch.new()
	hinge.add_child(latch)
	var pivot := Node3D.new()
	latch.add_child(pivot)
	pivot.position = Vector3(0.05, 1.02, DW - 0.25)
	var tongue := MeshInstance3D.new()
	var tb := BoxMesh.new()
	tb.size = Vector3(0.012, 0.03, 0.36)
	tongue.mesh = tb
	tongue.material_override = _iron_mat(Color(0.42, 0.3, 0.2))  # ferrugem
	tongue.position = Vector3(0, 0, 0.17)
	pivot.add_child(tongue)
	_bar(pivot, Vector3(-0.05, 0, 0), Vector3(0.01, 0, 0), 0.012, iron)  # pino do pivô
	latch.bar = pivot
	latch.hinge = hinge
	latch.door_col = door_col
	# O [E] fica do lado de dentro, onde a mão dele alcança pela grade.
	var it := Interactable.create(n, n.to_global(Vector3(cx - 0.15, 1.0, 1.65)), Vector3(0.2, 0.5, 0.4), "Trinco")
	it.click_only = true
	it.used.connect(func(pl): latch.begin(pl))
	latch.interact = it
	cage_latch = latch


# --- porão (noite 1) ---------------------------------------------------------------------------
# Acorda numa jaula no canto. Lanterna e câmera estão em cima de um barril. A saída é uma porta
# de madeira com fechadura: precisa do grampo E da chave de fenda (que pisca de vez em quando).

var porao_door: Node3D        ## dobradiça da porta do porão
var porao_lock: Interactable


## O porão é um cômodo grudado nos fundos da casa sede (a porta dele dá na cozinha).
## Monta tudo em coordenadas locais de `R`, girado 180°: no local a porta fica em z = -3;
## no mundo, z = -25 (a parede dos fundos da casa, que já tem o vão).
const PORAO_AT := Vector3(0, 0, -28)
var porao_root: Node3D
var porao_opened := false
var _porao_door_col: CollisionShape3D


func _porao(o: Vector3) -> void:
	var d: Dictionary = DATA[0]
	var R := Node3D.new()
	add_child(R)
	R.position = o
	R.rotation.y = PI
	R.add_to_group("nav_src")  # entra no navmesh do sítio (ele pode entrar aqui depois)
	porao_root = R
	var w := 6.0
	var h := 2.6
	# Piso 6 cm acima da grama do sítio (rente, ele piscava com a grama por baixo).
	box(Vector3(0, 0.03, 0), Vector3(w, 0.06, w), d.chao, false, 1, Color.WHITE, R)
	box(Vector3(0, h + 0.05, 0), Vector3(w + 0.3, 0.1, w + 0.3), d.parede, true, 1, Color.WHITE, R)
	# Sem a parede da porta: é a parede dos fundos da casa (com o vão).
	wall_x(w / 2.0, -w / 2.0, w / 2.0, h, d.parede, [], 0.3, R)
	wall_z(-w / 2.0, -w / 2.0, w / 2.0, h, d.parede, [], 0.3, R)
	wall_z(w / 2.0, -w / 2.0, w / 2.0, h, d.parede, [], 0.3, R)
	hanging_bulb(R.to_global(Vector3(0.5, h - 0.45, 0.3)), 0.6, 0.45)
	spawns.append(R.to_global(Vector3(-1.8, 0.1, 1.8)))
	spawn_yaws.append(-PI / 2.0 + PI)  # acorda virado para a porta da jaula
	_cage(Vector3.ZERO, R)
	# Trapo no chão da jaula (sem colisão) e manchas velhas.
	box(Vector3(-1.9, 0.07, 2.0), Vector3(0.9, 0.02, 1.3), "pano", false, 1, Color(0.35, 0.3, 0.24), R)
	for _k in 3:
		box(Vector3(randf_range(0, 2), 0.065, randf_range(-2, 0)), Vector3(0.6, 0.01, 0.4), "liso", false, 1, Color(0.12, 0.02, 0.02), R)
	# Caixotes, o barril com as coisas dele e o baú (esconderijo).
	box(Vector3(2.2, 0.4, -2.2), Vector3(0.8, 0.8, 0.8), "madeira", true, 1, Color.WHITE, R)
	box(Vector3(1.4, 0.3, -2.4), Vector3(0.6, 0.6, 0.6), "madeira", true, 1, Color.WHITE, R)
	_barrel(Vector3(2.3, 0, 1.3), R)
	_gear_on_barrel(R.to_global(Vector3(2.3, 0.92, 1.3)))
	_chest(R, Vector3(2.35, 0, -0.6), -PI / 2.0)  # frente (+Z do baú) virada para o meio
	# Grampo e chave de fenda em 2 lugares diferentes, sorteados.
	var spots := [Vector3(2.2, 0.82, -2.2), Vector3(-2.55, 0.07, -2.45), Vector3(1.4, 0.62, -2.4), Vector3(0.6, 0.07, 2.6)]
	spots.shuffle()
	_pickup(R.to_global(spots[0]), Vector3(0.3, 0.2, 0.3), "grampo", func(n: Node3D) -> void: _hairpin(n))
	_pickup(R.to_global(spots[1]), Vector3(0.35, 0.2, 0.35), "chave_fenda", func(n: Node3D) -> void: _screwdriver(n))
	_porao_door(Vector3(0, 0, -w / 2.0), R)


## Chamado depois do navmesh: a porta começa sem colisão para o navmesh passar por ela.
func lock_porao() -> void:
	if _porao_door_col:
		_porao_door_col.disabled = false


func in_porao(pos: Vector3) -> bool:
	if porao_root == null:
		return false
	var lp := porao_root.to_local(pos)
	return absf(lp.x) < 3.0 and absf(lp.z) < 3.0 and lp.y < 3.0


## Baú de madeira oco, com a tampa entreaberta: deitado lá dentro, só se vê por uma fresta.
func _chest(parent: Node3D, at: Vector3, yaw: float) -> void:
	var n := Node3D.new()
	parent.add_child(n)
	n.position = at
	n.rotation.y = yaw
	var wood := Color(0.36, 0.24, 0.14)
	var L := 1.5
	var W := 0.75
	var H := 0.65
	var t := 0.05
	box(Vector3(0, t / 2.0, 0), Vector3(L, t, W), "madeira", false, 1, wood, n)
	box(Vector3(0, H / 2.0, -W / 2.0), Vector3(L, H, t), "madeira", false, 1, wood, n)
	box(Vector3(0, H / 2.0, W / 2.0), Vector3(L, H, t), "madeira", false, 1, wood, n)
	box(Vector3(-L / 2.0, H / 2.0, 0), Vector3(t, H, W), "madeira", false, 1, wood, n)
	box(Vector3(L / 2.0, H / 2.0, 0), Vector3(t, H, W), "madeira", false, 1, wood, n)
	# Cantoneiras de ferro e a tampa (dobradiça atrás, aberta só um dedo).
	for x in [-L / 2.0, L / 2.0]:
		box(Vector3(x, H / 2.0, W / 2.0 + 0.03), Vector3(0.06, H, 0.01), "metal", false, 1, Color(0.2, 0.2, 0.2), n)
	var lid := Node3D.new()
	n.add_child(lid)
	lid.position = Vector3(0, H, -W / 2.0)
	lid.rotation.x = -0.07
	box(Vector3(0, 0.03, W / 2.0), Vector3(L + 0.04, 0.06, W + 0.04), "madeira", false, 1, wood.darkened(0.1), lid)
	_solid(n, Vector3(0, H / 2.0 + 0.03, 0), Vector3(L, H + 0.06, W))
	var inside := n.to_global(Vector3(0, 0.08, 0.05))
	var out := n.to_global(Vector3(0, 0.1, W / 2.0 + 0.7))
	var hs := HideSpot.make(n, n.to_global(Vector3(0, H / 2.0, W / 2.0 + 0.1)), Vector3(L, H, 0.3), inside, out, "Entrar no baú")
	hs.eye_height = 0.55   # deitado: olho na altura da fresta da tampa
	var f := n.global_basis.z  # frente do baú
	hs.look_yaw = atan2(-f.x, -f.z)  # olhando para fora, pela fresta


## Item no chão/caixote: monta o modelo com `make`, dá o item ao pegar.
func _pickup(pos: Vector3, size: Vector3, id: String, make: Callable) -> Interactable:
	var it := Interactable.create(self, pos, size, "Pegar " + Game.ITEM_NAMES[id].to_lower())
	make.call(it)
	it.used.connect(func(_p):
		if not Game.give_item(id):
			return
		Sfx.play("pegar", -6.0)
		if id == "camera":
			Game.recording = true  # volta o REC na tela
		it.queue_free())
	return it


func _barrel(at: Vector3, parent: Node3D = self) -> void:
	var wood := Tex.mat("madeira", Vector2(2, 1), Color(0.5, 0.36, 0.22))
	var iron := _iron_mat(Color(0.2, 0.2, 0.2))
	var n := Node3D.new()
	parent.add_child(n)
	n.position = at
	var bm := CylinderMesh.new()
	bm.top_radius = 0.3
	bm.bottom_radius = 0.3
	bm.height = 0.9
	bm.radial_segments = 10
	bm.rings = 2
	var body := MeshInstance3D.new()
	body.mesh = bm
	body.material_override = wood
	body.position.y = 0.45
	n.add_child(body)
	for y in [0.12, 0.45, 0.78]:
		var hm := CylinderMesh.new()
		hm.top_radius = 0.31
		hm.bottom_radius = 0.31
		hm.height = 0.04
		hm.radial_segments = 10
		var hoop := MeshInstance3D.new()
		hoop.mesh = hm
		hoop.material_override = iron
		hoop.position.y = y
		n.add_child(hoop)
	_solid(n, Vector3(0, 0.45, 0), Vector3(0.6, 0.9, 0.6))


## Lanterna e câmera em cima do barril (cada uma pega separado).
func _gear_on_barrel(top: Vector3) -> void:
	_pickup(top + Vector3(-0.1, 0.03, 0.08), Vector3(0.25, 0.15, 0.2), "lanterna", func(n: Node3D) -> void:
		var body := _bar(n, Vector3(-0.08, 0, 0), Vector3(0.06, 0, 0), 0.02, Tex.mat("liso", Vector2.ONE, Color(0.12, 0.12, 0.13)))
		body.name = "corpo"
		_bar(n, Vector3(0.06, 0, 0), Vector3(0.095, 0, 0), 0.03, Tex.mat("metal", Vector2.ONE, Color(0.6, 0.6, 0.6)))
		_bar(n, Vector3(0.095, 0, 0), Vector3(0.1, 0, 0), 0.026, Tex.mat("liso", Vector2.ONE, Color(0.9, 0.9, 0.8), 0.3))
		n.rotation.y = 0.5)
	_pickup(top + Vector3(0.1, 0.06, -0.08), Vector3(0.25, 0.2, 0.25), "camera", func(n: Node3D) -> void:
		# Filmadora VHS: corpo, lente, visor e alça.
		box(Vector3.ZERO, Vector3(0.1, 0.1, 0.2), "liso", false, 1, Color(0.1, 0.1, 0.1), n)
		_bar(n, Vector3(0, 0.0, -0.1), Vector3(0, 0.0, -0.16), 0.035, Tex.mat("liso", Vector2.ONE, Color(0.05, 0.05, 0.05)))
		_bar(n, Vector3(0, 0.0, -0.16), Vector3(0, 0.0, -0.165), 0.028, Tex.mat("liso", Vector2.ONE, Color(0.2, 0.25, 0.35), 0.4))
		box(Vector3(-0.05, 0.07, 0.04), Vector3(0.03, 0.04, 0.08), "liso", false, 1, Color(0.08, 0.08, 0.08), n)
		box(Vector3(0.04, 0.03, 0.05), Vector3(0.006, 0.006, 0.006), "liso", false, 1, Color.RED, n) \
			.material_override = Tex.mat("liso", Vector2.ONE, Color(1, 0.1, 0.1), 2.0)  # luz de REC
		n.rotation.y = -0.4)


## Chave de fenda pequena: cabo amarelo + haste. Pisca uma luz branca de vez em quando.
func _screwdriver(parent: Node3D) -> void:
	var n := Node3D.new()
	parent.add_child(n)
	n.rotation.y = randf() * TAU
	_bar(n, Vector3(-0.08, 0.015, 0), Vector3(-0.01, 0.015, 0), 0.014, Tex.mat("liso", Vector2.ONE, Color(0.85, 0.65, 0.1)))
	_bar(n, Vector3(-0.01, 0.015, 0), Vector3(0.08, 0.015, 0), 0.004, Tex.mat("metal", Vector2.ONE, Color(0.75, 0.75, 0.75), 0.4))
	var glint := OmniLight3D.new()
	glint.light_color = Color(0.9, 0.95, 1.0)
	glint.omni_range = 0.8
	glint.light_energy = 0.0
	glint.position.y = 0.12
	n.add_child(glint)
	var tw := create_tween().set_loops()
	tw.tween_interval(2.5)
	tw.tween_property(glint, "light_energy", 1.6, 0.12)
	tw.tween_property(glint, "light_energy", 0.0, 0.35)
	tw.tween_interval(0.25)
	tw.tween_property(glint, "light_energy", 1.0, 0.1)
	tw.tween_property(glint, "light_energy", 0.0, 0.3)


## Porta de madeira com fechadura (a tranca é por fora: por dentro só tem o buraco da chave).
func _porao_door(c: Vector3, parent: Node3D = self) -> void:
	var frame := Node3D.new()
	parent.add_child(frame)
	frame.position = c + Vector3(0, 0, 0.16)
	var wood := Color(0.32, 0.21, 0.13)
	box(Vector3(-0.5, 1.05, 0), Vector3(0.1, 2.1, 0.1), "madeira", false, 1, wood.darkened(0.3), frame)
	box(Vector3(0.5, 1.05, 0), Vector3(0.1, 2.1, 0.1), "madeira", false, 1, wood.darkened(0.3), frame)
	box(Vector3(0, 2.1, 0), Vector3(1.1, 0.1, 0.1), "madeira", false, 1, wood.darkened(0.3), frame)
	porao_door = Node3D.new()
	frame.add_child(porao_door)
	porao_door.position = Vector3(-0.45, 0, -0.02)  # dobradiça à esquerda
	box(Vector3(0.45, 1.02, 0), Vector3(0.9, 2.04, 0.05), "tabua_escura", false, 1, Color.WHITE, porao_door)
	for y in [0.35, 1.7]:  # travessas
		box(Vector3(0.45, y, 0.03), Vector3(0.84, 0.12, 0.02), "madeira", false, 1, wood, porao_door)
	var door_col := _solid(porao_door, Vector3(0.45, 1.02, 0), Vector3(0.9, 2.04, 0.06))
	door_col.disabled = true  # liga depois do navmesh (lock_porao)
	_porao_door_col = door_col
	# Espelho da fechadura (latão) com o buraco da chave e a maçaneta.
	var brass := Tex.mat("metal", Vector2.ONE, Color(0.6, 0.46, 0.2), 0.1)
	var plate := MeshInstance3D.new()
	var pb := BoxMesh.new()
	pb.size = Vector3(0.07, 0.2, 0.01)
	plate.mesh = pb
	plate.material_override = brass
	plate.position = Vector3(0.78, 1.0, 0.035)
	porao_door.add_child(plate)
	box(Vector3(0.78, 0.96, 0.042), Vector3(0.014, 0.035, 0.004), "liso", false, 1, Color.BLACK, porao_door)  # buraco
	box(Vector3(0.78, 0.985, 0.042), Vector3(0.022, 0.022, 0.004), "liso", false, 1, Color.BLACK, porao_door)
	_bar(porao_door, Vector3(0.78, 1.06, 0.04), Vector3(0.78, 1.06, 0.1), 0.012, brass)
	var knob := MeshInstance3D.new()
	var km := SphereMesh.new()
	km.radius = 0.03
	km.height = 0.05
	km.radial_segments = 8
	km.rings = 4
	knob.mesh = km
	knob.material_override = brass
	knob.position = Vector3(0.78, 1.06, 0.1)
	porao_door.add_child(knob)
	# Clique na fechadura (sem tecla na tela).
	var lock := Interactable.create(porao_door, porao_door.to_global(Vector3(0.78, 1.0, 0.12)), Vector3(0.25, 0.35, 0.1), "Fechadura")
	lock.click_only = true
	porao_lock = lock
	lock.used.connect(func(pl):
		var has_pin := Game.has_item("grampo")
		var has_tool := Game.has_item("chave_fenda")
		if has_pin and has_tool:
			(pl as Player).zoom_to(plate.global_position, 26.0)
			var lp := LockPick.open(get_tree().root, pl, true)  # porão = tutorial
			lp.picked.connect(func() -> void: _porao_open(door_col))
		elif has_pin or has_tool:
			Game.say("Só isso não vai... tá faltando alguma coisa pra fazer força junto.")
			Sfx.play("metal", -14.0)
		else:
			Game.say("Trancada.")
			Sfx.play("clique", -10.0))


func _porao_open(door_col: CollisionShape3D) -> void:
	Game.take_item("grampo")
	Game.take_item("chave_fenda")
	Sfx.play("clique", 0.0)
	porao_lock.queue_free()
	door_col.set_deferred("disabled", true)
	var tw := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.3)
	tw.tween_callback(func() -> void: Sfx.play("ev_rangido_1", -2.0))
	tw.tween_property(porao_door, "rotation:y", -1.6, 1.4)  # abre para dentro do porão
	porao_opened = true
	porao_escaped.emit()
	await tw.finished
	# Depois de arrombada, vira uma porta comum: [E] abre e fecha (com rangido).
	var it := Interactable.create(porao_door, porao_door.to_global(Vector3(0.45, 1.0, 0.0)), Vector3(0.9, 2.0, 0.25), "Fechar a porta")
	var is_open := [true]  # (array: o lambda consegue alterar)
	it.prompt_func = func() -> String: return "Fechar a porta" if is_open[0] else "Abrir a porta"
	it.used.connect(func(_p):
		is_open[0] = not is_open[0]
		Sfx.play("ev_rangido_1", -6.0, 0.1)
		Game.emit_noise(porao_door.global_position, 4.0)
		var t2 := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		t2.tween_property(porao_door, "rotation:y", -1.6 if is_open[0] else 0.0, 0.7)
		if is_open[0]:
			door_col.set_deferred("disabled", true)
		else:
			t2.tween_callback(func() -> void:
				door_col.disabled = false
				Sfx.play("baque", -12.0)))
