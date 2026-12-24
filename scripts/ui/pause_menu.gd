class_name PauseMenu
extends Control
## Menu de pausa: poucas opções, e as que perdem a partida pedem confirmação.

signal resume_requested
signal options_requested
signal skip_requested
signal title_requested
signal quit_requested

var skip_btn: Button
var _main_box: VBoxContainer
var _confirm_box: VBoxContainer
var _confirm_text: Label
var _confirm_action: Callable


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false


func _ready() -> void:
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.6)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	_main_box = _column()
	_main_box.add_child(UiTheme.label("PAUSADO", 54, UiTheme.BLOOD, UiTheme.TITLE))
	_main_box.add_child(UiTheme.button("Continuar", func(): resume_requested.emit(), 26))
	_main_box.add_child(UiTheme.button("Opções", func(): options_requested.emit(), 26))
	skip_btn = UiTheme.button("Pular a estrada", func(): skip_requested.emit(), 26)
	_main_box.add_child(skip_btn)
	_main_box.add_child(UiTheme.button("Voltar ao menu", func():
		_ask("Voltar ao menu? " + _loss(), func(): title_requested.emit()), 26))
	_main_box.add_child(UiTheme.button("Sair do jogo", func():
		_ask("Sair do jogo? " + _loss(), func(): quit_requested.emit()), 26))
	_confirm_box = _column()
	_confirm_text = UiTheme.label("", 26, UiTheme.BONE, UiTheme.TYPE)
	_confirm_box.add_child(_confirm_text)
	_confirm_box.add_child(UiTheme.button("Não, continuar aqui", _unask, 26))
	_confirm_box.add_child(UiTheme.button("Sim", func(): _confirm_action.call(), 26))
	_unask()


func _column() -> VBoxContainer:
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	v.grow_vertical = Control.GROW_DIRECTION_BOTH
	v.offset_left += 80
	v.offset_right += 80
	v.add_theme_constant_override("separation", 10)
	add_child(v)
	return v


func open(can_skip: bool) -> void:
	skip_btn.visible = can_skip
	visible = true
	_unask()


func _ask(text: String, action: Callable) -> void:
	_confirm_text.text = text
	_confirm_action = action
	_main_box.visible = false
	_confirm_box.visible = true
	UiTheme.focus_first(_confirm_box)


## O que o jogador perde se sair agora.
func _loss() -> String:
	if skip_btn.visible:
		return "A viagem recomeça do início."
	var t := SaveGame.age()
	if t < 0:
		return "Esta partida ainda não foi salva."
	if t < 10:
		return "A partida está salva."
	if t < 60:
		return "Você volta para onde estava há menos de um minuto."
	return "Você volta para onde estava há %d min." % (t / 60)


func _unask() -> void:
	_main_box.visible = true
	_confirm_box.visible = false
	if visible:
		UiTheme.focus_first(_main_box)


## ESC na confirmação volta para o menu. Devolve true se usou a tecla.
func back() -> bool:
	if visible and _confirm_box.visible:
		_unask()
		return true
	return false
