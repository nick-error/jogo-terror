class_name UiTheme
## Visual comum da interface: fontes, cores, tema dos menus e pequenos ajudantes.
## Fontes livres (licenças em assets/fonts, creditadas no menu Créditos).

const TITLE := preload("res://assets/fonts/RubikDistressed-Regular.ttf")  ## título, "NOITE N": letra rachada
const TYPE := preload("res://assets/fonts/SpecialElite-Regular.ttf")      ## menus, história: máquina de escrever
const VCR := preload("res://assets/fonts/VT323-Regular.ttf")              ## REC, relógio, monitor cardíaco
const HAND := preload("res://assets/fonts/Caveat.ttf")                    ## cartas à mão

const BLOOD := Color(0.72, 0.07, 0.05)
const BONE := Color(0.88, 0.84, 0.76)
const DIM := Color(0.6, 0.56, 0.5)


static func make() -> Theme:
	var t := Theme.new()
	t.default_font_size = 18
	var flat := _box(Color(0, 0, 0, 0))
	var hover := _box(Color(0.25, 0.02, 0.02, 0.8))
	# Foco do teclado: barra vermelha à esquerda (dá para usar o menu sem mouse).
	var focus := _box(Color(0.4, 0.04, 0.03, 0.35))
	focus.border_width_left = 3
	focus.border_color = Color(0.85, 0.15, 0.1)
	for cls in ["Button", "CheckBox", "OptionButton"]:
		t.set_font("font", cls, TYPE)
		t.set_stylebox("normal", cls, flat)
		t.set_stylebox("hover", cls, hover)
		t.set_stylebox("pressed", cls, hover)
		t.set_stylebox("disabled", cls, flat)
		t.set_stylebox("focus", cls, focus)
		t.set_color("font_color", cls, Color(0.8, 0.78, 0.7))
		t.set_color("font_hover_color", cls, Color(1, 0.35, 0.3))
		t.set_color("font_focus_color", cls, Color(1, 0.9, 0.82))
		t.set_color("font_pressed_color", cls, Color(1, 0.92, 0.86))
		t.set_color("font_hover_pressed_color", cls, Color(1, 0.92, 0.86))
	var panel := _box(Color(0.025, 0.02, 0.02, 0.94))
	panel.border_color = Color(0.32, 0.05, 0.04)
	panel.set_border_width_all(2)
	panel.set_content_margin_all(22)
	t.set_stylebox("panel", "PanelContainer", panel)
	t.set_stylebox("panel", "Panel", panel)
	t.set_color("font_color", "Label", Color(0.85, 0.82, 0.75))
	t.set_color("font_outline_color", "Label", Color(0, 0, 0))
	t.set_constant("outline_size", "Label", 4)
	# Barra deslizante: trilho fino, parte cheia vermelha.
	var track := _box(Color(0.2, 0.17, 0.15), 0)
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	var fill := _box(Color(0.6, 0.08, 0.06), 0)
	fill.content_margin_top = 3
	fill.content_margin_bottom = 3
	t.set_stylebox("slider", "HSlider", track)
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", fill)
	var foc2 := _box(Color(0, 0, 0, 0), 0)
	foc2.set_border_width_all(1)
	foc2.border_color = Color(0.85, 0.15, 0.1)
	foc2.set_expand_margin_all(4)
	t.set_stylebox("focus", "HSlider", foc2)
	var line := StyleBoxLine.new()
	line.color = Color(0.32, 0.05, 0.04)
	t.set_stylebox("separator", "HSeparator", line)
	return t


static func _box(c: Color, margin := 8) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.content_margin_left = margin
	s.content_margin_right = margin
	s.content_margin_top = margin / 2.0
	s.content_margin_bottom = margin / 2.0
	return s


static func label(text: String, size := 18, color := BONE, font: Font = null) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if font:
		l.add_theme_font_override("font", font)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func button(text: String, action: Callable, size := 18) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_size_override("font_size", size)
	b.pressed.connect(func():
		Sfx.play("clique", -16.0, 0.05)
		action.call())
	return b


## Põe o foco no primeiro botão visível (navegação por setas/Enter).
static func focus_first(root: Node) -> void:
	for n in root.find_children("*", "Button", true, false):
		if (n as Button).is_visible_in_tree() and not (n as Button).disabled:
			(n as Button).grab_focus()
			return
