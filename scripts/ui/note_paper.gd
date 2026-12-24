class_name NotePaper
extends PanelContainer
## Folha de caderno arrancada: pauta alinhada com as linhas do texto, margem vermelha,
## borda rasgada, dobras e manchas. Desenhada por código; `label` recebe o texto.

const PAPER := Color(0.79, 0.74, 0.61)

var label: Label
var _torn := PackedFloat32Array()


func _init() -> void:
	var pad := StyleBoxEmpty.new()
	pad.content_margin_left = 92
	pad.content_margin_right = 38
	pad.content_margin_top = 34
	pad.content_margin_bottom = 34
	add_theme_stylebox_override("panel", pad)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for i in 90:
		_torn.append(rng.randf_range(0.0, 7.0))
	label = UiTheme.label("", 23, Color(0.12, 0.11, 0.2), UiTheme.HAND)
	label.add_theme_constant_override("outline_size", 0)
	label.add_theme_constant_override("line_spacing", -3)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(690, 0)
	add_child(label)
	resized.connect(queue_redraw)


func _draw() -> void:
	# Borda de cima rasgada; as outras retas.
	var pts := PackedVector2Array()
	for i in _torn.size():
		pts.append(Vector2(size.x * i / (_torn.size() - 1.0), _torn[i]))
	pts.append(size)
	pts.append(Vector2(0, size.y))
	var sh := PackedVector2Array()
	for p in pts:
		sh.append(p + Vector2(7, 9))
	draw_colored_polygon(sh, Color(0, 0, 0, 0.45))
	draw_colored_polygon(pts, PAPER)
	# Pauta: uma linha por linha de texto.
	var lh := float(label.get_line_height()) + label.get_theme_constant("line_spacing")
	var y := label.position.y + lh * 0.86
	while y < size.y - 12.0:
		draw_line(Vector2(0, y), Vector2(size.x, y), Color(0.35, 0.42, 0.6, 0.28), 1.0)
		y += lh
	draw_line(Vector2(76, 8), Vector2(76, size.y), Color(0.7, 0.2, 0.18, 0.45), 1.5)
	# Furos do espiral, dobras e manchas velhas.
	for i in 3:
		draw_circle(Vector2(32, size.y * (0.18 + 0.32 * i)), 9.0, Color(0.05, 0.04, 0.03, 0.85))
	draw_line(Vector2(0, size.y * 0.5), Vector2(size.x, size.y * 0.5), Color(0.3, 0.24, 0.15, 0.25), 3.0)
	draw_line(Vector2(0, size.y * 0.5 + 2), Vector2(size.x, size.y * 0.5 + 2), Color(1, 1, 0.9, 0.18), 1.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(label.text)  # cada carta tem as suas manchas
	for i in 5:
		var c := Vector2(rng.randf() * size.x, rng.randf() * size.y)
		var r := rng.randf_range(12, 46)
		for k in 4:
			var q := c + Vector2(rng.randf_range(-r, r), rng.randf_range(-r, r)) * 0.5
			var rr := minf(r * 0.7, minf(minf(q.x, size.x - q.x), minf(q.y - 8.0, size.y - q.y)))
			if rr > 2.0:
				draw_circle(q, rr, Color(0.35, 0.22, 0.1, 0.07))
