class_name InventoryMenu
extends Control
## Menu do TAB (rodada 14): estado de saúde (monitor cardíaco + 4 estados), objetivos e
## inventário com os itens em 3D girando. 1/2/3 seguram o item do espaço, 4 o revólver,
## rodinha escolhe, G larga (sem barulho). O jogo NÃO pausa: o Corpo-Seco continua andando.

signal drop_requested(id: String)
signal letters_requested

const GUN_SLOT := 3  ## índice do espaço fixo do revólver (tecla 4)

## Rótulo e cor de cada estado de vida (índice = hp).
const STATES := {
	4: ["SAUDÁVEL", Color(0.45, 0.85, 0.5)],
	3: ["BOM", Color(0.85, 0.85, 0.35)],
	2: ["PRÉ-CRÍTICO", Color(0.95, 0.55, 0.15)],
	1: ["CRÍTICO", Color(0.95, 0.15, 0.1)],
}

var selected := 0
## Fornecido pelo main: devolve as linhas de objetivo ([texto, feito?]).
var objectives: Callable
## Fornecido pelo main: o título do objetivo (muda depois de sair da casa).
var objective_title: Callable
var _font: Font
var _t := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(queue_redraw)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = UiTheme.TYPE
	visible = false
	Game.inventory_changed.connect(queue_redraw)
	Game.held_changed.connect(queue_redraw)


func toggle() -> void:
	visible = not visible
	selected = clampi(selected, 0, GUN_SLOT)
	# Os modelos 3D só renderizam com o menu aberto.
	for id in _icons:
		(_icons[id].vp as SubViewport).render_target_update_mode = \
			SubViewport.UPDATE_ALWAYS if visible else SubViewport.UPDATE_DISABLED
	queue_redraw()


func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta
	for id in _icons:
		var spin: Node3D = _icons[id].spin
		spin.rotation.y += delta * (1.4 if _is_selected(id) else 0.5)
	queue_redraw()


func _is_selected(id: String) -> bool:
	if selected == GUN_SLOT:
		return id == "revolver"
	var c := Game.carried()
	return selected < c.size() and c[selected] == id


## Devolve true se o evento foi usado pelo menu.
func handle(event: InputEvent) -> bool:
	if not visible:
		return false
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_1, KEY_2, KEY_3:
				selected = event.physical_keycode - KEY_1
				var cc := Game.carried()
				if selected < cc.size():
					Game.hold("" if Game.held == cc[selected] else cc[selected])
				return true
			KEY_4:
				_toggle_gun()
				return true
	if event.is_action_pressed("arma"):
		_toggle_gun()
		return true
	if event.is_action_pressed("largar"):
		var c := Game.carried()
		if selected < c.size():
			drop_requested.emit(c[selected])
		return true
	if event.is_action_pressed("cartas"):
		letters_requested.emit()
		return true
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			selected = posmod(selected - 1, GUN_SLOT + 1)
			return true
		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			selected = posmod(selected + 1, GUN_SLOT + 1)
			return true
	return false


func _toggle_gun() -> void:
	selected = GUN_SLOT
	if Game.has_item("revolver"):
		Game.hold("" if Game.held == "revolver" else "revolver")


# --- desenho ---------------------------------------------------------------------------

func _draw() -> void:
	var k := minf(size.y / 720.0, size.x / 1200.0)  # desenhado para 1280x720; encolhe em telas 16:10 e 4:3
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.0, 0.0, 0.0, 0.82))
	# Faixa de cima: noite e linha vermelha.
	var left := maxf((size.x - 1160.0 * k) / 2.0, 20.0)
	var top := 48.0 * k
	_text("NOITE %d" % Game.night(), Vector2(left, top + 22 * k), int(34 * k), Color(0.75, 0.1, 0.07), UiTheme.TITLE)
	draw_line(Vector2(left, top + 36 * k), Vector2(left + 1160 * k, top + 36 * k), Color(0.55, 0.08, 0.06), 2.0 * k)
	var col_l := Rect2(Vector2(left, top + 60 * k), Vector2(360 * k, 560 * k))
	_health(col_l, k)
	_objectives(Rect2(col_l.position + Vector2(0, 220 * k), Vector2(360 * k, 300 * k)), k)
	_inventory(Rect2(Vector2(left + 400 * k, top + 60 * k), Vector2(760 * k, 560 * k)), k)


func _panel(r: Rect2, k: float) -> void:
	draw_rect(r, Color(0.07, 0.06, 0.055, 0.92))
	draw_rect(r, Color(0.32, 0.28, 0.24), false, 1.5 * k)


## Monitor cardíaco + nome do estado + 4 traços de vida.
func _health(area: Rect2, k: float) -> void:
	var hp := clampi(Game.hp, 1, 4)
	var st: Array = STATES[hp]
	var c: Color = st[1]
	_text("ESTADO", area.position + Vector2(0, 18 * k), int(17 * k), Color(0.6, 0.56, 0.5))
	var mon := Rect2(area.position + Vector2(0, 30 * k), Vector2(area.size.x, 110 * k))
	_panel(mon, k)
	# Grade do monitor.
	for gx in range(1, 12):
		var x := mon.position.x + mon.size.x * gx / 12.0
		draw_line(Vector2(x, mon.position.y), Vector2(x, mon.end.y), Color(c, 0.07), 1.0)
	for gy in range(1, 4):
		var y := mon.position.y + mon.size.y * gy / 4.0
		draw_line(Vector2(mon.position.x, y), Vector2(mon.end.x, y), Color(c, 0.07), 1.0)
	# Linha do coração: mais rápida e irregular quanto pior o estado.
	var bpm: float = [0, 160, 125, 95, 70][hp]
	var beats_on_screen := bpm / 60.0 * 3.0  # a tela mostra 3 s
	var n := 160
	var head := fmod(_t / 3.0, 1.0)  # ponto onde o traço está sendo escrito
	var prev := Vector2.ZERO
	for i in n + 1:
		var u := float(i) / n
		var ph := fmod(u * beats_on_screen + (0.13 * sin(u * 31.0) if hp == 1 else 0.0), 1.0)
		var v := _ecg(ph)
		var p := Vector2(mon.position.x + u * mon.size.x, mon.position.y + mon.size.y * (0.6 - v * 0.42))
		if i > 0:
			var behind := fmod(head - u + 1.0, 1.0)  # 0 = acabou de escrever
			if behind > 0.03:
				draw_line(prev, p, Color(c, clampf(1.0 - behind * 1.1, 0.08, 1.0)), 2.0 * k)
		prev = p
	_text("%d BPM" % int(bpm + sin(_t * 1.7) * 3.0), mon.position + Vector2(mon.size.x - 72 * k, 22 * k), int(22 * k), Color(c, 0.85), UiTheme.VCR)
	# Nome do estado, piscando quando crítico.
	var a := 1.0 if hp > 1 else 0.55 + 0.45 * absf(sin(_t * 4.0))
	_text(st[0], mon.position + Vector2(0, mon.size.y + 42 * k), int(30 * k), Color(c, a))
	# 4 traços de vida.
	var seg_w := (area.size.x - 3 * 8 * k) / 4.0
	for i in 4:
		var r := Rect2(mon.position + Vector2(i * (seg_w + 8 * k), mon.size.y + 56 * k), Vector2(seg_w, 12 * k))
		draw_rect(r, c if i < hp else Color(0.2, 0.18, 0.16))


## Forma de um batimento (P, QRS, T) para a fase 0..1.
func _ecg(ph: float) -> float:
	if ph < 0.1:
		return 0.12 * sin(ph / 0.1 * PI)            # onda P
	if ph < 0.16:
		return 0.0
	if ph < 0.19:
		return -0.25 * (ph - 0.16) / 0.03            # Q
	if ph < 0.23:
		return lerpf(-0.25, 1.0, (ph - 0.19) / 0.04)  # R subindo
	if ph < 0.27:
		return lerpf(1.0, -0.35, (ph - 0.23) / 0.04)  # S
	if ph < 0.3:
		return lerpf(-0.35, 0.0, (ph - 0.27) / 0.03)
	if ph < 0.5:
		return 0.0
	if ph < 0.68:
		return 0.22 * sin((ph - 0.5) / 0.18 * PI)     # onda T
	return 0.0


func _objectives(area: Rect2, k: float) -> void:
	_text("OBJETIVO", area.position + Vector2(0, 18 * k), int(17 * k), Color(0.6, 0.56, 0.5))
	var lines: Array = objectives.call() if objectives.is_valid() else []
	var r := Rect2(area.position + Vector2(0, 30 * k), Vector2(area.size.x, (50 + lines.size() * 30) * k))
	_panel(r, k)
	_text(objective_title.call() if objective_title.is_valid() else "", r.position + Vector2(16 * k, 28 * k), int(17 * k), Color(0.92, 0.88, 0.8))
	for i in lines.size():
		var done: bool = lines[i][1]
		var y := r.position.y + (62 + i * 30) * k
		var box := Rect2(Vector2(r.position.x + 18 * k, y - 13 * k), Vector2(14 * k, 14 * k))
		draw_rect(box, Color(0.6, 0.55, 0.48), false, 1.5 * k)
		if done:
			draw_line(box.position + Vector2(2, 7) * k, box.position + Vector2(6, 12) * k, Color(0.5, 0.85, 0.5), 2.5 * k)
			draw_line(box.position + Vector2(6, 12) * k, box.position + Vector2(13, 1) * k, Color(0.5, 0.85, 0.5), 2.5 * k)
		_text(lines[i][0], Vector2(r.position.x + 42 * k, y), int(16 * k),
			Color(0.55, 0.52, 0.48) if done else Color(0.88, 0.84, 0.76))
		if done:
			var w := _font.get_string_size(lines[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, int(16 * k)).x
			draw_line(Vector2(r.position.x + 42 * k, y - 6 * k), Vector2(r.position.x + 42 * k + w, y - 6 * k), Color(0.55, 0.52, 0.48), 1.5 * k)


func _inventory(area: Rect2, k: float) -> void:
	var c := Game.carried()
	_text("INVENTÁRIO  (%d/%d)" % [c.size(), Game.MAX_CARRY], area.position + Vector2(0, 18 * k), int(17 * k), Color(0.6, 0.56, 0.5))
	var sw := 172.0 * k
	var sh := 220.0 * k
	var gap := 14.0 * k
	for i in GUN_SLOT + 1:
		var x := area.position.x + i * (sw + gap) + (22.0 * k if i == GUN_SLOT else 0.0)  # arma um pouco separada
		var r := Rect2(Vector2(x, area.position.y + 30 * k), Vector2(sw, sh))
		var id := ""
		if i == GUN_SLOT:
			id = "revolver" if Game.has_item("revolver") else ""
		elif i < c.size():
			id = c[i]
		_slot(r, i, id, k)
	# Equipamento fixo (não ocupa espaço) e atalhos.
	var y := area.position.y + 30 * k + sh + 40 * k
	_text("EQUIPAMENTO", Vector2(area.position.x, y), int(15 * k), Color(0.6, 0.56, 0.5))
	var x0 := area.position.x
	for id in ["lanterna", "camera"]:
		var have: bool = Game.has_item(id) or (id == "lanterna" and not Game.gear_lost)
		var label: String = Game.ITEM_NAMES.get(id, id)
		var w := _font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, int(15 * k)).x + 24 * k
		var chip := Rect2(Vector2(x0, y + 12 * k), Vector2(w, 28 * k))
		_panel(chip, k)
		_text(label, chip.position + Vector2(12 * k, 20 * k), int(15 * k), Color(0.85, 0.8, 0.72) if have else Color(0.4, 0.38, 0.35))
		x0 += w + 10 * k
	# Cartas achadas: dá para reler (as pistas estão nelas).
	if not Game.letters.is_empty():
		var lx := area.position.x + 230 * k
		_text("CARTAS", Vector2(lx, y), int(15 * k), Color(0.6, 0.56, 0.5))
		for n in Game.letters.size():
			var p := Rect2(Vector2(lx + n * 34 * k, y + 11 * k), Vector2(24 * k, 30 * k))
			draw_rect(p, NotePaper.PAPER)
			for q in 4:
				draw_line(p.position + Vector2(4, 7 + q * 5) * k, p.position + Vector2(20 - (q % 2) * 5, 7 + q * 5) * k, Color(0.2, 0.2, 0.35, 0.8), 1.0 * k)
		_text("%s ler" % Game.key_text("cartas"), Vector2(lx + (Game.letters.size() * 34 + 8) * k, y + 32 * k), int(15 * k), Color(0.85, 0.8, 0.72))
	_text("1-3 segurar item    4 / %s revólver    %s largar    %s fechar" % [
		Game.key_text("arma"), Game.key_text("largar"), Game.key_text("inventario")],
		Vector2(area.position.x, y + 80 * k), int(15 * k), Color(0.5, 0.48, 0.45))


func _slot(r: Rect2, i: int, id: String, k: float) -> void:
	var sel := i == selected
	var in_hand := id != "" and Game.held == id
	draw_rect(r, Color(0.09, 0.08, 0.07, 0.95))
	# Luz de baixo no "pedestal" do item.
	draw_rect(Rect2(r.position + Vector2(0, r.size.y * 0.55), Vector2(r.size.x, r.size.y * 0.2)), Color(0.5, 0.12, 0.08, 0.08 if not sel else 0.16))
	var border := Color(0.85, 0.2, 0.15) if sel else (Color(0.85, 0.65, 0.3) if in_hand else Color(0.32, 0.28, 0.24))
	draw_rect(r, border, false, (3.0 if sel else 1.5) * k)
	_text(str(i + 1), r.position + Vector2(10 * k, 22 * k), int(16 * k), Color(0.6, 0.58, 0.54))
	if i == GUN_SLOT:
		_text("ARMA", r.position + Vector2(r.size.x - 50 * k, 22 * k), int(13 * k), Color(0.6, 0.58, 0.54))
	if id == "":
		_text_centered("vazio" if i != GUN_SLOT else "—", Rect2(r.position + Vector2(0, r.size.y * 0.42), Vector2(r.size.x, 20 * k)), int(15 * k), Color(0.35, 0.33, 0.3))
		return
	var tex := _icon_tex(id)
	var area := Rect2(r.position + Vector2(8 * k, 28 * k), Vector2(r.size.x - 16 * k, r.size.y * 0.55))
	var ts := tex.get_size()
	var s := minf(area.size.x / ts.x, area.size.y / ts.y)
	draw_texture_rect(tex, Rect2(area.position + (area.size - ts * s) / 2.0, ts * s), false)
	_text_wrapped(Game.ITEM_NAMES.get(id, id), Rect2(r.position + Vector2(6 * k, r.size.y * 0.7), Vector2(r.size.x - 12 * k, 40 * k)), int(15 * k))
	if in_hand:
		_text_centered("NA MÃO", Rect2(r.position + Vector2(0, r.size.y - 22 * k), Vector2(r.size.x, 16 * k)), int(13 * k), Color(0.95, 0.75, 0.3))
	if id == "revolver":
		# Balas: cartuchos desenhados (cheios = balas que você tem, até 6 visíveis).
		var n := mini(Game.ammo, 6)
		for b in 6:
			var p := r.position + Vector2(r.size.x / 2.0 - 3 * 14 * k + b * 14 * k + 3 * k, r.size.y - 48 * k)
			var bc := Color(0.85, 0.65, 0.3) if b < n else Color(0.22, 0.2, 0.18)
			draw_rect(Rect2(p, Vector2(8 * k, 16 * k)), bc)
			draw_rect(Rect2(p, Vector2(8 * k, 5 * k)), bc.darkened(0.35) if b < n else bc)
		if Game.ammo > 6:
			_text("+%d" % (Game.ammo - 6), r.position + Vector2(r.size.x - 34 * k, r.size.y - 34 * k), int(13 * k), Color(0.85, 0.65, 0.3))


# --- modelos 3D girando ------------------------------------------------------------------

## Cada item tem uma SubViewport própria (fundo transparente) com o modelo do ItemModels
## girando num pivô. Só renderiza com o menu aberto.
var _icons := {}

func _icon_tex(id: String) -> Texture2D:
	if _icons.has(id):
		return _icons[id].vp.get_texture()
	var vp := SubViewport.new()
	vp.size = Vector2i(256, 192)
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_2X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var root := Node3D.new()
	vp.add_child(root)
	var s := ItemModels.size_of(id)
	var spin := Node3D.new()  # pivô no centro do item
	root.add_child(spin)
	spin.position = Vector3(0, s.y / 2.0, 0)
	var holder := Node3D.new()
	spin.add_child(holder)
	holder.position = Vector3(0, -s.y / 2.0, 0)
	ItemModels.build(id, holder)
	spin.rotation.y = randf() * TAU
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = maxf(maxf(s.x, s.z) * 1.05, s.y * 1.6)
	var center := Vector3(0, s.y / 2.0, 0)
	root.add_child(cam)
	cam.look_at_from_position(center + Vector3(0, 0.8, 1.0).normalized() * 3.0, center, Vector3.UP)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-50, 35, 0)
	key.light_energy = 1.5
	key.light_color = Color(1.0, 0.9, 0.78)
	root.add_child(key)
	var rim := DirectionalLight3D.new()  # contraluz avermelhada
	rim.rotation_degrees = Vector3(-15, 200, 0)
	rim.light_energy = 0.9
	rim.light_color = Color(1.0, 0.35, 0.25)
	root.add_child(rim)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.5, 0.5, 0.5)
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	root.add_child(env)
	_icons[id] = {"vp": vp, "spin": spin}
	return vp.get_texture()


func _text(t: String, pos: Vector2, fs: int, col: Color, font: Font = _font) -> void:
	draw_string_outline(font, pos, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0, 0, 0, col.a))
	draw_string(font, pos, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


func _text_centered(t: String, r: Rect2, fs: int, col: Color) -> void:
	draw_string(_font, r.position + Vector2(0, fs), t, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, fs, col)


func _text_wrapped(t: String, r: Rect2, fs: int) -> void:
	draw_multiline_string(_font, r.position + Vector2(0, fs), t, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, fs, 2, Color(0.9, 0.86, 0.78))
