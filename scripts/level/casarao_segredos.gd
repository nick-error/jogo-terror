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

const F2 := Casarao.F2
## Em cima do criado-mudo do pregado (Casarao._furnish_upper: _dresser em (8, -25), h 0,6).
const BOX_AT := Vector3(8.0, F2 + 0.6, -25.02)
const GUEST_BOOK_AT := Vector3(-17.25, 0.06 + 0.9, -16.42)  ## cômoda do quarto de hóspedes
const LIB_BOOK_AT := Vector3(-18.95, 0.06 + 0.78, -24.55)   ## mesa de leitura da biblioteca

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
