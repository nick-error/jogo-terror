class_name CodeLock
extends Control
## Cofre de segredo com N rodas (0-9; N = tamanho do código, hoje 4). Tela com zoom: o mouse move um cursor; clicar na
## seta de cima/baixo de cada roda gira o número. Acertou todos, abre sozinho.
## Botão direito sai. Emite `opened` quando o código bate.

signal opened
signal cancelled

var player: Player
var code: Array = [0, 0, 0]
var digits: Array = [0, 0, 0]
var cursor := Vector2.ZERO
var _done := false
var _font: Font


static func open(at: Node, p: Player, the_code: Array) -> CodeLock:
	var layer := CanvasLayer.new()
	layer.layer = 16
	at.add_child(layer)
	p.tree_exiting.connect(layer.queue_free)  # saiu para o menu no meio: a tela vai junto
	var cl := CodeLock.new()
	cl.player = p
	cl.code = the_code
	cl.digits = []
	cl.digits.resize(the_code.size())
	cl.digits.fill(0)
	cl.set_anchors_preset(Control.PRESET_FULL_RECT)
	cl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(cl)
	p.input_enabled = false
	p.input_hook = cl._on_input
	return cl


func _ready() -> void:
	cursor = size / 2.0 + Vector2(0, size.y * 0.2)
	_font = get_theme_default_font()


## Retângulos das setas: [roda, +1/-1, Rect2].
func _arrows() -> Array:
	var out := []
	var c := size / 2.0
	for i in code.size():
		var x := c.x + (i - (code.size() - 1) / 2.0) * size.y * 0.16
		var w := size.y * 0.1
		out.append([i, 1, Rect2(x - w / 2.0, c.y - size.y * 0.2, w, size.y * 0.07)])
		out.append([i, -1, Rect2(x - w / 2.0, c.y + size.y * 0.13, w, size.y * 0.07)])
	return out


func _on_input(ev: InputEvent) -> void:
	if _done:
		return
	if ev is InputEventMouseButton and ev.pressed:
		var mb := ev as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			_finish(false)
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			for a in _arrows():
				if (a[2] as Rect2).grow(6).has_point(cursor):
					digits[a[0]] = posmod(digits[a[0]] + a[1], 10)
					Sfx.play("clique", -10.0, 0.2)
					_check()
			queue_redraw()
	elif ev is InputEventMouseMotion:
		var k := size.x / maxf(float(DisplayServer.window_get_size().x), 1.0)
		cursor = (cursor + (ev as InputEventMouseMotion).screen_relative * k).clamp(Vector2.ZERO, size)
		queue_redraw()


func _check() -> void:
	if digits == code:
		_done = true
		Sfx.play("porca", 0.0)
		get_tree().create_timer(0.6, false).timeout.connect(func() -> void: _finish(true))


func _finish(ok: bool) -> void:
	if player:
		player.input_hook = Callable()
		player.input_enabled = true
		player.zoom_reset()
	player = null
	if ok:
		opened.emit()
	else:
		cancelled.emit()
	get_parent().queue_free()


func _draw() -> void:
	var c := size / 2.0
	var h := size.y
	# Placa do cofre.
	draw_rect(Rect2(c - Vector2(h * 0.37, h * 0.26), Vector2(h * 0.74, h * 0.52)), Color(0.08, 0.08, 0.09, 0.92))
	draw_rect(Rect2(c - Vector2(h * 0.37, h * 0.26), Vector2(h * 0.74, h * 0.52)), Color(0.4, 0.38, 0.34), false, 3.0)
	for a in _arrows():
		var r: Rect2 = a[2]
		var hot := r.grow(6).has_point(cursor)
		var col := Color(0.9, 0.85, 0.7) if hot else Color(0.55, 0.52, 0.46)
		var tip := r.get_center() + Vector2(0, -r.size.y * 0.35 * a[1])
		var base_y: float = r.get_center().y + r.size.y * 0.35 * a[1]
		draw_colored_polygon(PackedVector2Array([tip, Vector2(r.position.x + 4, base_y), Vector2(r.end.x - 4, base_y)]), col)
	for i in code.size():
		var x := c.x + (i - (code.size() - 1) / 2.0) * h * 0.16
		draw_rect(Rect2(x - h * 0.055, c.y - h * 0.11, h * 0.11, h * 0.2), Color(0.75, 0.7, 0.6))
		var fs := int(h * 0.12)
		draw_string(_font, Vector2(x - h * 0.055, c.y + h * 0.05), str(digits[i]), HORIZONTAL_ALIGNMENT_CENTER, h * 0.11, fs,
			Color(0.1, 0.4, 0.15) if _done else Color(0.08, 0.06, 0.05))
	var fs2 := int(h * 0.035)
	draw_string_outline(_font, Vector2(0, h * 0.1), "Clique nas setas para girar os números", HORIZONTAL_ALIGNMENT_CENTER, size.x, fs2, 4, Color.BLACK)
	draw_string(_font, Vector2(0, h * 0.1), "Clique nas setas para girar os números", HORIZONTAL_ALIGNMENT_CENTER, size.x, fs2, Color(0.95, 0.92, 0.85))
	draw_string(_font, Vector2(0, h * 0.95), "botão direito: sair", HORIZONTAL_ALIGNMENT_CENTER, size.x, int(h * 0.028), Color(0.6, 0.6, 0.6))
	# Cursor.
	draw_circle(cursor, 5.0, Color(1, 1, 1, 0.9))
	draw_arc(cursor, 8.0, 0, TAU, 16, Color(0, 0, 0, 0.8), 2.0)
