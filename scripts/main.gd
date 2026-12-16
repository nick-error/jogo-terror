extends Node
## Nó raiz. Monta o pipeline de render, a interface e controla o fluxo do jogo:
## título → introdução → jogando ⇄ pausa → captura → cativeiro → ... → fim.
##
## Pipeline de imagem:
##   SubViewport (baixa resolução, ex. 320x180) com o mundo 3D
##     └ CanvasLayer + ColorRect com dither.gdshader  (cores reduzidas + Bayer)
##   SubViewportContainer estica essa imagem sem filtro (pixels "quadrados")
##   CanvasLayer 5  : HUD, título, telas (ficam sob o filtro VHS/CRT, como numa fita)
##   CanvasLayer 10 : ColorRect com vhs_crt.gdshader na resolução da janela
##   CanvasLayer 20 : menu de pausa (por cima dos filtros, para ficar legível)

enum St { TITLE, INTRO, PLAYING, PAUSED, CAPTURED, GAMEOVER, WIN }

const RES_OPTIONS := [[120, "120p (bem tosco)"], [180, "180p (padrão)"], [240, "240p (PS1 de verdade)"], [360, "360p"], [0, "Nativa (sem pixel)"]]

var st: St = St.TITLE

var vp_container: SubViewportContainer
var vp: SubViewport
var dither_mat: ShaderMaterial
var post_mat: ShaderMaterial

var world: Node3D
var sitio: SitioBuilder
var cativeiros: CaptivityBuilder
var player: Player
var enemy: CorpoSeco

var ui: CanvasLayer
var menu_layer: CanvasLayer
var theme_ui: Theme
var title_screen: Control
var card_screen: Control
var pause_menu: Control
var hud: Control
var prompt_label: Label
var msg_label: Label
var big_label: Label
var inv_panel: PanelContainer
var inv_label: Label
var ammo_label: Label
var vhs_overlay: Control
var vhs_clock: Label
var fade: ColorRect
var blood_root: Control

var _msg_timer := 0.0
var _vhs_seconds := 3 * 3600 + 12 * 60
var _heart: AudioStreamPlayer
var _wind: AudioStreamPlayer
var _drone: AudioStreamPlayer
var _blood: Array = []
var _flash := 0.0
var _card_callback: Callable


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	randomize()
	theme_ui = _make_theme()
	_build_pipeline()
	_build_ui()
	_build_pause_menu()
	Game.settings_changed.connect(_apply_settings)
	Game.message.connect(_show_msg)
	Game.player_caught.connect(_on_caught)
	Game.inventory_changed.connect(_update_inventory)
	get_window().size_changed.connect(_apply_settings)
	_drone = Sfx.loop("drone", -14.0)
	_wind = Sfx.loop("vento", -12.0)
	_heart = Sfx.loop("coracao", -80.0)
	_apply_settings()
	_show_title()
	if "--autoshot" in OS.get_cmdline_user_args():
		_autoshot()
	elif "--selftest" in OS.get_cmdline_user_args():
		SelfTest.run(self)


# --- pipeline -------------------------------------------------------------------

func _build_pipeline() -> void:
	vp_container = SubViewportContainer.new()
	vp_container.stretch = true
	vp_container.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	vp_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	vp_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# O mundo pausa; a interface (este nó) não.
	vp_container.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(vp_container)
	vp = SubViewport.new()
	vp.audio_listener_enable_3d = true
	vp.msaa_3d = Viewport.MSAA_DISABLED
	vp.positional_shadow_atlas_size = 1024
	vp_container.add_child(vp)

	var dl := CanvasLayer.new()
	vp.add_child(dl)
	var dr := ColorRect.new()
	dr.set_anchors_preset(Control.PRESET_FULL_RECT)
	dr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dither_mat = ShaderMaterial.new()
	dither_mat.shader = preload("res://shaders/dither.gdshader")
	dr.material = dither_mat
	dl.add_child(dr)

	ui = CanvasLayer.new()
	ui.layer = 5
	add_child(ui)

	var pl := CanvasLayer.new()
	pl.layer = 10
	add_child(pl)
	var pr := ColorRect.new()
	pr.set_anchors_preset(Control.PRESET_FULL_RECT)
	pr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	post_mat = ShaderMaterial.new()
	post_mat.shader = preload("res://shaders/vhs_crt.gdshader")
	pr.material = post_mat
	pl.add_child(pr)

	menu_layer = CanvasLayer.new()
	menu_layer.layer = 20
	add_child(menu_layer)


func _apply_settings() -> void:
	var s := Game.settings
	var win_h := float(get_window().size.y)
	var res: int = s.res_height
	var shrink := 1 if res == 0 else maxi(1, roundi(win_h / res))
	vp_container.stretch_shrink = shrink
	var eff_h := win_h / shrink
	# Grade do snap um pouco mais grossa que a resolução, para o tremor ficar visível.
	RenderingServer.global_shader_parameter_set("ps1_snap_res", eff_h * 0.6 if s.vertex_snap else 0.0)
	RenderingServer.global_shader_parameter_set("ps1_affine", 1.0 if s.affine else 0.0)
	dither_mat.set_shader_parameter("dither_on", s.dither)
	dither_mat.set_shader_parameter("brightness", s.brightness)
	post_mat.set_shader_parameter("vhs_on", s.vhs)
	post_mat.set_shader_parameter("crt_on", s.crt)
	if vhs_overlay:
		vhs_overlay.visible = s.vhs and st in [St.PLAYING, St.PAUSED, St.CAPTURED]
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(s.volume, 0.001)))


# --- mundo ------------------------------------------------------------------------

func _build_world() -> void:
	world = Node3D.new()
	world.name = "Mundo"
	vp.add_child(world)
	Sfx.world_root = world

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.015, 0.02, 0.035)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.25, 0.3, 0.45)
	env.ambient_light_energy = 0.45
	env.fog_enabled = true
	env.fog_light_color = Color(0.02, 0.025, 0.04)
	env.fog_density = 0.055
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)

	var moon := DirectionalLight3D.new()
	moon.light_color = Color(0.55, 0.62, 0.9)
	moon.light_energy = 0.32
	moon.rotation_degrees = Vector3(-50, 30, 0)
	world.add_child(moon)

	sitio = SitioBuilder.new()
	world.add_child(sitio)
	sitio.build()
	sitio.truck_used.connect(_on_win)

	cativeiros = CaptivityBuilder.new()
	world.add_child(cativeiros)
	cativeiros.build()
	cativeiros.escaped.connect(_on_escaped)

	player = Player.new()
	world.add_child(player)
	player.teleport(sitio.player_spawn, 0.0)
	player.prompt_changed.connect(func(t): prompt_label.text = t)

	enemy = CorpoSeco.new()
	world.add_child(enemy)
	enemy.setup(player, sitio.patrol_points)
	enemy.reset_to(sitio.enemy_spawn)


func _free_world() -> void:
	if world:
		world.queue_free()
		world = null
		Sfx.world_root = null


# --- fluxo -------------------------------------------------------------------------

func _show_title() -> void:
	st = St.TITLE
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_free_world()
	hud.visible = false
	pause_menu.visible = false
	card_screen.visible = false
	title_screen.visible = true
	fade.color.a = 0.0
	_apply_settings()


func _start_game() -> void:
	title_screen.visible = false
	Game.new_run()
	_show_card("Sítio São Bento, interior de Minas. 1998.\n\n" +
		"Dizem que o velho Bento batia na própria mãe. Quando ele morreu, a terra não quis o corpo. " +
		"Cuspiu de volta. A carne secou no osso, e ele continua lá, cuidando do sítio.\n\n" +
		"Você veio filmar. O motor morreu na porteira. Quando voltou da casa, a chave tinha sumido, " +
		"o tanque estava vazio e a porteira, acorrentada por dentro.\n\n" +
		"Não corra à toa. Ele ouve.", _begin_night)


func _begin_night() -> void:
	_build_world()
	hud.visible = true
	st = St.PLAYING
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_apply_settings()
	_update_inventory()
	_big_text("NOITE 1")
	_show_msg("Encontre a chave e gasolina. Tab: objetivos.")


func _show_card(text: String, then: Callable) -> void:
	st = St.INTRO
	card_screen.visible = true
	(card_screen.get_node("Texto") as Label).text = text
	_card_callback = then


func _close_card() -> void:
	card_screen.visible = false
	var cb := _card_callback
	_card_callback = Callable()
	if cb.is_valid():
		cb.call()


func _on_caught() -> void:
	if st != St.PLAYING:
		return
	st = St.CAPTURED
	player.input_enabled = false
	player.gun_out = false
	player.gun_model.visible = false
	# Vira a câmera para o Corpo-Seco: você vê quem te pegou.
	var to_e := enemy.global_position - player.global_position
	player.rotation.y = atan2(-to_e.x, -to_e.z)
	Sfx.play("susto", 0.0, 0.0)
	Sfx.play("baque", 2.0)
	_flash = 0.85
	_spawn_blood()
	var tw := create_tween()
	tw.tween_interval(0.9)
	tw.tween_property(fade, "color:a", 1.0, 1.2)
	tw.tween_interval(1.2)
	await tw.finished
	if st != St.CAPTURED:
		return
	Game.captures += 1
	if Game.captures >= Game.MAX_CAPTURES:
		_game_over()
		return
	Game.aggression += 1
	var idx := Game.captures - 1
	enemy.stop()
	enemy.global_position = sitio.enemy_spawn
	player.teleport(cativeiros.spawns[idx], PI)
	player.input_enabled = true
	st = St.PLAYING
	_big_text("NOITE %d" % (Game.captures + 1))
	_show_msg(cativeiros.intro_text(idx))
	_update_inventory()
	create_tween().tween_property(fade, "color:a", 0.0, 2.0)


func _on_escaped(spawn: Vector3, yaw: float, noise: float) -> void:
	player.input_enabled = false
	var tw := create_tween()
	tw.tween_property(fade, "color:a", 1.0, 0.6)
	await tw.finished
	player.teleport(spawn, yaw)
	enemy.reset_to(sitio.farthest_patrol_point(spawn))
	player.input_enabled = true
	create_tween().tween_property(fade, "color:a", 0.0, 1.0)
	await get_tree().create_timer(0.8).timeout
	Game.emit_noise(spawn, noise)


func _on_win() -> void:
	if st != St.PLAYING:
		return
	st = St.WIN
	player.input_enabled = false
	enemy.stop()
	Sfx.play("motor", 0.0, 0.0)
	var tw := create_tween()
	tw.tween_property(fade, "color:a", 1.0, 2.5)
	await tw.finished
	_free_world()
	hud.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_end_screen("Você fugiu do Sítio São Bento.",
		"...por enquanto.\n\nCapturas: %d de %d\n\nFIM DA DEMO" % [Game.captures, Game.MAX_CAPTURES - 1])


func _game_over() -> void:
	st = St.GAMEOVER
	_free_world()
	hud.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_end_screen("Ele te pegou pela quinta vez.", "A terra também não vai te aceitar.")


func _end_screen(title: String, sub: String) -> void:
	fade.color.a = 0.0
	_show_card(title + "\n\n" + sub, _show_title)


# --- input ---------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	# Encaminha mouse e teclas de ação para o jogador (ver Player.handle_input).
	if st == St.PLAYING and player and not event.is_action("pausa") and not event.is_action("inventario"):
		player.handle_input(event)


func _unhandled_input(event: InputEvent) -> void:
	if st == St.INTRO:
		if event.is_action_pressed("interagir") or event.is_action_pressed("atirar") \
				or (event is InputEventKey and event.pressed and event.physical_keycode in [KEY_ENTER, KEY_SPACE]):
			get_viewport().set_input_as_handled()
			_close_card()
		return
	if event.is_action_pressed("pausa"):
		if st == St.PLAYING or st == St.CAPTURED:
			_set_paused(true)
		elif st == St.PAUSED:
			_set_paused(false)
		get_viewport().set_input_as_handled()
	elif st == St.PLAYING:
		if event.is_action_pressed("inventario"):
			inv_panel.visible = not inv_panel.visible
		elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


var _state_before_pause: St = St.PLAYING

func _set_paused(p: bool) -> void:
	if p:
		_state_before_pause = st
		st = St.PAUSED
		get_tree().paused = true
		pause_menu.visible = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		st = _state_before_pause
		get_tree().paused = false
		pause_menu.visible = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


# --- por frame --------------------------------------------------------------------------

func _process(delta: float) -> void:
	_msg_timer -= delta
	msg_label.modulate.a = clampf(_msg_timer, 0.0, 1.0)
	_flash = move_toward(_flash, 0.0, delta * 0.6)
	post_mat.set_shader_parameter("flash", _flash)
	_update_blood(delta)
	# Batimento cardíaco sobe quando ele está caçando você.
	var target_db := -80.0
	if world and enemy and st == St.PLAYING:
		if enemy.state == CorpoSeco.S.CHASE:
			target_db = -2.0
		elif enemy.global_position.distance_to(player.global_position) < 12.0:
			target_db = -12.0
	_heart.volume_db = move_toward(_heart.volume_db, target_db, delta * 40.0)
	if world and player and not get_tree().paused:
		_vhs_seconds += delta
		var t := int(_vhs_seconds)
		vhs_clock.text = "DEZ. 16 1998\n%02d:%02d:%02d AM" % [(t / 3600) % 12, (t / 60) % 60, t % 60]
		ammo_label.visible = player.gun_out
		ammo_label.text = "BALAS %d" % Game.ammo


func _show_msg(text: String) -> void:
	msg_label.text = text
	_msg_timer = 4.5


func _big_text(text: String) -> void:
	big_label.text = text
	big_label.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(big_label, "modulate:a", 1.0, 1.0)
	tw.tween_interval(1.5)
	tw.tween_property(big_label, "modulate:a", 0.0, 1.5)


func _update_inventory() -> void:
	if inv_label == null:
		return
	var lines := ["OBJETIVO: fugir do sítio na caminhonete", ""]
	lines.append(("[X] " if Game.has_item("chave_caminhonete") else "[ ] ") + "Chave da caminhonete")
	lines.append(("[X] " if Game.has_item("galao") else "[ ] ") + "Galão de gasolina")
	lines.append(("[X] " if Game.gate_open else "[ ] ") + "Abrir a porteira" + ("" if Game.gate_open or Game.has_item("alicate") else " (algo para cortar a corrente?)"))
	lines.append("")
	var others := []
	for id in Game.items:
		if id not in ["chave_caminhonete", "galao"]:
			others.append(Game.ITEM_NAMES.get(id, id))
	if not others.is_empty():
		lines.append("Itens: " + ", ".join(others))
	if Game.has_item("revolver"):
		lines.append("Balas: %d   (Q saca, clique atira)" % Game.ammo)
	lines.append("Noite %d" % (Game.captures + 1))
	inv_label.text = "\n".join(lines)


# --- sangue lo-fi -------------------------------------------------------------------------
# Quadradinhos vermelhos que escorrem e somem. Violento, mas tosco de propósito.

func _spawn_blood() -> void:
	var size := get_viewport().get_visible_rect().size
	for i in 70:
		var r := ColorRect.new()
		var s := randf_range(6, 18)
		r.size = Vector2(s, s)
		r.color = Color(randf_range(0.35, 0.6), 0, 0)
		r.position = Vector2(randf_range(0.2, 0.8) * size.x, randf_range(0.1, 0.6) * size.y)
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		blood_root.add_child(r)
		_blood.append({"n": r, "v": randf_range(30, 160), "life": randf_range(1.5, 3.0)})


func _update_blood(delta: float) -> void:
	for b in _blood.duplicate():
		b.life -= delta
		b.n.position.y += b.v * delta
		b.n.modulate.a = clampf(b.life, 0.0, 1.0)
		if b.life <= 0.0:
			b.n.queue_free()
			_blood.erase(b)


# --- interface ------------------------------------------------------------------------------

func _make_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 18
	var flat := StyleBoxFlat.new()
	flat.bg_color = Color(0, 0, 0, 0)
	var hover := StyleBoxFlat.new()
	hover.bg_color = Color(0.25, 0.02, 0.02, 0.8)
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color(0.02, 0.02, 0.02, 0.92)
	panel.border_color = Color(0.35, 0.05, 0.05)
	panel.set_border_width_all(2)
	panel.set_content_margin_all(18)
	for cls in ["Button", "CheckBox", "OptionButton"]:
		t.set_stylebox("normal", cls, flat)
		t.set_stylebox("hover", cls, hover)
		t.set_stylebox("pressed", cls, hover)
		t.set_stylebox("focus", cls, StyleBoxEmpty.new())
		t.set_color("font_color", cls, Color(0.8, 0.78, 0.7))
		t.set_color("font_hover_color", cls, Color(1, 0.3, 0.25))
	t.set_stylebox("panel", "PanelContainer", panel)
	t.set_stylebox("panel", "Panel", panel)
	t.set_color("font_color", "Label", Color(0.85, 0.82, 0.75))
	t.set_color("font_outline_color", "Label", Color(0, 0, 0))
	t.set_constant("outline_size", "Label", 4)
	return t


func _label(text: String, size := 18, color := Color(0.85, 0.82, 0.75)) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = theme_ui
	ui.add_child(root)

	# HUD
	hud = Control.new()
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(hud)
	var dot := ColorRect.new()
	dot.color = Color(1, 1, 1, 0.35)
	dot.size = Vector2(3, 3)
	dot.set_anchors_preset(Control.PRESET_CENTER)
	dot.position -= Vector2(1.5, 1.5)
	hud.add_child(dot)
	prompt_label = _label("", 18)
	prompt_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	prompt_label.position.y += 40
	hud.add_child(prompt_label)
	msg_label = _label("", 18, Color(0.9, 0.85, 0.7))
	msg_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	msg_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	msg_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	msg_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	msg_label.position.y -= 50
	hud.add_child(msg_label)
	big_label = _label("", 56, Color(0.7, 0.08, 0.05))
	big_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	big_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	big_label.grow_vertical = Control.GROW_DIRECTION_BOTH
	big_label.position.y -= 120
	big_label.modulate.a = 0.0
	hud.add_child(big_label)
	ammo_label = _label("", 20)
	ammo_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	ammo_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	ammo_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	ammo_label.position += Vector2(-30, -30)
	hud.add_child(ammo_label)
	inv_panel = PanelContainer.new()
	inv_panel.position = Vector2(40, 90)
	inv_panel.visible = false
	inv_label = _label("", 17)
	inv_panel.add_child(inv_label)
	hud.add_child(inv_panel)
	vhs_overlay = Control.new()
	vhs_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	vhs_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(vhs_overlay)
	var play := _label("PLAY ►", 26, Color(0.95, 0.95, 0.95))
	play.position = Vector2(40, 30)
	vhs_overlay.add_child(play)
	vhs_clock = _label("", 22, Color(0.95, 0.95, 0.95))
	vhs_clock.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	vhs_clock.grow_vertical = Control.GROW_DIRECTION_BEGIN
	vhs_clock.position += Vector2(40, -30)
	vhs_overlay.add_child(vhs_clock)

	blood_root = Control.new()
	blood_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	blood_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(blood_root)

	# Título
	title_screen = ColorRect.new()
	(title_screen as ColorRect).color = Color(0.01, 0.0, 0.0)
	title_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(title_screen)
	var tv := VBoxContainer.new()
	tv.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	tv.grow_horizontal = Control.GROW_DIRECTION_BOTH
	tv.grow_vertical = Control.GROW_DIRECTION_BOTH
	tv.alignment = BoxContainer.ALIGNMENT_CENTER
	tv.add_theme_constant_override("separation", 10)
	title_screen.add_child(tv)
	var tl := _label("CORPO-SECO", 84, Color(0.6, 0.05, 0.03))
	tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tv.add_child(tl)
	var sub := _label("Sítio São Bento — 1998", 20, Color(0.6, 0.55, 0.5))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tv.add_child(sub)
	tv.add_child(Control.new())
	for b in [["Jogar", _start_game], ["Opções de vídeo", func(): pause_menu.visible = true], ["Sair", func(): get_tree().quit()]]:
		var btn := Button.new()
		btn.text = b[0]
		btn.add_theme_font_size_override("font_size", 26)
		btn.pressed.connect(b[1])
		tv.add_child(btn)
	var hint := _label("Use fones de ouvido. Jogue no escuro.", 15, Color(0.4, 0.38, 0.35))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tv.add_child(hint)

	# Cartão de texto (introdução / finais)
	card_screen = ColorRect.new()
	(card_screen as ColorRect).color = Color(0, 0, 0)
	card_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	card_screen.visible = false
	card_screen.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed:
			_close_card())
	root.add_child(card_screen)
	var ct := _label("", 22)
	ct.name = "Texto"
	ct.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ct.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ct.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ct.set_anchors_preset(Control.PRESET_FULL_RECT)
	ct.offset_left = 180
	ct.offset_right = -180
	card_screen.add_child(ct)
	var cont := _label("[ clique ou E para continuar ]", 15, Color(0.45, 0.42, 0.4))
	cont.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	cont.grow_horizontal = Control.GROW_DIRECTION_BOTH
	cont.grow_vertical = Control.GROW_DIRECTION_BEGIN
	cont.position.y -= 40
	card_screen.add_child(cont)

	fade = ColorRect.new()
	fade.color = Color(0, 0, 0, 0)
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(fade)


func _build_pause_menu() -> void:
	pause_menu = Control.new()
	pause_menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	pause_menu.theme = theme_ui
	pause_menu.visible = false
	menu_layer.add_child(pause_menu)
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.position.x -= 40
	panel.custom_minimum_size = Vector2(400, 0)
	pause_menu.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	panel.add_child(v)
	v.add_child(_label("PAUSA", 30, Color(0.7, 0.08, 0.05)))
	var cont := Button.new()
	cont.text = "Continuar"
	cont.pressed.connect(func():
		if st == St.PAUSED:
			_set_paused(false)
		else:
			pause_menu.visible = false)
	v.add_child(cont)
	v.add_child(HSeparator.new())
	v.add_child(_label("VÍDEO (muda na hora, olhe o fundo)", 14, Color(0.55, 0.5, 0.45)))

	var res_row := HBoxContainer.new()
	res_row.add_child(_label("Resolução interna", 17))
	var ob := OptionButton.new()
	ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for i in RES_OPTIONS.size():
		ob.add_item(RES_OPTIONS[i][1], i)
		if RES_OPTIONS[i][0] == Game.settings.res_height:
			ob.select(i)
	ob.item_selected.connect(func(i): Game.set_setting("res_height", RES_OPTIONS[i][0]))
	res_row.add_child(ob)
	v.add_child(res_row)

	for opt in [["vertex_snap", "PS1: vértices tremendo"], ["affine", "PS1: textura torta (afim)"],
			["dither", "PS1: dithering / poucas cores"], ["vhs", "Fita VHS"], ["crt", "TV de tubo (CRT)"]]:
		var cb := CheckBox.new()
		cb.text = opt[1]
		cb.button_pressed = Game.settings[opt[0]]
		var key: String = opt[0]
		cb.toggled.connect(func(on): Game.set_setting(key, on))
		v.add_child(cb)

	for sl in [["brightness", "Brilho", 0.6, 1.8, 0.05], ["sensitivity", "Sensibilidade do mouse", 0.0008, 0.005, 0.0001],
			["volume", "Volume", 0.0, 1.0, 0.05]]:
		v.add_child(_label(sl[1], 15))
		var s := HSlider.new()
		s.min_value = sl[2]
		s.max_value = sl[3]
		s.step = sl[4]
		s.value = Game.settings[sl[0]]
		var key2: String = sl[0]
		s.value_changed.connect(func(val): Game.set_setting(key2, val))
		v.add_child(s)

	v.add_child(HSeparator.new())
	v.add_child(_label("WASD andar · Shift correr · Ctrl agachar · E usar\nF lanterna · Q arma · Clique atirar · Tab objetivos", 13, Color(0.5, 0.48, 0.45)))
	var menu_btn := Button.new()
	menu_btn.text = "Voltar ao menu principal"
	menu_btn.pressed.connect(_show_title)
	v.add_child(menu_btn)
	var quit := Button.new()
	quit.text = "Sair do jogo"
	quit.pressed.connect(func(): get_tree().quit())
	v.add_child(quit)


# --- ferramenta de desenvolvimento ------------------------------------------------------
# `godot -- --autoshot` inicia o jogo sozinho, tira prints de alguns pontos do mapa
# (com filtros diferentes) em user://shots/ e fecha. Usado para checar o visual sem jogar.

func _autoshot() -> void:
	DirAccess.make_dir_recursive_absolute("user://shots")
	await get_tree().process_frame
	Game.new_run()
	title_screen.visible = false
	_begin_night()
	big_label.modulate.a = 0.0
	var shots := [
		["01_porteira", Vector3(0, 0.1, 44), 0.0, false, {}],
		["02_casa_lanterna", Vector3(0, 0.1, -8), 0.0, true, {}],
		["03_cozinha", Vector3(5.5, 0.1, -17), 0.9, true, {}],
		["04_milharal", Vector3(-5, 0.1, 25), PI / 2, true, {}],
		["05_crt", Vector3(0, 0.1, -8), 0.0, true, {"crt": true}],
		["06_sem_filtros", Vector3(0, 0.1, -8), 0.0, true, {"vhs": false, "crt": false, "dither": false, "res_height": 0, "vertex_snap": false, "affine": false}],
		["07_cativeiro", Vector3(400 - 1.8, 0.1, 1.8), PI * 0.8, false, {}],
	]
	var saved := Game.settings.duplicate()
	enemy.stop()
	for s in shots:
		Game.settings = saved.duplicate()
		for k in s[4]:
			Game.settings[k] = s[4][k]
		_apply_settings()
		player.teleport(s[1], s[2])
		player.flashlight.visible = s[3]
		if s[0] == "02_casa_lanterna":
			enemy.global_position = Vector3(1.5, 0.1, -13.5)
			enemy.rotation.y = PI * 0.9
		for i in 10:
			await get_tree().process_frame
		var img := get_viewport().get_texture().get_image()
		img.save_png("user://shots/%s.png" % s[0])
		print("shot ", s[0])
	Game.settings = saved
	get_tree().quit()
