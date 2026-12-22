extends Node
## Estado global da partida, mapa de teclas, barulho e configurações.
## Autoload "Game".

signal noise_emitted(pos: Vector3, radius: float)
signal message(text: String)
signal notice(text: String)   ## aviso curto de sistema (pegou item, mãos cheias): não é fala
signal inventory_changed
signal ammo_spent  ## atirou: o sítio confere se ainda sobra bala para o cadeado
signal note_opened(text: String)  ## bilhete do sobrevivente: o main mostra a folha
signal player_caught
signal player_hit(from: Vector3)  ## levou um golpe mas continua de pé
signal settings_changed
signal binds_changed

const MAX_CAPTURES := 5 ## a 5ª captura é game over
const MAX_HP := 4        ## o Corpo-Seco precisa acertar 4 vezes por noite para derrubar (rodada 13)
const MAX_CARRY := 3     ## itens nas mãos (equipamento não conta)
## Equipamento: não ocupa espaço nem pode ser largado.
const EQUIP := ["lanterna", "camera", "revolver"]
const SETTINGS_PATH := "user://settings.cfg"
const PROGRESS_PATH := "user://progresso.cfg"
## Teclas de desenvolvimento (F9 congela o Corpo-Seco). Trocar para false na versão da Steam.
const DEV_KEYS := true

const ITEM_NAMES := {
	"chave_caminhonete": "Chave da caminhonete",
	"galao": "Galão de gasolina",
	"alicate": "Alicate de corte",
	"revolver": "Revólver velho",
	"grampo": "Grampo de cabelo",
	"pe_de_cabra": "Pé de cabra",
	"corda": "Corda",
	"chave_ferrugem": "Chave enferrujada",
	"chave_fenda": "Chave de fenda pequena",
	"chave_porta": "Chave da porta da frente",
	"arame": "Cabide de arame",
	"linha": "Carretel de linha",
	"tesoura": "Tesoura",
	"chave_pequena": "Chave pequena",
	"chave_armario": "Chave do armário",
	"carne": "Pedaço de carne",
	"bandagem": "Bandagem",
	"fusivel": "Fusível",
	"valvula": "Válvula de rádio",
	"lanterna": "Lanterna",
	"camera": "Câmera",
}

var captures := 0
var ammo := 0
var aggression := 0 ## sobe a cada captura e a cada tiro levado
var items := {}
## Item na mão (teclas 1-3). Só o item que está na mão pode ser usado em alguma coisa:
## nada de "Usar tesoura" aparecer só porque ela está no inventário (pedido do Nick).
var held := ""
signal held_changed
var hp := MAX_HP
## Até quando (msec) a música de perseguição toca forçada (o cachorro latindo).
var alarm_until_ms := 0
var gate_open := false
var house_open := false  ## alguma saída do casarão foi aberta (o Corpo-Seco pode sair)
## Caio pegou a câmera no carro: a partir daí o modo VHS mostra "REC".
var recording := false
var gear_lost := false  ## acordou no porão sem lanterna/câmera (ficam em cima do barril)
## Semente da partida: a casa inteira sai dela. É o que o salvamento guarda.
var run_seed := 0
## O SaveGame está refazendo os puzzles de uma partida salva: sem som, fala nem barulho.
var restoring := false

## Modelo dos menus da Puppet Combo: um modo de mídia + CRT + proporção de tela.
var settings := {
	"video_mode": "vhs",  # vhs | 16mm | ps1 | nenhum
	"crt": false,
	"aspect": "16:9",     # 16:9 | 4:3
	"sensitivity": 0.0022,
	"brightness": 1.0,
	"volume": 0.8,
	"music": 0.7,
	# Tela
	"fullscreen": true,
	"vsync": true,
	"fps_cap": 0,         # 0 = sem limite
	"fov": 70.0,
	# Controles
	"invert_y": false,
	"crouch_toggle": false,
	"run_toggle": false,
	# Legendas e conforto
	"sub_size": "m",      # p | m | g
	"sub_bg": "tarja",    # nenhum | tarja | solido
	"captions": false,    # legendas de sons: [Passos pesados] >
	"reduce_flash": false,
	"focus_pause": true,
	"binds": {},          # ação → código (só o que o jogador trocou)
}
var defaults := settings.duplicate(true)

## Progresso guardado entre partidas (não é um save da noite): libera "Pular a estrada" no
## menu e lembra que o aviso inicial já foi mostrado.
var progress := {"saw_warning": false, "reached_house": false, "escaped": false}

## Rodando por linha de comando (testes e prints): sem tela cheia, sem aviso inicial, e
## nada de gravar em cima das configurações de quem joga.
var dev_run := not OS.get_cmdline_user_args().is_empty()

## Cartas já lidas, na ordem em que foram achadas (dá para reler pelo TAB).
var letters: Array[String] = []
var play_time := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_inputs()
	_load_settings()
	_start_window()
	_apply_binds()
	note_opened.connect(func(t: String):
		if not t in letters:
			letters.append(t))


## A janela já nasce em tela cheia (project.godot). Trocar para tela cheia no _ready, com a
## janela ainda escondida, deixava o Windows (OpenGL) desenhando só 1280x720 no canto de
## baixo e o mouse deslocado. Aqui só se volta para janela, se for a opção salva.
func _start_window() -> void:
	if DisplayServer.get_name() == "headless" or settings.fullscreen:
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	var win := get_window()
	win.size = Vector2i(1280, 720)
	var scr := DisplayServer.screen_get_usable_rect(win.current_screen)
	win.position = scr.position + (scr.size - win.size) / 2


func new_run() -> void:
	captures = 0
	ammo = 0
	aggression = 0
	items.clear()
	held = ""
	hp = MAX_HP
	alarm_until_ms = 0
	gate_open = false
	house_open = false
	recording = false
	gear_lost = false
	letters.clear()
	play_time = 0.0
	run_seed = randi()
	inventory_changed.emit()


## Noite atual. A captura na estrada já conta como a 1ª, então noite = capturas.
func night() -> int:
	return maxi(captures, 1)


func emit_noise(pos: Vector3, radius: float) -> void:
	if radius > 0.0 and not restoring:
		noise_emitted.emit(pos, radius)


## Itens que ocupam as mãos, na ordem em que foram pegos.
func carried() -> Array:
	var out := []
	for k in items:
		if not k in EQUIP:
			out.append(k)
	return out


func can_carry(id: String) -> bool:
	return id in EQUIP or items.has(id) or carried().size() < MAX_CARRY


## Devolve false (e avisa) se as mãos estão cheias: quem chama não deve sumir com o item.
func give_item(id: String) -> bool:
	if items.has(id):
		# O inventário não empilha: sem isto o 2º (bandagem, carne) sumia do mapa à toa.
		message.emit("Já tenho: %s." % String(ITEM_NAMES.get(id, id)).to_lower())
		return false
	if not can_carry(id):
		notice.emit("Mãos cheias. Largue alguma coisa no inventário [%s]." % key_text("inventario"))
		return false
	items[id] = true
	if not restoring:
		notice.emit("Pegou: " + ITEM_NAMES.get(id, id))
	inventory_changed.emit()
	return true


func has_item(id: String) -> bool:
	return items.has(id)


func take_item(id: String) -> void:
	items.erase(id)
	if held == id:
		hold("")
	inventory_changed.emit()


## Põe o item na mão ("" = mãos vazias).
func hold(id: String) -> void:
	held = id if items.has(id) else ""
	held_changed.emit()


func holding(id: String) -> bool:
	return held == id and items.has(id)


func add_ammo(n: int) -> void:
	ammo += n
	notice.emit("Pegou %d bala%s" % [n, "s" if n > 1 else ""])
	inventory_changed.emit()


func say(text: String) -> void:
	if not restoring:
		message.emit(text)


# --- configurações -------------------------------------------------------------

func set_setting(key: String, value) -> void:
	settings[key] = value
	settings_changed.emit()
	_save_settings()


func reset_settings() -> void:
	settings = defaults.duplicate(true)
	_apply_binds()
	settings_changed.emit()
	_save_settings()


func set_progress(key: String) -> void:
	if progress[key]:
		return
	progress[key] = true
	if dev_run:
		return
	var cfg := ConfigFile.new()
	for k in progress:
		cfg.set_value("progresso", k, progress[k])
	cfg.save(PROGRESS_PATH)


func _save_settings() -> void:
	if dev_run:
		return
	var cfg := ConfigFile.new()
	for k in settings:
		cfg.set_value("video", k, settings[k])
	cfg.save(SETTINGS_PATH)


## Arquivo editado à mão ou de versão antiga: valor de tipo errado é ignorado.
func _load_settings() -> void:
	if dev_run:
		settings.fullscreen = false
		return
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		for k in settings:
			var v = cfg.get_value("video", k, settings[k])
			if typeof(v) == typeof(settings[k]):
				settings[k] = v
	if cfg.load(PROGRESS_PATH) == OK:
		for k in progress:
			progress[k] = bool(cfg.get_value("progresso", k, false))


# --- teclas ----------------------------------------------------------------------
# O mapa de teclas é criado por código para não depender de edição no editor.

func _setup_inputs() -> void:
	_key("frente", [KEY_W, KEY_UP])
	_key("tras", [KEY_S, KEY_DOWN])
	_key("esquerda", [KEY_A, KEY_LEFT])
	_key("direita", [KEY_D, KEY_RIGHT])
	_key("correr", [KEY_SHIFT])
	_key("agachar", [KEY_CTRL, KEY_C])
	_key("interagir", [KEY_E])
	_key("lanterna", [KEY_F])
	_key("arma", [KEY_Q])
	_key("inventario", [KEY_TAB])
	_key("largar", [KEY_G])
	_key("cartas", [KEY_L])
	_key("pausa", [KEY_ESCAPE])
	if not InputMap.has_action("atirar"):
		InputMap.add_action("atirar")
		var mb := InputEventMouseButton.new()
		mb.button_index = MOUSE_BUTTON_LEFT
		InputMap.action_add_event("atirar", mb)


func _key(action: String, keys: Array) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action)
	for k in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		InputMap.action_add_event(action, ev)


## Ações que o jogador pode trocar em Opções > Controles, na ordem da lista.
const REBINDABLE := [
	["frente", "Para frente"], ["tras", "Para trás"], ["esquerda", "Esquerda"], ["direita", "Direita"],
	["correr", "Correr"], ["agachar", "Agachar"], ["interagir", "Interagir"], ["lanterna", "Lanterna"],
	["atirar", "Usar / atirar"], ["arma", "Sacar o revólver"], ["inventario", "Inventário"],
	["largar", "Largar item (no inventário)"], ["cartas", "Cartas (no inventário)"],
]
## Teclas com função fixa: não podem ser usadas em outra ação.
const RESERVED := [KEY_ESCAPE, KEY_1, KEY_2, KEY_3, KEY_4, KEY_F9, KEY_F11, KEY_META]
var _default_events := {}  # ação → eventos originais


## Código guardado: tecla física positiva, botão do mouse negativo.
static func _event_code(ev: InputEvent) -> int:
	if ev is InputEventMouseButton:
		return -(ev as InputEventMouseButton).button_index
	return (ev as InputEventKey).physical_keycode


static func _code_event(code: int) -> InputEvent:
	if code < 0:
		var mb := InputEventMouseButton.new()
		mb.button_index = -code as MouseButton
		return mb
	var k := InputEventKey.new()
	k.physical_keycode = code as Key
	return k


## Refaz o InputMap: os padrões e, por cima, o que o jogador trocou. As teclas alternativas
## (setas, C) continuam valendo, menos quando viraram a tecla de outra ação.
func _apply_binds() -> void:
	if _default_events.is_empty():
		for r in REBINDABLE:
			_default_events[r[0]] = InputMap.action_get_events(r[0])
	var main_code := {}
	for r in REBINDABLE:
		var a: String = r[0]
		main_code[a] = int(settings.binds.get(a, _event_code(_default_events[a][0])))
	for a in main_code:
		InputMap.action_erase_events(a)
		InputMap.action_add_event(a, _code_event(main_code[a]))
		for i in range(1, _default_events[a].size()):
			var ev: InputEvent = _default_events[a][i]
			if not _event_code(ev) in main_code.values():
				InputMap.action_add_event(a, ev)
	binds_changed.emit()


## Troca a tecla de uma ação. Se ela já era de outra, as duas trocam entre si (nenhuma ação
## fica sem tecla). Devolve false se a tecla é reservada.
func rebind(action: String, ev: InputEvent) -> bool:
	var code := _event_code(ev)
	if code == 0 or code in RESERVED:
		return false
	var old := _event_code(InputMap.action_get_events(action)[0])
	var binds: Dictionary = settings.binds.duplicate()
	for r in REBINDABLE:
		if r[0] != action and _event_code(InputMap.action_get_events(r[0])[0]) == code:
			binds[r[0]] = old
	binds[action] = code
	settings.binds = binds
	_apply_binds()
	_save_settings()
	return true


## Nome da tecla principal de uma ação, no teclado do jogador (ex.: "E", "SHIFT").
func key_text(action: String) -> String:
	var evs := InputMap.action_get_events(action)
	if evs.is_empty():
		return "?"
	if evs[0] is InputEventMouseButton:
		var b: int = (evs[0] as InputEventMouseButton).button_index
		return {1: "CLIQUE", 2: "BOTÃO DIREITO", 3: "BOTÃO DO MEIO"}.get(b, "MOUSE %d" % b)
	var phys: Key = (evs[0] as InputEventKey).physical_keycode
	var code := DisplayServer.keyboard_get_keycode_from_physical(phys)
	if code == KEY_NONE:
		code = phys
	return {KEY_SPACE: "ESPAÇO", KEY_ENTER: "ENTER", KEY_UP: "SETA CIMA", KEY_DOWN: "SETA BAIXO",
		KEY_LEFT: "SETA ESQUERDA", KEY_RIGHT: "SETA DIREITA"}.get(code, OS.get_keycode_string(code).to_upper())


## Os textos do jogo são escritos com as teclas padrão ("[E] Sair"). Aqui elas viram as
## teclas que o jogador escolheu.
func fix_keys(text: String) -> String:
	if not "[" in text and not text.begins_with("W acelera"):
		return text
	return text.replace("[E]", "[%s]" % key_text("interagir")).replace("[F]", "[%s]" % key_text("lanterna")) \
		.replace("W acelera · S freia · A/D vira", "%s acelera · %s freia · %s/%s vira" % [
			key_text("frente"), key_text("tras"), key_text("esquerda"), key_text("direita")])


# --- aparência das legendas (Opções > Legendas) -----------------------------------------

func sub_font_size() -> int:
	return {"p": 20, "m": 24, "g": 32}.get(settings.sub_size, 24)


func sub_box() -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = Color(0, 0, 0, {"nenhum": 0.0, "tarja": 0.62, "solido": 0.95}.get(settings.sub_bg, 0.62))
	b.set_content_margin_all(8)
	b.content_margin_left = 16
	b.content_margin_right = 16
	b.set_corner_radius_all(3)
	return b
