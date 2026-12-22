extends Node
## Estado global da partida, mapa de teclas, barulho e configurações.
## Autoload "Game".

signal noise_emitted(pos: Vector3, radius: float)
signal message(text: String)
signal inventory_changed
signal ammo_spent  ## atirou: o sítio confere se ainda sobra bala para o cadeado
signal note_opened(text: String)  ## bilhete do sobrevivente: o main mostra a folha
signal player_caught
signal player_hit(from: Vector3)  ## levou um golpe mas continua de pé
signal settings_changed

const MAX_CAPTURES := 5 ## a 5ª captura é game over
const MAX_HP := 4        ## o Corpo-Seco precisa acertar 4 vezes por noite para derrubar (rodada 13)
const MAX_CARRY := 3     ## itens nas mãos (equipamento não conta)
## Equipamento: não ocupa espaço nem pode ser largado.
const EQUIP := ["lanterna", "camera", "revolver"]
const SETTINGS_PATH := "user://settings.cfg"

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
var rng := RandomNumberGenerator.new()

## Modelo dos menus da Puppet Combo: um modo de mídia + CRT + proporção de tela.
var settings := {
	"video_mode": "vhs",  # vhs | 16mm | ps1 | nenhum
	"crt": false,
	"aspect": "16:9",     # 16:9 | 4:3
	"sensitivity": 0.0022,
	"brightness": 1.0,
	"volume": 0.8,
	"music": 0.7,
}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_inputs()
	_load_settings()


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
	rng.randomize()
	inventory_changed.emit()


func emit_noise(pos: Vector3, radius: float) -> void:
	if radius > 0.0:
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
		message.emit("Não dá pra carregar mais nada. Largue alguma coisa (TAB).")
		return false
	items[id] = true
	message.emit("Pegou: " + ITEM_NAMES.get(id, id))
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
	message.emit("Pegou %d bala%s" % [n, "s" if n > 1 else ""])
	inventory_changed.emit()


func say(text: String) -> void:
	message.emit(text)


# --- configurações -------------------------------------------------------------

func set_setting(key: String, value) -> void:
	settings[key] = value
	settings_changed.emit()
	_save_settings()


func _save_settings() -> void:
	var cfg := ConfigFile.new()
	for k in settings:
		cfg.set_value("video", k, settings[k])
	cfg.save(SETTINGS_PATH)


func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return
	for k in settings:
		settings[k] = cfg.get_value("video", k, settings[k])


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
