class_name CasaraoSegredos
extends Props
## Rodada 23: o revólver não fica mais solto no criado-mudo do quarto pregado. Fica numa
## CAIXINHA DE MADEIRA com segredo de 3 números (CodeLock). A pista amarra dois cômodos que
## o Nick achou inúteis (só tinham grampo):
##  - BIBLIOTECA: papel dobrado dentro de um livro aberto na mesa de leitura. Diz que o
##    segredo são as noites que três visitas dormiram na casa, nessa ordem.
##  - QUARTO DE HÓSPEDES: o livro de visitas em cima da cômoda, com várias visitas e quantas
##    noites cada uma ficou (sorteado por partida, como o cofre).
## Sem as duas coisas não dá para abrir: o livro sozinho tem nomes demais; o papel sozinho
## não tem números.
##
## PASSAGEM SECRETA: metade da estante da parede oeste da biblioteca gira quando se puxa o
## livro que está para fora (o arco riscado no chão é a dica). Atrás dela, um corredor
## estreito por fora da parede oeste da ala vai até o quarto de hóspedes e sai por um
## painel de papel de parede (que só abre por dentro). Lá dentro fica a VÁLVULA do rádio
## do paiol. O Corpo-Seco também passa por ela depois de aberta (links de navegação): é um
## atalho para despistar, não um esconderijo.

const F2 := Casarao.F2
## Em cima do criado-mudo do pregado (Casarao._furnish_upper: _dresser em (8, -25), h 0,6).
const BOX_AT := Vector3(8.0, F2 + 0.6, -25.02)
const GUEST_BOOK_AT := Vector3(-17.25, 0.06 + 0.9, -16.42)  ## cômoda do quarto de hóspedes
const LIB_BOOK_AT := Vector3(-18.95, 0.06 + 0.78, -24.55)   ## mesa de leitura da biblioteca
## Passagem: vãos na parede oeste da ala (x -22) e o corredor por fora dela.
const LIB_GAP_Z := -24.8
const GUEST_GAP_Z := -19.0
const PX0 := -23.35        ## face de dentro da parede de fora da passagem
const PX1 := -22.125       ## face de fora da parede oeste da ala
const PZ0 := -25.6
const PZ1 := -18.25
const PH := 2.6            ## pé-direito (o Corpo-Seco precisa de 2,4)
const AREA := Rect2(-23.6, -25.8, 1.6, 7.8)  ## para a ambiência de dentro (SitioBuilder.INTERIORS)
## Alçapão da cozinha → sala de carnes do porão. Fica entre as vigas do teto de baixo
## (x 5,75 e 7,25) e longe da porta adega x carnes (x 4,5..5,5).
const TRAP_HOLE := Rect2(6.0, -21.85, 1.0, 1.0)
## Rádio velho na bancada do paiol (SitioBuilder._paiol, c = (30, 0, -5)) e o calendário
## da cozinha que diz a estação (parede do corredor, lado da cozinha).
const RADIO_AT := Vector3(33.3, 0.9, -1.62)
const CALENDAR_AT := Vector3(10.6, 1.5, -20.09)
const STATIONS := [560, 680, 820, 980, 1170, 1300, 1450, 1580]
const RADIO_NOISE := 60.0      ## alcance do barulho da música (chega na casa toda)
const RADIO_EVERY := 5.0       ## repete o chamado enquanto toca
const GROUND_ROOMS := [[Rect2(PX0, PZ0, PX1 - PX0, PZ1 - PZ0), "tabua_escura"]]  ## Casarao.room_at

## Quem importa (na ordem do segredo) e quem só está no livro para confundir.
const KEY_GUESTS := ["Compadre Bento", "Comadre Zefa", "Padre Anselmo"]
const OTHER_GUESTS := ["Tio Lázaro", "Dona Cida e as meninas", "O moço da enciclopédia", "Primo Juca, de Itabira"]
const MONTHS := ["Janeiro", "Fevereiro", "Março", "Abril", "Maio", "Junho", "Julho", "Agosto",
	"Setembro", "Outubro", "Novembro", "Dezembro"]

const LIB_NOTE := "Guardei o revólver do pai na caixinha de madeira, no criado-mudo do quarto de cima, o do lado das crianças. Menino não mexe.\n\nO segredo eu não escrevo aqui. É o número de noites que dormiram nesta casa o compadre Bento, a comadre Zefa e o padre, nessa ordem.\n\nEstá tudo no livro de visitas."

var casa: Casarao
var code: Array = []
var box_opened := false
var box_spot := Vector3.ZERO   ## onde o revólver fica (fundo da caixinha)
var guest_text := ""
var _lid: Node3D
var _box_it: Interactable
signal box_open
var shelf_open := false
var panel_open := false
var valve_spot := Vector3.ZERO
var _shelf_hinge: Node3D
var _panel_hinge: Node3D
var _lib_link: NavigationLink3D
var _guest_link: NavigationLink3D
var trap_open := false   ## destrancado por baixo e aberto (vira atalho cozinha ↔ porão)
var rug_moved := false
var _trap_lid: Node3D
var _trap_col: CollisionShape3D
var _rug: Node3D
var _rug_it: Interactable
var _lid_it: Interactable
var radio_valve := false
var radio_on := false
var radio_playing := false     ## na estação certa, tocando a valsa
var radio_idx := 0
var station := 0               ## índice da estação certa em STATIONS
var _radio: Node3D
var _radio_snd: AudioStreamPlayer3D
var _radio_valve_n: Node3D
var _dial_needle: Node3D
var _radio_glow: OmniLight3D
var _radio_call_t := 0.0
var _radio_token := 0


func build(c: Casarao) -> void:
	casa = c
	rng.seed = c.rng.randi()
	# Noites de 2 a 9 (nunca 0: o segredo começa em 000).
	var nights := {}
	for g in KEY_GUESTS + OTHER_GUESTS:
		nights[g] = rng.randi_range(2, 9)
	code = KEY_GUESTS.map(func(g): return nights[g])
	_guest_book(nights)
	_lib_book()
	_box_lock()
	_passage()
	_trapdoor()
	station = rng.randi_range(0, STATIONS.size() - 1)
	radio_idx = wrapi(station + rng.randi_range(2, 5), 0, STATIONS.size())
	_radio_build()
	_calendar()


# --- caixinha ---------------------------------------------------------------------------------

func _box_lock() -> void:
	var n := _node(BOX_AT, 0.0)
	var wood := Color(0.36, 0.2, 0.11)
	var dark := wood.darkened(0.35)
	var brass := Color(0.72, 0.58, 0.28)
	const W := 0.5
	const H := 0.13
	const D := 0.3
	# Fundo e 4 paredes (oca: abre e mostra o revólver).
	box(Vector3(0, 0.01, 0), Vector3(W, 0.02, D), "madeira", false, 1, dark, n)
	for sz in [-1.0, 1.0]:
		box(Vector3(0, H / 2.0, sz * (D / 2.0 - 0.01)), Vector3(W, H, 0.02), "madeira", false, 1, wood, n)
	for sx in [-1.0, 1.0]:
		box(Vector3(sx * (W / 2.0 - 0.01), H / 2.0, 0), Vector3(0.02, H, D), "madeira", false, 1, wood, n)
	# Forro de pano vermelho escuro no fundo.
	box(Vector3(0, 0.022, 0), Vector3(W - 0.04, 0.004, D - 0.04), "liso", false, 1, Color(0.3, 0.05, 0.05), n)
	# Tampa com dobradiça atrás.
	_lid = Node3D.new()
	n.add_child(_lid)
	_lid.position = Vector3(0, H, -D / 2.0)
	box(Vector3(0, 0.015, D / 2.0), Vector3(W + 0.01, 0.03, D + 0.01), "madeira", false, 1, wood.lightened(0.05), _lid)
	box(Vector3(0, 0.032, D / 2.0), Vector3(W - 0.08, 0.004, D - 0.08), "madeira", false, 1, dark, _lid)  # filete
	for sx in [-1.0, 1.0]:
		cyl(n, Vector3(sx * 0.15, H - 0.005, -D / 2.0 - 0.006), 0.008, 0.008, 0.05, "metal", brass, 6).rotation.z = PI / 2.0
	# Fechadura de segredo na frente: placa de latão com 3 roletes numerados.
	box(Vector3(0, H * 0.55, D / 2.0 + 0.006), Vector3(0.17, 0.07, 0.01), "metal", false, 1, brass, n)
	for k in 3:
		var r := cyl(n, Vector3(-0.05 + k * 0.05, H * 0.55, D / 2.0 + 0.014), 0.018, 0.018, 0.03, "metal", Color(0.85, 0.82, 0.72), 10)
		r.rotation.z = PI / 2.0
	box(Vector3(0, H + 0.01, D / 2.0 + 0.008), Vector3(0.05, 0.03, 0.012), "metal", false, 1, brass, n)  # trinco
	box_spot = n.to_global(Vector3(0, 0.025, 0))
	_box_it = Interactable.create(self, n.to_global(Vector3(0, 0.08, D / 2.0 + 0.1)), Vector3(0.6, 0.3, 0.35), "Caixinha")
	_box_it.set_meta("passo", "caixinha")
	_box_it.prompt_func = func() -> String:
		return "Caixinha de madeira (segredo de 3 números)"
	_box_it.used.connect(func(pl):
		var p := pl as Player
		p.zoom_to(n.to_global(Vector3(0, H * 0.55, D / 2.0)), 26.0, 0.4)
		var cl := CodeLock.open(get_tree().root, p, code)
		cl.opened.connect(_open_box))


func _open_box() -> void:
	if box_opened:
		return
	box_opened = true
	_box_it.queue_free()
	Sfx.play("porca", -6.0)
	create_tween().set_trans(Tween.TRANS_SINE).tween_property(_lid, "rotation:x", -1.85, 0.8)
	box_open.emit()


# --- livro de visitas (quarto de hóspedes) --------------------------------------------------

func _guest_book(nights: Dictionary) -> void:
	var n := _node(GUEST_BOOK_AT, 0.35)
	var leather := Color(0.25, 0.12, 0.07)
	box(Vector3(0, 0.025, 0), Vector3(0.24, 0.05, 0.32), "liso", false, 1, leather, n)
	box(Vector3(0.005, 0.025, 0.0), Vector3(0.235, 0.042, 0.31), "liso", false, 1, Color(0.85, 0.8, 0.66), n)  # folhas
	box(Vector3(-0.115, 0.025, 0), Vector3(0.015, 0.052, 0.322), "liso", false, 1, leather.darkened(0.3), n)  # lombada
	box(Vector3(0.0, 0.051, 0.0), Vector3(0.14, 0.002, 0.05), "liso", false, 1, Color(0.7, 0.58, 0.3), n)  # etiqueta
	# Entradas em ordem de mês (sorteada), uma visita por linha.
	var names: Array = nights.keys()
	SaveGame.shuffle(names, rng)
	var months := range(12)
	SaveGame.shuffle(months, rng)
	var pairs := []
	for i in names.size():
		pairs.append([months[i], names[i]])
	pairs.sort_custom(func(a, b): return a[0] < b[0])
	var lines := ["LIVRO DE VISITAS", ""]
	for pr in pairs:
		var g: String = pr[1]
		lines.append("%s. %s. Ficou %d noites." % [MONTHS[pr[0]], g, nights[g]])
	lines.append("")
	lines.append("Que Deus abençoe esta casa e quem nela dorme.")
	guest_text = "\n".join(lines)
	var it := Interactable.create(n, n.to_global(Vector3(0, 0.06, 0)), Vector3(0.3, 0.14, 0.36), "Ler livro de visitas")
	it.used.connect(func(_p): Game.note_opened.emit(guest_text))


# --- papel dentro do livro (biblioteca) -----------------------------------------------------

func _lib_book() -> void:
	var n := _node(LIB_BOOK_AT, -0.25)
	var cover := Color(0.18, 0.22, 0.15)
	# Livro aberto: duas metades inclinadas e o papel dobrado por cima.
	for sx in [-1.0, 1.0]:
		var half := box(Vector3(sx * 0.095, 0.012, 0), Vector3(0.18, 0.02, 0.25), "liso", false, 1, Color(0.82, 0.77, 0.62), n)
		half.rotation.z = -sx * 0.06
		box(Vector3(sx * 0.097, 0.002, 0), Vector3(0.19, 0.004, 0.26), "liso", false, 1, cover, n)
	var paper := box(Vector3(0.03, 0.027, 0.01), Vector3(0.12, 0.003, 0.16), "liso", false, 1, Color(0.9, 0.87, 0.76), n)
	paper.rotation.y = 0.3
	for i in 4:
		box(Vector3(0.03, 0.029, -0.04 + i * 0.025), Vector3(0.08, 0.001, 0.004), "liso", false, 1, Color(0.2, 0.2, 0.3), n).rotation.y = 0.3
	var it := Interactable.create(n, n.to_global(Vector3(0, 0.04, 0)), Vector3(0.38, 0.12, 0.32), "Ler papel dentro do livro")
	it.used.connect(func(_p): Game.note_opened.emit(LIB_NOTE))


# --- passagem secreta (biblioteca → quarto de hóspedes) ------------------------------------

func _passage() -> void:
	var y := 0.06
	var k := "reboco_sujo"
	var cz := (PZ0 + PZ1) / 2.0
	var len_z := PZ1 - PZ0
	# Piso de tábua, paredes e teto (por fora parece um puxadinho colado na ala).
	box(Vector3((PX0 + PX1) / 2.0, 0.03, cz), Vector3(PX1 - PX0, 0.06, len_z), "tabua_escura", false)
	wall_z(PX0 - 0.1, PZ0 - 0.2, PZ1 + 0.2, PH + 0.1, k, [], 0.2)
	wall_x(PZ0 - 0.1, PX0 - 0.2, PX1, PH + 0.1, k, [], 0.2)
	wall_x(PZ1 + 0.1, PX0 - 0.2, PX1, PH + 0.1, k, [], 0.2)
	box(Vector3((PX0 + PX1) / 2.0 - 0.1, PH + 0.15, cz), Vector3(PX1 - PX0 + 0.5, 0.1, len_z + 0.6), "tabua_escura")
	# Teias, um caixote com a lata da válvula e restos de quem já usou isto.
	decal(Vector3(PX0 + 0.02, PH - 0.4, PZ0 + 0.6), Vector2(0.9, 0.9), "teia", Vector3.RIGHT)
	decal(Vector3(PX1 - 0.02, PH - 0.35, PZ1 - 0.9), Vector2(0.8, 0.8), "teia", Vector3.LEFT)
	decal(Vector3(-22.7, y + 0.004, -21.0), Vector2(0.9, 1.6), "arrasto", Vector3.UP, 0.1, Color(0.6, 0.55, 0.5))
	_carton(Vector3(-22.85, y, -22.2), 0.2, Vector3(0.5, 0.45, 0.4))
	valve_spot = Vector3(-22.85, y + 0.45, -22.2)
	_candle(Vector3(-22.95, y, -23.4))
	_bookshelf_door()
	_guest_panel()
	_lib_link = _link(Vector3(-21.0, 0.06, LIB_GAP_Z), Vector3(-22.75, 0.06, LIB_GAP_Z))
	_guest_link = _link(Vector3(-21.0, 0.06, GUEST_GAP_Z), Vector3(-22.75, 0.06, GUEST_GAP_Z))


func _link(a: Vector3, b: Vector3) -> NavigationLink3D:
	var l := NavigationLink3D.new()
	l.start_position = a
	l.end_position = b
	l.bidirectional = true
	l.enabled = false
	add_child(l)
	return l


func _candle(at: Vector3) -> void:
	cyl(self, at + Vector3(0, 0.05, 0), 0.025, 0.025, 0.1, "liso", Color(0.85, 0.8, 0.65), 8)
	box(at + Vector3(0, 0.003, 0), Vector3(0.12, 0.006, 0.12), "liso", false, 1, Color(0.7, 0.65, 0.5))  # cera escorrida


## Metade sul da estante da parede oeste: gira para dentro da biblioteca pela quina sul.
func _bookshelf_door() -> void:
	const W := 1.2
	const D := 0.35
	const H := 2.2
	var face_x := -21.875 + D  # frente da estante (as costas encostam na parede)
	_shelf_hinge = Node3D.new()
	add_child(_shelf_hinge)
	_shelf_hinge.position = Vector3(face_x, 0.06, LIB_GAP_Z + W / 2.0)
	var n := _bookshelf(Vector3(-21.7, 0.06, LIB_GAP_Z), PI / 2.0, W, H, D)
	n.reparent(_shelf_hinge)
	# O livro "errado": vermelho-escuro, sem título e um pouco para fora da fileira.
	var book := box(Vector3(0.28, 1.47, 0.07), Vector3(0.055, 0.27, 0.26), "liso", false, 1, Color(0.32, 0.04, 0.03), n)
	box(Vector3(0.28, 1.47, 0.201), Vector3(0.045, 0.2, 0.004), "liso", false, 1, Color(0.5, 0.38, 0.15), n)  # filete na lombada
	# Arco riscado no chão, de tanto a estante abrir e fechar.
	var hz := LIB_GAP_Z + W / 2.0
	for i in 9:
		var a := -0.15 - i * 0.14
		var r := 1.05
		var p := Vector3(face_x + sin(-a) * r * 0.95, 0.062, hz - cos(a) * r)
		var sc := box(p, Vector3(0.16, 0.002, 0.012), "liso", false, 1, Color(0.12, 0.09, 0.06))
		sc.rotation.y = a
	var it := Interactable.create(self, n.to_global(Vector3(0.28, 1.47, 0.25)), Vector3(0.3, 0.4, 0.3), "Livro")
	it.set_meta("passo", "estante")
	it.prompt_func = func() -> String: return "Livro sem título"
	it.used.connect(func(pl):
		it.queue_free()
		if not Game.restoring:
			(pl as Player).zoom_to(n.to_global(Vector3(0.28, 1.47, 0.2)), 34.0, 0.3)
		var tw := create_tween().set_trans(Tween.TRANS_SINE)
		tw.tween_property(book, "rotation:x", 0.45, 0.35)
		tw.tween_callback(func(): Sfx.play("clique", -4.0))
		tw.tween_interval(0.4)
		tw.tween_callback(func():
			Sfx.play_at("ev_rangido", _shelf_hinge.global_position + Vector3(0, 1, 0), 0.0, 18.0)
			Game.emit_noise(_shelf_hinge.global_position, 10.0))
		tw.tween_property(_shelf_hinge, "rotation:y", -1.3, 1.6)
		await tw.finished
		if not Game.restoring:
			(pl as Player).zoom_reset(0.4)  # sem isso o zoom do livro ficava para sempre
		shelf_open = true
		_lib_link.enabled = true)


## Painel de papel de parede no quarto de hóspedes. Do lado do quarto não tem nada para
## pegar (é só a parede com o papel descolando); de dentro da passagem, empurra-se.
func _guest_panel() -> void:
	const W := 0.9
	var hx := -21.875
	_panel_hinge = Node3D.new()
	add_child(_panel_hinge)
	_panel_hinge.position = Vector3(hx, 0.06, GUEST_GAP_Z + W / 2.0)
	box(Vector3(-0.06, Casarao.DOOR_H / 2.0 - 0.03, -W / 2.0), Vector3(0.1, Casarao.DOOR_H - 0.06, W - 0.02), "papel_parede", false, 1, Color.WHITE, _panel_hinge)
	box(Vector3(-0.06, 1.0, -W + 0.1), Vector3(0.12, 0.04, 0.06), "madeira", false, 1, Color(0.3, 0.2, 0.12), _panel_hinge)  # tranquinha de dentro
	var col := _solid(_panel_hinge, Vector3(-0.06, Casarao.DOOR_H / 2.0, -W / 2.0), Vector3(0.12, Casarao.DOOR_H, W))
	# Pelo lado do quarto: só o papel rasgado na emenda (dica para quem olha de perto).
	decal(Vector3(hx + 0.012, 1.2, GUEST_GAP_Z - W / 2.0 + 0.03), Vector2(0.06, 1.6), "sujeira_1", Vector3.RIGHT, 0.0, Color(0.4, 0.35, 0.3))
	var it := Interactable.create(self, Vector3(-22.4, 1.0, GUEST_GAP_Z), Vector3(0.4, 1.6, W), "Painel")
	it.set_meta("passo", "painel")
	it.prompt_func = func() -> String: return "Puxar a tranca e empurrar"
	it.used.connect(func(_pl):
		it.queue_free()
		col.set_deferred("disabled", true)
		Sfx.play_at("ev_rangido", _panel_hinge.global_position + Vector3(0, 1, 0), -4.0, 14.0)
		Game.emit_noise(_panel_hinge.global_position, 8.0)
		var tw := create_tween().set_trans(Tween.TRANS_SINE)
		tw.tween_property(_panel_hinge, "rotation:y", -1.4, 1.0)
		await tw.finished
		panel_open = true
		_guest_link.enabled = true)


# --- alçapão da cozinha (trancado por baixo) ------------------------------------------------
# De cima: tapete por cima; tirando o tapete, o alçapão não abre (ferrolho por baixo). De
# baixo (sala de carnes, atrás da porta do fio): escada de ferro; sobe, corre o ferrolho e
# empurra. Daí em diante é um atalho entre a cozinha e o porão. O Corpo-Seco não usa (o
# navmesh não vê a tampa: ele contorna o buraco, como na grade da lavanderia).

const BF := CasaraoAla.BF
const BC := CasaraoAla.BC


func _trapdoor() -> void:
	var h := TRAP_HOLE
	var hc := h.get_center()
	var t := 0.08
	# Poço curto entre o chão da cozinha e o teto do porão.
	var depth := -BC + 0.06
	var yc := (BC + 0.06) / 2.0
	box(Vector3(h.position.x - t / 2.0, yc, hc.y), Vector3(t, depth, h.size.y + 2 * t), "pedra")
	box(Vector3(h.end.x + t / 2.0, yc, hc.y), Vector3(t, depth, h.size.y + 2 * t), "pedra")
	box(Vector3(hc.x, yc, h.position.y - t / 2.0), Vector3(h.size.x, depth, t), "pedra")
	box(Vector3(hc.x, yc, h.end.y + t / 2.0), Vector3(h.size.x, depth, t), "pedra")
	# Escada de ferro do lado leste, do chão do porão até a boca.
	var iron := _iron_mat(Color(0.3, 0.27, 0.24))
	var lx := h.end.x - 0.12
	for sz in [-1.0, 1.0]:
		_bar(self, Vector3(lx, BF, hc.y + sz * 0.22), Vector3(lx, 0.02, hc.y + sz * 0.22), 0.016, iron)
	for i in 11:
		var yy := BF + 0.3 + i * 0.32
		_bar(self, Vector3(lx, yy, hc.y - 0.22), Vector3(lx, yy, hc.y + 0.22), 0.013, iron)
	# Tampa de tábuas com argola, dobradiça no lado norte. Colisão na camada das portas.
	_trap_lid = Node3D.new()
	add_child(_trap_lid)
	_trap_lid.position = Vector3(hc.x, 0.04, h.position.y)
	var wood := Color(0.42, 0.3, 0.2)
	for i in 4:
		box(Vector3(-h.size.x / 2.0 + 0.125 + i * 0.25, 0.0, h.size.y / 2.0), Vector3(0.24, 0.04, h.size.y), "madeira", false, 1, wood, _trap_lid)
	for zz in [0.15, h.size.y - 0.15]:
		box(Vector3(0, -0.035, zz), Vector3(h.size.x - 0.06, 0.03, 0.08), "madeira", false, 1, wood.darkened(0.3), _trap_lid)
	torus(_trap_lid, Vector3(0, 0.025, h.size.y - 0.12), 0.03, 0.045, "metal", Color(0.3, 0.3, 0.3))
	# Ferrolho por baixo.
	box(Vector3(h.size.x / 2.0 - 0.2, -0.06, h.size.y / 2.0), Vector3(0.25, 0.03, 0.04), "metal", false, 1, Color(0.35, 0.33, 0.3), _trap_lid)
	_trap_col = _solid(_trap_lid, Vector3(0, -0.01, h.size.y / 2.0), Vector3(h.size.x, 0.06, h.size.y))
	(_trap_col.get_parent() as StaticBody3D).collision_layer = Door.LAYER
	# Tapete por cima (desliza para o lado quando se puxa ou quando a tampa abre por baixo).
	_rug = Node3D.new()
	add_child(_rug)
	_rug.position = Vector3(hc.x, 0.068, hc.y)
	box(Vector3.ZERO, Vector3(1.7, 0.012, 1.3), "pano", false, 1, Color(0.42, 0.16, 0.1), _rug)
	decal(Vector3(0, 0.008, 0), Vector2(1.6, 1.2), "tapete", Vector3.UP, 0.0, Color(0.68, 0.64, 0.6), _rug)
	_rug_it = Interactable.create(self, Vector3(hc.x, 0.15, hc.y), Vector3(1.6, 0.2, 1.2), "Tapete")
	_rug_it.prompt_func = func() -> String: return "Puxar o tapete"
	_rug_it.used.connect(func(_p): _move_rug())
	_lid_it = Interactable.create(self, Vector3(hc.x, 0.15, hc.y), Vector3(h.size.x, 0.2, h.size.y), "Alçapão")
	_lid_it.prompt_func = func() -> String: return "Puxar a argola"
	_lid_it.used.connect(func(_p):
		Sfx.play_at("porta_trancada", _trap_lid.global_position, -4.0, 14.0)
		Game.emit_noise(_trap_lid.global_position, 6.0)
		Game.say("Não abre. Está preso por baixo."))
	_lid_it.process_mode = Node.PROCESS_MODE_DISABLED
	_lid_it.visible = false
	# Por baixo: subir (e destrancar na primeira vez).
	var up := Interactable.create(self, Vector3(lx - 0.15, BF + 1.2, hc.y), Vector3(0.5, 1.8, 0.9), "Escada")
	up.prompt_func = func() -> String: return "Subir pela escada" if trap_open else "Subir e abrir o alçapão"
	up.used.connect(func(pl): _trap_climb(pl as Player, true))


func _set_it_enabled(it: Interactable, on: bool) -> void:
	it.visible = on
	it.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
	for c in it.get_children():
		if c is CollisionShape3D:
			(c as CollisionShape3D).set_deferred("disabled", not on)


func _move_rug() -> void:
	if rug_moved:
		return
	rug_moved = true
	_rug_it.queue_free()
	Sfx.play_at("pano", _rug.global_position, -4.0, 10.0)
	var tw := create_tween().set_trans(Tween.TRANS_SINE)
	tw.tween_property(_rug, "position", _rug.position + Vector3(-1.25, 0, 0.15), 0.6)
	tw.parallel().tween_property(_rug, "rotation:y", 0.35, 0.6)
	if not trap_open:
		_set_it_enabled(_lid_it, true)


## Abre a tampa (de baixo). `quiet` = refazendo o salvamento.
func open_trap(quiet := false) -> void:
	if trap_open:
		return
	trap_open = true
	_move_rug()
	_lid_it.queue_free()
	_trap_col.set_deferred("disabled", true)
	if not quiet:
		Sfx.play_at("ev_rangido", _trap_lid.global_position, -2.0, 18.0)
		Game.emit_noise(_trap_lid.global_position, 10.0)
	create_tween().set_trans(Tween.TRANS_SINE).tween_property(_trap_lid, "rotation:x", -1.5, 0.0 if quiet else 0.7)
	var hc := TRAP_HOLE.get_center()
	var down := Interactable.create(self, Vector3(hc.x, 0.2, hc.y), Vector3(TRAP_HOLE.size.x, 0.4, TRAP_HOLE.size.y), "Alçapão")
	down.prompt_func = func() -> String: return "Descer pela escada"
	down.used.connect(func(pl): _trap_climb(pl as Player, false))


## Sobe/desce a escada do alçapão (cena curta, física parada, como a da lavanderia).
func _trap_climb(p: Player, going_up: bool) -> void:
	if not p.input_enabled:
		return
	var hc := TRAP_HOLE.get_center()
	p.input_enabled = false
	p.set_physics_process(false)
	var top := Vector3(hc.x, 0.08, hc.y)
	var under := Vector3(hc.x, -1.55, hc.y)   # cabeça logo abaixo da tampa
	var bottom := Vector3(hc.x - 0.1, BF + 0.05, hc.y)
	var tw := create_tween().set_trans(Tween.TRANS_SINE)
	if going_up:
		tw.tween_property(p, "global_position", bottom, 0.3)
		for k in 3:
			tw.tween_callback(func(): Sfx.play("metal", -24.0, 0.3))
			tw.tween_property(p, "global_position", bottom.lerp(under, (k + 1) / 3.0), 0.45)
		if not trap_open:
			tw.tween_interval(0.3)
			tw.tween_callback(func(): Sfx.play("clique", -6.0))   # ferrolho
			tw.tween_interval(0.5)
			tw.tween_callback(open_trap)
			tw.tween_interval(0.6)
		tw.tween_property(p, "global_position", top, 0.6)
		tw.tween_property(p, "global_position", top + Vector3(0, 0, 1.0), 0.35)
	else:
		tw.tween_property(p, "global_position", top, 0.3)
		for k in 4:
			tw.tween_callback(func(): Sfx.play("metal", -24.0, 0.3))
			tw.tween_property(p, "global_position", top.lerp(bottom, (k + 1) / 4.0), 0.45)
	await tw.finished
	p.velocity = Vector3.ZERO
	p.set_physics_process(true)
	p.input_enabled = true


# --- rádio velho (paiol) ------------------------------------------------------------------
# Falta uma válvula (está na passagem secreta). Com ela: liga, esquenta, e cada uso gira o
# dial para a próxima estação. Fora da estação: estática baixa. Na estação do calendário:
# uma valsa de sanfona ALTA por ~40 s, que chama o Corpo-Seco até o paiol (longe da casa).
# Se ele chega no rádio enquanto toca, derruba o botão e o rádio cala. Dá para usar de novo.

func _radio_build() -> void:
	_radio = _node(RADIO_AT, PI)
	var wood := Color(0.4, 0.24, 0.12)
	var n := _radio
	# Gabinete de capelinha: caixa com topo arredondado (cilindro deitado) e pés.
	box(Vector3(0, 0.17, 0), Vector3(0.44, 0.3, 0.24), "madeira", false, 1, wood, n)
	cyl(n, Vector3(0, 0.32, 0), 0.22, 0.22, 0.24, "madeira", wood, 14).rotation.x = PI / 2.0
	for sx in [-1.0, 1.0]:
		box(Vector3(sx * 0.18, 0.01, 0), Vector3(0.05, 0.02, 0.2), "madeira", false, 1, wood.darkened(0.4), n)
	# Pano do alto-falante (frente, em cima), mostrador e botões.
	box(Vector3(0, 0.33, 0.122), Vector3(0.3, 0.2, 0.006), "pano", false, 1, Color(0.55, 0.45, 0.3), n)
	for k in 5:
		box(Vector3(-0.12 + k * 0.06, 0.33, 0.127), Vector3(0.012, 0.21, 0.006), "madeira", false, 1, wood.darkened(0.2), n)
	box(Vector3(0, 0.12, 0.122), Vector3(0.24, 0.06, 0.006), "liso", false, 1, Color(0.85, 0.75, 0.5), n)  # mostrador
	_dial_needle = Node3D.new()
	n.add_child(_dial_needle)
	_dial_needle.position = Vector3(0, 0.12, 0.127)
	box(Vector3(0, 0, 0), Vector3(0.004, 0.05, 0.003), "liso", false, 1, Color(0.6, 0.05, 0.03), _dial_needle)
	for sx in [-1.0, 1.0]:
		cyl(n, Vector3(sx * 0.16, 0.08, 0.13), 0.025, 0.025, 0.03, "madeira", wood.darkened(0.5), 10).rotation.x = PI / 2.0
	# Tampa de trás solta, encostada na bancada, e as válvulas (uma faltando) à vista atrás.
	var back := box(Vector3(0.36, 0.17, -0.02), Vector3(0.012, 0.3, 0.22), "madeira", false, 1, wood.darkened(0.2), n)
	back.rotation.z = 0.25
	for k in 4:
		if k == 2:
			cyl(n, Vector3(-0.12 + k * 0.08, 0.05, -0.08), 0.022, 0.022, 0.02, "liso", Color(0.1, 0.08, 0.06), 8)  # soquete vazio
			continue
		cyl(n, Vector3(-0.12 + k * 0.08, 0.1, -0.08), 0.018, 0.018, 0.1, "liso", Color(0.35, 0.4, 0.38), 8)
	_radio_valve_n = Node3D.new()
	n.add_child(_radio_valve_n)
	cyl(_radio_valve_n, Vector3(0.04, 0.1, -0.08), 0.018, 0.018, 0.1, "liso", Color(0.35, 0.4, 0.38), 8)
	_radio_valve_n.visible = false
	_radio_glow = OmniLight3D.new()
	_radio_glow.position = Vector3(0, 0.12, 0.2)
	_radio_glow.light_color = Color(1.0, 0.7, 0.35)
	_radio_glow.light_energy = 0.0
	_radio_glow.omni_range = 1.2
	n.add_child(_radio_glow)
	_radio_snd = AudioStreamPlayer3D.new()
	_radio_snd.position = Vector3(0, 0.3, 0.1)
	_radio_snd.max_distance = 70.0
	_radio_snd.unit_size = 10.0
	_radio_snd.bus = "Efeitos"
	n.add_child(_radio_snd)
	_radio_snd.finished.connect(_radio_finished)
	_show_dial()
	var it := Interactable.create(self, RADIO_AT + Vector3(0, 0.25, -0.25), Vector3(0.6, 0.5, 0.4), "Rádio")
	it.prompt_func = func() -> String:
		if not radio_valve:
			return "Encaixar a válvula" if Game.holding("valvula") else "Rádio velho"
		if not radio_on:
			return "Ligar o rádio"
		return "Girar o dial (%d kHz)" % STATIONS[radio_idx]
	it.used.connect(_radio_use)


func _show_dial() -> void:
	_dial_needle.position.x = lerpf(-0.105, 0.105, float(radio_idx) / (STATIONS.size() - 1))


## Encaixa a válvula (também usado ao continuar um salvamento).
func put_valve() -> void:
	radio_valve = true
	_radio_valve_n.visible = true


func _radio_use(pl) -> void:
	if not radio_valve and Game.holding("valvula"):
		Game.take_item("valvula")
		put_valve()
		Sfx.play_at("clique", RADIO_AT, -6.0, 6.0)
		return
	if not radio_valve:
		Sfx.play_at("clique", RADIO_AT, -6.0, 6.0)
		if not Game.restoring:
			(pl as Player).zoom_to(RADIO_AT + Vector3(0, 0.15, 0), 34.0, 0.3)
			Game.say("Não liga. Falta uma das válvulas atrás.")
			get_tree().create_timer(1.2).timeout.connect((pl as Player).zoom_reset)
		return
	if not radio_on:
		radio_on = true
		_radio_token += 1
		var tok := _radio_token
		_play_radio("radio_liga_0", -4.0)
		create_tween().tween_property(_radio_glow, "light_energy", 0.6, 2.0)
		await get_tree().create_timer(2.4).timeout
		if tok == _radio_token and radio_on:
			_tune()
		return
	radio_idx = (radio_idx + 1) % STATIONS.size()
	_show_dial()
	Sfx.play_at("clique", RADIO_AT, -10.0, 6.0)
	_tune()


func _tune() -> void:
	radio_playing = radio_idx == station
	if radio_playing:
		_play_radio("radio_musica_0", 6.0)
		_radio_call_t = 0.0
	else:
		_play_radio("radio_chiado_0", -8.0)
		Game.emit_noise(RADIO_AT, 8.0)


func _play_radio(snd: String, db: float) -> void:
	_radio_snd.stream = Sfx.streams.get(snd)
	_radio_snd.volume_db = db
	if not Game.restoring and _radio_snd.stream != null:
		_radio_snd.play()
		Sfx.played.emit(snd, RADIO_AT, 70.0)


func _radio_finished() -> void:
	if not radio_on:
		return
	if radio_playing:
		# A valsa acabou: a estação sai do ar e o rádio fica só na estática até alguém girar.
		radio_playing = false
		_play_radio("radio_chiado_0", -8.0)
	elif _radio_snd.stream == Sfx.streams.get("radio_chiado_0"):
		_radio_snd.play()


func radio_off(knocked := false) -> void:
	radio_on = false
	radio_playing = false
	_radio_token += 1
	_radio_snd.stop()
	create_tween().tween_property(_radio_glow, "light_energy", 0.0, 0.4)
	if knocked:
		Sfx.play_at("baque", RADIO_AT, 0.0, 20.0)


func _process(delta: float) -> void:
	if not radio_playing:
		return
	_radio_call_t -= delta
	if _radio_call_t <= 0.0:
		_radio_call_t = RADIO_EVERY
		Game.emit_noise(RADIO_AT, RADIO_NOISE)
		for e in get_tree().get_nodes_in_group("corpo_seco"):
			var cs := e as CorpoSeco
			if cs.state != CorpoSeco.S.CHASE:
				cs.investigate(RADIO_AT, false)
	for e in get_tree().get_nodes_in_group("corpo_seco"):
		if (e as Node3D).global_position.distance_to(RADIO_AT) < 2.2:
			radio_off(true)


# --- calendário da cozinha (dá a estação) --------------------------------------------------

func _calendar() -> void:
	var n := _node(CALENDAR_AT, PI)
	box(Vector3(0, 0, 0), Vector3(0.32, 0.45, 0.01), "liso", false, 1, Color(0.85, 0.82, 0.72), n)
	box(Vector3(0, 0.15, 0.006), Vector3(0.3, 0.12, 0.003), "liso", false, 1, Color(0.55, 0.12, 0.1), n)  # gravura
	for r in 5:
		for c in 7:
			box(Vector3(-0.12 + c * 0.04, 0.05 - r * 0.045, 0.006), Vector3(0.012, 0.012, 0.002), "liso", false, 1, Color(0.2, 0.2, 0.25), n)
	# Um domingo circulado de vermelho.
	torus(n, Vector3(-0.12, 0.05 - 2 * 0.045, 0.008), 0.016, 0.022, "liso", Color(0.6, 0.05, 0.03)).rotation.x = PI / 2.0
	cyl(n, Vector3(0, 0.235, 0.0), 0.006, 0.006, 0.02, "metal", Color(0.4, 0.4, 0.4), 6).rotation.x = PI / 2.0  # prego
	var text := "CALENDÁRIO DO EMPÓRIO SÃO BENTO\n\nNos domingos tem um quadradinho circulado a lápis vermelho, e escrito do lado, com letra de velha:\n\n\"Missa do padre Anselmo no rádio. %d.\"" % STATIONS[station]
	var it := Interactable.create(self, CALENDAR_AT + Vector3(0, 0, -0.08), Vector3(0.4, 0.5, 0.16), "Calendário")
	it.prompt_func = func() -> String: return "Olhar o calendário"
	it.used.connect(func(_p): Game.note_opened.emit(text))
