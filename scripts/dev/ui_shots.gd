class_name UiShots
## Dev, interface: `godot -- --uishot` tira prints de todas as telas (user://shots/ui_*.png).
## check_ui() são as checagens da interface, chamadas no fim do SelfTest e por `-- --uitest`.


static func run(m: Node) -> void:
	DirAccess.make_dir_recursive_absolute("user://shots")
	var tree := m.get_tree()
	for i in 20:
		await tree.process_frame
	Game.progress.reached_house = true
	m._show_title()
	UiTheme.focus_first(m.title_screen)
	await m._shot("ui_01_menu")
	for i in 4:
		m.options.open(i)
		await m._shot("ui_02_opcoes_%d" % i)
	m.options.close()
	m.credits.open()
	await m._shot("ui_03_creditos")
	m.credits._licenses()
	await m._shot("ui_03_licencas")
	m.credits.close()
	m._show_warning()
	await m._shot("ui_04_aviso")
	m.warning_screen.free()
	m._start_game()
	await tree.create_timer(4.0).timeout
	await m._shot("ui_05_historia")
	m._card_click()
	m._card_click()
	await tree.create_timer(10.0).timeout
	Game.say("SENHORA: Se ver ele no caminho, não para o carro.   [E]")
	await m._shot("ui_06_fala")
	m._start_at_house()
	await tree.create_timer(9.0).timeout
	m.enemy.frozen = true
	Game.settings.captions = true
	m.player.flashlight.visible = true
	Game.recording = true
	for t in CasaraoExtras.NOTES:
		Game.letters.append(t[0])
	Game.give_item("pe_de_cabra")
	Game.give_item("bandagem")
	Game.give_item("revolver")
	Game.add_ammo(3)
	Game.say("Trancada. A fechadura é grande, de chave antiga.")
	var cam: Camera3D = m.player.cam
	Sfx.play_at("latido", cam.global_position + cam.global_basis.x * 5.0)
	Sfx.play_at("passo_forte", cam.global_position - cam.global_basis.x * 5.0)
	Sfx.play("visto_0", -30.0)
	await m._shot("ui_07_legendas")
	m.big_label.text = "NOITE 1"
	m.big_label.modulate.a = 1.0
	await m._shot("ui_08_noite")
	m.big_label.modulate.a = 0.0
	Game.hold("pe_de_cabra")
	m.inv_menu.toggle()
	await tree.create_timer(0.6).timeout
	await m._shot("ui_09_inventario")
	m._open_letters()
	for i in 4:
		m._note_i = i
		m._show_note(Game.letters[i])
		await m._shot("ui_10_carta_%d" % (i + 1))
	m._close_note()
	m._set_paused(true)
	await m._shot("ui_11_pausa")
	m.pause_menu._ask("Voltar ao menu? " + m.pause_menu._loss(), func(): pass)
	await m._shot("ui_12_confirma")
	m.pause_menu._unask()
	m.options.open(0)
	await m._shot("ui_13_opcoes_no_jogo")
	m._set_paused(false)
	# Outras telas: 1080p, 16:10 (Steam Deck) e 4:3.
	for s in [Vector2i(1920, 1080), Vector2i(1280, 800), Vector2i(1024, 768)]:
		m.get_window().size = s
		Game.say("Trancada. A fechadura é grande, de chave antiga.")
		m.inv_menu.toggle()
		await m._shot("ui_20_tab_%dx%d" % [s.x, s.y])
		m.inv_menu.toggle()
		m._set_paused(true)
		m.options.open(2)
		await m._shot("ui_21_opcoes_%dx%d" % [s.x, s.y])
		m._set_paused(false)
	m.get_window().size = Vector2i(1280, 720)
	Game.settings.aspect = "4:3"
	Game.settings.sub_size = "g"
	Game.settings.sub_bg = "solido"
	Game.say("Trancada. A fechadura é grande, de chave antiga.")
	await m._shot("ui_22_4x3_legenda_grande")
	Game.settings.aspect = "16:9"
	m._show_title()
	await m._shot("ui_14_menu_continuar")
	m._confirm_new(m.play_btn)
	await m._shot("ui_14_menu_nova")
	m._game_over()
	await m._shot("ui_30_fim")
	tree.quit()


static func _key(code: Key, on := true) -> InputEventKey:
	var k := InputEventKey.new()
	k.physical_keycode = code
	k.pressed = on
	return k


static func _tap(m: Node, code: Key) -> void:
	Input.parse_input_event(_key(code))
	await m.get_tree().process_frame
	Input.parse_input_event(_key(code, false))
	await m.get_tree().process_frame


static func check_ui(m: Node) -> void:
	var tree := m.get_tree()
	m._show_title()
	m.options.open()
	await tree.process_frame
	SelfTest.check("opções abrem no menu", m.options.visible)
	await _tap(m, KEY_ESCAPE)
	SelfTest.check("ESC fecha as opções e continua no menu", not m.options.visible and m.title_screen.visible)

	# Teclas: troca, conflito, reservada, textos e volta ao padrão.
	SelfTest.check("troca E por R", Game.rebind("interagir", _key(KEY_R)) and InputMap.event_is_action(_key(KEY_R), "interagir")
		and not InputMap.event_is_action(_key(KEY_E), "interagir"))
	SelfTest.check("o texto acompanha a tecla", Game.fix_keys("[E] Sair") == "[R] Sair")
	Game.rebind("lanterna", _key(KEY_R))
	SelfTest.check("tecla repetida: as duas ações trocam", InputMap.event_is_action(_key(KEY_F), "interagir")
		and InputMap.event_is_action(_key(KEY_R), "lanterna"))
	SelfTest.check("ESC e números não podem ser trocados", not Game.rebind("correr", _key(KEY_ESCAPE)) and not Game.rebind("correr", _key(KEY_1)))
	Game.rebind("arma", _key(KEY_C))
	SelfTest.check("tecla alternativa (C) sai do agachar quando vira outra ação", not InputMap.event_is_action(_key(KEY_C), "agachar"))
	Game.reset_settings()
	SelfTest.check("restaurar padrões volta as teclas", InputMap.event_is_action(_key(KEY_E), "interagir")
		and InputMap.event_is_action(_key(KEY_C), "agachar") and Game.settings.binds.is_empty())
	Game.settings.fullscreen = false

	# Começar direto na casa, sem a estrada.
	m._start_at_house()
	var t := 0.0
	while not (m.player and m.player.input_enabled) and t < 25.0:
		await SelfTest.wait(m, 0.25)
		t += 0.25
	var p: Player = m.player
	SelfTest.check("pular a estrada começa na noite 1, de pé", p != null and p.input_enabled and Game.night() == 1 and m.st == m.St.PLAYING)
	m.enemy.frozen = true

	# Avisos não apagam a fala.
	Game.say("fala de teste")
	Game.give_item("grampo")
	SelfTest.check("pegar item não apaga a fala", m.msg_label.text == "fala de teste" and m.notices.get_child_count() == 1)

	# Legendas de sons.
	var at := p.cam.global_position + p.cam.global_basis.x * 4.0
	Sfx.play_at("latido", at)
	SelfTest.check("legendas de sons desligadas: nada aparece", m.captions.get_child_count() == 0)
	Game.settings.captions = true
	Sfx.play_at("latido", at)
	SelfTest.check("som à direita ganha legenda com seta", m.captions.get_child_count() == 1
		and (m.captions.get_child(0) as Label).text == "[Cachorro latindo] >")
	Sfx.play_at("latido", at)
	Sfx.play_at("vidro_quebra", at + Vector3(500, 0, 0))
	Sfx.play("madeira")
	SelfTest.check("sem repetir, sem som longe demais, sem gestos do jogador", m.captions.get_child_count() == 1)
	Game.settings.captions = false

	# Cartas pelo TAB.
	Game.note_opened.emit("carta um")
	SelfTest.check("carta abre e trava o jogador", m.note_view.visible and not p.input_enabled)
	await _tap(m, KEY_E)
	Game.note_opened.emit("carta dois")
	await _tap(m, KEY_E)
	Game.note_opened.emit("carta um")
	await _tap(m, KEY_E)
	SelfTest.check("cartas lidas ficam guardadas uma vez só", Game.letters.size() == 2)
	await _tap(m, KEY_TAB)
	SelfTest.check("TAB abre o inventário", m.inv_menu.visible)
	await _tap(m, KEY_L)
	SelfTest.check("L relê a última carta", m.note_view.visible and not m.inv_menu.visible and m.paper.label.text == "carta dois")
	await _tap(m, KEY_D)
	SelfTest.check("D passa para a outra carta", m.paper.label.text == "carta um")
	await _tap(m, KEY_E)
	SelfTest.check("E guarda a carta e volta a andar", not m.note_view.visible and p.input_enabled)

	# Agachar alternado.
	Game.settings.crouch_toggle = true
	await _tap(m, KEY_CTRL)
	await SelfTest.wait(m, 0.3)
	SelfTest.check("agachar alternado: continua agachado sem segurar", p.crouching)
	await _tap(m, KEY_CTRL)
	await SelfTest.wait(m, 0.3)
	SelfTest.check("agachar alternado: segundo toque levanta", not p.crouching)
	Game.settings.crouch_toggle = false

	# Pausa: confirmação e opções por cima.
	await _tap(m, KEY_ESCAPE)
	SelfTest.check("ESC pausa", m.pause_menu.visible and tree.paused)
	m.pause_menu._ask("teste", func(): pass)
	await _tap(m, KEY_ESCAPE)
	SelfTest.check("ESC na confirmação volta para a pausa", m.pause_menu.visible and m.pause_menu._main_box.visible)
	m.options.open(2)
	m.options._listen("correr", m.options._tab_btns[0])
	await _tap(m, KEY_ESCAPE)
	SelfTest.check("ESC cancela a troca de tecla sem fechar nada", m.options.visible and m.options._listening == "")
	await _tap(m, KEY_ESCAPE)
	await _tap(m, KEY_ESCAPE)
	SelfTest.check("ESC, ESC: fecha as opções e volta ao jogo", not m.options.visible and not tree.paused and m.st == m.St.PLAYING)

	# Janela maior: a interface cresce e o mundo continua do tamanho da janela.
	m.get_window().size = Vector2i(1920, 1080)
	await SelfTest.wait(m, 0.3)
	SelfTest.check("1080p: interface em escala 1,5", is_equal_approx(m.get_window().content_scale_factor, 1.5))
	SelfTest.check("1080p: imagem cobre a janela", (m.vp_container.size * m.vp_container.scale).is_equal_approx(m.ui_root.size))
	m.get_window().size = Vector2i(1280, 720)
	m._game_over()
	SelfTest.check("tela final aparece com o resumo", m.end_screen.visible and "Noites" in (m.end_screen.get_node("V/Dados") as Label).text)
