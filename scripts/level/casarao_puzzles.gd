class_name CasaraoPuzzles
extends Props
## Rodada 19: três puzzles que o Nick escolheu, em cadeia.
##
##  1) RELÓGIO DE PÊNDULO na sala, parado. Dois furos de dar corda no mostrador: o da
##     esquerda gira o ponteiro das horas, o da direita o dos minutos (clique do mouse).
##     A hora certa está num desenho de criança no quarto das crianças ("a hora que ele
##     vem"). Acertou: badala (barulho: ele vem ver, sem gritar), o pêndulo volta a balançar
##     em silêncio e a portinha de baixo abre. Dentro: o FUSÍVEL.
##  2) FUSÍVEL → soquete vazio do quadro de luz (CasaraoExtras). É o circuito da LUZ NEGRA
##     da sala do cofre, que não tem lâmpada comum. Com a energia ligada e o fusível, a luz
##     negra mostra um dos números do cofre em tinta invisível (CasaraoAla.uv_ink) e marcas
##     de mão que não aparecem na lanterna.
##  3) CACHORRO solto com o alicate: fica em CasaraoExtras.release_dog().
## A hora sorteada muda a cada partida (como os números do cofre).

const F2 := Casarao.F2
const BF := CasaraoAla.BF
const BC := CasaraoAla.BC
const CLOCK_AT := Vector3(-10.5, 0.06, -17.73)   ## sala, encostado na parede do corredor
const CLUE_AT := Vector3(6.41, F2 + 1.4, -22.0)  ## parede leste do quarto das crianças
const UV_AT := Vector3(11.0, BC - 0.06, -25.0)   ## teto da sala do cofre

var casa: Casarao
var target_h := 3     ## 1..12
var target_m := 0     ## múltiplo de 15
var clock_h := 12
var clock_m := 0
var clock_solved := false
var clock_spot := Vector3.ZERO   ## onde fica o fusível (chão de dentro do relógio)
var uv_on := false
var _hour_hand: Node3D
var _min_hand: Node3D
var _pendulum: Node3D
var _clock_door: Node3D
var _door_it: Interactable
var _knobs: Array[Interactable] = []
var _uv_light: OmniLight3D
var _uv_tube: MeshInstance3D
var _uv_marks: Array[Node3D] = []
var _t := 0.0
signal clock_opened


func build(c: Casarao) -> void:
	casa = c
	rng.seed = c.rng.randi()
	target_h = rng.randi_range(1, 12)
	target_m = [0, 15, 30, 45][rng.randi_range(0, 3)]
	# Parado numa hora qualquer que não é a certa.
	clock_h = wrapi(target_h + rng.randi_range(3, 9), 1, 13)
	clock_m = rng.randi_range(0, 11) * 5
	_clock()
	_clue_drawing()
	_uv_lamp()
	c.extras.power_changed.connect(func(_on): _update_uv())
	c.extras.fuse_inserted.connect(_update_uv)


# --- relógio de pêndulo ----------------------------------------------------------------------

func _clock() -> void:
	var n := _node(CLOCK_AT, 0.0)
	var wood := Color(0.32, 0.18, 0.1)
	var dark := wood.darkened(0.4)
	var brass := Color(0.75, 0.6, 0.3)
	const W := 0.5
	const D := 0.32
	# Pé, laterais, fundo e teto do "tronco" (oco: a portinha da frente abre).
	box(Vector3(0, 0.1, 0), Vector3(W + 0.1, 0.2, D + 0.06), "madeira", false, 1, dark, n)
	for sx in [-1.0, 1.0]:
		box(Vector3(sx * (W / 2.0 - 0.02), 0.85, 0), Vector3(0.04, 1.3, D), "madeira", false, 1, wood, n)
	box(Vector3(0, 0.85, -D / 2.0 + 0.02), Vector3(W, 1.3, 0.04), "madeira", false, 1, wood.darkened(0.2), n)
	box(Vector3(0, 0.215, 0), Vector3(W - 0.04, 0.03, D - 0.04), "madeira", false, 1, dark, n)  # chão de dentro
	# Cabeça do relógio com o mostrador e a coroa em cima.
	box(Vector3(0, 1.82, 0), Vector3(W + 0.06, 0.56, D + 0.04), "madeira", false, 1, wood, n)
	box(Vector3(0, 2.13, 0), Vector3(W + 0.14, 0.06, D + 0.1), "madeira", false, 1, dark, n)
	for sx in [-1.0, 0.0, 1.0]:
		cyl(n, Vector3(sx * 0.24, 2.2, 0.05), 0.015, 0.03, 0.09, "metal", brass, 8)
	for sx in [-1.0, 1.0]:  # colunas torneadas dos lados do mostrador
		cyl(n, Vector3(sx * 0.27, 1.82, D / 2.0 + 0.03), 0.018, 0.018, 0.5, "madeira", dark, 8)
	# Colisão: cabeça inteira, mas o tronco só a metade de trás (senão a colisão tampa o
	# fusível lá dentro para o raio de interação).
	_solid(n, Vector3(0, 1.85, 0), Vector3(W + 0.1, 0.7, D + 0.06))
	_solid(n, Vector3(0, 0.75, -0.1), Vector3(W + 0.1, 1.5, 0.18))
	# Mostrador: aro de latão, fundo creme amarelado, marcas e números romanos.
	var fz := D / 2.0 + 0.025
	var face := Vector3(0, 1.84, fz)
	torus(n, face, 0.19, 0.215, "metal", brass).rotation.x = PI / 2.0
	cyl(n, face, 0.2, 0.2, 0.01, "liso", Color(0.8, 0.74, 0.58), 24).rotation.x = PI / 2.0
	var romans := ["XII", "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X", "XI"]
	for k in 12:
		var a := TAU * k / 12.0
		var dir := Vector3(sin(a), cos(a), 0)
		var tick := box(face + dir * 0.18 + Vector3(0, 0, 0.007), Vector3(0.008, 0.03 if k % 3 == 0 else 0.018, 0.003),
			"liso", false, 1, Color(0.08, 0.06, 0.05), n)
		tick.rotation.z = -a
		var lb := Label3D.new()
		lb.text = romans[k]
		lb.font_size = 32
		lb.pixel_size = 0.0011
		lb.outline_size = 0
		lb.modulate = Color(0.1, 0.07, 0.05)
		lb.shaded = true
		lb.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		n.add_child(lb)
		lb.position = face + dir * 0.14 + Vector3(0, 0, 0.007)
	# Furos de dar corda (onde se clica) com a chavinha de corda enfiada no da esquerda.
	var holes := [Vector3(-0.075, 1.77, fz + 0.007), Vector3(0.075, 1.77, fz + 0.007)]
	for h in holes:
		torus(n, h, 0.008, 0.016, "metal", brass).rotation.x = PI / 2.0
		cyl(n, h, 0.009, 0.009, 0.004, "liso", Color.BLACK, 8).rotation.x = PI / 2.0
	# Ponteiros (giram em Z local; vistos de frente, sentido horário = rotação negativa).
	_hour_hand = Node3D.new()
	n.add_child(_hour_hand)
	_hour_hand.position = face + Vector3(0, 0, 0.012)
	box(Vector3(0, 0.045, 0), Vector3(0.022, 0.1, 0.004), "metal", false, 1, Color(0.06, 0.05, 0.05), _hour_hand)
	box(Vector3(0, 0.095, 0), Vector3(0.034, 0.02, 0.004), "metal", false, 1, Color(0.06, 0.05, 0.05), _hour_hand)
	_min_hand = Node3D.new()
	n.add_child(_min_hand)
	_min_hand.position = face + Vector3(0, 0, 0.017)
	box(Vector3(0, 0.07, 0), Vector3(0.012, 0.16, 0.004), "metal", false, 1, Color(0.06, 0.05, 0.05), _min_hand)
	cyl(n, face + Vector3(0, 0, 0.02), 0.012, 0.012, 0.006, "metal", brass, 8).rotation.x = PI / 2.0
	_show_hands()
	# Pêndulo (parado) e os dois pesos de corda, atrás do vidro da portinha.
	_pendulum = Node3D.new()
	n.add_child(_pendulum)
	_pendulum.position = Vector3(0, 1.48, 0.0)
	_bar(_pendulum, Vector3.ZERO, Vector3(0, -0.85, 0), 0.006, _iron_mat(brass.darkened(0.2)))
	cyl(_pendulum, Vector3(0, -0.88, 0.0), 0.085, 0.085, 0.015, "metal", brass, 16).rotation.x = PI / 2.0
	_pendulum.rotation.z = 0.06  # parou torto
	for sx in [-1.0, 1.0]:
		_bar(n, Vector3(sx * 0.15, 1.5, -0.06), Vector3(sx * 0.15, 0.98, -0.06), 0.002, _iron_mat(Color(0.2, 0.2, 0.2)))
		cyl(n, Vector3(sx * 0.15, 0.88, -0.06), 0.03, 0.03, 0.2, "metal", brass.darkened(0.15), 10)
	clock_spot = n.to_global(Vector3(0.05, 0.23, 0.06))
	# Portinha da frente com vidro, dobradiça na esquerda.
	_clock_door = Node3D.new()
	n.add_child(_clock_door)
	_clock_door.position = Vector3(-W / 2.0 + 0.02, 0.25, D / 2.0 + 0.01)
	var dw := W - 0.04
	var dh := 1.28
	for b in [[Vector3(dw / 2.0, 0.04, 0), Vector3(dw, 0.08, 0.03)], [Vector3(dw / 2.0, dh - 0.04, 0), Vector3(dw, 0.08, 0.03)],
			[Vector3(0.04, dh / 2.0, 0), Vector3(0.08, dh, 0.03)], [Vector3(dw - 0.04, dh / 2.0, 0), Vector3(0.08, dh, 0.03)],
			[Vector3(dw / 2.0, 0.3, 0), Vector3(dw, 0.04, 0.03)]]:
		box(b[0], b[1], "madeira", false, 1, wood.lightened(0.05), _clock_door)
	box(Vector3(dw / 2.0, 0.15, 0), Vector3(dw - 0.1, 0.22, 0.02), "madeira", false, 1, wood.darkened(0.1), _clock_door)  # parte de baixo cega
	var glass := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(dw - 0.14, dh - 0.4)
	glass.mesh = qm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.5, 0.55, 0.5, 0.22)
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gm.cull_mode = BaseMaterial3D.CULL_DISABLED
	gm.roughness = 0.2
	glass.material_override = gm
	_clock_door.add_child(glass)
	glass.position = Vector3(dw / 2.0, 0.3 + (dh - 0.32) / 2.0, 0)
	cyl(_clock_door, Vector3(dw - 0.06, 0.6, 0.02), 0.012, 0.012, 0.02, "metal", brass, 8).rotation.x = PI / 2.0  # fechadura
	_door_it = Interactable.create(_clock_door, _clock_door.to_global(Vector3(dw / 2.0, 0.6, 0.03)), Vector3(dw, 1.0, 0.06), "Portinha do relógio")
	_door_it.prompt_func = func() -> String: return "Portinha do relógio (trancada)"
	_door_it.used.connect(func(_p): Sfx.play_at("porta_trancada", _door_it.global_position, -8.0, 6.0))
	# Os dois furos de corda: só clique (sem tecla na tela).
	for k in 2:
		var it := Interactable.create(n, n.to_global(holes[k] + Vector3(0, 0, 0.02)), Vector3(0.11, 0.09, 0.05), "")
		it.click_only = true
		it.used.connect(_turn_knob.bind(k))
		_knobs.append(it)


## Clique num furo de corda: 0 = horas (+1 h), 1 = minutos (+5 min).
func _turn_knob(_p, k: int) -> void:
	if clock_solved:
		return
	if k == 0:
		clock_h = wrapi(clock_h + 1, 1, 13)
	else:
		clock_m = (clock_m + 5) % 60
	Sfx.play_at("clique", _knobs[k].global_position, -12.0, 6.0)
	_show_hands()
	if clock_h == target_h and clock_m == target_m:
		_solve()


func set_time(h: int, m: int) -> void:
	clock_h = h
	clock_m = m
	_show_hands()
	if clock_h == target_h and clock_m == target_m and not clock_solved:
		_solve()


func _show_hands() -> void:
	_min_hand.rotation.z = -TAU * clock_m / 60.0
	_hour_hand.rotation.z = -TAU * (float(clock_h % 12) + clock_m / 60.0) / 12.0


func _solve() -> void:
	clock_solved = true
	for it in _knobs:
		it.collision_layer = 0
	var at := _hour_hand.global_position
	# Três badaladas graves. É barulho: o Corpo-Seco vem ver (sem gritar, < 40).
	for i in 3:
		get_tree().create_timer(0.6 + i * 1.5).timeout.connect(func():
			Sfx.play_at("badalo", at, 4.0, 45.0, 8.0))
	Game.emit_noise(at, 30.0)
	get_tree().create_timer(5.2).timeout.connect(func():
		Sfx.play_at("armario", _clock_door.global_position, -6.0, 10.0)
		var tw := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tw.tween_property(_clock_door, "rotation:y", -1.9, 1.6)
		_door_it.queue_free()
		clock_opened.emit())


func _process(delta: float) -> void:
	_t += delta
	if clock_solved and _pendulum:
		# Volta a balançar, em silêncio (Nick odeia tique-taque repetitivo).
		_pendulum.rotation.z = sin(_t * 2.2) * 0.12


# --- desenho com a hora (quarto das crianças) ----------------------------------------------

## Fonte de 3x5 pixels para os números do desenho (1 = pinta).
const DIGITS := {
	"0": "111101101101111", "1": "010110010010111", "2": "111001111100111", "3": "111001111001111",
	"4": "101101111001001", "5": "111100111001111", "6": "111100111101111", "7": "111001001001001",
	"8": "111101111101111", "9": "111101111001111"}


func _clue_drawing() -> void:
	var o := casa.oeste
	var img := Image.create(64, 84, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.86, 0.83, 0.74))
	for i in 40:
		o._px(img, rng.randi_range(0, 63), rng.randi_range(0, 83), Color(0.7, 0.66, 0.55))
	var k := Color(0.08, 0.07, 0.07)
	var red := Color(0.7, 0.08, 0.06)
	var blue := Color(0.15, 0.25, 0.65)
	# Relógio grande, desenhado com força.
	var c := Vector2(32, 28)
	o._circ(img, c, 21.0, k, 2)
	for n in 12:
		var a := TAU * n / 12.0
		var d := Vector2(sin(a), -cos(a))
		o._ln(img, c + d * 18.0, c + d * 20.0, k)
	for pair in [["12", Vector2(28, 10)], ["3", Vector2(45, 26)], ["6", Vector2(31, 41)], ["9", Vector2(17, 26)]]:
		_digits(img, pair[0], pair[1], blue)
	var am := TAU * target_m / 60.0
	var ah := TAU * (float(target_h % 12) + target_m / 60.0) / 12.0
	# Ponteiros grossos em vermelho (o minuto bem comprido, a hora curta), para dar para
	# ler de longe na resolução baixa.
	o._ln(img, c, c + Vector2(sin(am), -cos(am)) * 17.0, red, 2)
	o._ln(img, c, c + Vector2(sin(ah), -cos(ah)) * 10.0, red, 3)
	o._circ(img, c, 1.5, k)
	# Embaixo: a criança na cama, de olho aberto, e o homem alto entrando pela porta.
	o._ln(img, Vector2(4, 76), Vector2(30, 76), blue)
	o._ln(img, Vector2(4, 70), Vector2(30, 70), blue)
	o._ln(img, Vector2(4, 70), Vector2(4, 78), blue)
	o._circ(img, Vector2(9, 67), 3.0, k)
	o._px(img, 8, 66, red)
	o._px(img, 10, 66, red)
	o._ln(img, Vector2(44, 80), Vector2(44, 54), k)
	o._ln(img, Vector2(44, 54), Vector2(60, 54), k)
	o._ln(img, Vector2(60, 54), Vector2(60, 80), k)
	o._tall_man(img, Vector2(52, 80), 25.0)
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(0.6, 0.79)
	mi.mesh = qm
	mi.material_override = o._paper_mat(ImageTexture.create_from_image(img))
	add_child(mi)
	mi.position = CLUE_AT
	mi.rotation = Vector3(0, -PI / 2.0, 0.04)
	# Fita crepe nos cantos de cima e o escrito da criança embaixo.
	for sz in [-1.0, 1.0]:
		var tape := box(CLUE_AT + Vector3(-0.003, 0.38, sz * 0.27), Vector3(0.004, 0.04, 0.09), "liso", false, 1, Color(0.85, 0.78, 0.55))
		tape.rotation.x = sz * 0.5
	var lb := Label3D.new()
	lb.text = "a ora que ele vem"
	lb.font_size = 28
	lb.pixel_size = 0.002
	lb.outline_size = 0
	lb.modulate = red
	lb.shaded = true
	lb.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	add_child(lb)
	lb.position = CLUE_AT + Vector3(-0.004, -0.46, 0)
	lb.rotation = Vector3(0, -PI / 2.0, -0.05)


func _digits(img: Image, s: String, at: Vector2, col: Color) -> void:
	var x := int(at.x)
	for ch in s:
		var bits: String = DIGITS[ch]
		for i in 15:
			if bits[i] == "1":
				casa.oeste._px(img, x + i % 3, int(at.y) + int(i / 3.0), col)
		x += 4


# --- luz negra da sala do cofre ---------------------------------------------------------------

func _uv_lamp() -> void:
	# Calha de lâmpada fluorescente no teto, com o tubo de luz negra.
	var n := _node(UV_AT, 0.0)
	box(Vector3(0, 0.02, 0), Vector3(1.0, 0.05, 0.14), "metal", false, 1, Color(0.25, 0.25, 0.27), n)
	for sx in [-1.0, 1.0]:
		box(Vector3(sx * 0.46, -0.03, 0), Vector3(0.04, 0.06, 0.06), "metal", false, 1, Color(0.15, 0.15, 0.16), n)
	_uv_tube = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.018
	cm.bottom_radius = 0.018
	cm.height = 0.88
	cm.radial_segments = 8
	_uv_tube.mesh = cm
	n.add_child(_uv_tube)
	_uv_tube.position = Vector3(0, -0.04, 0)
	_uv_tube.rotation.z = PI / 2.0
	_uv_light = OmniLight3D.new()
	_uv_light.light_color = Color(0.45, 0.2, 1.0)
	_uv_light.light_energy = 1.3
	_uv_light.omni_range = 6.0
	n.add_child(_uv_light)
	_uv_light.position = Vector3(0, -0.15, 0)
	# Marcas que só aparecem na luz negra: mãos subindo a parede do cofre, um rastro de
	# dedos no chão até a parede do número.
	var hand := _hand_tex()
	var prints := [
		[Vector3(9.6, BF + 1.1, -27.86), 0.0, 0.2], [Vector3(10.0, BF + 1.45, -27.86), 0.0, -0.3],
		[Vector3(12.3, BF + 1.3, -27.86), 0.0, 0.1], [Vector3(8.14, BF + 0.9, -26.4), PI / 2.0, 0.4],
		[Vector3(8.14, BF + 1.0, -27.6), PI / 2.0, -0.2]]
	for p in prints:
		var q := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(0.24, 0.3)
		q.mesh = qm
		q.material_override = _glow_mat(hand)
		add_child(q)
		q.position = p[0]
		q.rotation = Vector3(0, p[1], p[2])
		_uv_marks.append(q)
	for i in 7:  # arrastado no chão (dedos)
		var s := box(Vector3(10.6 - i * 0.35, BF + 0.006, -26.2 - i * 0.12), Vector3(0.22, 0.002, 0.03), "liso", false, 1, Color.WHITE)
		s.material_override = _glow_mat(null)
		s.rotation.y = 0.3
		_uv_marks.append(s)
	_update_uv()


func _glow_mat(tex: Texture2D) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.7, 1.0, 0.55)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if tex:
		m.albedo_texture = tex
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.5
	return m


## Mão aberta 16x20 (palma + 5 dedos) borrada.
func _hand_tex() -> ImageTexture:
	var img := Image.create(16, 20, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var on := Color(1, 1, 1, 1)
	for y in range(9, 19):
		for x in range(3, 12):
			if rng.randf() < 0.88:
				img.set_pixel(x, y, on)
	for f in [[3, 5, 9], [5, 1, 9], [7, 0, 9], [9, 1, 9], [11, 6, 12]]:  # dedos: x, topo, base
		for y in range(f[1], f[2]):
			for x in [f[0], f[0] + 1]:
				if rng.randf() < 0.9 and x < 16:
					img.set_pixel(x, y, on)
	return ImageTexture.create_from_image(img)


## A luz negra só acende com energia ligada E o fusível no lugar.
func _update_uv() -> void:
	uv_on = casa.extras.power and casa.extras.fuse_in
	_uv_light.visible = uv_on
	_uv_tube.material_override = Tex.mat("liso", Vector2.ONE, Color(0.55, 0.3, 1.0) if uv_on else Color(0.2, 0.2, 0.22), 2.0 if uv_on else 0.0)
	for m in _uv_marks:
		m.visible = uv_on
	for l in casa.ala.uv_ink:
		l.visible = uv_on
	if uv_on:
		# Liga piscando, como fluorescente velha.
		_uv_light.light_energy = 0.0
		var tw := create_tween()
		for e in [1.3, 0.0, 0.0, 1.3, 0.2, 1.3]:
			tw.tween_property(_uv_light, "light_energy", e, 0.06)
