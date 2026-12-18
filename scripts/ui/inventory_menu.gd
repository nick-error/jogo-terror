class_name InventoryMenu
extends Control
## Menu rápido do inventário (TAB). Mostra as 3 mãos/slots e o equipamento.
## 1/2/3 ou a rodinha escolhem o slot; G larga o item no chão (sem barulho).
## O jogo NÃO pausa com o menu aberto: o Corpo-Seco continua andando.

signal drop_requested(id: String)

const SLOT := Vector2(150, 118)
const GAP := 18.0

var selected := 0
var _font: Font


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(queue_redraw)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = get_theme_default_font()
	visible = false
	Game.inventory_changed.connect(queue_redraw)
	Game.held_changed.connect(queue_redraw)


func toggle() -> void:
	visible = not visible
	selected = clampi(selected, 0, Game.MAX_CARRY - 1)
	queue_redraw()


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
					Game.hold(cc[selected])
				queue_redraw()
				return true
			KEY_G:
				var c := Game.carried()
				if selected < c.size():
					drop_requested.emit(c[selected])
				queue_redraw()
				return true
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			selected = posmod(selected - 1, Game.MAX_CARRY)
			queue_redraw()
			return true
		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			selected = posmod(selected + 1, Game.MAX_CARRY)
			queue_redraw()
			return true
	return false


func _draw() -> void:
	var c := Game.carried()
	var total_w := SLOT.x * Game.MAX_CARRY + GAP * (Game.MAX_CARRY - 1)
	var origin := Vector2((size.x - total_w) / 2.0, size.y - SLOT.y - 250.0)
	# Fundo escuro atrás de tudo.
	draw_rect(Rect2(origin - Vector2(24, 64), Vector2(total_w + 48, SLOT.y + 140)), Color(0, 0, 0, 0.72))
	_text("MÃOS (%d/%d)" % [c.size(), Game.MAX_CARRY], origin + Vector2(0, -30), 20, Color(0.9, 0.86, 0.78))
	for i in Game.MAX_CARRY:
		var r := Rect2(origin + Vector2(i * (SLOT.x + GAP), 0), SLOT)
		var sel := i == selected
		draw_rect(r, Color(0.12, 0.1, 0.09, 0.95))
		draw_rect(r, Color(0.85, 0.2, 0.15) if sel else Color(0.45, 0.42, 0.38), false, 3.0 if sel else 1.5)
		_text(str(i + 1), r.position + Vector2(8, 22), 16, Color(0.6, 0.58, 0.54))
		if i < c.size():
			var id: String = c[i]
			_icon(id, Rect2(r.position + Vector2(8, 10), Vector2(SLOT.x - 16, 66)))
			_text_wrapped(Game.ITEM_NAMES.get(id, id), Rect2(r.position + Vector2(6, 76), Vector2(SLOT.x - 12, 40)), 15)
			if Game.held == id:
				_text("NA MÃO", r.position + Vector2(SLOT.x - 70, 22), 14, Color(0.95, 0.75, 0.3))
		else:
			_text_centered("vazio", Rect2(r.position + Vector2(0, 50), Vector2(SLOT.x, 20)), 15, Color(0.4, 0.38, 0.35))
	# Equipamento (não ocupa slot).
	var eq := []
	for id in Game.EQUIP:
		if Game.has_item(id):
			eq.append(Game.ITEM_NAMES[id] + (" (%d balas)" % Game.ammo if id == "revolver" else ""))
	var y := origin.y + SLOT.y + 30
	_text("Equipamento: " + (", ".join(eq) if not eq.is_empty() else "nada"), Vector2(origin.x, y), 16, Color(0.75, 0.72, 0.66))
	_text("1-3 segurar na mão   ·   G largar   ·   TAB fechar", Vector2(origin.x, y + 26), 15, Color(0.55, 0.53, 0.5))


## Ícone: o próprio modelo 3D do item (ItemModels), fotografado uma vez numa
## SubViewport transparente com câmera ortográfica de cima, meio de lado.
var _icons := {}

func _icon(id: String, area: Rect2) -> void:
	var tex := _icon_tex(id)
	var ts := tex.get_size()
	var k := minf(area.size.x / ts.x, area.size.y / ts.y)
	var sz := ts * k
	draw_texture_rect(tex, Rect2(area.position + (area.size - sz) / 2.0, sz), false)


func _icon_tex(id: String) -> Texture2D:
	if _icons.has(id):
		return _icons[id]
	var vp := SubViewport.new()
	vp.size = Vector2i(160, 110)
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var root := Node3D.new()
	vp.add_child(root)
	ItemModels.build(id, root)
	var s := ItemModels.size_of(id)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = maxf(maxf(s.x, s.z) * 0.95, s.y * 1.5)
	var center := Vector3(0, s.y / 2.0, 0)
	root.add_child(cam)
	cam.position = center + Vector3(0, 1.0, 0.75).normalized() * 3.0
	cam.look_at_from_position(cam.position, center, Vector3.UP)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-60, 30, 0)
	sun.light_energy = 1.4
	root.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.6, 0.6, 0.6)
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	root.add_child(env)
	_icons[id] = vp.get_texture()
	# Depois de alguns quadros a foto está pronta: para de renderizar.
	get_tree().create_timer(0.3, true).timeout.connect(func():
		if is_instance_valid(vp):
			vp.render_target_update_mode = SubViewport.UPDATE_DISABLED)
	return _icons[id]


func _text(t: String, pos: Vector2, fs: int, col: Color) -> void:
	draw_string_outline(_font, pos, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color.BLACK)
	draw_string(_font, pos, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


func _text_centered(t: String, r: Rect2, fs: int, col: Color) -> void:
	draw_string(_font, r.position + Vector2(0, fs), t, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, fs, col)


func _text_wrapped(t: String, r: Rect2, fs: int) -> void:
	draw_multiline_string(_font, r.position + Vector2(0, fs), t, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, fs, 2, Color(0.9, 0.86, 0.78))
