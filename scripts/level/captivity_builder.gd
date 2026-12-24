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
		"nome": "Quartinho pregado",
		"intro": "Cheiro de mofo e coisa podre. A porta foi pregada por fora.",
		"parede": "papel_parede", "chao": "piso_sujo",
		"item": "pe_de_cabra", "item_cor": Color(0.5, 0.15, 0.1), "item_tam": Vector3(0.7, 0.04, 0.04),
		"saida": "Tábuas pregadas", "saida_tex": "madeira",
		"usar": "Arrancar as tábuas com o pé de cabra",
		"fala_sem": "Pregadas firme. Na mão não vai.",
		"fala_ok": "As tábuas estalam alto. Você sai no corredor de cima. Corra.",
		"som": "tabua", "barulho": 25.0,
		"volta": Vector3(8.0, Casarao.F2 + 0.1, -27.0), "volta_yaw": PI / 2.0,
	},
	{
		"nome": "Fosso debaixo da cozinha",
		"intro": "Fundo de um fosso de pedra. O alçapão lá em cima está aberto, mas alto demais.",
		"parede": "pedra", "chao": "lama",
		"item": "corda", "item_cor": Color(0.55, 0.45, 0.25), "item_tam": Vector3(0.3, 0.1, 0.3),
		"saida": "Alçapão no teto", "saida_tex": "tabua_escura",
		"usar": "Laçar o gancho com a corda e subir",
		"fala_sem": "Alto demais. Nem pulando.",
		"fala_ok": "Você sobe, a corda rangendo, e sai pelo alçapão da cozinha.",
		"som": "tabua", "barulho": 8.0,
		"volta": Vector3(9.0, 0.1, -20.6), "volta_yaw": 0.0,
	},
	{
		"nome": "Porão de pedra",
		"intro": "Ossos e terra. Um portão de ferro enferrujado separa você da escada.",
		"parede": "tijolo", "chao": "chao_porao",
		"item": "chave_ferrugem", "item_cor": Color(0.45, 0.25, 0.1), "item_tam": Vector3(0.12, 0.02, 0.05),
		"saida": "Portão de ferro", "saida_tex": "grade",
		"usar": "Destrancar com a chave enferrujada",
		"fala_sem": "Trancado. A fechadura parece antiga.",
		"fala_ok": "O portão geme. Você sobe a escadinha e sai na lavanderia.",
		"som": "metal", "barulho": 12.0,
		"volta": Vector3(-4.5, 0.1, -25.0), "volta_yaw": PI,
	},
]

var rng := RandomNumberGenerator.new()
var spawns: Array[Vector3] = []
## O jogador já chegou com a ferramenta deste cativeiro (o pé de cabra DELE): não gasta. Sem
## isso ele perdia para sempre o único pé de cabra da casa, que ainda abre outras coisas.
var keep_tool := false
var spawn_yaws: Array[float] = []   ## para onde ele está virado ao acordar
var cage_latch: CageLatch           ## trinco da jaula do porão (noite 1)


func build() -> void:
	rng.seed = Game.run_seed + 1
	add_to_group("cativeiros")  # o Corpo-Seco pergunta se um barulho veio de dentro da jaula trancada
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

	_mattress(o + Vector3(-1.8, 0, 1.8))
	_crate(o + Vector3(2.2, 0.4, -2.2), 0.8)
	_crate(o + Vector3(1.4, 0.3, -2.4), 0.6)
	_bucket(o + Vector3(2.4, 0.0, 1.0))
	_dress(i, o, w, h)

	# Item escondido em uma de 3 posições.
	var spots := [o + Vector3(2.2, 0.85, -2.2), o + Vector3(2.4, 0.55, 1.0), o + Vector3(-2.5, 0.1, -2.4)]
	var sp := rng.randi() % spots.size()
	var pos: Vector3 = spots[sp]
	var item_id: String = d.item
	var it := Interactable.create(self, pos, d.item_tam + Vector3(0.25, 0.25, 0.25), "Pegar " + Game.ITEM_NAMES[item_id].to_lower())
	if item_id == "grampo":
		_hairpin(it)
		ItemModels.sparkle(it, Vector3(0.1, 0.02, 0.1))
	else:
		# O mesmo modelo da mão e do inventário, apoiado no móvel (ou no chão).
		var im := Node3D.new()
		it.add_child(im)
		im.position.y = -0.095 if sp == 2 else -0.045
		im.rotation.y = 0.6
		ItemModels.build(item_id, im)
		ItemModels.sparkle(im, ItemModels.size_of(item_id))
	it.used.connect(func(_p):
		if not Game.give_item(item_id):
			return
		Sfx.play("pegar", -6.0)
		it.queue_free())

	SaveGame.tag(it, item_id, pos)

	# Saída.
	var exit_pos: Vector3
	var exit_size: Vector3
	if i == 2:
		exit_pos = o + Vector3(0, h - 0.1, -1.0)  # alçapão no teto
		exit_size = Vector3(1.2, 0.1, 1.2)
		# Gancho e luz fraca vindo de cima.
		var night := StandardMaterial3D.new()
		night.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		night.albedo_color = Color(0.16, 0.15, 0.13)
		box(exit_pos + Vector3(0, 0.07, 0), exit_size, "liso", false).material_override = night  # o vão claro
	else:
		exit_pos = o + Vector3(0, 1.1, -w / 2.0 + 0.2)
		exit_size = Vector3(1.4, 2.2, 0.1)
		if d.saida_tex == "grade":
			_gate(exit_pos, exit_size, i == 0)  # grade de verdade (barras 3D), não textura
		else:
			_boarded(exit_pos, exit_size)
	var ex := Interactable.create(self, exit_pos if i != 2 else o + Vector3(0, 1.5, -1.0),
		exit_size + Vector3(0.2, 0.2, 0.4) if i != 2 else Vector3(1.2, 3.0, 1.2), d.saida)
	ex.prompt_func = func():
		return d.usar if Game.holding(item_id) else d.saida
	ex.used.connect(func(_p):
		if not Game.holding(item_id):
			Game.say(d.fala_sem)
			return
		# O pé de cabra também existe na casa: quem já trouxe o seu e não pegou o do cativeiro
		# fica com ele (antes sumia aqui, e o sótão/porta dos fundos/armarinho travavam).
		# Junção Terror + Testes: só gasta se ele NÃO chegou com o pé de cabra da casa e
		# pegou o do cativeiro (o inventário não empilha: gastar levaria os dois).
		if not keep_tool and (not is_instance_valid(it) or it.is_queued_for_deletion()):
			Game.take_item(item_id)
		Sfx.play(d.som, 0.0)
		Game.say(d.fala_ok)
		escaped.emit(d.volta, d.volta_yaw, d.barulho))


## Porta de verdade, pregada por fora: as tábuas cruzadas aparecem nos rasgos da folha.
func _boarded(c: Vector3, size: Vector3) -> void:
	var wood := Color(0.46, 0.34, 0.24)
	box(c + Vector3(0, 0, -0.03), Vector3(size.x - 0.2, size.y - 0.06, 0.05), "porta", false)
	for sx in [-1.0, 1.0]:
		box(c + Vector3(sx * (size.x / 2.0 - 0.05), 0, 0), Vector3(0.12, size.y, 0.1), "madeira", false, 1, wood.darkened(0.3))
	box(c + Vector3(0, size.y / 2.0, 0), Vector3(size.x + 0.04, 0.12, 0.1), "madeira", false, 1, wood.darkened(0.3))
	var nail := _iron_mat(Color(0.3, 0.27, 0.25))
	for q in [[0.62, 0.22], [0.18, -0.16], [-0.28, 0.10], [-0.66, -0.20]]:
		var n := Node3D.new()
		add_child(n)
		n.position = c + Vector3(0, q[0], 0.045)
		n.rotation.z = q[1]
		box(Vector3.ZERO, Vector3(size.x + 0.12, 0.17, 0.035), "madeira", false, 1, wood, n)
		for sx in [-1.0, 1.0]:
			for sy in [-0.04, 0.04]:
				_bar(n, Vector3(sx * (size.x / 2.0 - 0.04), sy, 0.01), Vector3(sx * (size.x / 2.0 - 0.04), sy, 0.026), 0.012, nail)


# --- decoração dos cativeiros das noites 2 a 4 -----------------------------------------------
# Rodada visual: eram três salas iguais, com cubos e retângulos vermelhos no chão. Cada uma
# agora conta o que aconteceu ali. Só o que já colidia (caixotes e balde) continua colidindo.

const FACE := 2.85  ## face interna das paredes (a sala tem 6 m e a parede, 30 cm)


func _mattress(c: Vector3) -> void:
	# Rente ao chão: dá para subir e descer.
	box(c + Vector3(0, 0.03, 0), Vector3(1.0, 0.06, 1.9), "pano", false, 1, Color(0.42, 0.37, 0.28))
	for k in 5:  # gomos costurados
		box(c + Vector3(0, 0.063, -0.76 + k * 0.38), Vector3(0.98, 0.012, 0.30), "pano", false, 1, Color(0.46, 0.41, 0.31))
	decal(c + Vector3(0.05, 0.07, -0.1), Vector2(0.8, 0.8), "sujeira_1")
	decal(c + Vector3(-0.1, 0.072, 0.45), Vector2(0.5, 0.5), "sangue_1", Vector3.UP, 0.8)
	var blanket := box(c + Vector3(0.38, 0.09, -0.62), Vector3(0.5, 0.07, 0.45), "pano", false, 1, Color(0.42, 0.33, 0.26))
	blanket.rotation = Vector3(0.05, 0.5, 0.12)


## Caixote de feira: miolo escuro recuado e ripas por fora (o tamanho de fora é o da colisão).
func _crate(c: Vector3, s: float) -> void:
	box(c, Vector3(s, s, s) * 0.93, "tabua_escura", false, 1, Color(0.5, 0.45, 0.4))
	_solid(self, c, Vector3(s, s, s))
	var e := s / 2.0
	var wood := Color(0.62, 0.5, 0.38)
	for y in [-0.36, 0.0, 0.36]:
		for q in 4:
			var ang := q * PI / 2.0
			box(c + Vector3(sin(ang), 0, cos(ang)) * (e - 0.012) + Vector3(0, y * s, 0), Vector3(s, s * 0.25, 0.024), "madeira", false, 1, wood).rotation.y = ang
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			box(c + Vector3(sx * (e - 0.03), 0, sz * (e - 0.03)), Vector3(0.075, s, 0.075), "madeira", false, 1, wood.darkened(0.3))
	for k in 3:
		box(c + Vector3((k - 1) * s * 0.33, e - 0.012, 0), Vector3(s * 0.29, 0.024, s), "madeira", false, 1, wood)


func _bucket(c: Vector3) -> void:
	_solid(self, c + Vector3(0, 0.25, 0), Vector3(0.4, 0.5, 0.4))
	var tin := Tex.mat("metal", Vector2.ONE, Color(0.5, 0.5, 0.46))
	Loft.add(self, Loft.tube([[Vector3(0, 0.0, 0), 0.01, 0.01], [Vector3(0, 0.0, 0), 0.14, 0.14], [Vector3(0, 0.44, 0), 0.20, 0.20], [Vector3(0, 0.455, 0), 0.215, 0.215],
		[Vector3(0, 0.47, 0), 0.20, 0.20]], 10), tin, c)
	Loft.add(self, Loft.tube([[Vector3(0, 0.46, 0), 0.198, 0.198], [Vector3(0, 0.461, 0), 0.01, 0.01]], 10), Tex.mat("liso", Vector2.ONE, Color(0.035, 0.03, 0.02)), c)
	var iron := _iron_mat()
	for k in 6:  # alça caída para o lado
		var a := PI * k / 6.0
		var b := PI * (k + 1) / 6.0
		_bar(self, c + Vector3(cos(a) * 0.21, 0.45 - sin(a) * 0.05, sin(a) * 0.23), c + Vector3(cos(b) * 0.21, 0.45 - sin(b) * 0.05, sin(b) * 0.23), 0.008, iron)


func _dress(i: int, o: Vector3, _w: float, h: float) -> void:
	decal(o + Vector3(0.3, 0, 0.2), Vector2(2.6, 2.6), "sujeira_0", Vector3.UP, 0.4)
	match i:
		1: _dress_quartinho(o, h)
		2: _dress_fosso(o, h)
		3: _dress_porao(o, h)


## Noite 2: quarto de alguém que ficou preso muito tempo.
func _dress_quartinho(o: Vector3, h: float) -> void:
	var F := FACE
	# Janela tapada na parede leste, com um fio de luar entre as tábuas.
	var pale := Tex.mat("liso", Vector2.ONE, Color(0.10, 0.13, 0.19), 0.9)
	var glass := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(1.1, 1.0)
	glass.mesh = qm
	glass.material_override = pale
	add_child(glass)
	glass.position = o + Vector3(F - 0.01, 1.45, 0.4)
	glass.rotation.y = -PI / 2.0
	for k in 4:
		box(o + Vector3(F - 0.035, 1.08 + k * 0.25, 0.4), Vector3(0.03, 0.2, 1.45), "madeira", false, 1, Color(0.5, 0.4, 0.3)).rotation.x = [0.05, -0.08, 0.03, 0.10][k]
	# Riscos contando os dias, unhadas no papel e a mão de quem tentou a porta.
	for g in 9:
		var gx := -1.2 + (g % 5) * 0.42
		var gy := 1.5 - (g / 5) * 0.3
		for t in (5 if g < 8 else 3):
			var a := Vector3(gx + t * 0.05, gy, F - 0.004)
			var b := a + Vector3(0.012, 0.18, 0)
			if t == 4:
				a = Vector3(gx - 0.03, gy + 0.03, F - 0.004)
				b = Vector3(gx + 0.2, gy + 0.15, F - 0.004)
			_bar(self, o + a, o + b, 0.006, Tex.mat("liso", Vector2.ONE, Color(0.05, 0.03, 0.02)))
	decal(o + Vector3(-F, 1.0, 1.5), Vector2(1.7, 0.45), "garras", Vector3.RIGHT, 0.1)
	decal(o + Vector3(1.05, 1.15, -F), Vector2(0.32, 0.32), "mao", Vector3.BACK, 0.2)
	decal(o + Vector3(1.25, 0.75, -F), Vector2(0.32, 0.32), "mao", Vector3.BACK, -0.5)
	decal(o + Vector3(0.0, 0, -1.4), Vector2(0.7, 2.4), "arrasto", Vector3.UP, 0.1, Color(0.4, 0.35, 0.33))
	decal(o + Vector3(-1.7, 0, -1.9), Vector2(1.0, 1.0), "sangue_0", Vector3.UP, 0.0, Color(0.5, 0.45, 0.42))
	decal(o + Vector3(-F, h - 0.5, -F + 0.5), Vector2(1.0, 1.0), "teia", Vector3.RIGHT)
	# Cadeira de palhinha com uma corda cortada no encosto, virada para o colchão.
	var n := Node3D.new()
	add_child(n)
	n.position = o + Vector3(-2.1, 0, -0.6)
	n.rotation.y = 0.35
	var wood := Color(0.42, 0.28, 0.18)
	box(Vector3(0, 0.44, 0), Vector3(0.42, 0.04, 0.42), "palha", false, 1, Color(0.6, 0.5, 0.35), n)
	for sx in [-0.19, 0.19]:
		box(Vector3(sx, 0.22, 0.19), Vector3(0.04, 0.44, 0.04), "madeira", false, 1, wood, n)
		box(Vector3(sx, 0.48, -0.19), Vector3(0.04, 0.96, 0.04), "madeira", false, 1, wood, n)
	for y in [0.62, 0.78, 0.92]:
		box(Vector3(0, y, -0.19), Vector3(0.36, 0.06, 0.025), "madeira", false, 1, wood, n)
	var rope := Tex.mat("palha", Vector2.ONE, Color(0.62, 0.52, 0.36))
	for sx in [-0.19, 0.19]:
		for k in 3:
			_bar(n, Vector3(sx - 0.035, 0.66 + k * 0.025, -0.16), Vector3(sx + 0.035, 0.665 + k * 0.025, -0.16), 0.011, rope)
		_bar(n, Vector3(sx, 0.66, -0.155), Vector3(sx * 1.3, 0.42, -0.08), 0.010, rope)


## Noite 3: fosso fundo; o alçapão aberto lá em cima é a única luz.
func _dress_fosso(o: Vector3, h: float) -> void:
	var F := FACE
	# Moldura do alçapão, o gancho e a luz da cozinha descendo.
	var c := o + Vector3(0, h, -1.0)
	for sx in [-1.0, 1.0]:
		box(c + Vector3(sx * 0.66, -0.06, 0), Vector3(0.12, 0.12, 1.44), "madeira", false, 1, Color(0.4, 0.3, 0.2))
		box(c + Vector3(0, -0.06, sx * 0.66), Vector3(1.2, 0.12, 0.12), "madeira", false, 1, Color(0.4, 0.3, 0.2))
	var iron := _iron_mat(Color(0.35, 0.3, 0.27))
	_bar(self, c + Vector3(0.45, -0.1, 0), c + Vector3(0.45, -0.38, 0), 0.02, iron)
	_bar(self, c + Vector3(0.45, -0.38, 0), c + Vector3(0.3, -0.42, 0), 0.02, iron)
	_bar(self, c + Vector3(0.3, -0.42, 0), c + Vector3(0.27, -0.28, 0), 0.016, iron)
	var shaft := SpotLight3D.new()
	shaft.light_color = Color(0.75, 0.82, 1.0)
	shaft.light_energy = 1.1
	shaft.spot_range = 7.0
	shaft.spot_angle = 24.0
	add_child(shaft)
	shaft.position = c + Vector3(0, -0.15, 0)
	shaft.rotation.x = -PI / 2.0
	# Raízes furando a pedra, limo escorrido e marcas de quem tentou escalar.
	var root := Tex.mat("madeira", Vector2.ONE, Color(0.28, 0.22, 0.16))
	for r in [[-1.6, -1.0, 4.6], [-0.9, -1.0, 4.2], [1.9, -1.0, 4.8], [1.2, 1.0, 4.4], [-2.2, 1.0, 3.9]]:
		var p := o + Vector3(r[0], r[2], r[1] * F)
		for k in 5:
			var q: Vector3 = p + Vector3(sin(k * 2.1 + r[0]) * 0.16, -0.34, -r[1] * (0.05 if k % 2 == 0 else -0.03))
			_bar(self, p, q, 0.028 - k * 0.0045, root)
			p = q
	decal(o + Vector3(0.5, 1.75, -F), Vector2(1.5, 0.5), "garras", Vector3.BACK, PI / 2.0)
	decal(o + Vector3(-0.5, 1.5, -F), Vector2(0.32, 0.32), "mao", Vector3.BACK, 0.1)
	decal(o + Vector3(-0.35, 1.95, -F), Vector2(0.32, 0.32), "mao", Vector3.BACK, -0.2)
	decal(o + Vector3(0.0, 0, 0.8), Vector2(1.4, 1.4), "sangue_2", Vector3.UP, 0.0, Color(0.5, 0.45, 0.42))
	# O que caiu antes: ossos de bicho e um chapéu de palha.
	_bones(o + Vector3(-1.9, 0, -1.7), false)
	var straw := Tex.mat("palha", Vector2.ONE, Color(0.7, 0.6, 0.4))
	Loft.add(self, Loft.tube([[Vector3(0, 0.0, 0), 0.24, 0.24], [Vector3(0, 0.02, 0), 0.22, 0.22], [Vector3(0, 0.025, 0), 0.11, 0.12], [Vector3(0, 0.12, 0), 0.09, 0.10], [Vector3(0, 0.13, 0), 0.01, 0.01]], 10), straw, o + Vector3(1.1, 0.01, 1.9)).rotation.z = 0.06


## Noite 4: a despensa dele. Os outros que não saíram.
func _dress_porao(o: Vector3, h: float) -> void:
	var F := FACE
	# Vigas e pilares seguram o teto de tijolo.
	for z in [-1.6, 1.6]:
		box(o + Vector3(0, h - 0.09, z), Vector3(5.7, 0.18, 0.2), "tabua_escura", false, 1, Color(0.7, 0.6, 0.5))
	for x in [-1.0, 1.0]:
		for z in [-1.0, 1.0]:
			box(o + Vector3(x * (F - 0.09), h / 2.0, z * 1.6), Vector3(0.18, h, 0.18), "tabua_escura", false, 1, Color(0.7, 0.6, 0.5))
	# Ganchos com corrente pendendo da viga: um deles segura um embrulho de mortalha.
	var iron := _iron_mat(Color(0.35, 0.28, 0.23))
	for k in 3:
		var top := o + Vector3(-0.3 + k * 0.85, h - 0.18, 1.6)
		var n_links := 3 + k  # acima da cabeça de quem anda
		for l in n_links:
			var side := Vector3(0.018, 0, 0) if l % 2 == 0 else Vector3(0, 0, 0.018)
			_bar(self, top + side - Vector3(0, l * 0.07, 0), top + side - Vector3(0, l * 0.07 + 0.08, 0), 0.007, iron)
			_bar(self, top - side - Vector3(0, l * 0.07, 0), top - side - Vector3(0, l * 0.07 + 0.08, 0), 0.007, iron)
		var e := top - Vector3(0, n_links * 0.07, 0)
		_bar(self, e, e - Vector3(0, 0.12, 0), 0.012, iron)
		_bar(self, e - Vector3(0, 0.12, 0), e + Vector3(0.07, -0.14, 0), 0.012, iron)
		_bar(self, e + Vector3(0.07, -0.14, 0), e + Vector3(0.08, -0.07, 0), 0.009, iron)
	# Mortalhas amarradas, encostadas na parede oeste.
	var sheet := Tex.mat("pano", Vector2(1, 1.5), Color(0.72, 0.66, 0.54))
	var rope := Tex.mat("palha", Vector2.ONE, Color(0.55, 0.45, 0.3))
	for k in 2:
		var b := Node3D.new()
		add_child(b)
		b.position = o + Vector3(-F + 0.55, 0, -1.9 + k * 0.75)
		b.rotation.z = 0.20 + k * 0.05
		Loft.add(b, Loft.tube([[Vector3(0, 1.72, 0), 0.02, 0.02], [Vector3(0, 1.66, 0), 0.10, 0.10], [Vector3(0, 1.52, 0.01), 0.12, 0.13], [Vector3(0, 1.40, 0), 0.09, 0.09], [Vector3(0, 1.28, 0), 0.16, 0.22],
			[Vector3(0, 0.95, 0), 0.15, 0.19], [Vector3(0, 0.6, 0), 0.13, 0.17], [Vector3(0, 0.25, 0), 0.10, 0.12], [Vector3(0, 0.02, 0), 0.08, 0.10]], 9), sheet)
		for y in [1.38, 0.98, 0.45]:
			var rr: float = {1.38: 0.095, 0.98: 0.175, 0.45: 0.145}[y]
			Loft.add(b, Loft.tube([[Vector3(0, y, 0), rr, rr * 1.22], [Vector3(0, y + 0.035, 0), rr, rr * 1.22]], 9), rope)
	_bones(o + Vector3(1.5, 0, 0.9), true)
	_bones(o + Vector3(-0.6, 0, -2.3), true)
	decal(o + Vector3(-1.2, 0, -0.9), Vector2(0.8, 2.8), "arrasto", Vector3.UP, 1.1, Color(0.4, 0.35, 0.33))
	decal(o + Vector3(0.6, 0, 1.6), Vector2(1.5, 1.5), "sangue_0", Vector3.UP, 2.0, Color(0.5, 0.45, 0.42))
	decal(o + Vector3(1.15, 1.2, -F), Vector2(0.32, 0.32), "mao", Vector3.BACK, 0.3)
	decal(o + Vector3(F, h - 0.55, F - 0.5), Vector2(1.0, 1.0), "teia", Vector3.LEFT)


## Montinho de ossos; `human` = com caveira.
func _bones(c: Vector3, human: bool) -> void:
	var bone := Tex.mat("liso", Vector2.ONE, Color(0.50, 0.46, 0.36))
	var dark := Tex.mat("liso", Vector2.ONE, Color(0.03, 0.025, 0.02))
	for k in 6:
		var a := k * 1.13
		var m := c + Vector3(cos(a * 1.7) * 0.18, 0.03 + (k % 3) * 0.03, sin(a * 2.3) * 0.16)
		var dir := Vector3(cos(a), 0.05, sin(a)) * (0.13 + (k % 2) * 0.06)
		_bar(self, m - dir, m + dir, 0.014, bone)
		for s in [-1.0, 1.0]:  # as cabeças do osso
			_bar(self, m + dir * s - Vector3(0, 0.018, 0), m + dir * s + Vector3(0, 0.018, 0), 0.02, bone)
	for k in 4:  # costelas
		var x := c + Vector3(0.28 + k * 0.05, 0, -0.1)
		_bar(self, x, x + Vector3(0, 0.12, 0.03), 0.008, bone)
		_bar(self, x + Vector3(0, 0.12, 0.03), x + Vector3(0, 0.13, 0.14), 0.007, bone)
	if not human:
		return
	var n := Node3D.new()
	add_child(n)
	n.position = c + Vector3(-0.05, 0.10, 0.12)
	# Olhando para onde o jogador acorda.
	n.rotation = Vector3(-0.15, 0.6, 0.35)
	Loft.add(n, Loft.tube([[Vector3(0, 0.115, -0.015), 0.01, 0.01], [Vector3(0, 0.10, -0.015), 0.055, 0.07], [Vector3(0, 0.05, -0.012), 0.078, 0.098], [Vector3(0, 0.0, 0.0), 0.072, 0.09],
		[Vector3(0, -0.04, 0.025), 0.05, 0.055], [Vector3(0, -0.085, 0.035), 0.04, 0.04]], 10), bone)
	for sx in [-1.0, 1.0]:
		var eye := Loft.add(n, Loft.tube([[Vector3(0, 0.022, 0), 0.004, 0.004], [Vector3(0, 0.012, 0), 0.020, 0.012], [Vector3(0, -0.012, 0), 0.020, 0.012], [Vector3(0, -0.02, 0), 0.004, 0.004]], 6), dark, Vector3(sx * 0.031, 0.015, 0.082))
		eye.rotation.y = sx * 0.35
	_bar(n, Vector3(0, -0.03, 0.083), Vector3(0, -0.012, 0.09), 0.008, dark)
	for k in 5:  # dentes
		_bar(n, Vector3((k - 2) * 0.012, -0.085, 0.074), Vector3((k - 2) * 0.012, -0.065, 0.077), 0.0045, bone)


func intro_text(i: int) -> String:
	return DATA[i].intro


# --- peças 3D ------------------------------------------------------------------------------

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
	# O navmesh é assado com a porta da jaula fechada (e o vão é estreito): um link liga o
	# lado de dentro ao de fora quando ela abre, senão o Corpo-Seco nunca entra na jaula.
	var link := NavigationLink3D.new()
	link.start_position = Vector3(cx + 0.9, 0.06, 1.4)
	link.end_position = Vector3(cx - 0.9, 0.06, 1.4)
	link.bidirectional = true
	link.enabled = false
	n.add_child(link)
	latch.opened.connect(func(): link.enabled = true)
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


## O "porão" da noite 1 agora é o quarto da jaula, no 2º andar do casarão (canto sudoeste).
## Monta tudo em coordenadas locais de `R`: no local a porta fica em z = -3. Girado -90°,
## a porta cai na parede x = -6 do casarão (que já tem o vão) e dá no quarto de costura.
const PORAO_AT := Vector3(-9, Casarao.F2, -15)
const PORAO_YAW := -PI / 2.0
var porao_root: Node3D
var porao_opened := false
var _porao_door_col: CollisionShape3D
var _porao_is_open: Array = []
var _porao_toggle: Callable


## Porta do quarto da jaula (depois de arrombada): o Corpo-Seco chegando perto abre.
func _physics_process(_delta: float) -> void:
	if not porao_opened or _porao_is_open.is_empty() or _porao_is_open[0] or not _porao_toggle.is_valid():
		return
	var c := porao_door.global_position + porao_door.global_basis.x * 0.45
	for e in get_tree().get_nodes_in_group("corpo_seco"):
		var ce := e as Node3D
		if absf(ce.global_position.y - c.y) < 1.5 and Vector2(ce.global_position.x - c.x, ce.global_position.z - c.z).length() < 1.8:
			_porao_toggle.call(true)
			return


func _porao(o: Vector3) -> void:
	var d: Dictionary = DATA[0]
	var R := Node3D.new()
	add_child(R)
	R.position = o
	R.rotation.y = PORAO_YAW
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
	spawn_yaws.append(-PI / 2.0 + PORAO_YAW)  # acorda virado para a porta da jaula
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
	SaveGame.shuffle(spots, rng)
	_pickup(R.to_global(spots[0]), Vector3(0.3, 0.2, 0.3), "grampo", func(n: Node3D) -> void: _hairpin(n))
	_pickup(R.to_global(spots[1]), Vector3(0.35, 0.2, 0.35), "chave_fenda", func(n: Node3D) -> void: _screwdriver(n))
	_porao_door(Vector3(0, 0, -w / 2.0), R)


## Rodada 18: enquanto a porta do quarto da jaula não foi aberta, nenhum barulho lá de
## dentro chega no Corpo-Seco (ele ia até a porta trancada e ficava preso ali).
func in_locked_porao(pos: Vector3) -> bool:
	if porao_opened or porao_root == null:
		return false
	var l := porao_root.to_local(pos)
	return absf(l.x) < 3.4 and absf(l.z) < 3.4 and l.y > -0.5 and l.y < 3.0


## Chamado depois do navmesh: a porta começa sem colisão para o navmesh passar por ela.
func lock_porao() -> void:
	if _porao_door_col:
		_porao_door_col.disabled = false


func in_porao(pos: Vector3) -> bool:
	if porao_root == null:
		return false
	var lp := porao_root.to_local(pos)
	return absf(lp.x) < 3.0 and absf(lp.z) < 3.0 and lp.y < 3.0


## Item no chão/caixote: monta o modelo com `make`, dá o item ao pegar.
func _pickup(pos: Vector3, size: Vector3, id: String, make: Callable) -> Interactable:
	var it := Interactable.create(self, pos, size, "Pegar " + Game.ITEM_NAMES[id].to_lower())
	make.call(it)
	SaveGame.tag(it, id, pos)
	it.used.connect(func(_p):
		if not Game.give_item(id):
			return
		Sfx.play("pegar", -6.0)
		if id == "camera":
			Game.recording = true  # volta o REC na tela
		it.queue_free())
	return it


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
			Sfx.play("porta_trancada", -4.0)
		else:
			Game.say("Trancada.")
			Sfx.play("porta_trancada", -6.0))


func _porao_open(door_col: CollisionShape3D) -> void:
	# Rodada 16 (Nick): as ferramentas do "tutorial" QUEBRAM. Para as outras fechaduras da
	# casa é preciso achar grampos novos (e a chave de fenda do armário do casal).
	Game.take_item("grampo")
	Game.take_item("chave_fenda")
	Sfx.play("clique", 0.0)
	Sfx.play("metal", -6.0, 0.1)
	Game.say("A porta abriu... mas o grampo partiu e a ponta da chave de fenda quebrou.")
	porao_lock.queue_free()
	door_col.set_deferred("disabled", true)
	var tw := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.3)
	tw.tween_callback(func() -> void: Sfx.play("porta_abre", 0.0))
	tw.tween_property(porao_door, "rotation:y", -1.6, 1.4)  # abre para dentro do porão
	porao_opened = true
	porao_escaped.emit()
	# Depois de arrombada ela vira porta comum: fica na camada das portas (o Corpo-Seco não
	# enrosca nela) e abre sozinha quando ele chega perto (rodada 18: preso lá dentro).
	(door_col.get_parent() as CollisionObject3D).collision_layer = Door.LAYER
	_porao_door_col = door_col
	await tw.finished
	# Depois de arrombada, vira uma porta comum: [E] abre e fecha (com rangido).
	var it := Interactable.create(porao_door, porao_door.to_global(Vector3(0.45, 1.0, 0.0)), Vector3(0.9, 2.0, 0.25), "Fechar a porta")
	var is_open := [true]  # (array: o lambda consegue alterar)
	it.prompt_func = func() -> String: return "Fechar a porta" if is_open[0] else "Abrir a porta"
	_porao_is_open = is_open
	_porao_toggle = func(by_enemy: bool):
		if by_enemy and is_open[0]:
			return
		is_open[0] = not is_open[0]
		if by_enemy:
			Sfx.play_at("porta_bate", porao_door.global_position, -4.0, 18.0)
		var t3 := create_tween().set_trans(Tween.TRANS_SINE)
		t3.tween_property(porao_door, "rotation:y", -1.6 if is_open[0] else 0.0, 0.35 if by_enemy else 0.7)
		door_col.set_deferred("disabled", is_open[0])
	it.used.connect(func(_p):
		is_open[0] = not is_open[0]
		Sfx.play("porta_abre", -6.0)
		Game.emit_noise(porao_door.global_position, 4.0)
		var t2 := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		t2.tween_property(porao_door, "rotation:y", -1.6 if is_open[0] else 0.0, 0.7)
		if is_open[0]:
			door_col.set_deferred("disabled", true)
		else:
			t2.tween_callback(func() -> void:
				door_col.disabled = false
				Sfx.play("porta_bate", -14.0)))
