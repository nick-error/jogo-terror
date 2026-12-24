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

enum St { TITLE, INTRO, DRIVE, PLAYING, PAUSED, CAPTURED, GAMEOVER, WIN, LOADING }

## Modos de vídeo. res = linhas da resolução interna (0 = nativa); post = modo do vhs_crt.gdshader.
const VIDEO_MODES := {
	"vhs":    {"label": "VHS",    "res": 240, "snap": true,  "affine": true,  "dither": false, "post": 1},
	"16mm":   {"label": "16mm",   "res": 360, "snap": false, "affine": false, "dither": false, "post": 2},
	"ps1":    {"label": "PS1",    "res": 240, "snap": true,  "affine": true,  "dither": true,  "post": 0},
	"nenhum": {"label": "Nenhum", "res": 0,   "snap": false, "affine": false, "dither": false, "post": 0},
}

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
var sustos: CasaraoSustos
var intro: RoadIntro
var title_world: TitleScene

var ui: CanvasLayer
var ui_root: Control
var stamina_bar: Control
var _stamina_fill: ColorRect
const STAMINA_W := 160.0
var post_rect: ColorRect
var jammer_rect: ColorRect
var jammer_mat: ShaderMaterial
var _jam := 0.0        ## intensidade atual da falha de sinal (0..1)
var _jam_spike := 0.0  ## pico momentâneo (as "falhadas")
var _jam_force := -1.0 ## dev (prints): força uma intensidade
var vhs_label: Label
var menu_layer: CanvasLayer
var theme_ui: Theme
var title_screen: Control
var card_screen: Control
var world_env: Environment
var world_moon: DirectionalLight3D
var _dark := 0.0  ## 0 = fora, 1 = dentro de casa (sem luz ambiente nem lua)
var note_view: Control
var paper: NotePaper
var note_foot: Label
var _note_i := -1        ## carta aberta pelo TAB (-1 = lendo direto do lugar onde estava)
var pause_menu: PauseMenu
var options: OptionsMenu
var credits: CreditsView
var warning_screen: Control
var end_screen: Control
var captions: Captions
var notices: VBoxContainer
var rec_label: Label
var front: Control     ## textos de ler (menu, história, cartas, fim): acima do filtro, abaixo das legendas
var title_logo: Control
var skip_road_btn: Button
var play_btn: Button
var continue_btn: Button
var loading_label: Label
var _new_asked: Button  ## botão que já avisou que a partida salva vai ser perdida
var hud: Control
var prompt_label: Label
var msg_label: Label
var subs: Control   ## camada das legendas (acima do filtro)
var big_label: Label
var inv_menu: InventoryMenu
var _hurt_t := 0.0  ## tempo desde o último golpe (a vida volta depois de um tempo sem apanhar)
var ammo_label: Label
var vhs_overlay: Control
var vhs_clock: Label
var fade: ColorRect
var blood_root: Control

var _msg_timer := 0.0
var _vhs_seconds := 0.0  ## relógio da fita: segundos desde a meia-noite de 16/12/1998
var _aud := {}  # nome → AudioStreamPlayer (música e ambiências em loop)
var _blood: Array = []
var _flash := 0.0
var _card_callback: Callable


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	randomize()
	theme_ui = UiTheme.make()
	_build_pipeline()
	_build_ui()
	_build_menus()
	Game.settings_changed.connect(_apply_settings)
	Game.message.connect(_show_msg)
	Game.notice.connect(_show_notice)
	Game.binds_changed.connect(_refresh_prompt)
	Game.player_caught.connect(_on_caught)
	Game.player_hit.connect(_on_hit)
	Game.note_opened.connect(_open_note)
	get_window().size_changed.connect(_apply_settings)
	RenderingServer.set_default_clear_color(Color.BLACK)  # barras pretas no 4:3
	for n in ["musica_menu", "musica", "perseguicao", "amb_externo", "amb_interno", "amb_cativeiro", "coracao", "tensao"]:
		_aud[n] = Sfx.loop(n, -80.0)
	_apply_settings()
	_show_title()
	if not Game.dev_run and not Game.progress.saw_warning:
		_show_warning()
	if "--uishot" in OS.get_cmdline_user_args():
		UiShots.run(self)
	if "--carshot" in OS.get_cmdline_user_args():
		_carshot()
	if "--footshot" in OS.get_cmdline_user_args():
		_footshot()
	if "--tireshot" in OS.get_cmdline_user_args():
		_tireshot()
	if "--cageshot" in OS.get_cmdline_user_args():
		_cageshot()
	if "--roofshot" in OS.get_cmdline_user_args():
		_roofshot()
	if "--navprobe" in OS.get_cmdline_user_args():
		_navprobe()
	if "--houseshot" in OS.get_cmdline_user_args():
		_houseshot()
	if "--propshot" in OS.get_cmdline_user_args():
		_propshot()
	if "--r12shot" in OS.get_cmdline_user_args():
		_r12shot()
	if "--r13shot" in OS.get_cmdline_user_args():
		_r13shot()
	if "--tabshot" in OS.get_cmdline_user_args():
		_tabshot()
	if "--huntprobe" in OS.get_cmdline_user_args():
		_huntprobe()
	if "--r15shot" in OS.get_cmdline_user_args():
		_r15shot()
	if "--r16shot" in OS.get_cmdline_user_args():
		_r16shot()
	if "--r17shot" in OS.get_cmdline_user_args():
		_r17shot()
	if "--r18shot" in OS.get_cmdline_user_args():
		_r18shot()
	if "--r19shot" in OS.get_cmdline_user_args():
		_r19shot()
	if "--avoshot" in OS.get_cmdline_user_args():
		_avoshot()
	if "--caixashot" in OS.get_cmdline_user_args():
		_caixashot()
	if "--segredoshot" in OS.get_cmdline_user_args():
		_segredoshot()
	if "--r24shot" in OS.get_cmdline_user_args():
		_r24shot()
	if "--mesashot" in OS.get_cmdline_user_args():
		_mesashot()
	if "--r21shot" in OS.get_cmdline_user_args():
		_r21shot()
	if "--reachprobe" in OS.get_cmdline_user_args():
		_reachprobe()
	if "--doorprobe" in OS.get_cmdline_user_args():
		_doorprobe()
	if "--visualshot" in OS.get_cmdline_user_args():
		VisualShot.run(self)
	if "--screamtest" in OS.get_cmdline_user_args():
		_screamtest()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--soundtest="):
			SoundTest.run(self, arg.get_slice("=", 1))
	if "--monstershot" in OS.get_cmdline_user_args():
		_monstershot()
	if "--drivetest" in OS.get_cmdline_user_args():
		_drivetest()
	elif "--autoshot" in OS.get_cmdline_user_args():
		_autoshot()
	elif "--test21" in OS.get_cmdline_user_args():
		_test21()
	elif "--rondaprobe" in OS.get_cmdline_user_args():
		_rondaprobe()
	elif "--doorlist" in OS.get_cmdline_user_args():
		_doorlist()
	elif "--uitest" in OS.get_cmdline_user_args():
		await UiShots.check_ui(self)
		await SaveTest.check(self)
		get_tree().quit(1 if SelfTest.fails > 0 else 0)
	elif "--savetest" in OS.get_cmdline_user_args():
		SaveTest.run(self)
	elif "--savereplay" in OS.get_cmdline_user_args():
		var part: PackedStringArray = OS.get_cmdline_user_args()[-1].split("/")
		SaveTest.replay(self, int(part[0]), int(part[1]))
	elif "--selftest" in OS.get_cmdline_user_args():
		SelfTest.run(self)
	elif "--bugtest" in OS.get_cmdline_user_args():
		BugTest.run(self)
	elif "--soak" in OS.get_cmdline_user_args():
		Soak.run(self, OS.get_cmdline_user_args()[-1])


# --- pipeline -------------------------------------------------------------------

func _build_pipeline() -> void:
	vp_container = SubViewportContainer.new()
	vp_container.stretch = true
	vp_container.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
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
	post_rect = pr

	# Falha de sinal quando ele te vê (jammer.gdshader). Fica escondido quando amount = 0.
	var jl := CanvasLayer.new()
	jl.layer = 11
	add_child(jl)
	jammer_rect = ColorRect.new()
	jammer_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	jammer_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	jammer_mat = ShaderMaterial.new()
	jammer_mat.shader = preload("res://shaders/jammer.gdshader")
	jammer_rect.material = jammer_mat
	jammer_rect.visible = false
	jl.add_child(jammer_rect)

	menu_layer = CanvasLayer.new()
	menu_layer.layer = 20
	add_child(menu_layer)


func _apply_settings() -> void:
	var s := Game.settings
	var mode: Dictionary = VIDEO_MODES.get(s.video_mode, VIDEO_MODES.vhs)
	_apply_window()
	var win := Vector2(get_window().size)
	# A interface foi desenhada para 720 linhas: em telas maiores (1080p, 4K) ela cresce
	# junto, em vez de virar letra miúda. O mundo 3D fica fora disso (pixels reais).
	var ui_k := maxf(minf(win.y / 720.0, win.x / 960.0), 0.25)
	if not is_equal_approx(get_window().content_scale_factor, ui_k):
		get_window().content_scale_factor = ui_k
	# Proporção 4:3: encolhe a imagem e tudo que vai em cima dela, centralizado.
	var margin := 0.0
	if s.aspect == "4:3":
		margin = maxf((win.x - win.y * 4.0 / 3.0) / 2.0, 0.0)
	for c in [post_rect, ui_root, front]:
		if c:
			c.offset_left = margin / ui_k
			c.offset_right = -margin / ui_k
	vp_container.scale = Vector2.ONE / ui_k
	vp_container.position = Vector2(margin / ui_k, 0.0)
	vp_container.size = Vector2(win.x - 2.0 * margin, win.y)
	var res: int = mode.res
	var shrink := 1 if res == 0 else maxi(1, roundi(win.y / res))
	vp_container.stretch_shrink = shrink
	var eff_h := win.y / shrink
	# Grade do snap = resolução da imagem: o tremor fica sutil (antes era 0,6x e as
	# paredes pulavam demais ao virar a câmera).
	RenderingServer.global_shader_parameter_set("ps1_snap_res", eff_h if mode.snap else 0.0)
	RenderingServer.global_shader_parameter_set("ps1_affine", 0.25 if mode.affine else 0.0)  # leve: 1.0 deixava as paredes "nadando"
	dither_mat.set_shader_parameter("dither_on", mode.dither)
	dither_mat.set_shader_parameter("brightness", minf(s.brightness, 1.4))  # teto: nem no máximo dá para jogar sem lanterna
	post_mat.set_shader_parameter("mode", mode.post)
	post_mat.set_shader_parameter("crt_on", s.crt)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(s.volume, 0.001)))
	_apply_sub_style()


## Tela cheia, sincronia e limite de FPS. Só mexe no que mudou (trocar o modo da janela
## dispara size_changed, que chama _apply_settings de novo).
func _apply_window() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var s := Game.settings
	Engine.max_fps = s.fps_cap
	var vs := DisplayServer.VSYNC_ENABLED if s.vsync else DisplayServer.VSYNC_DISABLED
	if DisplayServer.window_get_vsync_mode() != vs:
		DisplayServer.window_set_vsync_mode(vs)
	if Game.dev_run:
		return  # testes e prints: janela de 1280x720 sempre
	var full := DisplayServer.window_get_mode() in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]
	if full != s.fullscreen and not _mode_pending:
		_mode_pending = true
		_switch_mode.call_deferred(s.fullscreen)


var _mode_pending := false

## Troca de modo fora do meio do quadro e confere depois: se a área de desenho não
## acompanhou a janela (imagem num canto, mouse deslocado), força o tamanho real.
func _switch_mode(fullscreen: bool) -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)
	for i in 3:
		await get_tree().process_frame
	_mode_pending = false
	var real := DisplayServer.window_get_size()
	if get_window().size != real:
		get_window().size = real
	_apply_settings()


## Tamanho e fundo das legendas (falas, avisos e prompt), conforme as opções.
func _apply_sub_style() -> void:
	if msg_label == null:
		return
	var fs := Game.sub_font_size()
	msg_label.add_theme_font_size_override("font_size", fs)
	msg_label.add_theme_stylebox_override("normal", Game.sub_box())
	_fit_msg()
	prompt_label.add_theme_font_size_override("font_size", fs - 4)


# --- mundo ------------------------------------------------------------------------

func _new_world(world_name: String) -> void:
	_free_world()
	world = Node3D.new()
	world.name = world_name
	vp.add_child(world)
	Sfx.world_root = world
	if prompt_label:
		_show_prompt("")  # nada de "[E] Sair" sobrando de um mundo anterior
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = preload("res://shaders/ceu.gdshader")
	sky_mat.set_shader_parameter("lua", Tex.texture("lua"))
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_32  # não é usado para iluminar
	env.sky = sky
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.25, 0.3, 0.45)
	env.ambient_light_energy = 0.45
	env.fog_enabled = true
	env.fog_light_color = Color(0.02, 0.025, 0.04)
	env.fog_density = 0.055
	env.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	world_env = env

	var moon := DirectionalLight3D.new()
	world_moon = moon
	moon.light_color = Color(0.55, 0.62, 0.9)
	moon.light_energy = 0.32
	moon.rotation_degrees = Vector3(-50, 30, 0)
	world.add_child(moon)


func _build_title_world() -> void:
	_new_world("Menu")
	title_world = TitleScene.new()
	world.add_child(title_world)
	title_world.build()


func _build_intro_world() -> void:
	_new_world("Estrada")
	intro = RoadIntro.new()
	world.add_child(intro)
	intro.build()
	intro.attacked.connect(func():
		_flash = 0.9
		_spawn_blood())
	intro.recording_started.connect(func(): Game.recording = true)
	intro.finished.connect(_on_intro_finished, CONNECT_ONE_SHOT)  # pular no meio do ataque emitia 2x
	intro.prompt_changed.connect(_show_prompt)


func _build_world() -> void:
	_new_world("Sitio")

	# Cativeiros antes do sítio: o porão fica colado na casa e entra no navmesh do sítio.
	cativeiros = CaptivityBuilder.new()
	world.add_child(cativeiros)
	cativeiros.build()
	cativeiros.escaped.connect(_on_escaped)
	cativeiros.porao_escaped.connect(_on_porao_escaped)

	sitio = SitioBuilder.new()
	Sfx.indoor_test = sitio.is_interior
	world.add_child(sitio)
	sitio.build()
	sitio.truck_used.connect(_on_win)
	sitio.casa.house_opened.connect(_on_house_opened)
	cativeiros.lock_porao()
	_cull_small(sitio)
	_cull_small(cativeiros)

	player = Player.new()
	world.add_child(player)
	player.prompt_changed.connect(_show_prompt)

	enemy = CorpoSeco.new()
	world.add_child(enemy)
	enemy.setup(player, sitio.patrol_points)
	enemy.reset_to(sitio.enemy_spawn)
	var dir := Diretor.new()
	world.add_child(dir)
	dir.setup(enemy, player)
	sustos = CasaraoSustos.new()
	world.add_child(sustos)
	sustos.setup(sitio.casa, player, enemy)


## Objeto pequeno some de longe (25 cm a ~9 m, 50 cm a ~18 m): nessa distância ele tem poucos
## pixels, no escuro, e quase sempre está atrás de parede, que o Godot desenha do mesmo jeito.
## O que brilha (itens, lâmpadas) fica de fora.
func _cull_small(root: Node) -> void:
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var m := n as MeshInstance3D
		if m.mesh == null or m.visibility_range_end > 0.0:
			continue
		var mat := m.material_override if m.material_override else m.get_active_material(0)
		if not mat is ShaderMaterial or float((mat as ShaderMaterial).get_shader_parameter("emission") or 0.0) > 0.0:
			continue
		var size := (m.global_transform * m.get_aabb()).size
		var big := maxf(size.x, maxf(size.y, size.z))
		if big < 1.0:
			m.visibility_range_end = maxf(8.0, big * 36.0)


func _free_world() -> void:
	if world:
		# Tira da árvore já (não só no fim do frame) para o próximo mundo não
		# disputar câmera/luzes com o antigo.
		vp.remove_child(world)
		world.queue_free()
		world = null
		Sfx.world_root = null
	player = null
	enemy = null
	intro = null
	title_world = null


# --- fluxo -------------------------------------------------------------------------

## Animações do fluxo (abertura, captura, acordar, fim). Voltar ao menu cancela todas:
## antes elas continuavam por cima do título (tela preta, letreiro da estrada) e a noite 1
## podia começar sozinha. Tween cancelado não emite `finished`, então quem estava no
## `await` dele simplesmente para ali.
var _flow: Array[Tween] = []
var _flow_id := 0  ## muda a cada volta ao menu; quem espera por timer confere se ainda é o mesmo


func _flow_tween() -> Tween:
	_flow = _flow.filter(func(t: Tween): return t.is_valid())
	var tw := create_tween()
	_flow.append(tw)
	return tw


func _cancel_flow() -> void:
	_flow_id += 1
	for t in _flow:
		t.kill()
	_flow.clear()
	for c in fade.get_children():
		c.queue_free()
	big_label.modulate.a = 0.0
	msg_label.text = ""
	note_view.visible = false
	if inv_menu.visible:
		inv_menu.toggle()


func _show_title() -> void:
	_cancel_flow()
	st = St.TITLE
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build_title_world()
	hud.visible = false
	pause_menu.visible = false
	options.visible = false
	end_screen.visible = false
	card_screen.visible = false
	_clear_texts()
	skip_road_btn.visible = Game.progress.reached_house
	_refresh_continue()
	title_screen.visible = true
	UiTheme.focus_first(title_screen)  # dá para jogar o menu só com o teclado
	fade.color.a = 0.0
	_apply_settings()


func _start_game() -> void:
	title_screen.visible = false
	_free_world()  # a história é na tela preta
	Game.new_run()
	_show_card("Sítio São Bento, interior de Minas. 1998.\n\n" +
		"Dizem que o velho Bento batia na própria mãe. Quando ele morreu, a terra não quis o corpo. " +
		"Cuspiu de volta. A carne secou no osso, e ele continua lá, cuidando do sítio.\n\n" +
		"Caio grava vídeos de lugares abandonados. Pegou a caminhonete do tio emprestada, a câmera, " +
		"e saiu depois do jantar.\n\n" +
		"Ninguém filma o Sítio São Bento de dia. Não tem graça.", _start_drive)


## Quem já chegou à casa uma vez pode começar direto na noite 1 (menu e tela final).
func _start_at_house() -> void:
	title_screen.visible = false
	end_screen.visible = false
	fade.color.a = 1.0
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_free_world()
	Game.new_run()
	Game.captures = 1
	for i in 2:
		await get_tree().process_frame  # a tela preta aparece antes da construção travar o quadro
	_begin_night()


## "Continuar": monta a mesma casa (mesma semente) e refaz o que já estava feito.
func _continue_game() -> void:
	var d := SaveGame.read()
	if d.is_empty():
		_refresh_continue()
		return
	title_screen.visible = false
	st = St.LOADING
	fade.color.a = 1.0
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_free_world()
	loading_label.visible = true
	for i in 2:
		await get_tree().process_frame  # a tela preta aparece antes da construção travar o quadro
	Game.new_run()
	Game.run_seed = d.jogo.run_seed
	_build_world()
	await SaveGame.restore(self, d)
	loading_label.visible = false
	_clear_texts()
	hud.visible = true
	inv_menu.visible = false
	st = St.PLAYING
	_apply_settings()
	SaveGame.reset_clock(true)
	player.input_enabled = true
	_big_text("NOITE %d" % Game.night())
	create_tween().tween_property(fade, "color:a", 0.0, 1.5)


## Com partida salva: "Continuar" em primeiro, e começar do zero pede um segundo clique.
func _refresh_continue() -> void:
	var has := SaveGame.exists()
	continue_btn.visible = has
	for b in [play_btn, skip_road_btn]:
		b.text = b.get_meta("text")
	if has:
		play_btn.text = "Nova partida"
	_new_asked = null


## Devolve true quando já pode começar do zero (sem partida salva, ou no segundo clique).
func _confirm_new(btn: Button) -> bool:
	if not SaveGame.exists() or _new_asked == btn:
		return true
	_refresh_continue()
	_new_asked = btn
	btn.text = "Perder a partida salva? Escolha de novo"
	return false


func _start_drive() -> void:
	_build_intro_world()
	hud.visible = true
	_vhs_seconds = 23.0 * 3600 + 41 * 60  # a mesma hora do letreiro
	inv_menu.visible = false
	st = St.DRIVE
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_apply_settings()
	# Respiro entre a história e a estrada: tela preta só com o motor, um letreiro de
	# lugar/hora e a imagem surgindo devagar. O carro só responde depois disso.
	var it := intro
	it.input_enabled = false
	fade.color.a = 1.0
	var place := UiTheme.label("Estrada do São Bento\n16 de dezembro de 1998 · 23:41", 24, Color(0.75, 0.72, 0.65), UiTheme.TYPE)
	place.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	place.grow_horizontal = Control.GROW_DIRECTION_BOTH
	place.grow_vertical = Control.GROW_DIRECTION_BOTH
	place.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	place.modulate.a = 0.0
	front.add_child(place)
	var tw := _flow_tween()
	tw.tween_interval(1.5)
	tw.tween_property(place, "modulate:a", 1.0, 1.2)
	tw.tween_interval(2.3)
	tw.tween_property(place, "modulate:a", 0.0, 1.0)
	tw.tween_property(fade, "color:a", 0.0, 2.5)
	await tw.finished
	place.queue_free()
	if intro == it and intro.phase == RoadIntro.Phase.DRIVE:
		intro.input_enabled = true


func _on_intro_finished() -> void:
	if st == St.PAUSED:
		_set_paused(false)
	fade.color.a = 1.0
	var flow := _flow_id
	await get_tree().create_timer(1.5).timeout
	# Pausou nesse meio tempo: espera (antes a noite começava com o menu de pausa aberto e,
	# ao despausar, o jogo voltava para a estrada que não existe mais).
	while st == St.PAUSED and flow == _flow_id:
		await get_tree().process_frame
	if flow != _flow_id:
		return
	# A captura da estrada é a 1ª: acorda no porão (cativeiro 0).
	Game.captures = 1
	_begin_night()


func _begin_night() -> void:
	_build_world()
	hud.visible = true
	st = St.PLAYING
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	enemy.stop()
	player.teleport(cativeiros.spawns[0], cativeiros.spawn_yaws[0])
	_apply_settings()
	_set_night_clock()
	Game.set_progress("reached_house")
	Game.hp = Game.MAX_HP
	# Acorda sem nada: lanterna e câmera ficaram em cima do barril, fora da jaula.
	Game.gear_lost = true
	Game.recording = false
	player.flashlight.visible = false
	_wake_up("NOITE 1", "QUE PORR... o que era aquilo?!\nOnde eu tô?? Eu tô... preso?!")
	SaveGame.reset_clock()
	SaveGame.save(self, true)


## Cada captura custa um dia inteiro: ele acorda na madrugada seguinte.
func _set_night_clock() -> void:
	_vhs_seconds = Game.night() * 86400.0 + 3 * 3600 + 12 * 60


## Acordar no cativeiro: começa deitado de lado, pisca algumas vezes (o preto abre e fecha),
## senta e levanta. O "NOITE N" aparece enquanto ele se levanta; só então o jogador anda.
func _wake_up(title: String, msg: String) -> void:
	var p := player
	p.input_lock = true
	p.scripted_head = true
	p.head.position.y = 0.28          # cabeça no colchão
	p.head.rotation.x = 0.15
	p.cam.rotation.z = 1.25           # deitado de lado: o mundo torto
	fade.color.a = 1.0
	var tw := _flow_tween()
	# Olhos abrindo e fechando.
	for a in [0.55, 0.95, 0.35, 0.8, 0.0]:
		tw.tween_property(fade, "color:a", a, 0.55).set_trans(Tween.TRANS_SINE)
		tw.tween_interval(0.25)
	await tw.finished
	if not is_instance_valid(p) or p != player:
		return
	# Senta (vira a cabeça para o normal) e levanta.
	Sfx.play("passo", -16.0)
	_big_text(title)
	tw = _flow_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(p.cam, "rotation:z", 0.0, 1.4)
	tw.tween_property(p.head, "position:y", 0.95, 1.4)
	tw.tween_property(p.head, "rotation:x", -0.1, 1.4)
	tw.chain().tween_property(p.head, "position:y", Player.STAND_H - Player.EYE_OFFSET, 1.0)
	tw.parallel().tween_property(p.head, "rotation:x", 0.0, 1.0)
	await tw.finished
	if not is_instance_valid(p) or p != player:
		return
	p.scripted_head = false
	p._pitch = 0.0
	p.input_lock = false
	p.input_enabled = st == St.PLAYING or st == St.PAUSED
	_show_msg(msg)


## Rodada 13 (Nick): dentro de casa é BREU. Sem luz ambiente e sem lua (a lua não tem
## sombra, atravessava o telhado): só as lâmpadas fracas e a lanterna. Mesmo com o brilho
## no máximo não dá para andar sem lanterna. O cativeiro trancado fica como era (dá para
## achar a lanterna em cima do barril).
func _update_darkness(delta: float) -> void:
	if world_env == null or not is_instance_valid(world_moon):
		return
	var inside := false
	if st in [St.PLAYING, St.CAPTURED, St.PAUSED] and player and sitio:
		var pos := player.global_position
		# Os dutos correm por fora das paredes, mas são tão escuros quanto a casa.
		inside = (sitio.is_interior(pos) or player.in_vent != null) and not _in_captivity(pos)
	_dark = move_toward(_dark, 1.0 if inside else 0.0, delta * 1.5)
	world_env.ambient_light_energy = lerpf(0.45, 0.0, _dark)
	world_moon.light_energy = lerpf(0.32, 0.0, _dark)


func _open_note(text: String) -> void:
	if st != St.PLAYING or player == null:
		return
	_note_i = -1
	msg_label.text = ""  # a fala não fica em cima do papel
	_show_note(text)


func _show_note(text: String) -> void:
	paper.label.text = text
	paper.reset_size()  # o CenterContainer devolve o tamanho certo para a carta nova
	paper.queue_redraw()
	note_view.visible = true
	player.input_enabled = false
	var many := _note_i >= 0 and Game.letters.size() > 1
	note_foot.text = ("Carta %d de %d     %s / %s trocar     %s guardar" % [_note_i + 1, Game.letters.size(),
		Game.key_text("esquerda"), Game.key_text("direita"), Game.key_text("interagir")]) if many \
		else "%s guardar" % Game.key_text("interagir")
	Sfx.play("papel", -10.0)


## TAB > cartas: relê as que já achou (o jogo não pausa).
func _open_letters() -> void:
	if Game.letters.is_empty() or player == null or not player.input_enabled:
		return
	inv_menu.toggle()
	msg_label.text = ""
	_note_i = Game.letters.size() - 1
	_show_note(Game.letters[_note_i])


func _close_note() -> void:
	note_view.visible = false
	if player and st == St.PLAYING:
		player.input_enabled = true


func _show_card(text: String, then: Callable) -> void:
	st = St.INTRO
	card_screen.visible = true
	var l := card_screen.get_node("Texto") as Label
	l.text = text
	_card_callback = then
	# O texto vai sendo "datilografado"; o 1º clique mostra tudo, o 2º continua.
	l.visible_ratio = 0.0
	_card_tw = create_tween()
	_card_tw.tween_property(l, "visible_ratio", 1.0, text.length() / 48.0)


var _card_tw: Tween

func _card_click() -> void:
	if _card_tw and _card_tw.is_running():
		_card_tw.kill()
		(card_screen.get_node("Texto") as Label).visible_ratio = 1.0
	else:
		_close_card()


func _close_card() -> void:
	if _card_tw:
		_card_tw.kill()
	card_screen.visible = false
	var cb := _card_callback
	_card_callback = Callable()
	if cb.is_valid():
		cb.call()


func _on_caught() -> void:
	if st != St.PLAYING:
		return
	st = St.CAPTURED
	note_view.visible = false
	if inv_menu.visible:
		inv_menu.toggle()
	player.abort_minigame()
	player.input_lock = true
	if player.hidden_in != null:
		player.hidden_in.exit(player)  # arrancado do esconderijo
	_show_prompt("")
	if Game.held == "revolver":
		Game.hold("")  # larga a arma (guarda) ao ser pego
	player.gun_out = false
	player.gun_model.visible = false
	if not await _capture_scene():
		return
	Game.captures += 1
	Game.hp = Game.MAX_HP
	if Game.captures >= Game.MAX_CAPTURES:
		_game_over()
		return
	Game.aggression += 1
	sitio.add_bandage()  # mais uma bandagem escondida a cada noite nova
	sitio.armadilhas.place(Game.night())  # e as armadilhas dele mudam de lugar
	var idx := Game.captures - 1
	cativeiros.keep_tool = idx > 0 and Game.has_item(CaptivityBuilder.DATA[idx].item)
	enemy.stop()
	enemy.global_position = sitio.enemy_spawn
	player.teleport(cativeiros.spawns[idx], cativeiros.spawn_yaws[idx])
	player.input_hook = Callable()
	player.cam.fov = Game.settings.fov
	st = St.PLAYING
	_set_night_clock()
	_wake_up("NOITE %d" % Game.night(), cativeiros.intro_text(idx))
	SaveGame.save(self, true)  # a noite perdida já fica gravada


## Espera `dur` segundos da cena da captura chamando `each(t)` a cada quadro. Pausa junto com
## o jogo. Devolve false se o jogador saiu para o menu no meio.
func _scene_wait(dur: float, each := Callable()) -> bool:
	var t := 0.0
	var flow := _flow_id  # voltou ao menu no meio (mesmo que já tenha começado outra partida)
	while t < dur:
		await get_tree().process_frame
		if not is_instance_valid(player) or flow != _flow_id:
			return false
		if st == St.PAUSED:
			continue
		if st != St.CAPTURED:
			return false
		t += get_process_delta_time()
		if each.is_valid():
			each.call(t)
	return true


## Rodada 21: a captura em três tempos. Cara a cara com ele, um corte seco para o preto, e
## você abre os olhos no chão sendo arrastado pelo corredor. Na 5ª captura não há arrasto:
## o preto não abre mais.
func _capture_scene() -> bool:
	var p := player
	var e := enemy
	e.drag_speed = 0.0
	var to_e := e.global_position - p.global_position
	to_e.y = 0.0
	var dir := to_e.normalized() if to_e.length() > 0.05 else -p.global_basis.z
	var yaw0 := p.rotation.y
	var yaw1 := atan2(-dir.x, -dir.z)
	if Game.has_item("lanterna"):
		p.flashlight.visible = true  # é a luz que mostra o rosto dele
	Sfx.play("jumpscare", 2.0, 0.05)
	Sfx.play("baque", 2.0)
	_flash = 0.4  # clarão menor que o do golpe: o rosto tem que aparecer
	_spawn_blood()
	var from := e.global_position
	var close := p.global_position + dir * maxf(minf(to_e.length(), 1.3), 1.0)
	close.y = from.y
	var ok: bool = await _scene_wait(1.15, func(t: float):
		var k := clampf(t / 0.22, 0.0, 1.0)
		e.global_position = from.lerp(close, k)
		e.rotation.y = lerp_angle(e.rotation.y, atan2(dir.x, dir.z), k)
		p.rotation.y = lerp_angle(yaw0, yaw1, k)
		var face := e.head_n.global_position + Vector3.UP * 0.1 - p.cam.global_position
		p.head.rotation.x = lerpf(p.head.rotation.x, atan2(face.y, Vector2(face.x, face.z).length()), k)
		p.cam.fov = lerpf(Game.settings.fov, 44.0, clampf(t / 1.1, 0.0, 1.0))
		p.cam.rotation.z = sin(t * 47.0) * 0.02)
	if not ok:
		return false
	fade.color.a = 1.0
	Sfx.play("golpe", 2.0)
	if not await _scene_wait(1.3):
		return false
	p.cam.fov = Game.settings.fov
	p.cam.rotation.z = 0.0
	p.flashlight.visible = false
	if Game.captures + 1 >= Game.MAX_CAPTURES:
		return true
	# Arrastado pelo corredor do térreo: bochecha no chão, ele de costas te puxando.
	var a := Vector3(1.5, 0.06, -18.9)
	p.teleport(a, PI / 2.0)
	p.scripted_head = true
	p.head.position.y = 0.3
	p.head.rotation.x = 0.34
	p.cam.rotation.z = 0.42
	e.global_position = a + Vector3(-1.9, 0.05, 0)
	e.rotation.y = PI / 2.0  # anda para -X
	e.velocity = Vector3.ZERO
	e.drag_speed = 1.15
	var lamp := OmniLight3D.new()  # luz fraca só da cena: sem ela o corredor é breu
	lamp.light_color = Color(1.0, 0.62, 0.35)
	lamp.light_energy = 1.3
	lamp.omni_range = 4.5
	world.add_child(lamp)
	var pull := [0]
	blood_root.visible = false
	ok = await _scene_wait(3.4, func(t: float):
		# Puxões: anda aos trancos, não deslizando.
		var x := e.global_position.x + 1.9 + sin(t * 5.0) * 0.07
		p.global_position = Vector3(x, a.y, a.z)
		p.cam.rotation.z = 0.42 + sin(t * 2.5) * 0.06
		lamp.global_position = Vector3(x - 1.5, 1.5, a.z + 0.45)
		# Os olhos abrem, pesam, abrem de novo e fecham de vez.
		fade.color.a = clampf(0.28 - sin(t / 3.4 * TAU * 1.5 - 0.6) * 0.72, 0.0, 1.0) if t < 3.1 else 1.0
		if int(t / 0.85) > pull[0]:
			pull[0] = int(t / 0.85)
			Sfx.play(Sfx.pick("arrastar") if Sfx.has_any("arrastar") else "madeira", -10.0, 0.15))
	lamp.queue_free()
	blood_root.visible = true
	if is_instance_valid(e):
		e.drag_speed = 0.0
	if not ok:
		return false
	fade.color.a = 1.0
	p.scripted_head = false
	p.cam.rotation.z = 0.0
	return await _scene_wait(0.8)


## 1º golpe do Corpo-Seco: dói, empurra para longe dele e deixa a tela avermelhada
## até a vida voltar. Se estava escondido, é arrancado do esconderijo.
func _on_hit(from: Vector3) -> void:
	if st != St.PLAYING or player == null:
		return
	if note_view.visible:
		_close_note()
	player.abort_minigame()
	if player.hidden_in != null:
		player.hidden_in.exit(player)
	var away := player.global_position - from
	away.y = 0.0
	away = away.normalized() if away.length() > 0.01 else -player.global_transform.basis.z
	if player.in_vent != null:
		player.velocity = away * 2.0  # no duto: tranco curto, sem pular (batia no teto)
	else:
		player.velocity = away * 7.0 + Vector3.UP * 2.5  # tranco para trás
	player.rotation.y += randf_range(-0.25, 0.25)    # cabeça vira com o tapa
	Sfx.play("golpe", 0.0, 0.1)
	_flash = 0.7
	_spawn_blood()
	_hurt_t = 0.0


## Larga um item no chão, na frente do jogador. Não faz barulho para o Corpo-Seco.
func _drop_item(id: String) -> void:
	if player == null or player.hidden_in != null:
		return
	var fwd := -player.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var space := player.get_world_3d().direct_space_state
	# Colado numa parede/porta/grade: larga antes dela (o item caía do outro lado).
	var mid := player.global_position + Vector3.UP * 0.8
	var ahead := PhysicsRayQueryParameters3D.create(mid, mid + fwd * 0.75, 1 | Door.LAYER)
	ahead.exclude = [player.get_rid()]
	var wall := space.intersect_ray(ahead)
	var from := mid + fwd * 0.6
	if wall:
		from = mid + fwd * maxf(mid.distance_to(wall.position) - 0.15, 0.0)
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 5.0, 1 | Door.LAYER)
	q.exclude = [player.get_rid()]
	var hit := space.intersect_ray(q)
	var at: Vector3 = hit.position if hit else player.global_position
	Game.take_item(id)
	ItemDrop.spawn(world, id, at, player.rotation.y)
	Sfx.play("pano", -12.0, 0.2)  # só o jogador ouve (não emite barulho)


## Porta do porão arrombada: ele já está dentro da casa. O Corpo-Seco volta a andar,
## longe dali, e ouve o barulho da porta.
func _on_porao_escaped() -> void:
	enemy.reset_to(sitio.farthest_patrol_point(player.global_position, true))
	var flow := _flow_id
	await get_tree().create_timer(1.5).timeout
	if enemy and flow == _flow_id:
		Game.emit_noise(player.global_position, CaptivityBuilder.DATA[0].barulho)


## Abriu uma saída do casarão: a partir de agora o Corpo-Seco também anda lá fora.
func _on_house_opened() -> void:
	Game.house_open = true
	sitio.open_outside()
	if enemy:
		enemy.patrol_points = sitio.patrol_points


## Está preso num cativeiro? (os de longe, ou o porão ainda trancado)
func _in_captivity(pos: Vector3) -> bool:
	return pos.x > 300.0 or (cativeiros != null and cativeiros.in_porao(pos) and not cativeiros.porao_opened)


func _on_escaped(spawn: Vector3, yaw: float, noise: float) -> void:
	player.input_enabled = false
	var tw := _flow_tween()
	tw.tween_property(fade, "color:a", 1.0, 0.6)
	await tw.finished
	# Itens largados no cativeiro (precisa de uma mão livre para sair de lá) vêm junto, no
	# chão em volta: não dá para voltar lá, e uma chave perdida travava o jogo.
	var k := 0
	for it in get_tree().get_nodes_in_group("item_drop"):
		if it.global_position.x > 300.0 and not it.is_queued_for_deletion():
			var at := spawn + Vector3(-0.35 + 0.35 * (k % 3), 0.4, -0.25 + 0.4 * (k / 3))
			var hit := player.get_world_3d().direct_space_state.intersect_ray(
				PhysicsRayQueryParameters3D.create(at, at + Vector3.DOWN, 1))
			at.y = (hit.position.y if hit else spawn.y - 0.1)
			if absf(at.y) < 0.03 and ItemDrop.HOUSE.has_point(Vector2(at.x, at.z)):
				at.y = ItemDrop.GROUND_FLOOR_TOP  # piso visível do térreo (senão fica enterrado)
			at.y += ItemModels.size_of(it.get_meta("id")).y / 2.0
			it.global_position = at
			k += 1
	player.teleport(spawn, yaw)
	enemy.reset_to(sitio.farthest_patrol_point(spawn, true))
	player.input_enabled = true
	_flow_tween().tween_property(fade, "color:a", 0.0, 1.0)
	var flow := _flow_id
	await get_tree().create_timer(0.8).timeout
	if flow == _flow_id:
		Game.emit_noise(spawn, noise)


func _on_win() -> void:
	if st != St.PLAYING:
		return
	st = St.WIN
	SaveGame.erase()
	player.input_lock = true
	enemy.stop()
	Sfx.play("motor", 0.0, 0.0)
	var tw := _flow_tween()
	tw.tween_property(fade, "color:a", 1.0, 2.5)
	await tw.finished
	_free_world()
	hud.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Game.set_progress("escaped")
	_end_screen("VOCÊ FUGIU", "O sítio ficou para trás. A fita continua gravando.")


func _game_over() -> void:
	st = St.GAMEOVER
	SaveGame.erase()
	_free_world()
	hud.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_end_screen("ELE FICOU COM VOCÊ", "A terra também não vai te aceitar.")


func _end_screen(title: String, sub: String) -> void:
	st = St.INTRO
	fade.color.a = 0.0
	_clear_texts()
	(end_screen.get_node("V/Titulo") as Label).text = title
	(end_screen.get_node("V/Sub") as Label).text = sub
	var t := int(Game.play_time)
	(end_screen.get_node("V/Dados") as Label).text = "Noites no sítio   %d\nCartas achadas    %d de %d\nTempo na casa     %d min %02d s" % [
		mini(Game.night(), Game.MAX_CAPTURES - 1), Game.letters.size(), CasaraoExtras.NOTES.size(), t / 60, t % 60]
	end_screen.visible = true
	UiTheme.focus_first(end_screen)


# --- input ---------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	# Encaminha mouse e teclas de ação para o jogador (ver Player.handle_input).
	if event is InputEventKey and event.pressed and not event.echo and (event.physical_keycode == KEY_F11 \
			or (event.physical_keycode == KEY_ENTER and event.alt_pressed)):
		Game.set_setting("fullscreen", not Game.settings.fullscreen)
		get_viewport().set_input_as_handled()
		return
	if event.is_action("pausa") or event.is_action("inventario"):
		return
	if st == St.PLAYING and note_view and note_view.visible:
		if _note_i >= 0 and (event.is_action_pressed("esquerda") or event.is_action_pressed("direita")):
			_note_i = posmod(_note_i + (1 if event.is_action_pressed("direita") else -1), Game.letters.size())
			_show_note(Game.letters[_note_i])
		elif event.is_action_pressed("interagir") or event.is_action_pressed("atirar") \
				or (event is InputEventMouseButton and event.pressed):
			_close_note()
			get_viewport().set_input_as_handled()
		return
	if st == St.PLAYING and player:
		player.menu_open = inv_menu.visible
		player.handle_input(event)
	elif st == St.DRIVE and intro:
		intro.handle_input(event)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pausa") and (options.back() or credits.back() or pause_menu.back()):
		get_viewport().set_input_as_handled()
		return
	if st == St.INTRO:
		if end_screen.visible:
			return
		if event.is_action_pressed("interagir") or event.is_action_pressed("atirar") \
				or (event is InputEventKey and event.pressed and event.physical_keycode in [KEY_ENTER, KEY_SPACE]):
			get_viewport().set_input_as_handled()
			_card_click()
		return
	if event.is_action_pressed("pausa"):
		if st in [St.PLAYING, St.CAPTURED, St.DRIVE]:
			_set_paused(true)
		elif st == St.PAUSED:
			_set_paused(false)
		get_viewport().set_input_as_handled()
	elif st == St.PLAYING or st == St.DRIVE:
		# DEV: F9 congela/descongela o Corpo-Seco para testar sem perseguição.
		if Game.DEV_KEYS and event is InputEventKey and event.pressed and not event.echo \
				and event.physical_keycode == KEY_F9 and enemy and st == St.PLAYING:
			enemy.frozen = not enemy.frozen
			# Ao congelar volta ao estado de patrulha (some a música de perseguição).
			enemy._set_state(CorpoSeco.S.PATROL)
			_show_msg("[DEV] Corpo-Seco congelado (F9)" if enemy.frozen else "[DEV] Corpo-Seco solto (F9)")
			get_viewport().set_input_as_handled()
			return
		if st == St.PLAYING and note_view.visible:
			pass  # lendo uma carta: o TAB não abre por cima
		elif st == St.PLAYING and player and player.is_busy() \
				and not event is InputEventMouse and not event.is_action("inventario"):
			pass  # no meio de minijogo/ferramenta não troca nem larga o item que está em uso
		elif st == St.PLAYING and inv_menu.handle(event):
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("inventario") and st == St.PLAYING:
			inv_menu.toggle()
		elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


var _state_before_pause: St = St.PLAYING

func _set_paused(p: bool) -> void:
	if p:
		if SaveGame.calm(self):
			SaveGame.save(self, true)
		_state_before_pause = st
		st = St.PAUSED
		get_tree().paused = true
		pause_menu.open(_state_before_pause == St.DRIVE)
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		st = _state_before_pause
		get_tree().paused = false
		pause_menu.visible = false
		options.visible = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Trocou de janela no meio do jogo: pausa (senão ele te pega enquanto você responde alguém).
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and not Game.dev_run and Game.settings.focus_pause \
			and st in [St.PLAYING, St.DRIVE]:
		_set_paused(true)


# --- por frame --------------------------------------------------------------------------

func _process(delta: float) -> void:
	_msg_timer -= delta
	msg_label.modulate.a = clampf(_msg_timer, 0.0, 1.0)
	msg_label.visible = msg_label.text != "" and not inv_menu.visible  # sem texto, sem tarja
	notices.visible = not inv_menu.visible and not note_view.visible
	subs.visible = hud.visible or st == St.DRIVE
	_flash = move_toward(_flash, 0.0, delta * 0.6)
	# Machucado (rodada 14, Nick): SEM tom vermelho fixo na tela; só manchas de sangue
	# paradas nas bordas da lente, mais manchas quanto menos vida. O clarão vermelho
	# do golpe (_flash) continua, e some sozinho.
	_update_stains(Game.hp if st in [St.PLAYING, St.PAUSED] else Game.MAX_HP)
	_update_darkness(delta)
	_update_stamina(delta)
	post_mat.set_shader_parameter("flash", _flash * (0.3 if Game.settings.reduce_flash else 1.0))
	_update_blood(delta)
	_mix_audio(delta)
	_ambient_events(delta)
	vhs_overlay.visible = Game.settings.video_mode == "vhs" and Game.recording \
		and st in [St.DRIVE, St.PLAYING, St.PAUSED, St.CAPTURED]
	if world and (player or intro) and not get_tree().paused:
		_vhs_seconds += delta
		if st == St.PLAYING:
			Game.play_time += delta
			SaveGame.tick(self, delta)
		var t := int(_vhs_seconds)
		var h := (t / 3600) % 24
		vhs_clock.text = "DEZ. %d 1998\n%s %d:%02d:%02d" % [16 + t / 86400, "AM" if h < 12 else "PM",
			12 if h % 12 == 0 else h % 12, (t / 60) % 60, t % 60]
		rec_label.modulate.a = 1.0 if t % 2 == 0 else 0.25  # a luz de gravação pisca
		_watch_sounds()
		ammo_label.visible = player != null and player.gun_out
		ammo_label.text = "BALAS %d" % Game.ammo


## Música e ambiência por contexto: menu, estrada, externo, interno, cativeiro,
## perseguição. Cada canal desliza até o volume-alvo (crossfade simples).
func _mix_audio(delta: float) -> void:
	var off := -80.0
	var target := {"musica_menu": off, "musica": off, "perseguicao": off,
		"amb_externo": off, "amb_interno": off, "amb_cativeiro": off, "coracao": off, "tensao": off}
	_aud.coracao.pitch_scale = 1.0
	var music_db := linear_to_db(maxf(Game.settings.music, 0.001))
	var room := "fora"
	var cut_music := false
	var playing := st in [St.PLAYING, St.CAPTURED] or (st == St.PAUSED and _state_before_pause != St.DRIVE and player != null)
	if st == St.TITLE:
		target.musica_menu = 4.0 + music_db
	elif (st == St.DRIVE or (st == St.PAUSED and _state_before_pause == St.DRIVE)) and intro:
		if intro.phase in [RoadIntro.Phase.WAIT_CAMERA, RoadIntro.Phase.EMPTY, RoadIntro.Phase.LOOK_DOWN] or intro.tension:
			target.coracao = -6.0
		elif intro.phase == RoadIntro.Phase.ON_FOOT:
			target.musica = -26.0 + music_db
		# Dentro do carro: sem música por enquanto (só o motor; ver RoadIntro.in_car_quiet).
	elif playing and player and enemy:
		var pos := player.global_position
		# Quarto do bebê (rodada 17): silêncio total, só a caixinha de música.
		var baby := sitio.casa.oeste.in_baby_room(pos)
		if _in_captivity(pos):
			target.amb_cativeiro = -4.0
			room = "cativeiro"
		elif baby:
			room = "casa"
		elif sitio.is_interior(pos) or player.in_vent != null:
			target.amb_interno = 6.0
			room = "porao" if pos.y < -1.5 else "casa"
		else:
			target.amb_externo = 4.0
		# Música: perseguição ALTA enquanto ele te vê e até 2 s depois de te perder;
		# depois uma tensão média enquanto ele ainda procura (caçando/investigando/
		# procurando); só quando volta a patrulhar é que tudo baixa.
		var es := enemy.state
		var hunting := es in [CorpoSeco.S.CHASE, CorpoSeco.S.SEARCH, CorpoSeco.S.STUNNED]
		var loud := hunting and enemy.seen_ago() < 2.6  # 0,6 s de "visão" + 2 s
		# Falha de tela: quando ELE te vê, ou quando ele grita PERTO (até 9 m, mesmo andar).
		# Grito de longe (ouviu algo, latido do cachorro) não mexe na tela.
		var seen_loud := loud
		if is_instance_valid(enemy._scream) and enemy._scream.playing \
				and enemy.global_position.distance_to(pos) < 9.0 and absf(enemy.global_position.y - pos.y) < 2.0:
			seen_loud = true
		# Cachorro do porão latindo: a mesma música alta de perseguição (pedido do Nick).
		if Time.get_ticks_msec() < Game.alarm_until_ms:
			loud = true
		if player.in_vent != null:
			room = "duto"
		var tense := not loud and (hunting or es == CorpoSeco.S.INVESTIGATE)
		target.musica = (-30.0 if loud or tense else -8.0) + music_db
		if baby and not loud and not tense:
			target.musica = off
		if loud:
			target.perseguicao = 4.0 + music_db  # mais alta (pedido do Nick, rodada 11)
		elif tense:
			target.tensao = -4.0 + music_db
		elif enemy.get("lurking") == true:
			# De tocaia, parado: a casa inteira se cala. O silêncio é o aviso.
			target.musica = off
			target.amb_interno = -12.0
			target.amb_externo = off
		# Percebeu o jogador e está encarando, antes do grito: a música some de uma vez.
		var notice: Variant = enemy.get("notice")
		if not loud and notice != null and float(notice) > 0.05:
			cut_music = true
		# Coração: mais alto e mais rápido quanto mais perto ele está (até 10 m), só no
		# mesmo andar: atravessa paredes, mas não o piso.
		var d := enemy.global_position.distance_to(pos)
		var same_floor := absf(enemy.global_position.y - pos.y) < 2.0
		var near := clampf(1.0 - (d - 2.0) / 8.0, 0.0, 1.0) if same_floor else 0.0
		if loud:
			near = 1.0
		if near > 0.0:
			target.coracao = lerpf(-30.0, -3.0, near)
		if Game.hp < Game.MAX_HP:
			near = maxf(near, 0.5)
			target.coracao = maxf(target.coracao, -14.0)
		_aud.coracao.pitch_scale = lerpf(0.9, 1.6, near)
		_jammer_tick(delta, seen_loud, enemy.seen_ago())
	else:
		_jammer_tick(delta, false, 99.0)
	Sfx.set_room(room, delta)
	if cut_music:
		for k in ["musica", "tensao", "perseguicao"]:
			target[k] = off
			_aud[k].volume_db = off
	elif target.perseguicao > off and _aud.perseguicao.volume_db < -60.0:
		_aud.perseguicao.play(0.0)  # a caçada sempre entra pela pancada do começo
	# Enquanto ele grita, todo o resto abaixa bastante: o grito já está no teto do
	# volume, então é assim que ele fica "mais alto" de verdade.
	if enemy != null and is_instance_valid(enemy._scream) and enemy._scream.playing:
		for k in target:
			if target[k] > -79.0:
				target[k] -= 18.0  # rodada 13: era -9; o grito sobressai bem mais
	for k in target:
		var p: AudioStreamPlayer = _aud[k]
		# Sobe rápido (susto) e desce devagar.
		var spd := 60.0 if target[k] > p.volume_db else 20.0
		p.volume_db = move_toward(p.volume_db, target[k], delta * spd)


## Falha de sinal na tela enquanto ele te vê: forte nos primeiros instantes, com picos
## aleatórios ("falhadas") e sumindo em ~2 s depois que ele te perde de vista.
func _jammer_tick(delta: float, loud: bool, seen: float) -> void:
	var base := 0.0
	if loud:
		# Dosado para atrapalhar sem cegar: dá para ver por onde fugir nos intervalos.
		base = clampf(1.0 - seen / 2.6, 0.0, 1.0) * 0.22
		if seen < 0.3:
			base = 0.3
		if randf() < delta * 2.5:
			_jam_spike = randf_range(0.3, 0.55)
	_jam_spike = move_toward(_jam_spike, 0.0, delta * 3.0)
	_jam = move_toward(_jam, maxf(base, _jam_spike if loud else 0.0), delta * (8.0 if loud else 1.5))
	if _jam_force >= 0.0:
		_jam = _jam_force
	jammer_rect.visible = _jam > 0.01
	if jammer_rect.visible:
		# 10% mais fraca no jogo (Nick, rodada 11b); prints usam o valor forçado.
		jammer_mat.set_shader_parameter("amount", _jam * (0.9 if _jam_force < 0.0 else 1.0) * (0.3 if Game.settings.reduce_flash else 1.0))
		jammer_mat.set_shader_parameter("seed", randf())


## Sons soltos de ambiente (grilo perto, sapo, coruja, cachorro longe, galho / rangidos
## dentro de casa), em intervalos e posições aleatórias em volta do jogador.
var _amb_ev_t := 6.0

func _ambient_events(delta: float) -> void:
	_amb_ev_t -= delta
	if _amb_ev_t > 0.0 or Sfx.world_root == null:
		return
	_amb_ev_t = randf_range(4.0, 11.0)
	var listener: Vector3
	var inside := false
	if st == St.PLAYING and player:
		listener = player.global_position
		if _in_captivity(listener) or sitio.casa.oeste.in_baby_room(listener):
			return  # cativeiro: tem a própria ambiência; quarto do bebê: silêncio
		inside = sitio.is_interior(listener) or player.in_vent != null
	elif st == St.DRIVE and intro and intro.phase != RoadIntro.Phase.DONE:
		if intro.tension:
			return  # silêncio durante a troca do pneu
		if intro.phase == RoadIntro.Phase.ON_FOOT and intro.on_foot.player:
			listener = intro.on_foot.player.global_position
			inside = intro.on_foot.inside_shed()
		else:
			return  # dentro do carro: sem eventos (soavam como passos leves com o carro andando)
	else:
		return
	var pool: Array = Sfx.EVENTOS_INTERNOS if inside else Sfx.EVENTOS_EXTERNOS
	var ang := randf() * TAU
	var d := randf_range(3.0, 8.0) if inside else randf_range(12.0, 35.0)
	var pos := listener + Vector3(cos(ang) * d, 1.0, sin(ang) * d)
	Sfx.play_at(pool[randi() % pool.size()], pos, randf_range(-8.0, 0.0), 60.0)


## Fala mais larga que a imagem quebra em linhas; se encostar no relógio da fita, sobe.
func _fit_msg() -> void:
	var fs := msg_label.get_theme_font_size("font_size")
	var w := msg_label.get_theme_font("font").get_multiline_string_size(msg_label.text, HORIZONTAL_ALIGNMENT_CENTER, -1, fs).x + 36.0
	var room := ui_root.size.x - 80.0
	msg_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if w > room else TextServer.AUTOWRAP_OFF
	msg_label.custom_minimum_size.x = room if w > room else 0.0
	msg_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	msg_label.position.y -= 110 if w > ui_root.size.x - 440.0 else 60


func _show_msg(text: String) -> void:
	msg_label.text = Game.fix_keys(text)
	_fit_msg()
	# Fala da senhora em outra cor: dá para saber quem fala sem ler o nome.
	msg_label.add_theme_color_override("font_color",
		Color(0.98, 0.82, 0.55) if text.begins_with("SENHORA:") else Color(0.96, 0.93, 0.85))
	# Falas longas ficam mais tempo na tela (mínimo 4,5 s).
	_msg_timer = maxf(4.5, 2.5 + text.length() * 0.055)


## Avisos do sistema ("Pegou: Grampo") ficam no alto, à direita: antes usavam a mesma linha
## das falas e apagavam o que o Caio estava dizendo.
func _show_notice(text: String) -> void:
	var l := UiTheme.label(text, Game.sub_font_size() - 4, Color(0.95, 0.9, 0.78))
	l.add_theme_stylebox_override("normal", Game.sub_box())
	l.size_flags_horizontal = Control.SIZE_SHRINK_END
	notices.add_child(l)
	while notices.get_child_count() > 3:
		var old := notices.get_child(0)
		notices.remove_child(old)
		old.queue_free()
	var tw := l.create_tween()
	tw.tween_interval(2.8)
	tw.tween_property(l, "modulate:a", 0.0, 0.6)
	tw.tween_callback(l.queue_free)


var _prompt_raw := ""

func _show_prompt(text: String) -> void:
	_prompt_raw = text
	prompt_label.text = Game.fix_keys(text)


func _refresh_prompt() -> void:
	_show_prompt(_prompt_raw)


func _clear_texts() -> void:
	msg_label.text = ""
	big_label.text = ""
	_show_prompt("")
	captions.clear()
	for c in notices.get_children():
		c.queue_free()


## Sons contínuos que não passam pelo Sfx.play: voz e passos dele, coração, exaustor, caixinha.
func _watch_sounds() -> void:
	if not Game.settings.captions or st != St.PLAYING or enemy == null or sitio == null:
		return
	captions.watch(enemy._voice, "Gemido rouco")
	captions.watch(enemy._steps, "Passos arrastados")
	captions.watch(sitio.casa.oeste._music, "Caixinha de música desafinada")
	captions.watch(sitio.casa.dutos._fan_snd, "Exaustor girando")
	if _aud.coracao.volume_db > -18.0:
		captions.add("Coração acelerado")


func _big_text(text: String) -> void:
	big_label.text = text
	big_label.modulate.a = 0.0
	var tw := _flow_tween()
	tw.tween_property(big_label, "modulate:a", 1.0, 1.0)
	tw.tween_interval(1.5)
	tw.tween_property(big_label, "modulate:a", 0.0, 1.5)


## Dentro da casa o jogador ainda não sabe da caminhonete: só "sair dessa casa" (Nick).
func _inside_house_phase() -> bool:
	return sitio == null or sitio.casa == null or not sitio.casa.opened


func _objective_title() -> String:
	return "Arrume algum jeito de sair dessa casa" if _inside_house_phase() else "Fugir do sítio na caminhonete"


## Objetivos para o TAB: [texto, feito?].
func _objective_lines() -> Array:
	if _inside_house_phase():
		return []
	var fuel: bool = Game.has_item("galao") or (sitio != null and sitio.fueled)
	return [
		["Chave da caminhonete", Game.has_item("chave_caminhonete")],
		["Galão de gasolina", fuel],
		["Abrir a porteira", Game.gate_open],
	]


# --- sangue lo-fi -------------------------------------------------------------------------
# Quadradinhos vermelhos que escorrem e somem. Violento, mas tosco de propósito.

## Texturas de respingo geradas uma vez: manchas irregulares (vários círculos
## sobrepostos, borda serrilhada) com escorridos para baixo. Baixa resolução e
## filtro "nearest" de propósito, para combinar com o visual PS1.
var _splat_tex: Array[ImageTexture] = []
var _drop_tex: ImageTexture


func _make_splats() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 666
	for v in 6:
		var w := 48
		var h := 96  # metade de baixo é para os escorridos
		var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
		img.fill(Color(0, 0, 0, 0))
		var blobs := []
		blobs.append([Vector2(24, 22), rng.randf_range(6, 9)])
		for k in rng.randi_range(4, 7):  # lóbulos colados no centro
			var ang := rng.randf() * TAU
			blobs.append([Vector2(24, 22) + Vector2(cos(ang), sin(ang)) * rng.randf_range(5, 9), rng.randf_range(2.5, 5)])
		for k in rng.randi_range(8, 14):  # respingos soltos em volta
			var ang := rng.randf() * TAU
			blobs.append([Vector2(24, 22) + Vector2(cos(ang), sin(ang)) * rng.randf_range(12, 21), rng.randf_range(0.6, 1.8)])
		var drips := []
		for k in rng.randi_range(1, 3):
			drips.append([rng.randf_range(14, 34), rng.randf_range(40, 90), rng.randf_range(1.5, 3.0)])
		for y in h:
			for x in w:
				var p := Vector2(x, y)
				var inside := false
				var edge := 99.0
				for bl in blobs:
					var dd: float = p.distance_to(bl[0]) - bl[1]
					edge = minf(edge, dd)
				inside = edge < rng.randf_range(-0.5, 0.8)  # borda irregular
				for dr in drips:
					if y > 22 and y < dr[1] and absf(x - dr[0]) < dr[2] * (1.0 - (y - 22.0) / (dr[1] - 22.0) * 0.5):
						inside = true
					if absf(y - dr[1]) < dr[2] and absf(x - dr[0]) < dr[2] + 0.5:
						inside = true  # gota na ponta do escorrido
				if inside:
					# Mais escuro na borda, um brilho úmido perto do centro.
					var shade := clampf(-edge / 10.0, 0.0, 1.0)
					var c := Color(0.22, 0.0, 0.01).lerp(Color(0.45, 0.01, 0.02), shade)
					c = c.darkened(rng.randf() * 0.15)  # granulado
					img.set_pixel(x, y, c)
		_splat_tex.append(ImageTexture.create_from_image(img))
	var di := Image.create(8, 12, false, Image.FORMAT_RGBA8)
	di.fill(Color(0, 0, 0, 0))
	for y in 12:
		for x in 8:
			# Gota: redonda embaixo, afinando em cima.
			var r := 3.5 if y > 5 else 3.5 * y / 6.0
			if Vector2(x - 3.5, maxf(y - 7.5, 0.0)).length() < r:
				di.set_pixel(x, y, Color(0.38, 0.0, 0.015))
	_drop_tex = ImageTexture.create_from_image(di)


func _spawn_blood() -> void:
	if _splat_tex.is_empty():
		_make_splats()
	var size := get_viewport().get_visible_rect().size
	var px := maxf(size.y / 180.0, 2.0)  # tamanho de "pixel" de tela, como a resolução interna
	# Manchas grandes, concentradas nas bordas (como se espirrasse na lente).
	for i in 7:
		var t := TextureRect.new()
		t.texture = _splat_tex[randi() % _splat_tex.size()]
		t.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		t.stretch_mode = TextureRect.STRETCH_SCALE
		var sc := px * randf_range(1.0, 2.2)
		t.size = Vector2(48, 96) * sc
		var edge_x := randf_range(-0.05, 0.35) if randf() < 0.5 else randf_range(0.65, 0.95)
		t.position = Vector2(edge_x * size.x, randf_range(-0.15, 0.45) * size.y) - Vector2(24, 22) * sc
		t.pivot_offset = Vector2(24, 22) * sc
		t.rotation = randf_range(-0.25, 0.25)
		t.flip_h = randf() < 0.5
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		t.scale = Vector2(0.2, 0.2)
		blood_root.add_child(t)
		# "Splat": cresce rápido do centro.
		create_tween().tween_property(t, "scale", Vector2.ONE, 0.08)
		_blood.append({"n": t, "v": randf_range(4, 14), "stretch": randf_range(0.05, 0.2), "life": randf_range(2.5, 4.0)})
	# Gotas espalhadas que escorrem e se alongam.
	for i in 26:
		var d := TextureRect.new()
		d.texture = _drop_tex
		d.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		d.stretch_mode = TextureRect.STRETCH_SCALE
		var sc := px * randf_range(0.6, 1.4)
		d.size = Vector2(8, 12) * sc
		d.position = Vector2(randf_range(0.05, 0.95) * size.x, randf_range(0.0, 0.6) * size.y)
		d.mouse_filter = Control.MOUSE_FILTER_IGNORE
		blood_root.add_child(d)
		_blood.append({"n": d, "v": randf_range(40, 140), "stretch": randf_range(0.4, 1.2), "life": randf_range(1.5, 3.0)})


var _stains: Array[TextureRect] = []
var _stain_hp := -1

## Manchas fixas de sangue nas bordas da tela conforme a vida: 4 = nada, 3 = 1, 2 = 3, 1 = 5.
func _update_stains(hp: int) -> void:
	if hp == _stain_hp:
		return
	_stain_hp = hp
	for t in _stains:
		t.queue_free()
	_stains.clear()
	var n: int = {3: 1, 2: 3, 1: 5}.get(hp, 0)
	if n == 0:
		return
	if _splat_tex.is_empty():
		_make_splats()
	var size := get_viewport().get_visible_rect().size
	var px := maxf(size.y / 180.0, 2.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242 + hp
	# Cantos e bordas, longe do centro (a mira e o que está na frente ficam limpos).
	var spots := [Vector2(0.04, 0.08), Vector2(0.95, 0.85), Vector2(0.9, 0.06), Vector2(0.06, 0.8), Vector2(0.5, 0.0)]
	for i in n:
		var t := TextureRect.new()
		t.texture = _splat_tex[(i + hp) % _splat_tex.size()]
		t.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		t.stretch_mode = TextureRect.STRETCH_SCALE
		var sc := px * rng.randf_range(0.8, 1.2)
		t.size = Vector2(48, 96) * sc
		t.pivot_offset = Vector2(24, 22) * sc
		t.position = Vector2(spots[i].x * size.x, spots[i].y * size.y) - Vector2(24, 22) * sc
		t.rotation = rng.randf_range(-0.6, 0.6)
		t.flip_h = rng.randf() < 0.5
		t.modulate.a = 0.55
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		blood_root.add_child(t)
		_stains.append(t)


func _update_blood(delta: float) -> void:
	for b in _blood.duplicate():
		b.life -= delta
		b.n.position.y += b.v * delta
		b.n.scale.y += b.stretch * delta  # escorre: fica mais comprido
		b.n.modulate.a = clampf(b.life, 0.0, 1.0) * 0.7  # sangue na lente meio transparente
		if b.life <= 0.0:
			b.n.queue_free()
			_blood.erase(b)


func _update_stamina(delta: float) -> void:
	if stamina_bar == null:
		return
	var p := player if is_instance_valid(player) else null
	var k := p.stamina if p and st == St.PLAYING else 1.0
	# Gastando ou recarregando: aparece. Cheia: some em ~1 s.
	var target := 0.0 if k >= 0.999 else 1.0
	stamina_bar.modulate.a = move_toward(stamina_bar.modulate.a, target, delta * (4.0 if target > 0.0 else 1.0))
	_stamina_fill.size.x = STAMINA_W * clampf(k, 0.0, 1.0)
	_stamina_fill.position.x = (STAMINA_W - _stamina_fill.size.x) / 2.0  # encolhe para o centro
	var tired := p != null and p.winded
	_stamina_fill.color = Color(0.75, 0.22, 0.18, 0.85) if tired else Color(0.85, 0.82, 0.74, 0.7)


# --- interface ------------------------------------------------------------------------------

func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = theme_ui
	ui.add_child(root)
	ui_root = root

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
	prompt_label = UiTheme.label("", 18)
	prompt_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	prompt_label.position.y += 40
	hud.add_child(prompt_label)
	# Fôlego (pedido do Nick, 22/12): barrinha embaixo, no centro. Só aparece gastando ou
	# recarregando; cheia, some devagar. Sem fôlego (winded) fica avermelhada.
	stamina_bar = Control.new()
	stamina_bar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	stamina_bar.position = Vector2(-STAMINA_W / 2.0, -30.0)
	stamina_bar.size = Vector2(STAMINA_W, 4.0)
	stamina_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stamina_bar.modulate.a = 0.0
	var back := ColorRect.new()
	back.color = Color(0, 0, 0, 0.55)
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	stamina_bar.add_child(back)
	_stamina_fill = ColorRect.new()
	_stamina_fill.size = Vector2(STAMINA_W, 4.0)
	stamina_bar.add_child(_stamina_fill)
	hud.add_child(stamina_bar)
	# Legendas e prompt numa camada ACIMA do filtro VHS/CRT (antes ficavam embaixo e saíam
	# borradas). Fonte maior, contorno e uma tarja preta translúcida atrás, como legenda de TV.
	var sub_layer := CanvasLayer.new()
	sub_layer.layer = 15
	add_child(sub_layer)
	subs = Control.new()
	subs.set_anchors_preset(Control.PRESET_FULL_RECT)
	subs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	subs.theme = theme_ui
	sub_layer.add_child(subs)
	# As letras finas (cartas, história, botões) ficavam duplicadas e ilegíveis debaixo do VHS.
	var front_layer := CanvasLayer.new()
	front_layer.layer = 14
	add_child(front_layer)
	front = Control.new()
	front.set_anchors_preset(Control.PRESET_FULL_RECT)
	front.mouse_filter = Control.MOUSE_FILTER_IGNORE
	front.theme = theme_ui
	front_layer.add_child(front)
	hud.remove_child(prompt_label)
	subs.add_child(prompt_label)
	msg_label = UiTheme.label("", 24, Color(0.96, 0.93, 0.85))
	msg_label.add_theme_constant_override("outline_size", 6)
	msg_label.add_theme_color_override("font_outline_color", Color.BLACK)
	msg_label.add_theme_constant_override("line_spacing", 4)
	msg_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	msg_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	msg_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	msg_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	msg_label.position.y -= 60
	subs.add_child(msg_label)
	big_label = UiTheme.label("", 84, UiTheme.BLOOD, UiTheme.TITLE)
	big_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	big_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	big_label.grow_vertical = Control.GROW_DIRECTION_BOTH
	big_label.position.y -= 120
	big_label.modulate.a = 0.0
	hud.add_child(big_label)
	ammo_label = UiTheme.label("", 28, Color(0.95, 0.95, 0.95), UiTheme.VCR)
	ammo_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	ammo_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	ammo_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	ammo_label.position += Vector2(-30, -30)
	hud.add_child(ammo_label)
	notices = VBoxContainer.new()
	notices.mouse_filter = Control.MOUSE_FILTER_IGNORE
	notices.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	notices.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	notices.offset_left -= 40
	notices.offset_right -= 40
	notices.offset_top += 34
	subs.add_child(notices)
	captions = Captions.new()
	captions.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	captions.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	captions.grow_vertical = Control.GROW_DIRECTION_BEGIN
	captions.offset_left -= 40
	captions.offset_right -= 40
	captions.offset_top -= 180  # acima das falas e do contador de balas
	captions.offset_bottom -= 180
	subs.add_child(captions)
	inv_menu = InventoryMenu.new()
	inv_menu.objectives = _objective_lines
	inv_menu.objective_title = _objective_title
	subs.add_child(inv_menu)
	subs.move_child(captions, -1)  # ouvir passos com o inventário aberto importa
	inv_menu.drop_requested.connect(_drop_item)
	inv_menu.letters_requested.connect(_open_letters)
	vhs_overlay = Control.new()
	vhs_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	vhs_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(vhs_overlay)
	rec_label = UiTheme.label("● REC", 34, Color(0.95, 0.2, 0.15), UiTheme.VCR)
	rec_label.position = Vector2(40, 26)
	vhs_overlay.add_child(rec_label)
	vhs_clock = UiTheme.label("", 30, Color(0.95, 0.95, 0.95), UiTheme.VCR)
	vhs_clock.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	vhs_clock.grow_vertical = Control.GROW_DIRECTION_BEGIN
	vhs_clock.position += Vector2(40, -30)
	vhs_overlay.add_child(vhs_clock)

	blood_root = Control.new()
	blood_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	blood_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(blood_root)

	# Título: transparente, por cima da cena 3D do menu (TitleScene).
	# Um degradê preto à esquerda dá leitura ao texto.
	title_screen = Control.new()  # botões: na camada da frente
	title_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	title_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	front.add_child(title_screen)
	title_logo = Control.new()    # sombra e logotipo: dentro da fita, com o filtro
	title_logo.set_anchors_preset(Control.PRESET_FULL_RECT)
	title_logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(title_logo)
	title_screen.visibility_changed.connect(func(): title_logo.visible = title_screen.visible)
	var grad := Gradient.new()
	grad.set_color(0, Color(0, 0, 0, 0.92))
	grad.set_color(1, Color(0, 0, 0, 0.0))
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill_from = Vector2(0.0, 0.5)
	gt.fill_to = Vector2(0.6, 0.5)
	var shade := TextureRect.new()
	shade.texture = gt
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_logo.add_child(shade)
	var tl := UiTheme.label("CORPO-SECO", 100, Color(0.68, 0.05, 0.03), UiTheme.TITLE)
	tl.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	tl.position += Vector2(78, -208)
	title_logo.add_child(tl)
	var tv := VBoxContainer.new()
	tv.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	tv.position += Vector2(80, -84)
	tv.add_theme_constant_override("separation", 6)
	title_screen.add_child(tv)
	var sub := UiTheme.label("Sítio São Bento, 1998", 22, Color(0.7, 0.64, 0.56), UiTheme.TYPE)
	tv.add_child(sub)
	tv.add_child(Control.new())
	for b in [["Continuar", _continue_game], ["Jogar", func(): if _confirm_new(play_btn): _start_game()],
			["Pular a estrada", func(): if _confirm_new(skip_road_btn): _start_at_house()], ["Opções", func(): options.open()],
			["Créditos", func(): credits.open()], ["Sair", func(): get_tree().quit()]]:
		var btn := UiTheme.button(b[0], b[1], 30)
		btn.set_meta("text", b[0])
		match b[0]:
			"Continuar": continue_btn = btn
			"Jogar": play_btn = btn
			"Pular a estrada": skip_road_btn = btn
		tv.add_child(btn)
	tv.add_child(Control.new())
	tv.add_child(UiTheme.label("Use fones de ouvido. Jogue no escuro.", 16, Color(0.5, 0.46, 0.41), UiTheme.TYPE))
	var ver := UiTheme.label("v" + str(ProjectSettings.get_setting("application/config/version", "")), 18, Color(0.45, 0.42, 0.38), UiTheme.VCR)
	ver.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	ver.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	ver.grow_vertical = Control.GROW_DIRECTION_BEGIN
	ver.position += Vector2(-24, -14)
	title_screen.add_child(ver)

	# Bilhete do sobrevivente (rodada 13): folha de caderno no meio da tela. Ler NÃO pausa.
	note_view = ColorRect.new()
	(note_view as ColorRect).color = Color(0, 0, 0, 0.55)
	note_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	note_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	note_view.visible = false
	front.add_child(note_view)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.offset_bottom = -34
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	note_view.add_child(center)
	paper = NotePaper.new()
	center.add_child(paper)
	note_foot = UiTheme.label("", 16, Color(0.7, 0.66, 0.58), UiTheme.TYPE)
	note_foot.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	note_foot.grow_horizontal = Control.GROW_DIRECTION_BOTH
	note_foot.grow_vertical = Control.GROW_DIRECTION_BEGIN
	note_foot.position.y -= 10
	note_view.add_child(note_foot)

	# Cartão de texto (introdução / finais)
	card_screen = ColorRect.new()
	(card_screen as ColorRect).color = Color(0, 0, 0)
	card_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	card_screen.visible = false
	card_screen.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed:
			_card_click())
	front.add_child(card_screen)
	var ct := UiTheme.label("", 24, UiTheme.BONE, UiTheme.TYPE)
	ct.name = "Texto"
	ct.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ct.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ct.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ct.set_anchors_preset(Control.PRESET_FULL_RECT)
	ct.offset_left = 180
	ct.offset_right = -180
	card_screen.add_child(ct)
	var cont := UiTheme.label("clique para continuar", 16, Color(0.5, 0.46, 0.42), UiTheme.TYPE)
	cont.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	cont.grow_horizontal = Control.GROW_DIRECTION_BOTH
	cont.grow_vertical = Control.GROW_DIRECTION_BEGIN
	cont.position.y -= 40
	card_screen.add_child(cont)

	# Tela final (fuga ou 5ª captura): resumo da partida e tentar de novo sem refazer a estrada.
	end_screen = ColorRect.new()
	(end_screen as ColorRect).color = Color.BLACK
	end_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	end_screen.visible = false
	front.add_child(end_screen)
	var ev := VBoxContainer.new()
	ev.name = "V"
	ev.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	ev.grow_horizontal = Control.GROW_DIRECTION_BOTH
	ev.grow_vertical = Control.GROW_DIRECTION_BOTH
	ev.add_theme_constant_override("separation", 18)
	end_screen.add_child(ev)
	for e in [["Titulo", 72, UiTheme.BLOOD, UiTheme.TITLE], ["Sub", 24, UiTheme.BONE, UiTheme.TYPE], ["Dados", 30, UiTheme.DIM, UiTheme.VCR]]:
		var el := UiTheme.label("", e[1], e[2], e[3])
		el.name = e[0]
		if e[0] != "Dados":
			el.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		else:
			el.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		ev.add_child(el)
	for b in [["Tentar de novo", _start_at_house], ["Voltar ao menu", _show_title]]:
		var eb := UiTheme.button(b[0], b[1], 26)
		eb.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		ev.add_child(eb)

	fade = ColorRect.new()
	fade.color = Color(0, 0, 0, 0)
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(fade)


## Pausa, opções e créditos: por cima dos filtros, para ficarem legíveis.
func _build_menus() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = theme_ui
	menu_layer.add_child(root)
	loading_label = UiTheme.label("Voltando para a casa...", 24, Color(0.75, 0.72, 0.65), UiTheme.TYPE)
	loading_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	loading_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	loading_label.visible = false
	root.add_child(loading_label)
	pause_menu = PauseMenu.new()
	root.add_child(pause_menu)
	options = OptionsMenu.new()
	root.add_child(options)
	credits = CreditsView.new()
	root.add_child(credits)
	pause_menu.resume_requested.connect(func(): _set_paused(false))
	pause_menu.options_requested.connect(func(): options.open())
	pause_menu.skip_requested.connect(func():
		if intro:
			intro.skip())
	pause_menu.title_requested.connect(_show_title)
	pause_menu.quit_requested.connect(func(): get_tree().quit())
	# Fechou as opções ou os créditos: o foco volta para o menu de baixo.
	options.visibility_changed.connect(func():
		# O painel cobre meia tela: o logotipo e a pausa somem enquanto ele está aberto.
		title_logo.modulate.a = 0.0 if options.visible else 1.0
		title_screen.modulate.a = 0.0 if options.visible else 1.0
		title_screen.process_mode = Node.PROCESS_MODE_DISABLED if options.visible else Node.PROCESS_MODE_INHERIT
		pause_menu.modulate.a = 0.0 if options.visible else 1.0)
	var refocus := func():
		if pause_menu.visible:
			UiTheme.focus_first(pause_menu)
		elif title_screen.visible:
			UiTheme.focus_first(title_screen)
	options.closed.connect(refocus)
	credits.closed.connect(refocus)


## Primeira vez que o jogo abre: aviso de conteúdo e de luzes, com os dois ajustes que
## interessam antes de começar. Não volta a aparecer.
func _show_warning() -> void:
	warning_screen = ColorRect.new()
	(warning_screen as ColorRect).color = Color.BLACK
	warning_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	menu_layer.get_child(0).add_child(warning_screen)
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	v.grow_horizontal = Control.GROW_DIRECTION_BOTH
	v.grow_vertical = Control.GROW_DIRECTION_BOTH
	v.add_theme_constant_override("separation", 16)
	warning_screen.add_child(v)
	v.add_child(UiTheme.label("ANTES DE COMEÇAR", 44, UiTheme.BLOOD, UiTheme.TITLE))
	var t := UiTheme.label("Este jogo tem violência, sangue, sustos com som muito alto, um animal ferido e cenas de cativeiro.\n\n" +
		"Também tem clarões e falhas de imagem que piscam e podem causar crises em pessoas com epilepsia fotossensível.", 21, UiTheme.BONE, UiTheme.TYPE)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.custom_minimum_size.x = 800
	v.add_child(t)
	for o in [["Reduzir clarões e falhas de imagem", "reduce_flash"], ["Mostrar legendas de sons", "captions"]]:
		var c := Button.new()
		var key: String = o[1]
		var text: String = o[0]
		c.toggle_mode = true
		c.alignment = HORIZONTAL_ALIGNMENT_LEFT
		c.add_theme_font_size_override("font_size", 21)
		c.button_pressed = Game.settings[key]
		c.text = ("[x] " if c.button_pressed else "[  ] ") + text
		c.toggled.connect(func(on):
			c.text = ("[x] " if on else "[  ] ") + text
			Game.set_setting(key, on))
		v.add_child(c)
	var b := UiTheme.button("Entendi", func():
		Game.set_progress("saw_warning")
		warning_screen.queue_free()
		UiTheme.focus_first(title_screen), 28)
	v.add_child(b)
	b.grab_focus()


# --- ferramenta de desenvolvimento ------------------------------------------------------
# `godot -- --autoshot` inicia o jogo sozinho, tira prints de alguns pontos do mapa
# (com filtros diferentes) em user://shots/ e fecha. Usado para checar o visual sem jogar.

func _autoshot() -> void:
	DirAccess.make_dir_recursive_absolute("user://shots")
	var saved := Game.settings.duplicate()
	for i in 30:
		await get_tree().process_frame
	await _shot("00_menu")
	# Estrada: avança o carro manualmente por alguns pontos do roteiro.
	title_screen.visible = false
	Game.new_run()
	_start_drive()
	await get_tree().process_frame
	for d in [10.0, 130.0, 265.0, 600.0]:
		intro.place_car(d)
		intro.speed = 8.0
		await _shot("01_estrada_%d" % int(d))
	intro.place_car(RoadIntro.S_REVEAL + 1.0)
	intro._reveal_creature()
	intro.speed = 0.0
	await get_tree().create_timer(0.3).timeout
	await _shot("02_bicho_na_estrada")
	intro.skip()
	await get_tree().create_timer(2.0).timeout
	enemy.stop()
	big_label.modulate.a = 0.0
	msg_label.text = ""
	var shots := [
		["03_vhs", Vector3(0, 0.1, -8), {"video_mode": "vhs"}],
		["04_16mm", Vector3(0, 0.1, -8), {"video_mode": "16mm"}],
		["05_ps1", Vector3(0, 0.1, -8), {"video_mode": "ps1"}],
		["06_nenhum", Vector3(0, 0.1, -8), {"video_mode": "nenhum"}],
		["07_vhs_crt_43", Vector3(0, 0.1, -8), {"video_mode": "vhs", "crt": true, "aspect": "4:3"}],
	]
	enemy.global_position = Vector3(1.5, 0.1, -13.5)
	enemy.rotation.y = PI * 0.9
	player.flashlight.visible = true
	for sh in shots:
		Game.settings = saved.duplicate()
		for k in sh[2]:
			Game.settings[k] = sh[2][k]
		player.teleport(sh[1], 0.0)
		await _shot(sh[0])
	Game.settings = saved
	get_tree().quit()


func _shot(file: String) -> void:
	_apply_settings()
	for i in 12:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png("user://shots/%s.png" % file)
	print("shot ", file)


## `godot -- --carshot`: prints do interior do carro e das placas (conferência visual).
func _carshot() -> void:
	DirAccess.make_dir_recursive_absolute("user://shots")
	await get_tree().process_frame
	title_screen.visible = false
	Game.new_run()
	_start_drive()
	await get_tree().process_frame
	intro.input_enabled = false
	intro.place_car(20.0)
	for v in [["c_frente", 0.0, -0.15, 0.0], ["c_esquerda", 1.4, -0.1, 0.0], ["c_direita", -1.4, -0.1, 0.0],
			["c_volante_virado", 0.0, -0.6, 1.2], ["c_tras", 3.0, -0.05, 0.0]]:
		intro._yaw = v[1]
		intro._pitch = v[2]
		intro.wheel_spin.rotation.y = v[3]
		intro.set_physics_process(false)
		intro.cam.rotation = Vector3(v[2], v[1], 0)
		await _shot(v[0])
	intro.place_car(120.0)
	intro.cam.rotation = Vector3(0, 0, 0)
	await _shot("c_estrada_chao")
	intro.place_car(225.0)  # meio de uma curva
	await _shot("c_curva")
	intro.cam.rotation = Vector3(-0.05, 0.9, 0)
	await _shot("c_retrovisor")
	# Vista de fora (claro, sem filtro) para conferir a montagem da carroceria.
	var bak := Game.settings.duplicate()
	Game.settings.video_mode = "nenhum"
	Game.settings.brightness = 1.8
	var outside := Camera3D.new()
	intro.add_child(outside)
	outside.global_position = intro.car.global_position + Vector3(-2.6, 1.9, -2.6)
	outside.look_at(intro.car.global_position + Vector3(0, 1.1, -0.3))
	outside.current = true
	var fill := OmniLight3D.new()
	fill.omni_range = 8.0
	fill.light_energy = 2.0
	outside.add_child(fill)
	await _shot("c_externo")
	outside.queue_free()
	intro.cam.current = true
	Game.settings = bak
	_spawn_blood()
	_flash = 0.5
	await _shot("c_sangue_0")
	await get_tree().create_timer(1.2).timeout
	await _shot("c_sangue_1")
	# Salva o som do jumpscare para conferir a forma de onda.
	var wav: AudioStreamWAV = Sfx.streams["jumpscare"]
	wav.save_to_wav("user://shots/jumpscare.wav")
	for n in ["passo_0", "passo_forte_0", "motor_loop"]:
		(Sfx.streams[n] as AudioStreamWAV).save_to_wav("user://shots/%s.wav" % n)
	Game.settings.video_mode = "nenhum"
	for d in [60.0, 230.0, 560.0, 1020.0]:
		intro.place_car(d - 6.0)
		intro.cam.rotation = Vector3(0.05, -0.42, 0)
		await _shot("c_placa_%d" % int(d))
	# A senhora: chegando, conversando (com filtro VHS normal) e depois que ela entra.
	Game.settings = bak.duplicate()
	intro.place_car(RoadIntro.S_WOMAN - 30.0)
	intro.cam.rotation = Vector3(0.0, -0.25, 0)
	await _shot("c_senhora_chegando")
	intro.place_car(RoadIntro.S_WOMAN_STOP, 2.0)
	intro.cam.rotation = Vector3(0.0, -0.45, 0)
	await _shot("c_senhora_conversa")
	intro.set_physics_process(true)
	intro._start_talk()
	for i in 3:
		intro._next_line()
	await get_tree().create_timer(1.0).timeout
	intro.set_physics_process(false)
	intro.cam.rotation = Vector3(0.0, -0.45, 0)
	await _shot("c_senhora_susto")
	# Vista de fora, clara, para conferir a casa e o modelo dela.
	Game.settings.video_mode = "nenhum"
	Game.settings.brightness = 1.8
	var out2 := Camera3D.new()
	intro.add_child(out2)
	var wp := intro.woman.global_position
	out2.global_position = wp - intro.road_right(RoadIntro.S_WOMAN) * 2.2 + Vector3(0, 1.4, 0) - intro.road_dir(RoadIntro.S_WOMAN) * 1.0
	out2.look_at(wp + Vector3(0, 1.0, 0))
	out2.current = true
	await _shot("c_senhora_externo")
	get_tree().quit()


## `godot -- --footshot`: percorre a parte a pé (pneu furado e borracharia). Para cada
## ponto, coloca o jogador olhando para o objeto, confere se o "[E]" aparece (raycast
## chega no objeto, sem parede no meio) e tira um print.
func _footshot() -> void:
	DirAccess.make_dir_recursive_absolute("user://shots")
	await get_tree().process_frame
	title_screen.visible = false
	Game.new_run()
	_start_drive()
	await get_tree().create_timer(9.0).timeout  # espera a pausa de abertura terminar
	intro.place_car(RoadIntro.S_NAILS - 12.0)
	intro.speed = 10.0
	await get_tree().create_timer(4.0).timeout
	intro._exit_car()
	await get_tree().create_timer(0.3).timeout
	var of: OnFootSection = intro.on_foot
	var pl: Player = of.player
	pl.flashlight.visible = true
	var b := of._borr
	# [nome, posição local da âncora (ou null = relativo ao carro), alvo]
	var spots := [
		["f_carro_roda", intro.car.to_global(Vector3(2.6, 0, -1.2)), intro.car.to_global(Vector3(0.95, 0.4, -1.75)), "Pneu furado"],
		["f_cacamba", intro.car.to_global(Vector3(0.3, 0, 4.6)), intro.car.to_global(Vector3(0, 0.9, 3.0)), "Caçamba"],
		["f_tabua", intro.road_point(RoadIntro.S_NAILS - 1.1) + intro.road_right(RoadIntro.S_NAILS) * 1.0, intro.road_point(RoadIntro.S_NAILS), "Examinar tábua"],
		["f_borracharia", b.to_global(Vector3(2.0, 0, 1.0)), b.to_global(Vector3(11, 1.8, 0)), ""],
		["f_bancada", b.to_global(Vector3(13.0, 0, 0.9)), b.to_global(Vector3(14.3, 0.95, 0.9)), "Pegar chave de roda"],
		["f_porta_escritorio", b.to_global(Vector3(11.5, 0, 0.0)), b.to_global(Vector3(11.5, 1.1, -1.5)), "Porta do escritório"],
		["f_chave_cachorro", b.to_global(Vector3(16.6, 0, 3.2)), b.to_global(Vector3(15.14, 1.45, 2.7)), "Pegar chave"],
		["f_det_painel", b.to_global(Vector3(13.4, 0, 1.4)), b.to_global(Vector3(14.84, 1.6, 1.4)), ""],
		["f_det_compressor", b.to_global(Vector3(12.0, 0, 0.3)), b.to_global(Vector3(13.6, 0.3, -0.7)), ""],
		["f_det_casinha", b.to_global(Vector3(15.6, 0, 0.4)), b.to_global(Vector3(17.0, 0.3, 2.2)), ""],
		["f_det_chave", b.to_global(Vector3(15.9, 0, 2.7)), b.to_global(Vector3(15.12, 1.42, 2.66)), ""],
	]
	for sp in spots:
		await _foot_look(pl, sp[1], sp[2])
		var got: String = (pl.ray.get_collider() as Interactable).get_prompt() if pl.ray.get_collider() is Interactable else "(nada)"
		print("FOOT ", sp[0], " prompt=", got, (" OK" if sp[3] == "" or got.begins_with(sp[3].substr(0, 5)) else " ERRADO"))
		await _shot(sp[0])
	# Pega a chave → aparição; abre o escritório; pega o macaco.
	(pl.ray.get_collider() as Interactable).use(pl)
	await _foot_look(pl, b.to_global(Vector3(16.0, 0, 1.0)), b.to_global(Vector3(25.0, 1.5, -2.0)))
	await _shot("f_aparicao")
	await get_tree().create_timer(1.0).timeout
	await _foot_look(pl, b.to_global(Vector3(11.5, 0, 0.0)), b.to_global(Vector3(11.5, 1.1, -1.5)))
	(pl.ray.get_collider() as Interactable).use(pl)
	await get_tree().create_timer(1.5).timeout
	await _foot_look(pl, b.to_global(Vector3(11.6, 0, -3.3)), b.to_global(Vector3(12.2, 0.15, -4.3)))
	var got2: String = (pl.ray.get_collider() as Interactable).get_prompt() if pl.ray.get_collider() is Interactable else "(nada)"
	print("FOOT f_macaco prompt=", got2)
	await _shot("f_escritorio")
	await _foot_look(pl, b.to_global(Vector3(10.5, 0, -2.4)), b.to_global(Vector3(9.12, 1.55, -3.4)))
	await _shot("f_jornal")
	await _foot_look(pl, b.to_global(Vector3(12.4, 0, -3.0)), b.to_global(Vector3(14.86, 1.5, -3.4)))
	await _shot("f_det_mesa")
	# Veado cruzando.
	of.has["macaco"] = true
	var ds := OnFootSection.S_DEER - 6.5
	await _foot_look(pl, intro.road_point(ds), intro.road_point(OnFootSection.S_DEER) + Vector3(0, 0.8, 0))
	of.events["veado"] = true
	of._deer_jump()
	await get_tree().create_timer(1.0).timeout
	print("FOOT veado em ", of.deer.global_position, " visível=", of.deer.visible, " jogador ", pl.global_position)
	await _shot("f_veado")
	get_tree().quit()


## Prints do casarão: [nome, posição dos pés, para onde olha].
## `godot -- --r12shot`: prints dos puzzles da rodada 12 (abrindo cada coisa).
func _r12shot() -> void:
	DirAccess.make_dir_recursive_absolute("user://shots")
	await get_tree().process_frame
	title_screen.visible = false
	Game.new_run()
	Game.captures = 1
	_begin_night()
	await get_tree().create_timer(8.0).timeout
	enemy.frozen = true
	enemy.global_position = Vector3(-30, 0.05, 20)
	player.flashlight.visible = true
	var casa: Casarao = sitio.casa
	var ex := casa.extras
	var F := Casarao.F2
	var B := CasaraoAla.BF
	var kind := func(k: String) -> Interactable:
		for n in casa.find_children("*", "Interactable", true, false):
			if n.get_meta("kind", "") == k:
				return n
		return null
	var find := func(prompt: String) -> Interactable:
		for n in casa.find_children("*", "Interactable", true, false):
			if (n as Interactable).prompt == prompt:
				return n
		return null
	# Gaveta da costura com a linha.
	for n in casa.find_children("*", "Interactable", true, false):
		var st := String(n.get_meta("stash", ""))
		if st.begins_with("comoda_costura_") and casa.stashes[st].get("model", "") == "linha":
			n.use(player)
	await _r12_look("r12_gaveta_costura", Vector3(-3.0, F, -13.4), Vector3(-3.0, F + 0.3, -12.4))
	await _r12_look("r12_armario_fechado", Vector3(-5.0, F, -19.9), Vector3(-5.0, F + 0.9, -18.3))
	Game.give_item("chave_armario")
	Game.hold("chave_armario")
	find.call("Armário trancado").use(player)
	await get_tree().create_timer(0.9).timeout
	await _r12_look("r12_armario_aberto", Vector3(-5.0, F, -19.9), Vector3(-5.0, F + 0.5, -18.3))
	kind.call("geladeira").use(player)
	await get_tree().create_timer(0.7).timeout
	await _r12_look("r12_geladeira", Vector3(9.3, 0, -25.6), Vector3(9.0, 0.8, -27.5))
	if casa.stashes["forno"].get("model", "") == "":
		sitio._place("forno", "municao", "Caixa de balas", func(): Game.add_ammo(1))
	await _r12_look("r12_fogao", Vector3(9.2, 0, -24.5), Vector3(10.5, 0.5, -24.2))
	kind.call("forno").use(player)
	await get_tree().create_timer(0.5).timeout
	await _r12_look("r12_forno_aberto", Vector3(9.6, 0, -24.4), Vector3(10.5, 0.45, -24.3))
	if casa.stashes["pote_farinha"].get("model", "") == "":
		sitio._place("pote_farinha", "municao", "Caixa de balas", func(): Game.add_ammo(1))
	kind.call("pote").use(player)
	await get_tree().create_timer(0.5).timeout
	await _r12_look("r12_pote_farinha", Vector3(1.8, 0, -21.3), Vector3(2.6, 0.3, -20.5))
	if casa.stashes["colchao"].get("model", "") == "":
		sitio._place("colchao", "municao", "Caixa de balas", func(): Game.add_ammo(1))
	kind.call("colchao").use(player)
	await _r12_look("r12_colchao", Vector3(5.2, F, -23.0), Vector3(5.45, F + 0.3, -25.2))
	await _r12_look("r12_corrente", Vector3(12.8, 0, -17.8), Vector3(14.0, 1.0, -16.6))
	await _r12_look("r12_cachorro", Vector3(15.5, B, -23.6), Vector3(15.4, B + 0.4, -27.4))
	ex.feed_dog()
	await get_tree().create_timer(0.6).timeout
	await _r12_look("r12_cachorro_comendo", Vector3(15.9, B, -25.6), Vector3(15.4, B + 0.3, -27.2))
	await _r12_look("r12_quadro_luz", Vector3(18.4, B, -26.4), Vector3(17.08, B + 1.2, -27.0))
	await _r12_look("r12_fio_adega", Vector3(9.4, B, -25.9), Vector3(8.05, B + 1.05, -25.36))
	Game.give_item("chave_fenda")
	Game.hold("chave_fenda")
	var fuse := ex.find_children("*", "Interactable", true, false).filter(func(n): return n.prompt == "Quadro de luz")[0] as Interactable
	fuse.use(player)
	await get_tree().create_timer(3.0).timeout
	await _r12_look("r12_quadro_aberto", Vector3(18.2, B, -26.6), Vector3(17.08, B + 1.2, -27.0))
	fuse.use(player)
	await get_tree().create_timer(0.3).timeout
	await _r12_look("r12_sem_luz_corredor", Vector3(5.0, 0, -19.0), Vector3(-6.0, 1.4, -19.0))
	fuse.use(player)
	var zc: float = (casa.vents[0].a as Vector3).z
	player.force_crouch = true
	await get_tree().create_timer(1.0).timeout
	await _r12_look("r12_fresta_de_dentro", Vector3(-7.5, 0, zc), Vector3(-7.5, 0.7, -25.0), 30)
	player.force_crouch = false
	await get_tree().create_timer(0.6).timeout
	await _r12_look("r12_fresta_da_sala", Vector3(-7.5, 0, -25.0), Vector3(-7.5, 0.6, -28.0), 30)
	var hc := CasaraoExtras.ATTIC_HATCH.get_center()
	await _r12_look("r12_grade_sotao", Vector3(hc.x, F, hc.y - 1.8), Vector3(hc.x, F + 2.8, hc.y))
	Game.give_item("pe_de_cabra")
	Game.hold("pe_de_cabra")
	ex.find_children("*", "Interactable", true, false).filter(func(n): return n.prompt == "Grade pregada no teto")[0].use(player)
	await get_tree().create_timer(0.8).timeout
	await _r12_look("r12_escada_corda", Vector3(hc.x, F, hc.y - 2.2), Vector3(hc.x, F + 1.6, hc.y))
	await _r12_look("r12_sotao_alicate", Vector3(hc.x - 0.5, Casarao.F2 + Casarao.H2 + 0.15, hc.y - 1.0), ex.attic_spot, 30)
	await _r12_look("r12_sotao_fundo", Vector3(0.0, Casarao.F2 + Casarao.H2 + 0.15, -14.0), Vector3(0.0, Casarao.F2 + Casarao.H2 + 1.2, -26.0), 30)
	await _r12_look("r12_sotao_lado", Vector3(-1.0, Casarao.F2 + Casarao.H2 + 0.15, -20.0), Vector3(4.0, Casarao.F2 + Casarao.H2 + 1.0, -19.0), 30)
	get_tree().quit()


## `godot -- --r13shot`: breu dentro de casa (com e sem lanterna), olhos dele no escuro,
## paredes do sótão, bilhete aberto, bandagem.
## Dev: grava (com --write-movie) a casa por 3 s e depois o grito tocando 2x, para medir
## o volume REAL que sai no Master (ambiente + mixagem + limitador).
## Dev: prints do TAB novo (vida 4 e 1) e das manchas de sangue fixas (vida 2 e 1).
func _tabshot() -> void:
	DirAccess.make_dir_recursive_absolute("user://shots")
	await get_tree().process_frame
	title_screen.visible = false
	Game.new_run()
	Game.captures = 1
	_begin_night()
	await get_tree().create_timer(6.0).timeout
	enemy.frozen = true
	player.flashlight.visible = true
	for id in ["revolver", "pe_de_cabra", "alicate", "bandagem"]:
		Game.give_item(id)
	Game.ammo = 4
	Game.hold("pe_de_cabra")
	for hp in [4, 2, 1]:
		Game.hp = hp
		await get_tree().create_timer(0.3).timeout
		await _shot("t_tela_vida_%d" % hp)
	for f in [[0.55, false], [0.12, true]]:
		player.stamina = f[0]
		player.winded = f[1]
		await get_tree().create_timer(0.4).timeout
		player.stamina = f[0]
		await _shot("t_folego_%d" % int(f[0] * 100))
	for hp in [4, 1]:
		Game.hp = hp
		inv_menu.selected = 0
		inv_menu.toggle()
		await get_tree().create_timer(0.8).timeout
		await _shot("t_tab_vida_%d" % hp)
		inv_menu.toggle()
	Game.hold("revolver")
	await get_tree().create_timer(0.3).timeout
	await _shot("t_revolver_na_mao")
	# Cachorro baleado: deitado, sangrando.
	var ex: CasaraoExtras = sitio.casa.extras
	Game.hp = 4
	ex.shoot_dog()
	await get_tree().create_timer(6.5).timeout
	var dp := ex.dog.global_position
	await _r12_look("t_cachorro_baleado", Vector3(dp.x, CasaraoAla.BF, dp.z + 2.2), dp + Vector3(0, 0.2, 0))
	# Plaquinha de choque na porta da adega.
	var hp: Vector3 = ex.adega_door.hinge.to_global(Vector3(0.48, 1.55, 0.03))
	await _r12_look("t_plaquinha", hp + ex.adega_door.global_basis.z * 1.3 + Vector3(0, -1.55, 0), hp)
	get_tree().quit()


## Dev: cena do Nick: cachorro late, você corre para um armário da caldeira e se esconde.
## Imprime para onde o Corpo-Seco vai, se vasculha o cômodo do armário e por quanto tempo.
func _huntprobe() -> void:
	await get_tree().process_frame
	title_screen.visible = false
	Game.new_run()
	Game.captures = 1
	_begin_night()
	await get_tree().create_timer(3.0).timeout
	sitio.open_outside()
	var ex: CasaraoExtras = sitio.casa.extras
	var spots := []
	for n in get_tree().get_nodes_in_group("hide_spots"):
		var h := n as HideSpot
		if h.global_position.y < -2.0:
			spots.append(h)
			print("HUNT spot ", h.prompt, " ", h.global_position.snapped(Vector3.ONE * 0.1))
	var hs: HideSpot = null
	for h in spots:
		if h.global_position.x > 17.0 and (hs == null or h.global_position.x > hs.global_position.x):
			hs = h
	if hs == null:
		hs = spots[0]
	var room: Rect2 = sitio.casa.room_at(hs.global_position)
	print("HUNT hide=", hs.global_position.snapped(Vector3.ONE * 0.1), " room=", room)
	for trial in 4:
		enemy.peek_chance = 1.0 if trial == 3 else 0.0  # 0-2: sem abrir (mede a busca); 3: força abrir
		enemy.reset_to(Vector3(0.0, 0.1, -15.0))  # térreo, longe
		player.teleport(ex.dog.global_position + Vector3(0, 0.05, 2.0))
		await get_tree().create_timer(0.5).timeout
		ex.bark()
		await get_tree().create_timer(1.5).timeout
		# "Correu" até o armário (passos de corrida perto dele) e entrou.
		Game.emit_noise(hs.exit_pos, 13.0)
		hs.use(player)
		var t := 0.0
		var search_t := 0.0
		var in_room_t := 0.0
		var log := []
		var last := -1
		while t < 45.0 and player.hidden_in != null:
			await get_tree().create_timer(0.25).timeout
			t += 0.25
			if enemy.state != last:
				last = enemy.state
				log.append("%.1fs:%s" % [t, CorpoSeco.S.keys()[last]])
			if enemy.state == CorpoSeco.S.SEARCH:
				search_t += 0.25
				var p2 := Vector2(enemy.global_position.x, enemy.global_position.z)
				if room.grow(0.2).has_point(p2) and absf(enemy.global_position.y - hs.global_position.y) < 1.5:
					in_room_t += 0.25
			if enemy.state == CorpoSeco.S.PATROL and search_t > 0.0:
				break
		print("HUNT trial ", trial, " caught=", player.hidden_in == null, " search_s=", search_t,
			" in_room_s=", in_room_t, " center=", enemy._search_center.snapped(Vector3.ONE * 0.1), " ", log)
		if player.hidden_in != null:
			hs.exit(player)
	get_tree().quit()


## Dev: prints da rodada 15 (esqueleto, plaquinha, fresta do duto, porta dos fundos, carta, TAB).
func _r15shot() -> void:
	DirAccess.make_dir_recursive_absolute("user://shots")
	await get_tree().process_frame
	title_screen.visible = false
	Game.new_run()
	Game.captures = 1
	_begin_night()
	await get_tree().create_timer(6.0).timeout
	enemy.frozen = true
	enemy.global_position = Vector3(0, -50, 0)
	player.flashlight.visible = true
	var ex: CasaraoExtras = sitio.casa.extras
	for x in CasaraoExtras.PEEK_T:
		for yy in [0.6, 0.8, 1.0]:
			var q := PhysicsRayQueryParameters3D.create(Vector3(x, yy, -28.6), Vector3(x, yy, -26.5), 1)
			var hit: Dictionary = player.get_world_3d().direct_space_state.intersect_ray(q)
			print("PEEKRAY x=", x, " y=", yy, " ", "livre" if hit.is_empty() else str(hit.collider.get_parent().name) + " " + str((hit.position as Vector3).snapped(Vector3.ONE * 0.01)))
	var sk := CasaraoExtras.SKELETON_AT
	await _r12_look("r15_esqueleto", sk + Vector3(2.2, 0, 0.9), sk + Vector3(0.3, 0.4, 0), 30)
	await _r12_look("r15_esqueleto_perto", sk + Vector3(1.3, 0, 0.2), sk + Vector3(0.2, 0.5, 0), 10)
	var hp: Vector3 = ex.adega_door.hinge.to_global(Vector3(0.48, 1.55, 0.03))
	await _r12_look("r15_plaquinha", hp + ex.adega_door.global_basis.z * 0.9 + Vector3(0, -1.55, 0), hp)
	await _r12_look("r15_fresta_cozinha", Vector3(4.0, 0, -26.0), Vector3(4.0, 0.8, -28.0))
	await _r12_look("r15_porta_fundos_fora", Vector3(-4.5, 0, -31.5), Vector3(-4.5, 1.2, -28.0))
	await _r12_look("r15_boca_quartinho", Vector3(-1.75, 0, -26.3), Vector3(-1.75, 0.5, -28.0))
	# Dentro do duto, agachado, olhando pela fresta.
	Input.action_press("agachar")
	await _r12_look("r15_duto_olhando_fresta", Vector3(4.0, 0, -28.75), Vector3(4.0, 0.75, -24.0), 30)
	Input.action_release("agachar")
	_open_note(CasaraoExtras.NOTES[3][0])
	await _shot("r15_carta_4")
	_close_note()
	inv_menu.toggle()
	await get_tree().create_timer(0.6).timeout
	await _shot("r15_tab")
	inv_menu.toggle()
	get_tree().quit()


## Dev: prints da rodada 16 (ala oeste, duto U com grade parafusada, quarto lacrado,
## grade da lavanderia, exaustor e galeria). Com uma luz de conferência presa na câmera.
func _r16shot() -> void:
	DirAccess.make_dir_recursive_absolute("user://shots")
	await get_tree().process_frame
	title_screen.visible = false
	Game.new_run()
	Game.captures = 1
	_begin_night()
	await get_tree().create_timer(6.0).timeout
	enemy.frozen = true
	enemy.global_position = Vector3(0, -50, 0)
	player.flashlight.visible = true
	var lamp := OmniLight3D.new()
	lamp.light_energy = 0.5
	lamp.omni_range = 9.0
	player.cam.add_child(lamp)
	var F := Casarao.F2
	var zc := Casarao.Z0 - 0.725
	var D: CasaraoDutos = sitio.casa.dutos
	await _r12_look("r16_ala_oeste_fora", Vector3(-31.0, 0, -19.0), Vector3(-15.0, 3.0, -23.0), 30)
	await _r12_look("r16_fundos_lacrado_fora", Vector3(28.0, 0, -38.0), Vector3(15.0, 3.5, -26.0), 30)
	await _r12_look("r16_corredor_oeste", Vector3(-13.0, 0, -16.8), Vector3(-13.0, 1.2, -27.0))
	await _r12_look("r16_porta_trancada", Vector3(-12.6, 0, -24.2), Vector3(-14.0, 1.1, -25.0))
	await _r12_look("r16_biblioteca", Vector3(-15.0, 0, -22.8), Vector3(-19.5, 0.9, -26.5))
	await _r12_look("r16_hospedes", Vector3(-14.8, 0, -16.8), Vector3(-19.5, 0.6, -20.0))
	await _r12_look("r16_quarto_avo", Vector3(-14.8, F, -22.6), Vector3(-19.5, F + 0.9, -26.5))
	await _r12_look("r16_quarto_bebe", Vector3(-14.8, F, -21.4), Vector3(-20.5, F + 1.0, -18.0))
	await _r12_look("r16_corredor_cima_boca_u", Vector3(-6.0, F, -26.4), Vector3(-6.0, F + 0.5, -28.0))
	Input.action_press("agachar")
	await _r12_look("r16_duto_u_grade_parafusada", Vector3(-6.5, F, zc), Vector3(-9.0, F + 0.5, zc), 30)
	Game.give_item("chave_fenda")
	Game.hold("chave_fenda")
	for it in D.find_children("*", "Interactable", true, false):
		var itx := it as Interactable
		if itx.prompt_func.is_valid() and str(itx.prompt_func.call()).contains("Desparafusar a grade"):
			itx.used.emit(player)
	await get_tree().create_timer(3.5).timeout
	await _r12_look("r16_duto_u_mochila", Vector3(-8.2, F, zc), Vector3(-11.0, F + 0.2, zc), 30)
	await _r12_look("r16_duto_s_boca_lacrado", Vector3(Casarao.X1 + 0.6, F, -23.4), Vector3(15.0, F + 0.4, -24.7), 30)
	Input.action_release("agachar")
	await _r12_look("r16_lacrado_1", Vector3(14.2, F, -22.0), Vector3(18.5, F + 0.9, -27.0))
	await _r12_look("r16_lacrado_2", Vector3(20.8, F, -23.0), Vector3(15.5, F + 1.0, -22.0))
	await _r12_look("r16_lacrado_mesa", Vector3(17.2, F, -25.8), Vector3(17.0, F + 0.65, -27.45))
	var hc := CasaraoDutos.LAV_HOLE.get_center()
	await _r12_look("r16_lavanderia_grade", Vector3(-5.4, 0, -21.4), Vector3(hc.x, 0.0, hc.y))
	Input.action_press("agachar")
	await _r12_look("r16_exaustor_girando", Vector3(hc.x - 0.1, CasaraoAla.BF, hc.y), Vector3(CasaraoDutos.FAN_X, CasaraoAla.BF + 0.6, hc.y), 30)
	sitio.casa.extras.set_power(false)
	await get_tree().create_timer(7.0).timeout
	D._knock_fan()
	await get_tree().create_timer(1.5).timeout
	await _r12_look("r16_exaustor_caido", Vector3(hc.x - 0.1, CasaraoAla.BF, hc.y), Vector3(CasaraoDutos.FAN_X - 1.0, CasaraoAla.BF + 0.3, hc.y), 30)
	Input.action_release("agachar")
	await _r12_look("r16_galeria", Vector3(-8.2, CasaraoAla.BF, -21.6), Vector3(-10.8, CasaraoAla.BF + 0.9, -25.2))
	await _r12_look("r16_galeria_2", Vector3(-10.4, CasaraoAla.BF, -27.0), Vector3(-8.5, CasaraoAla.BF + 0.5, -21.8))
	get_tree().quit()


## Dev: prints do quarto do bebê (rodada 17). Luz de conferência presa na câmera.
func _r17shot() -> void:
	DirAccess.make_dir_recursive_absolute("user://shots")
	await get_tree().process_frame
	title_screen.visible = false
	Game.new_run()
	Game.captures = 1
	_begin_night()
	await get_tree().create_timer(6.0).timeout
	enemy.frozen = true
	enemy.global_position = Vector3(0, -50, 0)
	player.flashlight.visible = true
	var lamp := OmniLight3D.new()
	lamp.light_energy = 0.45
	lamp.omni_range = 8.0
	player.cam.add_child(lamp)
	var F := Casarao.F2
	var ow: CasaraoOeste = sitio.casa.oeste
	ow._scare_done = true  # (o susto é disparado à mão, mais abaixo)
	await _r12_look("r17_bebe_entrada", Vector3(-14.6, F, -19.0), Vector3(-20.0, F + 1.0, -19.5), 30)
	await _r12_look("r17_bebe_parede_norte", Vector3(-18.6, F, -18.2), Vector3(-19.6, F + 1.1, -21.9), 10)
	await _r12_look("r17_bebe_desenhos_perto", Vector3(-18.6, F, -20.6), Vector3(-18.4, F + 0.9, -21.9), 10)
	await _r12_look("r17_bebe_berco_cavalinho", Vector3(-17.0, F, -20.6), Vector3(-19.5, F + 0.6, -17.4), 10)
	await _r12_look("r17_bebe_homem_alto", Vector3(-19.4, F, -18.4), Vector3(-20.8, F + 1.1, -21.9), 10)
	await _r12_look("r17_bebe_caixinha_fechada", Vector3(-17.4, F, -17.3), Vector3(-17.5, F + 0.85, -16.4), 10)
	player.teleport(Vector3(-16.5, F + 0.05, -19.6))
	await get_tree().create_timer(0.3).timeout
	var dd := ow._doll.global_position - player.cam.global_position
	player.rotation.y = atan2(-dd.x, -dd.z)
	player._pitch = atan2(dd.y, Vector2(dd.x, dd.z).length())
	player.head.rotation.x = player._pitch
	await get_tree().create_timer(0.3).timeout
	await _shot("r17_susto_0_antes")
	ow.scare()
	await get_tree().create_timer(1.05).timeout
	await _shot("r17_susto_1_caindo")
	await get_tree().create_timer(3.5).timeout
	await _r12_look("r17_susto_2_boneca_no_chao", Vector3(-18.2, F, -20.0), Vector3(-18.45, F + 0.05, -21.2), 10)
	await _r12_look("r17_susto_3_caixinha_aberta", Vector3(-17.5, F, -17.0), Vector3(-17.5, F + 0.85, -16.4), 10)
	get_tree().quit()


## Dev: prints da rodada 18 (armarinho do quarto lacrado, gavetas da cômoda da avó).
func _r18shot() -> void:
	DirAccess.make_dir_recursive_absolute("user://shots")
	await get_tree().process_frame
	title_screen.visible = false
	Game.new_run()
	Game.captures = 1
	_begin_night()
	await get_tree().create_timer(6.0).timeout
	enemy.frozen = true
	enemy.global_position = Vector3(0, -50, 0)
	player.flashlight.visible = true
	var lamp := OmniLight3D.new()
	lamp.light_energy = 0.45
	lamp.omni_range = 8.0
	player.cam.add_child(lamp)
	var F := Casarao.F2
	var dk: CasaraoDutos = sitio.casa.dutos
	var lock_at := Vector3(19.98, F + 1.03, -27.405)
	await _r12_look("r18_armarinho_trancado", Vector3(19.4, F, -26.0), lock_at + Vector3(-0.3, -0.1, 0), 10)
	await _r12_look("r18_mirando_cadeado", Vector3(19.6, F, -26.0), lock_at, 10)
	Game.ammo = 1
	Game.give_item("revolver")
	player._shoot()
	await get_tree().create_timer(1.0).timeout
	await _r12_look("r18_cadeado_estourado", Vector3(19.4, F, -26.0), lock_at + Vector3(-0.3, -0.2, 0), 10)
	Game.give_item("pe_de_cabra")
	Game.hold("pe_de_cabra")
	for it in dk.find_children("*", "Interactable", true, false):
		if (it as Interactable).prompt == "Armarinho de grade":
			(it as Interactable).used.emit(player)
	await get_tree().create_timer(2.5).timeout
	await _r12_look("r18_armarinho_aberto_chave", Vector3(19.5, F, -26.3), dk.lacrado_spot + Vector3(0, 0.1, 0), 10)
	Game.items.clear()
	await _r12_look("r18_comoda_avo", Vector3(-16.4, F, -26.2), Vector3(-16.4, F + 0.45, -27.65), 10)
	get_tree().quit()


## `--r19shot`: relógio de pêndulo, desenho com a hora, fusível, luz negra, cachorro solto.
## Começa direto na noite, sem o cativeiro (modos de teste).
func _dev_night() -> void:
	DirAccess.make_dir_recursive_absolute("user://shots")
	await get_tree().process_frame
	title_screen.visible = false
	Game.new_run()
	Game.captures = 1
	_begin_night()
	await get_tree().create_timer(7.0).timeout
	Game.gear_lost = false
	Game.give_item("lanterna")


## `godot -- --test21`: só os testes da rodada 21 (o --selftest completo leva ~6 min).
func _test21() -> void:
	await _dev_night()
	await SelfTest.rodada21(self, player, enemy, sitio.casa)
	print("TESTE 21: %d falha(s)" % SelfTest.fails)
	get_tree().quit(1 if SelfTest.fails > 0 else 0)


## `godot --headless --fixed-fps 60 -- --rondaprobe 7 [semdiretor]`: 40 min de ronda com o jogador trocando de
## cômodo a cada 75 s. Mede quanto tempo o Corpo-Seco passa perto e a maior calmaria.
func _rondaprobe() -> void:
	await _dev_night()
	for a in OS.get_cmdline_user_args():
		if a.is_valid_int():
			seed(int(a))  # sorteio repetível
	if "semdiretor" in OS.get_cmdline_user_args():
		enemy.diretor = null
	enemy.dev_blind = true
	enemy.reset_to(sitio.enemy_spawn)
	var pts := sitio.patrol_points.duplicate()
	var perto := 0.0
	var calmaria := 0.0
	var maior := 0.0
	var visitas := 0
	var tocaias := 0
	var t := 0.0
	var troca := 0.0
	var antes := false
	var lurk := false
	while t < 2400.0:
		await get_tree().physics_frame
		var dt := 1.0 / 60.0
		t += dt
		troca -= dt
		if troca <= 0.0:
			troca = 75.0
			player.teleport((pts.pick_random() as Vector3) + Vector3.UP * 0.1)
		var d := enemy.global_position - player.global_position
		var near := absf(d.y) < 2.0 and Vector2(d.x, d.z).length() < 9.0
		if near:
			perto += dt
			calmaria = 0.0
			if not antes:
				visitas += 1
		else:
			calmaria += dt
			maior = maxf(maior, calmaria)
			if calmaria > 180.0 and fmod(calmaria, 60.0) < dt:
				print("  calmaria %d s: jogador %s  ele %s  estado %s tarefa %s alvo %s" % [calmaria, player.global_position.round(),
					enemy.global_position.round(), CorpoSeco.S.keys()[enemy.state], enemy._task, enemy._target.round()])
		antes = near
		if enemy.lurking and not lurk:
			tocaias += 1
		lurk = enemy.lurking
	print("RONDA %s: perto %.0f%%  visitas %d  tocaias %d  maior calmaria %.0f s" % [
		"sem diretor" if enemy.diretor == null else "com diretor", perto / 24.0, visitas, tocaias, maior])
	get_tree().quit()


## `godot -- --r21shot`: tocaia no escuro, encarando, captura, arrasto e manequim.
func _r21shot() -> void:
	await _dev_night()
	enemy.frozen = true
	player.flashlight.visible = true
	var F := Casarao.F2
	enemy.global_position = Vector3(0.5, F, -24.5)
	enemy.rotation.y = PI
	enemy.state = CorpoSeco.S.LURK
	for i in 60:
		enemy._animate(0.05, 0.0)
	player.flashlight.visible = false
	await _r12_look("r21_tocaia_breu", Vector3(0.5, F, -17.0), Vector3(0.5, F + 1.7, -24.5), 10)
	player.flashlight.visible = true
	await _r12_look("r21_tocaia_lanterna", Vector3(0.5, F, -18.5), Vector3(0.5, F + 1.5, -24.5), 10)
	enemy.global_position = Vector3(0, -50, 0)
	sustos.set_process(false)
	for k in [0, 1, 2]:
		sitio.casa.manequim.global_position = CasaraoSustos.MANEQUIM[k][0]
		sitio.casa.manequim.rotation.y = CasaraoSustos.MANEQUIM[k][1]
		var see: Vector3 = [Vector3(-0.9, F, -15.5), Vector3(0.5, F, -18.0), Vector3(-1.5, 0, -17.6)][k]
		await _r12_look("r21_manequim_%d" % k, see, CasaraoSustos.MANEQUIM[k][0] + Vector3.UP * 1.1, 10)
	sustos.set_process(true)
	player.teleport(Vector3(-7.5, 0.1, -13.5))
	enemy.frozen = false
	Game.hp = 1
	enemy.reset_to(Vector3(-7.5, 0.1, -14.6))
	enemy._catch()
	var t := 0.0
	for shot in [[0.3, "r21_captura_1"], [1.0, "r21_captura_2"], [2.9, "r21_arrasto_1"], [3.6, "r21_arrasto_2"], [5.0, "r21_arrasto_3"]]:
		while t < shot[0]:
			await get_tree().process_frame
			t += get_process_delta_time()
		print("%s t=%.2f fade=%.2f olho=%s rosto=%s frente=%s drag=%.1f" % [shot[1], t, fade.color.a, player.cam.global_position,
			enemy.head_n.global_position, -player.cam.global_basis.z, enemy.drag_speed])
		await RenderingServer.frame_post_draw  # sem os 12 quadros de espera do _shot: a cena anda
		get_viewport().get_texture().get_image().save_png("user://shots/%s.png" % shot[1])
	get_tree().quit()


func _r19shot() -> void:
	DirAccess.make_dir_recursive_absolute("user://shots")
	await get_tree().process_frame
	title_screen.visible = false
	Game.new_run()
	Game.captures = 1
	_begin_night()
	await get_tree().create_timer(6.0).timeout
	enemy.frozen = true
	enemy.global_position = Vector3(0, -50, 0)
	player.flashlight.visible = true
	var F := Casarao.F2
	var BF := CasaraoAla.BF
	var pz: CasaraoPuzzles = sitio.casa.puzzles
	var ex: CasaraoExtras = sitio.casa.extras
	var ck := CasaraoPuzzles.CLOCK_AT
	# Sem luz extra: como o jogador vê (só lanterna).
	await _r12_look("r19_relogio_lanterna", ck + Vector3(0.6, 0.05, 2.2), ck + Vector3(0, 1.3, 0), 10)
	var lamp := OmniLight3D.new()
	lamp.light_energy = 0.45
	lamp.omni_range = 8.0
	player.cam.add_child(lamp)
	await _r12_look("r19_relogio", ck + Vector3(0.4, 0.05, 1.8), ck + Vector3(0, 1.2, 0), 10)
	await _r12_look("r19_mostrador", ck + Vector3(0, 0.05, 0.75), ck + Vector3(0, 1.84, 0.2), 10)
	await _r12_look("r19_desenho_hora", CasaraoPuzzles.CLUE_AT + Vector3(-1.0, -1.25, 0), CasaraoPuzzles.CLUE_AT + Vector3(0, -0.05, 0), 10)
	print("r19: hora alvo %d:%02d" % [pz.target_h, pz.target_m])
	pz.set_time(pz.target_h, pz.target_m)
	await get_tree().create_timer(8.0).timeout
	await _r12_look("r19_relogio_aberto_fusivel", ck + Vector3(0.2, 0.05, 1.1), pz.clock_spot + Vector3(0, 0.1, 0), 10)
	await _r12_look("r19_mostrador_certo", ck + Vector3(0, 0.05, 0.75), ck + Vector3(0, 1.84, 0.2), 10)
	# Rodada 20: animação da chave de fenda tirando a tampa.
	Game.give_item("chave_fenda")
	Game.hold("chave_fenda")
	await _r12_look("r19_quadro_tampa", ex.fuse_at + Vector3(0.7, -1.0, 0.0), ex.fuse_at, 10)
	(_find_interactable(ex, "Quadro de luz")).used.emit(player)
	await get_tree().create_timer(1.1).timeout
	await _shot("r20_anim_chave_fenda")
	await get_tree().create_timer(4.5).timeout
	Game.items.clear()
	Game.hold("")
	await _r12_look("r19_quadro_soquete_vazio", ex.fuse_at + Vector3(0.7, -1.0, 0.0), ex.fuse_at, 10)
	lamp.light_energy = 0.0
	player.flashlight.visible = false
	await _r12_look("r19_cofre_sem_fusivel", Vector3(12.8, BF, -24.0), Vector3(8.2, BF + 1.3, -27.0), 10)
	ex.fuse_in = true
	ex.fuse_inserted.emit()
	await get_tree().create_timer(1.0).timeout
	await _r12_look("r19_cofre_luz_negra", Vector3(12.8, BF, -24.0), Vector3(8.2, BF + 1.3, -27.0), 10)
	await _r12_look("r19_cofre_luz_negra_cofre", Vector3(11.0, BF, -24.2), Vector3(11.0, BF + 0.9, -27.9), 10)
	player.flashlight.visible = true
	lamp.light_energy = 0.45
	await _r12_look("r19_quadro_com_fusivel", ex.fuse_at + Vector3(0.7, -1.0, 0.0), ex.fuse_at, 10)
	Game.give_item("alicate")
	Game.hold("alicate")
	await _r12_look("r19_cachorro_alicate", CasaraoExtras.DOG_AT + Vector3(-0.3, 0, 1.6), CasaraoExtras.DOG_AT + Vector3(0, 0.4, 0), 10)
	ex.chain_door.locked_by = ""  # corrente da escada já cortada (mesmo alicate)
	var dog_it := _find_interactable(ex.dog, "Cachorro")
	dog_it.used.emit(player)
	await get_tree().create_timer(0.62).timeout
	await _shot("r20_anim_alicate")
	await get_tree().create_timer(1.2).timeout
	lamp.light_energy = 1.6  # conferência: o cachorro marrom some no escuro
	Game.hold("")
	for k in 3:
		await get_tree().create_timer(3.0 if k == 0 else 4.0).timeout
		# Pausa o cachorro e fotografa de trás, em cima do caminho que ele acabou de fazer.
		ex.set_process(false)
		var dp := ex.dog.global_position
		var back: Vector3 = ex.dog.global_basis.z.normalized() * -2.2
		back.y = 0.0
		print("r19: cachorro em ", dp)
		await _r12_look("r19_cachorro_solto_%d" % k, dp + back, dp + Vector3(0, 0.35, 0), 6)
		ex.set_process(true)
	# Corpo-Seco alcança o cachorro: golpe e fica olhando (foto de trás dele).
	var dl := ex.dog.global_position
	var bk: Vector3 = ex.dog.global_basis.z.normalized() * -1.0
	bk.y = 0.0
	player.teleport(dl + bk * 4.0 + Vector3(0, 0.05, 0))
	enemy.reset_to(dl + bk * 1.1 + Vector3(0, 0.1, 0))
	enemy.dev_blind = true
	_jam_force = 0.0
	enemy.frozen = false
	await get_tree().create_timer(0.35).timeout
	await _r12_look("r19_golpe_no_cachorro", dl + bk * 4.0, dl + Vector3(0, 0.9, 0), 1)
	await get_tree().create_timer(1.5).timeout
	await _r12_look("r19_olhando_o_cachorro", dl + bk * 4.0, dl + Vector3(0, 0.6, 0), 1)
	print("r19: estado depois do golpe ", enemy.state, " prey ", enemy._prey_t)
	get_tree().quit()


## Dev: lista as portas da casa na ordem do save (índice, posição, tranca).
func _doorlist() -> void:
	await get_tree().process_frame
	title_screen.visible = false
	Game.new_run()
	_begin_night()
	await get_tree().create_timer(2.0).timeout
	for i in sitio.casa.doors.size():
		var d: Door = sitio.casa.doors[i]
		print("porta %d %s locked='%s' pick=%s enemy_key=%s" % [i, d.global_position, d.locked_by, d.pick_lock, d.enemy_key])
	get_tree().quit()


func _find_interactable(root: Node, prompt: String) -> Interactable:
	for n in root.find_children("*", "Interactable", true, false):
		if (n as Interactable).prompt == prompt:
			return n
	return null


## Dev: o Corpo-Seco consegue chegar em lugares-chave (dentro da jaula aberta, dentro do
## quarto pregado sem as tábuas, e sair dele)?
func _reachprobe() -> void:
	await get_tree().process_frame
	title_screen.visible = false
	Game.new_run()
	Game.captures = 0
	_begin_night()
	await get_tree().create_timer(3.0).timeout
	sitio.open_outside()
	# Jaula e porta do quarto abertas.
	var latch: CageLatch = cativeiros.cage_latch
	latch.player = player
	latch._open()
	cativeiros._porao_open(cativeiros._porao_door_col)
	# Tábuas do quarto pregado arrancadas.
	Game.give_item("pe_de_cabra")
	Game.hold("pe_de_cabra")
	for it in sitio.casa.find_children("*", "Interactable", true, false):
		var itx := it as Interactable
		if itx.prompt_func.is_valid() and str(itx.prompt_func.call()).contains("tábuas"):
			itx.used.emit(player)
	await get_tree().create_timer(2.0).timeout
	player.teleport(Vector3(0, 0.1, 30.0))
	var F := Casarao.F2
	var R: Node3D = cativeiros.porao_root
	var cases := [
		["corredor -> dentro da jaula", Vector3(0.5, F + 0.1, -15.0), R.to_global(Vector3(-1.8, 0.1, 1.8))],
		["jaula -> corredor", R.to_global(Vector3(-1.8, 0.1, 1.8)), Vector3(0.5, F + 0.1, -15.0)],
		["corredor -> quarto pregado", Vector3(4.0, F + 0.1, -27.0), Vector3(9.0, F + 0.1, -22.5)],
		["quarto pregado -> corredor", Vector3(9.0, F + 0.1, -22.5), Vector3(4.0, F + 0.1, -27.0)],
	]
	var ss := player.get_world_3d().direct_space_state
	for pair in [[Vector3(9.0, F, -27.2), Vector3(9.0, F, -24.8)], [R.to_global(Vector3(0.6, 0.0, 1.4)), R.to_global(Vector3(-1.6, 0.0, 1.4))]]:
		for hh in [0.3, 1.0, 1.7, 1.95, 2.05]:
			for off in [-0.25, 0.0, 0.25]:
				var a: Vector3 = pair[0] + Vector3.UP * hh
				var b: Vector3 = pair[1] + Vector3.UP * hh
				var side: Vector3 = (b - a).normalized().cross(Vector3.UP) * off
				var q := PhysicsRayQueryParameters3D.create(a + side, b + side, 1)
				var hit: Dictionary = ss.intersect_ray(q)
				if hit:
					print("RAY h=", hh, " off=", off, " hit ", hit.collider, " ", hit.collider.get_parent(), " at ", (hit.position as Vector3).snapped(Vector3.ONE * 0.01))
	for c in cases:
		enemy.reset_to(c[1])
		enemy.investigate(c[2])
		var best := 99.0
		var t := 0.0
		var stuck_at := Vector3.ZERO
		while t < 20.0:
			await get_tree().physics_frame
			t += 1.0 / 60.0
			if enemy.state != CorpoSeco.S.INVESTIGATE:
				enemy.investigate(c[2])
			var d := Vector2(enemy.global_position.x - c[2].x, enemy.global_position.z - c[2].z).length()
			if absf(enemy.global_position.y - c[2].y) < 1.0:
				best = minf(best, d)
			if best < 1.0:
				break
			if is_equal_approx(t, 60.0 / 60.0 * 2.0) or (t > 2.0 and t < 2.0 + 1.0 / 60.0):
				var path: PackedVector3Array = enemy.agent.get_current_navigation_path()
				var pts := []
				for pp in path:
					pts.append(pp.snapped(Vector3.ONE * 0.1))
				print("PATH ", c[0], " pos=", enemy.global_position.snapped(Vector3.ONE * 0.1), " ", pts)
		print("REACH ", c[0], ": ", "OK" if best < 1.0 else "FALHOU", " t=", snappedf(t, 0.1), " best=", snappedf(best, 0.01),
			" fim=", enemy.global_position.snapped(Vector3.ONE * 0.1))
	get_tree().quit()


## Dev: para cada porta (aberta e fechada, dos dois lados) manda o Corpo-Seco atravessar e
## imprime as que ele não consegue passar (achar onde ele "buga" na porta).
func _doorprobe() -> void:
	await get_tree().process_frame
	title_screen.visible = false
	Game.new_run()
	Game.captures = 1
	_begin_night()
	await get_tree().create_timer(3.0).timeout
	sitio.open_outside()
	player.teleport(Vector3(0, 0.1, 30.0))
	var bad := 0
	for d in sitio.casa.doors:
		if d.locked_by != "" and not d.enemy_key:
			continue
		for want_open in [false, true]:
			for side in [1.0, -1.0]:
				if d.is_open != want_open:
					d.toggle(d.global_position + d.global_basis.z * side, false)
					await get_tree().create_timer(1.0).timeout
				var n: Vector3 = d.global_basis.z
				var a: Vector3 = d.global_position + n * side * 1.6 + Vector3.UP * 0.1
				var b: Vector3 = d.global_position - n * side * 1.8 + Vector3.UP * 0.1
				enemy.reset_to(a)
				enemy.investigate(b)
				var best := 99.0
				var t := 0.0
				while t < 7.0:
					await get_tree().physics_frame
					t += 1.0 / 60.0
					best = minf(best, Vector2(enemy.global_position.x - b.x, enemy.global_position.z - b.z).length())
					if best < 1.0:
						break
				if best >= 1.0:
					bad += 1
					print("DOOR STUCK at ", d.global_position.snapped(Vector3.ONE * 0.1), " open=", want_open,
						" side=", side, " best=", snappedf(best, 0.01), " end=", enemy.global_position.snapped(Vector3.ONE * 0.1),
						" state=", enemy.state)
	print("DOORPROBE done, ", sitio.casa.doors.size(), " doors, ", bad, " stuck")
	get_tree().quit()


func _screamtest() -> void:
	await get_tree().process_frame
	title_screen.visible = false
	Game.new_run()
	Game.captures = 1
	_begin_night()
	enemy.frozen = true
	await get_tree().create_timer(3.0).timeout
	enemy._scream_tick()
	await get_tree().create_timer(3.0).timeout
	enemy._scream_tick()
	await get_tree().create_timer(3.0).timeout
	# Latido a ~4 m do cachorro (ele grita junto, como no jogo).
	var ex: CasaraoExtras = sitio.casa.extras
	player.teleport(ex.dog.global_position + Vector3(4.0, 0.05, 0))
	await get_tree().create_timer(0.5).timeout
	enemy.frozen = false
	ex.bark()
	await get_tree().create_timer(4.5).timeout
	get_tree().quit()


func _r13shot() -> void:
	DirAccess.make_dir_recursive_absolute("user://shots")
	await get_tree().process_frame
	title_screen.visible = false
	Game.new_run()
	Game.captures = 1
	_begin_night()
	await get_tree().create_timer(8.0).timeout
	enemy.frozen = true
	var F := Casarao.F2
	enemy.global_position = Vector3(-6.0, 0.05, -19.0)
	enemy.rotation.y = -PI / 2.0
	player.flashlight.visible = false
	await _r12_look("r13_corredor_sem_lanterna", Vector3(1.0, 0, -19.0), Vector3(-6.0, 1.6, -19.0), 60)
	player.flashlight.visible = true
	await _r12_look("r13_corredor_lanterna", Vector3(1.0, 0, -19.0), Vector3(-6.0, 1.6, -19.0))
	player.flashlight.visible = false
	await _r12_look("r13_olhos_no_escuro", Vector3(-3.5, 0, -19.0), Vector3(-6.0, 2.3, -19.0))
	await _r12_look("r13_sala_sem_lanterna", Vector3(-4.0, 0, -13.0), Vector3(-10.5, 1.0, -16.5))
	await _r12_look("r13_cozinha_sem_lanterna", Vector3(4.5, 0, -21.0), Vector3(10.0, 0.8, -26.0))
	dither_mat.set_shader_parameter("brightness", 1.4)  # brilho no máximo do menu
	await _r12_look("r13_cozinha_brilho_max", Vector3(4.5, 0, -21.0), Vector3(10.0, 0.8, -26.0))
	await _r12_look("r13_corredor_brilho_max", Vector3(1.0, 0, -19.0), Vector3(-6.0, 1.6, -19.0))
	player.flashlight.visible = true
	await _r12_look("r13_corredor_brilho_max_lanterna", Vector3(1.0, 0, -19.0), Vector3(-6.0, 1.6, -19.0))
	dither_mat.set_shader_parameter("brightness", minf(Game.settings.brightness, 1.4))
	var hc := CasaraoExtras.ATTIC_HATCH.get_center()
	var ay := CasaraoExtras.ATTIC_Y
	await _r12_look("r13_sotao_lateral", Vector3(1.0, ay, -18.0), Vector3(4.4, ay + 0.6, -19.0), 30)
	await _r12_look("r13_sotao_fundo", Vector3(0.0, ay, -16.0), Vector3(0.0, ay + 0.8, -27.6), 30)
	await _r12_look("r13_sotao_frente", Vector3(-1.0, ay, -20.0), Vector3(-3.0, ay + 0.5, -12.4), 30)
	await _r12_look("r13_sotao_canto", Vector3(-2.0, ay, -24.0), Vector3(-4.4, ay + 0.4, -27.6), 30)
	# Bilhete aberto.
	await _r12_look("r13_bilhete_mesa", Vector3(-8.75, 0, -26.2), Vector3(-8.75, 0.85, -27.25))
	_open_note(CasaraoExtras.NOTES[1][0])
	await _shot("r13_bilhete_aberto")
	_close_note()
	get_tree().quit()


## `godot -- --caixashot`: caixinha do revólver fechada e aberta, livro de visitas e o papel
## da biblioteca (com a folha aberta).
func _caixashot() -> void:
	DirAccess.make_dir_recursive_absolute("user://shots")
	await get_tree().process_frame
	title_screen.visible = false
	Game.new_run()
	Game.captures = 1
	_begin_night()
	await get_tree().create_timer(14.0).timeout
	enemy.frozen = true
	enemy.global_position = Vector3(0, -50, 0)
	sitio.casa.oeste.avo.set_physics_process(false)
	player.flashlight.visible = true
	var lamp := OmniLight3D.new()
	lamp.light_energy = 0.5
	lamp.omni_range = 7.0
	player.cam.add_child(lamp)
	var sg: CasaraoSegredos = sitio.casa.segredos
	var F := Casarao.F2
	await _r12_look("caixa_fechada", Vector3(8.0, F + 0.05, -24.0), sg.BOX_AT + Vector3(0, 0.05, 0), 10)
	sg._open_box()
	await get_tree().create_timer(1.2).timeout
	await _r12_look("caixa_aberta", Vector3(8.0, F + 0.05, -24.1), sg.BOX_AT, 4)
	await _r12_look("livro_visitas", Vector3(-17.25, 0.1, -17.5), CasaraoSegredos.GUEST_BOOK_AT, 10)
	Game.note_opened.emit(sg.guest_text)
	await get_tree().create_timer(0.6).timeout
	await _shot("livro_visitas_folha")
	_close_note()
	await _r12_look("papel_biblioteca", Vector3(-18.95, 0.1, -23.55), CasaraoSegredos.LIB_BOOK_AT, 10)
	Game.note_opened.emit(CasaraoSegredos.LIB_NOTE)
	await get_tree().create_timer(0.6).timeout
	await _shot("papel_biblioteca_folha")
	get_tree().quit()


## `godot -- --r24shot`: porcos e palha, latas e cacos, brilho dos itens, mesa, avó baleada.
func _r24shot() -> void:
	DirAccess.make_dir_recursive_absolute("user://shots")
	await get_tree().process_frame
	title_screen.visible = false
	Game.new_run()
	Game.captures = 1
	_begin_night()
	await get_tree().create_timer(14.0).timeout
	enemy.frozen = true
	enemy.global_position = Vector3(0, -50, 0)
	player.flashlight.visible = true
	var lamp := OmniLight3D.new()
	lamp.light_energy = 0.5
	lamp.omni_range = 9.0
	player.cam.add_child(lamp)
	var ch: Chiqueiro = sitio.chiqueiro
	var pc := ch.PEN.get_center()
	await _r12_look("r24_porcos", Vector3(-23.0, 0.1, 1.5), Vector3(pc.x, 0.3, pc.y), 10)
	await _r12_look("r24_porco_perto", ch.pigs[0].global_position + Vector3(1.2, 0.1, 0.8), ch.pigs[0].global_position + Vector3(0, 0.35, 0), 4)
	await _r12_look("r24_palha", Vector3(-31.0, 0.1, 1.0), Chiqueiro.HAY_AT + Vector3(0, 0.4, 0), 10)
	var ar: Armadilhas = sitio.armadilhas
	for x in ar._nodes:
		x.queue_free()
	ar._nodes.clear()
	var r := RandomNumberGenerator.new()
	ar._nodes.append(ar._cans(Vector3(4.5, 0.0, -19.0), false, 2.0, r))
	ar._nodes.append(ar._glass(Vector3(0.0, 0.0, -14.0), r))
	await _r12_look("r24_latas", Vector3(1.8, 0.1, -19.0), Vector3(4.5, 0.25, -19.0), 10)
	await _r12_look("r24_cacos", Vector3(0.0, 0.1, -16.0), Vector3(0.0, 0.0, -14.0), 6)
	# Item largado no chão brilhando (lanterna desligada para ver o brilho).
	ItemDrop.spawn(world, "chave_fenda", Vector3(-5.0, 0.07, -15.0), 0.3)
	player.flashlight.visible = false
	lamp.light_energy = 0.0
	await _r12_look("r24_item_brilho", Vector3(-5.0, 0.1, -16.6), Vector3(-5.0, 0.1, -15.0), 10)
	player.flashlight.visible = true
	lamp.light_energy = 0.5
	var t: Area3D = get_tree().get_first_node_in_group("mesa_esconderijo")
	var c: Vector3 = t.get_meta("center")
	enemy.global_position = c + Vector3(0.0, 0.0, 1.5)
	enemy.rotation.y = 0.0
	player.force_crouch = true
	player.teleport(c + Vector3(0.0, 0.1, 0.0))
	await get_tree().create_timer(0.6).timeout
	enemy._table_strike(t)
	await get_tree().create_timer(0.5).timeout
	await _r12_look("r24_mesa_levantada", c + Vector3(0.0, 0.1, 0.1), enemy.global_position + Vector3(0, 1.8, 0), 2)
	player.force_crouch = false
	enemy.global_position = Vector3(0, -50, 0)
	var avo: Avo = sitio.casa.oeste.avo
	avo.shot()
	await get_tree().create_timer(0.8).timeout
	await _r12_look("r24_avo_baleada", avo.global_position + avo.global_basis.z * 1.8 + Vector3(0, 0.05, 0), avo.global_position + Vector3(0, 0.9, 0), 10)
	get_tree().quit()


## `godot -- --segredoshot`: estante fechada/aberta, passagem, painel, alçapão e rádio.
func _segredoshot() -> void:
	DirAccess.make_dir_recursive_absolute("user://shots")
	await get_tree().process_frame
	title_screen.visible = false
	Game.new_run()
	Game.captures = 1
	_begin_night()
	await get_tree().create_timer(14.0).timeout
	enemy.frozen = true
	enemy.global_position = Vector3(0, -50, 0)
	sitio.casa.oeste.avo.set_physics_process(false)
	player.flashlight.visible = true
	var lamp := OmniLight3D.new()
	lamp.light_energy = 0.5
	lamp.omni_range = 8.0
	player.cam.add_child(lamp)
	var sg: CasaraoSegredos = sitio.casa.segredos
	var gz := CasaraoSegredos.LIB_GAP_Z
	await _r12_look("seg_estante_fechada", Vector3(-18.6, 0.1, -24.3), Vector3(-21.6, 1.2, gz), 10)
	await _r12_look("seg_livro", Vector3(-20.8, 0.1, gz + 0.3), Vector3(-21.4, 1.47, gz + 0.32), 6)
	(SaveGame._pending(self)["estante"] as Interactable).used.emit(player)
	await get_tree().create_timer(3.2).timeout
	await _r12_look("seg_estante_aberta", Vector3(-18.6, 0.1, -24.0), Vector3(-22.3, 1.0, gz), 6)
	await _r12_look("seg_passagem", Vector3(-22.7, 0.1, -25.2), Vector3(-22.7, 0.8, -21.0), 10)
	(SaveGame._pending(self)["painel"] as Interactable).used.emit(player)
	await get_tree().create_timer(1.5).timeout
	await _r12_look("seg_painel_aberto", Vector3(-18.5, 0.1, -19.0), Vector3(-22.0, 1.0, -19.0), 10)
	var hc := CasaraoSegredos.TRAP_HOLE.get_center()
	await _r12_look("seg_tapete", Vector3(hc.x + 1.6, 0.1, hc.y - 1.6), Vector3(hc.x, 0.0, hc.y), 10)
	sg._move_rug()
	await get_tree().create_timer(0.8).timeout
	await _r12_look("seg_alcapao_fechado", Vector3(hc.x + 1.4, 0.1, hc.y - 1.4), Vector3(hc.x, 0.0, hc.y), 4)
	sg.open_trap(true)
	await get_tree().create_timer(0.5).timeout
	await _r12_look("seg_alcapao_aberto", Vector3(hc.x + 0.3, 0.1, hc.y + 1.4), Vector3(hc.x, -0.9, hc.y - 0.1), 4)
	player.global_position = Vector3(hc.x, 0.1, hc.y + 0.6)
	await _r12_look("seg_alcapao_cima", Vector3(hc.x, 0.1, hc.y + 0.75), Vector3(hc.x, -2.0, hc.y), 4)
	await _r12_look("seg_alcapao_baixo", Vector3(hc.x - 1.2, CasaraoAla.BF + 0.1, hc.y + 2.0), Vector3(hc.x, CasaraoAla.BC + 0.5, hc.y), 10)
	await _r12_look("seg_calendario", Vector3(10.6, 0.1, -21.3), CasaraoSegredos.CALENDAR_AT, 10)
	await _r12_look("seg_radio", CasaraoSegredos.RADIO_AT + Vector3(-0.3, -0.85, -1.2), CasaraoSegredos.RADIO_AT + Vector3(0, 0.15, 0), 10)
	sg.put_valve()
	sg.radio_on = true
	sg._radio_glow.light_energy = 0.6
	await _r12_look("seg_radio_ligado", CasaraoSegredos.RADIO_AT + Vector3(0.2, -0.85, -0.9), CasaraoSegredos.RADIO_AT + Vector3(0, 0.15, 0), 4)
	await _r12_look("seg_fora", Vector3(-27.0, 0.1, -21.5), Vector3(-22.5, 1.5, -21.5), 10)
	get_tree().quit()


## `godot -- --avoshot`: a avó quieta na cadeira e gritando.
func _avoshot() -> void:
	DirAccess.make_dir_recursive_absolute("user://shots")
	await get_tree().process_frame
	title_screen.visible = false
	Game.new_run()
	Game.captures = 1
	_begin_night()
	await get_tree().create_timer(14.0).timeout
	enemy.frozen = true
	enemy.global_position = Vector3(0, -50, 0)
	player.flashlight.visible = false
	var lamp := OmniLight3D.new()
	lamp.light_energy = 0.6
	lamp.omni_range = 9.0
	player.cam.add_child(lamp)
	var avo: Avo = sitio.casa.oeste.avo
	avo.set_physics_process(false)
	var a := avo.global_position
	var F := Casarao.F2
	# De lado (fora da vista dela), quieta.
	await _r12_look("avo_quieta", Vector3(-14.6, F + 0.05, -26.2), a + Vector3(0, 0.9, 0), 10)
	avo._pose(1.0)
	await _r12_look("avo_gritando", a + avo.global_basis.z * 1.8 + Vector3(0, 0.05, 0), a + Vector3(0, 1.0, 0), 10)
	get_tree().quit()


## `godot -- --mesashot`: mesa de jantar alta, a vista de baixo dela e ele olhando embaixo.
func _mesashot() -> void:
	DirAccess.make_dir_recursive_absolute("user://shots")
	await get_tree().process_frame
	title_screen.visible = false
	Game.new_run()
	Game.captures = 1
	_begin_night()
	await get_tree().create_timer(14.0).timeout
	enemy.frozen = true
	enemy.dev_blind = true
	enemy.global_position = Vector3(0, -50, 0)
	player.flashlight.visible = true
	var lamp := OmniLight3D.new()
	lamp.light_energy = 0.5
	lamp.omni_range = 9.0
	player.cam.add_child(lamp)
	var c := Vector3(7.5, 0, -15.0)
	await _r12_look("mesa_frente", c + Vector3(-1.6, 0.05, 2.4), c + Vector3(0, 0.7, 0), 10)
	player.force_crouch = true
	await _r12_look("mesa_embaixo", c + Vector3(0.6, 0.05, 0.0), c + Vector3(0.6, 0.4, 2.0), 30)
	# Ele na frente, abaixado olhando.
	player.force_crouch = false
	enemy.global_position = c + Vector3(0, 0.0, 1.35)
	enemy.rotation.y = 0.0
	enemy.torso.rotation.x = -1.35
	enemy.head_n.rotation.x = 0.6
	enemy.model.position.y = -0.45
	await _r12_look("mesa_ele_olhando", c + Vector3(2.6, 0.05, 2.5), c + Vector3(0, 0.9, 1.2), 10)
	enemy.torso.rotation.x = -0.38
	enemy.head_n.rotation.x = 0.0
	enemy.model.position.y = 0.0
	sitio.casa.dining_lid.position.y += 0.3
	sitio.casa.dining_lid.rotation.x = -0.28
	await _r12_look("mesa_levantada", c + Vector3(2.6, 0.05, 2.5), c + Vector3(0, 0.9, 1.2), 10)
	get_tree().quit()


func _r12_look(file: String, at: Vector3, look: Vector3, settle := 4) -> void:
	player.teleport(at + Vector3(0, 0.05, 0))
	for i in settle:
		await get_tree().physics_frame
	var d: Vector3 = look - player.cam.global_position
	player.rotation.y = atan2(-d.x, -d.z)
	player._pitch = atan2(d.y, Vector2(d.x, d.z).length())
	player.head.rotation.x = player._pitch
	for i in 4:
		await get_tree().physics_frame
	await _shot(file)


## `godot -- --propshot`: close nos móveis/itens refeitos (com uma luz extra de conferência).
func _propshot() -> void:
	DirAccess.make_dir_recursive_absolute("user://shots")
	await get_tree().process_frame
	title_screen.visible = false
	Game.new_run()
	Game.captures = 1
	_begin_night()
	await get_tree().create_timer(8.0).timeout
	enemy.frozen = true
	enemy.global_position = Vector3(-30, 0.05, 20)
	player.flashlight.visible = true
	var lamp := OmniLight3D.new()
	lamp.omni_range = 6.0
	lamp.light_energy = 0.8
	player.cam.add_child(lamp)
	var F := Casarao.F2
	# Itens enfileirados no chão do hall.
	var ids := ["revolver", "municao", "chave_porta", "chave_caminhonete", "pe_de_cabra", "galao", "alicate", "chave_fenda", "corda"]
	for i in ids.size():
		var n := Node3D.new()
		world.add_child(n)
		n.position = Vector3(-0.9 + (i % 5) * 0.45, 0.06, -14.0 + (i / 5) * 0.45)
		ItemModels.build(ids[i], n)
	var shots := [
		["p_itens", Vector3(0.0, 0, -12.9), Vector3(0.0, 0.0, -13.9)],
		["p_tv", Vector3(-5.3, 0, -16.2), Vector3(-3.3, 0.85, -16.9)],
		["p_sofa", Vector3(-8.3, 0, -14.0), Vector3(-11.2, 0.5, -15.0)],
		["p_privada", Vector3(1.6, 0, -25.4), Vector3(2.3, 0.5, -27.6)],
		["p_pia", Vector3(1.0, 0, -25.9), Vector3(0.45, 0.9, -27.6)],
		["p_banheira", Vector3(3.0, F, -15.2), Vector3(3.6, F + 0.4, -12.95)],
		["p_pia_cima", Vector3(4.0, F, -16.2), Vector3(5.7, F + 0.9, -17.0)],
		["p_piano", Vector3(8.6, F, -16.2), Vector3(9.0, F + 0.8, -18.6)],
		["p_poltrona", Vector3(9.0, F, -13.6), Vector3(11.2, F + 0.6, -14.6)],
		["p_espelho", Vector3(8.2, F, -15.0), Vector3(6.1, F + 1.0, -16.0)],
		["p_fogao", Vector3(8.6, 0, -22.6), Vector3(11.3, 0.8, -24.0)],
		["p_despensa", Vector3(1.6, 0, -21.0), Vector3(1.25, 1.0, -23.7)],
		["p_lavanderia", Vector3(-3.6, 0, -23.6), Vector3(-5.5, 0.8, -22.0)],
		["p_casal", Vector3(-4.6, F, -22.0), Vector3(-6.5, F + 0.6, -25.3)],
	]
	for sh in shots:
		player.teleport(sh[1] + Vector3(0, 0.05, 0))
		await get_tree().physics_frame
		var d: Vector3 = sh[2] - player.cam.global_position
		player.rotation.y = atan2(-d.x, -d.z)
		player._pitch = atan2(d.y, Vector2(d.x, d.z).length())
		player.head.rotation.x = player._pitch
		for i in 4:
			await get_tree().physics_frame
		await _shot(sh[0])
	# Caixa da privada abrindo.
	for c in sitio.casa.get_children():
		if c is Interactable and c.get_meta("kind", "") == "privada" and c.global_position.y < 2.0:
			player.teleport(Vector3(1.9, 0.1, -26.3))
			await get_tree().physics_frame
			c.use(player)
			await get_tree().create_timer(0.6).timeout
			# Simula segurar o botão e arrastar o mouse para cima.
			var press := InputEventMouseButton.new()
			press.button_index = MOUSE_BUTTON_LEFT
			press.pressed = true
			player.input_hook.call(press)
			for i in 10:
				var mm := InputEventMouseMotion.new()
				mm.screen_relative = Vector2(0, -15)
				player.input_hook.call(mm)
				await get_tree().process_frame
			await _shot("p_privada_abrindo")
			for i in 20:
				var mm := InputEventMouseMotion.new()
				mm.screen_relative = Vector2(0, -15)
				if player.input_hook.is_valid():
					player.input_hook.call(mm)
				await get_tree().process_frame
			await get_tree().create_timer(1.4).timeout
			await _shot("p_privada_aberta")
			break
	# Corpo-Seco se espremendo para dentro do duto do escritório.
	var vt: Dictionary = sitio.casa.vents[0]
	var g: Dictionary = vt.grates[0]
	player.teleport(g.room + Vector3(0.3, 0, 2.8))
	await get_tree().physics_frame
	var dd: Vector3 = g.room + Vector3(0, 0.6, -0.4) - player.cam.global_position
	player.rotation.y = atan2(-dd.x, -dd.z)
	player._pitch = atan2(dd.y, Vector2(dd.x, dd.z).length())
	player.head.rotation.x = player._pitch
	enemy.reset_to(g.room)
	enemy.frozen = false
	enemy._vent = vt
	enemy._vent_grate = g
	enemy._vent_inside = false
	enemy._vent_wait = CorpoSeco.VENT_ENTER_TIME
	enemy._squeeze_from = g.room
	enemy._squeezing = true
	enemy._col.disabled = true
	enemy.state = CorpoSeco.S.VENT
	for k in [0.3, 0.8, 1.2]:
		await get_tree().create_timer(0.3 if k == 0.3 else 0.45).timeout
		enemy.frozen = true
		await _shot("p_duto_%d" % int(k * 10))
		enemy.frozen = false
	enemy.frozen = true
	# Inventário com ícones 3D.
	for id in ["revolver", "chave_porta", "pe_de_cabra", "alicate"]:
		Game.give_item(id)
	inv_menu.toggle()
	await get_tree().create_timer(0.5).timeout
	await _shot("p_inventario")
	inv_menu.toggle()
	# Revólver na mão.
	player.gun_out = true
	player.gun_model.visible = true
	await _shot("p_arma")
	get_tree().quit()


const F2_PROBE := 3.25
## Dev: imprime trechos de caminho do navmesh (para achar onde ele quebra).
func _navprobe() -> void:
	await get_tree().process_frame
	title_screen.visible = false
	Game.new_run()
	Game.captures = 1
	_begin_night()
	await get_tree().create_timer(3.0).timeout
	var map: RID = world.get_world_3d().navigation_map
	var pts := [Vector3(0, 0.1, -15), Vector3(13, 0.1, -20), Vector3(13, 0.1, -16.6), Vector3(15.5, 0.1, -16.6),
		Vector3(15.5, 0.1, -17.5), Vector3(15.5, -1.5, -19.5), Vector3(15.5, -3.5, -22.5), Vector3(15.5, -3.5, -24), Vector3(11, -3.5, -25)]
	for i in pts.size() - 1:
		var path := NavigationServer3D.map_get_path(map, pts[i], pts[i + 1], true)
		print("NAV %s -> %s end=%s closest=%s" % [pts[i], pts[i + 1], path[path.size() - 1] if path.size() else "-", NavigationServer3D.map_get_closest_point(map, pts[i + 1])])
	# Jogador subindo a escada do porão andando.
	enemy.frozen = true
	player.teleport(Vector3(15.5, CasaraoAla.BF + 0.1, -24.5))
	player.rotation.y = PI
	await get_tree().create_timer(0.5).timeout
	Input.action_press("frente")
	for i in 8:
		await get_tree().create_timer(1.0).timeout
		print("STAIR t=%d pos=%s floor=%s" % [i + 1, player.global_position, player.is_on_floor()])
	Input.action_release("frente")
	# Corpo-Seco subindo e descendo a escada do porão (investigando um ponto).
	player.teleport(Vector3(-10.0, F2_PROBE, -22.0))
	enemy.frozen = false
	for leg in [[Vector3(15.5, CasaraoAla.BF + 0.1, -25.0), Vector3(13.0, 0.1, -19.0)],
			[Vector3(13.0, 0.1, -19.0), Vector3(11.0, CasaraoAla.BF + 0.1, -25.0)]]:
		enemy.reset_to(leg[0])
		enemy._target = leg[1]
		enemy._set_state(CorpoSeco.S.INVESTIGATE)
		enemy._target = leg[1]
		for i in 24:
			await get_tree().create_timer(0.5).timeout
			print("ENEMY %s -> %s t=%.1f pos=%s st=%d" % [leg[0], leg[1], (i + 1) * 0.5, enemy.global_position, enemy.state])
	get_tree().quit()


func _houseshot() -> void:
	DirAccess.make_dir_recursive_absolute("user://shots")
	await get_tree().process_frame
	title_screen.visible = false
	Game.new_run()
	Game.captures = 1
	_begin_night()
	await get_tree().create_timer(8.0).timeout
	enemy.frozen = true
	enemy.global_position = Vector3(-6.0, 0.05, -19.0)
	enemy.rotation.y = -PI / 2.0
	player.flashlight.visible = true
	var F := Casarao.F2
	var shots := [
		["h_sala", Vector3(-4.0, 0, -13.0), Vector3(-10.5, 1.0, -16.5)],
		["h_hall", Vector3(0, 0, -17.0), Vector3(0, 1.3, -12.0)],
		["h_jantar", Vector3(4.0, 0, -13.0), Vector3(9.0, 0.6, -15.5)],
		["h_corredor", Vector3(5.0, 0, -19.0), Vector3(-6.0, 1.4, -19.0)],
		["h_escada_baixo", Vector3(-1.75, 0, -18.6), Vector3(-1.75, 2.4, -24.5)],
		["h_cozinha", Vector3(4.5, 0, -21.0), Vector3(10.0, 0.8, -26.0)],
		["h_escritorio", Vector3(-7.0, 0, -21.0), Vector3(-10.5, 0.8, -26.5)],
		["h_escada_cima", Vector3(-1.2, F, -27.2), Vector3(-1.75, 1.0, -20.8)],
		["h_corredor_cima", Vector3(-10.5, F, -27.0), Vector3(8.0, F + 1.2, -27.0)],
		["h_casal", Vector3(-4.0, F, -19.0), Vector3(-9.0, F + 0.6, -24.0)],
		["h_costura", Vector3(-1.2, F, -13.0), Vector3(-6.0, F + 1.0, -15.5)],
		["h_criancas", Vector3(2.2, F, -20.0), Vector3(5.5, F + 0.4, -25.0)],
		["h_banheiro", Vector3(5.2, F, -18.2), Vector3(3.0, F + 0.3, -12.8)],
		["h_deposito", Vector3(7.0, F, -18.3), Vector3(11.0, F + 0.6, -12.8)],
		["h_fora", Vector3(9.0, 0, 4.0), Vector3(0, 3.0, -20.0)],
		# Ala de serviço e porão (rodada 10).
		["a_corredor", Vector3(13.0, 0, -17.0), Vector3(13.0, 1.0, -28.0)],
		["a_escada_porao", Vector3(13.0, 0, -16.6), Vector3(15.5, -0.5, -20.0)],
		["a_escada_desce", Vector3(15.5, 0, -16.5), Vector3(15.5, -2.0, -21.5)],
		["a_escada_lado", Vector3(16.6, 0, -16.6), Vector3(15.0, -0.4, -21.0)],
		["a_escada_meio", Vector3(15.5, -1.4, -19.8), Vector3(15.5, -2.6, -24.0)],
		["a_escada_meio2", Vector3(15.5, -2.2, -20.9), Vector3(15.5, -1.5, -24.0)],
		["a_oficina", Vector3(15.0, 0, -23.8), Vector3(19.0, 0.9, -28.0)],
		["a_empregada", Vector3(17.8, 0, -22.0), Vector3(21.5, 0.6, -17.5)],
		["a_numero_empregada", Vector3(19.5, 0, -18.2), Vector3(21.86, 1.5, -18.2)],
		["b_pe_escada", Vector3(15.5, CasaraoAla.BF, -27.0), Vector3(15.5, CasaraoAla.BF + 1.5, -19.0)],
		["b_corredor", Vector3(15.5, CasaraoAla.BF, -22.8), Vector3(15.5, CasaraoAla.BF + 0.6, -28.0)],
		["b_cofre", Vector3(11.0, CasaraoAla.BF, -23.2), Vector3(11.0, CasaraoAla.BF + 0.7, -28.0)],
		["b_caldeira", Vector3(17.6, CasaraoAla.BF, -22.8), Vector3(20.5, CasaraoAla.BF + 0.8, -27.5)],
		["b_adega", Vector3(7.2, CasaraoAla.BF, -24.0), Vector3(2.2, CasaraoAla.BF + 1.2, -25.2)],
		["b_carnes", Vector3(5.0, CasaraoAla.BF, -22.6), Vector3(4.0, CasaraoAla.BF + 0.8, -17.0)],
		["h_numero_costura", Vector3(-3.4, F, -15.0), Vector3(-3.4, F + 1.55, -17.91)],
	]
	for sh in shots:
		player.teleport(sh[1] + Vector3(0, 0.05, 0))
		await get_tree().physics_frame
		var d: Vector3 = sh[2] - player.cam.global_position
		player.rotation.y = atan2(-d.x, -d.z)
		player._pitch = atan2(d.y, Vector2(d.x, d.z).length())
		player.head.rotation.x = player._pitch
		for i in 4:
			await get_tree().physics_frame
		await _shot(sh[0])
	# Duto do térreo: boca vista do escritório e o Corpo-Seco rastejando lá dentro.
	var zc: float = (sitio.casa.vents[0].a as Vector3).z
	player.force_crouch = true
	await get_tree().create_timer(1.0).timeout  # termina de agachar ANTES de entrar no duto
	enemy._set_crawl(true)
	enemy.global_position = Vector3(-8.2, 0.06, zc)
	enemy.rotation.y = -PI / 2.0
	for sh in [["h_duto_boca", Vector3(-10.8, 0, -25.6), Vector3(-10.8, 0.5, -28.6)],
			["h_duto_dentro", Vector3(-10.6, 0, zc), Vector3(-5.0, 0.4, zc)]]:
		player.teleport(sh[1] + Vector3(0, 0.05, 0))
		for i in 30:
			await get_tree().physics_frame
		var d: Vector3 = sh[2] - player.cam.global_position
		player.rotation.y = atan2(-d.x, -d.z)
		player._pitch = atan2(d.y, Vector2(d.x, d.z).length())
		player.head.rotation.x = player._pitch
		for i in 4:
			await get_tree().physics_frame
		await _shot(sh[0])
	# Portas: corredor de baixo (fechadas) e falha de sinal ("ele te viu").
	player.force_crouch = false
	for sh in [["r11_portas_corredor", Vector3(-11.0, 0, -19.0), Vector3(0.0, 1.2, -19.6)],
			["r11_portas_cima", Vector3(-0.2, F, -13.0), Vector3(1.0, F + 1.0, -22.0)]]:
		player.teleport(sh[1] + Vector3(0, 0.05, 0))
		for i in 30:
			await get_tree().physics_frame
		var d2: Vector3 = sh[2] - player.cam.global_position
		player.rotation.y = atan2(-d2.x, -d2.z)
		player._pitch = atan2(d2.y, Vector2(d2.x, d2.z).length())
		player.head.rotation.x = player._pitch
		for i in 4:
			await get_tree().physics_frame
		await _shot(sh[0])
	enemy.global_position = Vector3(-4.0, 0.05, -19.0)
	enemy.rotation.y = -PI / 2.0
	for k in [0.45, 0.9]:
		_jam_force = k
		for i in 3:
			await get_tree().process_frame
		await _shot("r11_jammer_%d" % int(k * 100))
	_jam_force = -1.0
	# Poço entre os dutos: a tampa parafusada vista de dentro do duto S (2º andar).
	var sa: Vector3 = sitio.casa.shaft_at
	player.teleport(Vector3(sa.x, Casarao.F2 + 0.05, sa.z + 2.2))
	for i in 30:
		await get_tree().physics_frame
	var dd: Vector3 = Vector3(sa.x, Casarao.F2, sa.z) - player.cam.global_position
	player.rotation.y = atan2(-dd.x, -dd.z)
	player._pitch = atan2(dd.y, Vector2(dd.x, dd.z).length())
	player.head.rotation.x = player._pitch
	for i in 4:
		await get_tree().physics_frame
	await _shot("h_poco_tampa")
	print("HOUSESHOT fim")
	get_tree().quit()


func _foot_look(pl: Player, pos: Vector3, target: Vector3) -> void:
	pl.teleport(Vector3(pos.x, 0.05, pos.z))
	await get_tree().physics_frame
	var eye := pl.cam.global_position
	var d := target - eye
	pl.rotation.y = atan2(-d.x, -d.z)
	pl._pitch = atan2(d.y, Vector2(d.x, d.z).length())
	pl.head.rotation.x = pl._pitch
	for i in 3:
		await get_tree().physics_frame
	pl.ray.force_raycast_update()


## `godot --write-movie x.avi --fixed-fps 30 -- --drivetest`: dirige ~25 s acelerando e
## freando, para gravar o áudio do carro e procurar estalos.
func _drivetest() -> void:
	await get_tree().process_frame
	title_screen.visible = false
	Game.new_run()
	_start_drive()
	await get_tree().create_timer(9.0).timeout
	for step in [["frente", 8.0], ["", 3.0], ["tras", 2.0], ["frente", 8.0], ["", 3.0]]:
		if step[0] != "":
			Input.action_press(step[0])
		await get_tree().create_timer(step[1]).timeout
		if step[0] != "":
			Input.action_release(step[0])
	get_tree().quit()


## `godot -- --tireshot`: roda a troca de pneu animada e tira prints (t_00..t_NN) a cada 1,5 s.
func _tireshot() -> void:
	DirAccess.make_dir_recursive_absolute("user://shots")
	await get_tree().process_frame
	title_screen.visible = false
	Game.new_run()
	_start_drive()
	await get_tree().create_timer(9.0).timeout
	intro.place_car(RoadIntro.S_NAILS - 12.0)
	intro.speed = 10.0
	await get_tree().create_timer(4.0).timeout
	intro._exit_car()
	await get_tree().create_timer(0.3).timeout
	var of: OnFootSection = intro.on_foot
	of.player.flashlight.visible = true
	for id in ["estepe", "chave_roda", "macaco"]:
		of.has[id] = true
	of._change_tire()
	var n := 0
	while not of.tire_done and n < 60:
		await get_tree().create_timer(1.5).timeout
		await _shot("t_%02d" % n)
		n += 1
	await _shot("t_fim")
	print("TIRESHOT fim, prints: ", n)
	get_tree().quit()


## `godot -- --cageshot`: acordar no porão, jaula, trinco, grade de saída e o grampo;
## depois o vulto no telhado da borracharia.
func _cageshot() -> void:
	DirAccess.make_dir_recursive_absolute("user://shots")
	await get_tree().process_frame
	title_screen.visible = false
	Game.new_run()
	Game.captures = 1
	_begin_night()
	await get_tree().create_timer(1.6).timeout
	await _shot("c_acordando")
	await get_tree().create_timer(6.0).timeout
	await _shot("c_jaula_dentro")
	var R: Node3D = cativeiros.porao_root
	player.flashlight.visible = true
	await _foot_look(player, R.to_global(Vector3(-0.9, 0, 1.7)), R.to_global(Vector3(-0.45, 1.0, 1.85)))
	await _shot("c_trinco")
	cativeiros.cage_latch.force_open(player)
	await get_tree().create_timer(2.0).timeout
	await _foot_look(player, R.to_global(Vector3(1.2, 0, 1.2)), R.to_global(Vector3(-1.5, 0.8, 1.6)))
	await _shot("c_jaula_fora")
	await _foot_look(player, R.to_global(Vector3(0.3, 0, -1.0)), R.to_global(Vector3(0, 1.1, -2.8)))
	await _shot("c_grade")
	for c in cativeiros.get_children():
		if c is Interactable and (c as Interactable).prompt.begins_with("Pegar grampo"):
			var gp: Vector3 = c.global_position
			await _foot_look(player, gp + Vector3(0.35, 0, 0.35), gp)
			await _shot("c_grampo")
	await _foot_look(player, R.to_global(Vector3(1.4, 0, 0.3)), R.to_global(Vector3(2.3, 0.95, 1.3)))
	await _shot("c_barril")
	await _foot_look(player, R.to_global(Vector3(1.5, 0, 0.0)), R.to_global(Vector3(0.5, 2.1, 0.3)))
	await _shot("c_lampada")
	Game.give_item("grampo")
	Game.give_item("chave_fenda")
	await _foot_look(player, R.to_global(Vector3(0.3, 0, -1.9)), R.to_global(Vector3(0.33, 1.0, -2.8)))
	cativeiros.porao_lock.use(player)
	await get_tree().create_timer(0.6).timeout
	await _shot("c_fechadura")
	for c in get_tree().root.get_children():
		if c is CanvasLayer and c.get_child_count() > 0 and c.get_child(0) is LockPick:
			var lp: LockPick = c.get_child(0)
			lp.st = LockPick.St.RING
			lp.round_i = 1
	await get_tree().create_timer(0.3).timeout
	await _shot("c_pinos")
	# Casa: da cozinha olhando a porta do porão; por fora, os fundos; esconderijos por dentro.
	cativeiros._porao_open(cativeiros._porao_door_col)
	await get_tree().create_timer(2.0).timeout
	await _foot_look(player, Vector3(0.5, 0, -21.5), Vector3(0, 1.0, -25.0))
	await _shot("c_casa_porta")
	await _foot_look(player, Vector3(6.0, 0, -34.0), Vector3(0, 1.3, -28.0))
	await _shot("c_fundos")
	for hs in cativeiros.find_children("*", "HideSpot", true, false) + sitio.find_children("*", "HideSpot", true, false):
		if (hs as HideSpot).prompt.contains("baú") or (hs as HideSpot).prompt.contains("guarda"):
			(hs as HideSpot).use(player)
			await get_tree().create_timer(0.5).timeout
			await _shot("c_dentro_" + ("bau" if (hs as HideSpot).prompt.contains("baú") else "armario"))
			(hs as HideSpot).exit(player)
	# Menu rápido do inventário e tela de "machucado".
	for n in get_tree().root.get_children():  # fecha a fechadura que ficou aberta nos prints
		if n is CanvasLayer and n.get_child_count() > 0 and n.get_child(0) is LockPick:
			n.queue_free()
	Game.give_item("pe_de_cabra")
	Game.give_item("corda")
	inv_menu.toggle()
	await get_tree().create_timer(0.3).timeout
	await _shot("c_inventario")
	inv_menu.toggle()
	enemy.frozen = true
	enemy.global_position = player.global_position + (-player.global_transform.basis.z) * 2.0
	Game.hp = 1
	_on_hit(enemy.global_position)
	await get_tree().create_timer(0.25).timeout
	await _shot("c_golpe")
	await get_tree().create_timer(2.5).timeout
	await _shot("c_machucado")
	print("CAGESHOT fim")
	get_tree().quit()


## `godot -- --roofshot`: sai da borracharia com tudo e olha para trás (vulto no telhado).
func _roofshot() -> void:
	DirAccess.make_dir_recursive_absolute("user://shots")
	await get_tree().process_frame
	title_screen.visible = false
	Game.new_run()
	_start_drive()
	await get_tree().create_timer(9.0).timeout
	intro.place_car(RoadIntro.S_NAILS - 12.0)
	intro.speed = 10.0
	await get_tree().create_timer(4.0).timeout
	intro._exit_car()
	await get_tree().create_timer(0.3).timeout
	var of: OnFootSection = intro.on_foot
	for id in ["estepe", "chave_roda", "macaco"]:
		of.has[id] = true
	of.events["veado"] = true
	var s0 := OnFootSection.S_BORR + 9.0
	var pos := intro.road_point(s0) + intro.road_right(s0) * 2.0
	await _foot_look(of.player, pos, of._borr.to_global(Vector3(8.2, 4.3, -3.6)))
	# Primeiro de lado (não encarando), depois direto.
	of._roof_fig.visible = true  # (o _foot_look já encarou: mostra de novo)
	of.player.rotation.y += 0.3
	await get_tree().create_timer(0.5).timeout
	await _shot("r_vulto_canto")
	print("ROOF visivel=", of._roof_fig.visible)
	of.player.rotation.y -= 0.3
	await get_tree().create_timer(0.5).timeout
	await _shot("r_vulto_encarado")
	print("ROOF depois de encarar visivel=", of._roof_fig.visible)
	get_tree().quit()


## `godot -- --monstershot`: o Corpo-Seco parado no terreiro, iluminado, de vários ângulos.
func _monstershot() -> void:
	DirAccess.make_dir_recursive_absolute("user://shots")
	await get_tree().process_frame
	title_screen.visible = false
	Game.new_run()
	Game.captures = 1
	_begin_night()
	await get_tree().create_timer(8.0).timeout
	enemy.set_physics_process(false)
	var at := Vector3(0, 0, 8)
	enemy.global_position = at
	enemy.rotation.y = 0.0  # olhando para -Z... vira para o jogador em +Z
	enemy.rotation.y = PI
	var l := OmniLight3D.new()
	l.light_energy = 1.6
	l.omni_range = 8.0
	world.add_child(l)
	l.global_position = at + Vector3(0.8, 2.2, 2.0)
	Game.settings.video_mode = "nenhum"
	_apply_settings()
	var shots := [
		["m_frente", at + Vector3(0, 0, 3.2), at + Vector3(0, 1.1, 0), CorpoSeco.S.PATROL, 0.0],
		["m_tres_quartos", at + Vector3(2.2, 0, 2.2), at + Vector3(0, 1.1, 0), CorpoSeco.S.PATROL, 0.0],
		["m_lado", at + Vector3(3.0, 0, 0.0), at + Vector3(0, 1.1, 0), CorpoSeco.S.PATROL, 2.5],
		["m_rosto", at + Vector3(0.05, 0, 1.2), at + Vector3(0, 1.75, -0.1), CorpoSeco.S.PATROL, 0.0],
		["m_cacando", at + Vector3(0.3, 0, 2.6), at + Vector3(0, 1.3, 0), CorpoSeco.S.CHASE, 4.0],
	]
	for sh in shots:
		enemy.state = sh[3]
		for k in 40:
			enemy._time += 1.0 / 60.0
			enemy._animate(1.0 / 60.0, sh[4])
		await _foot_look(player, sh[1], sh[2])
		await _shot(sh[0])
	Game.settings.video_mode = "vhs"
	_apply_settings()
	await _foot_look(player, at + Vector3(0.3, 0, 3.0), at + Vector3(0, 1.3, 0))
	await _shot("m_vhs")
	print("MONSTERSHOT fim")
	get_tree().quit()
