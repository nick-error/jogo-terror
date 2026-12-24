class_name OptionsMenu
extends Control
## Opções em abas (Vídeo, Som, Controles, Legendas e conforto). Fica à direita da tela para
## o jogador ver o efeito de cada ajuste no jogo na mesma hora. Tudo vale na hora e é salvo.

signal closed

const TABS := ["Vídeo", "Som", "Controles", "Legendas"]

var _tab := 0
var _body: VBoxContainer
var _tab_btns: Array[Button] = []
var _hint: Label
var _listening := ""       ## ação esperando a tecla nova ("" = nenhuma)
var _listen_btn: Button


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func _ready() -> void:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(610, 672)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.offset_left -= 24
	panel.offset_right -= 24
	add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 9)
	panel.add_child(v)
	v.add_child(UiTheme.label("OPÇÕES", 34, UiTheme.BLOOD, UiTheme.TITLE))
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	v.add_child(tabs)
	var group := ButtonGroup.new()
	for i in TABS.size():
		var b := UiTheme.button(TABS[i], _show_tab.bind(i))
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.toggle_mode = true
		b.button_group = group
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_stylebox_override("pressed", _marked())
		b.add_theme_stylebox_override("hover_pressed", _marked())
		tabs.add_child(b)
		_tab_btns.append(b)
	v.add_child(HSeparator.new())
	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", 9)
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_body)
	_hint = UiTheme.label("", 15, UiTheme.DIM)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.custom_minimum_size = Vector2(560, 44)
	_hint.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	v.add_child(_hint)
	v.add_child(HSeparator.new())
	var foot := HBoxContainer.new()
	v.add_child(foot)
	foot.add_child(UiTheme.button("Voltar", close))
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(gap)
	foot.add_child(UiTheme.button("Restaurar padrões", func():
		Game.reset_settings()
		_show_tab(_tab)))


func open(tab := 0) -> void:
	visible = true
	_show_tab(tab)
	_tab_btns[tab].grab_focus()


func close() -> void:
	_listening = ""
	visible = false
	closed.emit()


func _show_tab(i: int) -> void:
	_tab = i
	_listening = ""
	for k in _tab_btns.size():
		_tab_btns[k].set_pressed_no_signal(k == i)
	_hint.text = ""
	for c in _body.get_children():
		_body.remove_child(c)
		c.queue_free()
	match i:
		0: _video()
		1: _sound()
		2: _controls()
		3: _subtitles()


func _video() -> void:
	_choice("Filtro", "video_mode", ["vhs", "16mm", "ps1", "nenhum"], ["VHS", "16mm", "PS1", "Nenhum"],
		"VHS: fita gravada. 16mm: filme antigo. PS1: console de 1995. Nenhum: imagem limpa.")
	_toggle("TV de tubo", "crt", "Curvatura, linhas e cor vazando de uma TV antiga, por cima do filtro.")
	_choice("Proporção", "aspect", ["4:3", "16:9"], ["4:3", "Tela toda"], "4:3 deixa barras pretas dos lados, como TV antiga.")
	_slider("Brilho", "brightness", 0.6, 1.4, 0.05, "Mesmo no máximo a casa continua escura: a lanterna faz falta.",
		func(v): return "%d%%" % roundi(v * 100))
	_slider("Campo de visão", "fov", 60.0, 90.0, 1.0, "Quanto cabe na tela. Valores maiores ajudam quem fica enjoado.",
		func(v): return "%d°" % int(v))
	_body.add_child(HSeparator.new())
	_choice("Janela", "fullscreen", [true, false], ["Tela cheia", "Janela"], "F11 troca a qualquer momento.")
	_toggle("Sincronia vertical", "vsync", "Evita que a imagem rasgue ao girar a câmera.")
	_choice("Limite de FPS", "fps_cap", [30, 60, 120, 0], ["30", "60", "120", "Sem"], "Limitar gasta menos bateria e esquenta menos.")


func _sound() -> void:
	var pct := func(v): return "%d%%" % roundi(v * 100)
	_slider("Volume geral", "volume", 0.0, 1.0, 0.05, "", pct)
	_slider("Música", "music", 0.0, 1.0, 0.05, "Só a música. Os barulhos da casa e dele não mudam.", pct)
	var tip := UiTheme.label("Jogue de fone: dá para saber de que lado ele vem.", 16, UiTheme.DIM, UiTheme.TYPE)
	_body.add_child(tip)


func _controls() -> void:
	_slider("Sensibilidade", "sensitivity", 0.0004, 0.006, 0.0002, "", func(v): return "%.1f" % (v * 1000.0))
	_toggle("Inverter mouse", "invert_y", "Mouse para cima olha para baixo.")
	_choice("Agachar", "crouch_toggle", [false, true], ["Segurar", "Alternar"], "Alternar: um toque agacha, outro levanta.")
	_choice("Correr", "run_toggle", [false, true], ["Segurar", "Alternar"], "Alternar: um toque começa a correr; para quando você para.")
	_body.add_child(HSeparator.new())
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 5)
	_body.add_child(grid)
	for r in Game.REBINDABLE:
		var row := HBoxContainer.new()
		row.custom_minimum_size.x = 272
		var l := UiTheme.label(str(r[1]).get_slice(" (", 0), 16, UiTheme.BONE, UiTheme.TYPE)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.clip_text = true
		row.add_child(l)
		var b := Button.new()
		b.text = Game.key_text(r[0])
		b.custom_minimum_size.x = 96
		b.add_theme_font_size_override("font_size", 15)
		var action: String = r[0]
		b.pressed.connect(func(): _listen(action, b))
		_tip(b, "%s: clique e aperte a tecla nova. Se ela já tiver outra função, as duas trocam." % r[1])
		row.add_child(b)
		grid.add_child(row)


func _subtitles() -> void:
	_choice("Tamanho", "sub_size", ["p", "m", "g"], ["Pequena", "Média", "Grande"], "Vale para falas, avisos e legendas de sons.")
	_choice("Fundo", "sub_bg", ["nenhum", "tarja", "solido"], ["Nenhum", "Tarja", "Sólido"], "")
	_toggle("Legendas de sons", "captions", "Escreve os barulhos importantes e de que lado vieram. Só aparece o que daria para ouvir.")
	_body.add_child(HSeparator.new())
	_toggle("Reduzir clarões", "reduce_flash", "Enfraquece as falhas de sinal e os clarões vermelhos. Para quem tem sensibilidade à luz.")
	_toggle("Pausar fora do jogo", "focus_pause", "Pausa sozinho quando você troca de janela.")


# --- peças ------------------------------------------------------------------------------

static func _marked() -> StyleBoxFlat:
	return UiTheme._box(Color(0.45, 0.04, 0.03, 0.9))


func _row(text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = 32
	var l := UiTheme.label(text, 18, UiTheme.BONE, UiTheme.TYPE)
	l.custom_minimum_size.x = 205
	row.add_child(l)
	_body.add_child(row)
	return row


## A explicação aparece embaixo quando o mouse ou o foco está no controle.
func _tip(c: Control, text: String) -> void:
	c.mouse_entered.connect(func(): _hint.text = text)
	c.focus_entered.connect(func(): _hint.text = text)


func _choice(text: String, key: String, values: Array, labels: Array, tip: String) -> void:
	var row := _row(text)
	var group := ButtonGroup.new()
	for i in values.size():
		var val = values[i]
		var b := UiTheme.button(labels[i], func(): Game.set_setting(key, val), 16)
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.toggle_mode = true
		b.button_group = group
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_stylebox_override("pressed", _marked())
		b.add_theme_stylebox_override("hover_pressed", _marked())
		b.button_pressed = Game.settings[key] == val
		_tip(b, tip)
		row.add_child(b)


func _toggle(text: String, key: String, tip: String) -> void:
	_choice(text, key, [false, true], ["Desligado", "Ligado"], tip)


func _slider(text: String, key: String, lo: float, hi: float, step: float, tip: String, fmt: Callable) -> void:
	var row := _row(text)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = Game.settings[key]
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(s)
	var val := UiTheme.label(fmt.call(s.value), 17, UiTheme.DIM, UiTheme.TYPE)
	val.custom_minimum_size.x = 62
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(val)
	s.value_changed.connect(func(v: float):
		val.text = fmt.call(v)
		Game.set_setting(key, v))
	_tip(s, tip)


# --- trocar tecla -------------------------------------------------------------------------

func _listen(action: String, b: Button) -> void:
	if _listening != "":
		return
	_listening = action
	_listen_btn = b
	b.text = "..."
	_hint.text = "Aperte a tecla ou o botão do mouse. ESC cancela."


func _input(ev: InputEvent) -> void:
	if _listening == "" or not visible:
		return
	if not (ev is InputEventKey or ev is InputEventMouseButton):
		return
	get_viewport().set_input_as_handled()
	if not ev.is_pressed() or ev.is_echo():
		return
	var action := _listening
	var esc: bool = ev is InputEventKey and (ev as InputEventKey).physical_keycode == KEY_ESCAPE
	if ev is InputEventMouseButton and (ev as InputEventMouseButton).button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		return
	if not esc and not Game.rebind(action, ev):
		_hint.text = "Essa tecla já tem uma função fixa. Escolha outra."
		return
	_show_tab(2)  # redesenha: outra ação pode ter trocado junto


## ESC: cancela a troca de tecla ou fecha. Devolve true se usou a tecla.
func back() -> bool:
	if not visible:
		return false
	close()
	return true
