class_name CaptivityBuilder
extends LevelKit
## Os 4 cativeiros. Ficam longe do sítio (x = 400+) e não fazem parte do navmesh.
## Cada um é uma sala fechada com: um item escondido (posição sorteada) e uma saída
## que só abre com esse item. Ao sair, o jogador volta para um ponto do sítio.

## Emitido quando o jogador escapa: posição e direção onde ele reaparece no sítio,
## e o raio de barulho que a fuga fez (o Corpo-Seco pode ouvir).
signal escaped(spawn: Vector3, yaw: float, noise: float)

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


func build() -> void:
	for i in DATA.size():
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

	# Decoração comum: colchão sujo, correntes, caixotes, balde.
	box(o + Vector3(-1.8, 0.08, 1.8), Vector3(1.0, 0.15, 1.9), "pano", true, 1, Color(0.45, 0.4, 0.3))
	box(o + Vector3(-2.85, 1.2, 1.0), Vector3(0.05, 1.0, 0.05), "metal", false)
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
	box(Vector3.ZERO, d.item_tam, "liso", false, 1, d.item_cor, it).material_override = Tex.mat("liso", Vector2.ONE, d.item_cor, 0.4)
	it.used.connect(func(_p):
		Sfx.play("pegar", -6.0)
		Game.give_item(item_id)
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
