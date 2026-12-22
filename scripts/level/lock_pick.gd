class_name LockPick
extends Control
## Minijogo da fechadura (grampo + chave de fenda). Duas etapas, curtas de propósito:
##  1) ENCAIXAR: as duas ferramentas aparecem juntas no canto; o jogador arrasta com o mouse
##     até a fechadura (centro da tela). Chegando perto, o jogo enfia sozinho.
##  2) PINOS: 3 rodadas. Um ponteiro gira num anel vermelho com um trecho verde; ESPAÇO com o
##     ponteiro no verde levanta um pino. Errou: o verde muda de lugar (não volta do zero).
## Botão direito desiste. Emite `picked` ao abrir, `cancelled` ao desistir.

signal picked
signal cancelled

enum St { ALIGN, INSERT, RING, DONE }

const ROUNDS := 3
const GREEN_DEG := [62.0, 50.0, 40.0]     ## largura do trecho verde por rodada
const SPEED_DEG := [250.0, 300.0, 350.0]  ## velocidade do ponteiro (graus/s)

var player: Player
var st := St.ALIGN
var tool_pos := Vector2.ZERO   ## ponta das ferramentas (coordenadas desta tela)
var round_i := 0
var needle := 0.0              ## ângulo do ponteiro (graus)
var green_at := 0.0            ## centro do trecho verde (graus)
var _flash := 0.0
var _flash_col := Color.GREEN
var _insert_t := 0.0
## Tutorial (porão): mostra o aviso do barulho, mas errar NÃO chama o monstro.
var tutorial := false
var fails := 0


static func open(at: Node, p: Player, is_tutorial := false) -> LockPick:
	var layer := CanvasLayer.new()
	layer.layer = 16  # acima do filtro VHS: texto nítido
	at.add_child(layer)
	p.tree_exiting.connect(layer.queue_free)  # saiu para o menu no meio: a tela vai junto
	var lp := LockPick.new()
	lp.player = p
	lp.tutorial = is_tutorial
	lp.set_anchors_preset(Control.PRESET_FULL_RECT)
	lp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(lp)
	p.input_enabled = false
	p.input_hook = lp._on_input
	return lp


func _ready() -> void:
	tool_pos = size * Vector2(0.78, 0.82)
	_new_green()


func _center() -> Vector2:
	return size / 2.0


func _new_green() -> void:
	green_at = randf_range(0.0, 360.0)
	# Não deixa o verde nascer em cima do ponteiro (seria de graça).
	if absf(angle_difference(deg_to_rad(green_at), deg_to_rad(needle))) < 1.2:
		green_at = fmod(green_at + 180.0, 360.0)


func _on_input(ev: InputEvent) -> void:
	if st == St.DONE:
		return  # já abriu: só esperando a animação do último pino
	if ev is InputEventMouseButton and ev.pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_RIGHT:
		_finish(false)
		return
	match st:
		St.ALIGN:
			if ev is InputEventMouseMotion:
				# Mouse → tela deste minijogo (a janela pode ser maior que a resolução interna).
				var k := size.x / maxf(float(DisplayServer.window_get_size().x), 1.0)
				tool_pos += (ev as InputEventMouseMotion).screen_relative * k
				tool_pos = tool_pos.clamp(Vector2.ZERO, size)
				if tool_pos.distance_to(_center()) < size.y * 0.06:
					st = St.INSERT
					_insert_t = 0.0
		St.RING:
			if ev is InputEventKey and ev.pressed and not ev.echo and (ev as InputEventKey).physical_keycode == KEY_SPACE:
				_try_pin()


func _try_pin() -> void:
	var half: float = GREEN_DEG[round_i] / 2.0
	var diff := absf(rad_to_deg(angle_difference(deg_to_rad(needle), deg_to_rad(green_at))))
	if diff <= half:
		round_i += 1
		_flash = 0.35
		_flash_col = Color(0.3, 1.0, 0.4)
		Sfx.play("clique", -4.0, 0.15)
		if round_i >= ROUNDS:
			st = St.DONE
			Sfx.play("porca", -2.0)
			get_tree().create_timer(0.45, false).timeout.connect(func() -> void: _finish(true))
		else:
			_new_green()
	else:
		_flash = 0.35
		_flash_col = Color(1.0, 0.2, 0.15)
		fails += 1
		if fails >= 2 and not tutorial:
			# Segundo erro: a ferramenta escapa e bate alto. Ele ouve de onde veio.
			fails = 0
			Sfx.play("metal", 2.0, 0.05)
			Game.emit_noise(player.global_position, 22.0)
		else:
			Sfx.play("metal", -12.0, 0.1)
		_new_green()


func _process(delta: float) -> void:
	_flash = maxf(_flash - delta, 0.0)
	match st:
		St.INSERT:
			_insert_t += delta
			tool_pos = tool_pos.lerp(_center(), minf(delta * 12.0, 1.0))
			if _insert_t > 0.35:
				Sfx.play("porca", -6.0)
				st = St.RING
		St.RING:
			needle = fmod(needle + SPEED_DEG[round_i] * delta, 360.0)
	queue_redraw()


func _finish(ok: bool) -> void:
	if player:
		player.input_hook = Callable()
		player.input_enabled = true
		player.zoom_reset()
	player = null
	if ok:
		picked.emit()
	else:
		cancelled.emit()
	get_parent().queue_free()  # o CanvasLayer (e este nó junto)


# --- desenho ---------------------------------------------------------------------------------

func _draw() -> void:
	var c := _center()
	var u := size.y / 240.0  # unidade: proporcional à altura da tela
	var font := ThemeDB.fallback_font
	var fs := int(9 * u)
	var help := ""
	if st == St.ALIGN or st == St.INSERT:
		help = "Arraste o grampo e a chave de fenda até a fechadura"
		# Marca discreta na fechadura.
		draw_arc(c, 9 * u, 0, TAU, 20, Color(1, 1, 1, 0.25), 1.0 * u)
		_draw_tools(tool_pos, u)
	else:
		help = "ESPAÇO com o ponteiro no verde   (%d/%d)" % [mini(round_i + 1, ROUNDS), ROUNDS]
		var r := 42 * u
		draw_arc(c, r, 0, TAU, 48, Color(0.55, 0.08, 0.06, 0.85), 7 * u)
		var half: float = GREEN_DEG[mini(round_i, ROUNDS - 1)] / 2.0
		var a0 := deg_to_rad(green_at - half - 90.0)
		var a1 := deg_to_rad(green_at + half - 90.0)
		if st != St.DONE:
			draw_arc(c, r, a0, a1, 16, Color(0.2, 0.85, 0.3, 0.95), 7 * u)
		var na := deg_to_rad(needle - 90.0)
		draw_line(c, c + Vector2(cos(na), sin(na)) * (r + 6 * u), Color(0.95, 0.95, 0.9), 2.0 * u)
		draw_circle(c, 3 * u, Color(0.8, 0.8, 0.75))
		# Pinos já levantados.
		for k in ROUNDS:
			var pc := c + Vector2((k - 1) * 12 * u, r + 16 * u)
			draw_rect(Rect2(pc - Vector2(3, 5) * u, Vector2(6, 10) * u),
				Color(0.3, 1.0, 0.4) if k < round_i else Color(0.35, 0.35, 0.35))
		if _flash > 0.0:
			draw_arc(c, r + 8 * u, 0, TAU, 48, Color(_flash_col, _flash * 2.0), 3 * u)
	draw_string(font, Vector2(0, 26 * u), help, HORIZONTAL_ALIGNMENT_CENTER, size.x, fs, Color(0.95, 0.93, 0.85))
	# Aviso do barulho (no tutorial também: o jogador não sabe que ali não conta).
	draw_string(font, Vector2(0, 40 * u), "Errar a sequência duas vezes faz barulho e avisa o Corpo-Seco de onde você está",
		HORIZONTAL_ALIGNMENT_CENTER, size.x, int(7 * u), Color(0.95, 0.45, 0.35))
	draw_string(font, Vector2(0, size.y - 10 * u), "botão direito: desistir", HORIZONTAL_ALIGNMENT_CENTER, size.x, int(7 * u), Color(0.6, 0.6, 0.6, 0.8))


## Grampo (prateado, com a ponta dobrada) e chave de fenda (cabo amarelo) juntos,
## pontas em `tip`, apontando para cima-esquerda.
func _draw_tools(tip: Vector2, u: float) -> void:
	var dir := Vector2(1, 1).normalized()  # das pontas para os cabos
	var side := Vector2(-dir.y, dir.x)
	# Chave de fenda: haste + cabo.
	var s0 := tip + side * 4 * u
	draw_line(s0, s0 + dir * 40 * u, Color(0.7, 0.7, 0.72), 2.5 * u)
	draw_line(s0 + dir * 40 * u, s0 + dir * 70 * u, Color(0.85, 0.65, 0.1), 7 * u)
	# Grampo: duas pernas finas + dobra.
	var g0 := tip - side * 3 * u
	draw_line(g0 + dir * 2 * u - side * 2 * u, g0 + dir * 55 * u, Color(0.8, 0.8, 0.8), 1.2 * u)
	draw_line(g0 + side * 2 * u, g0 + dir * 55 * u + side * 2 * u, Color(0.8, 0.8, 0.8), 1.2 * u)
	draw_line(g0 + dir * 55 * u, g0 + dir * 55 * u + side * 2 * u, Color(0.8, 0.8, 0.8), 1.2 * u)
