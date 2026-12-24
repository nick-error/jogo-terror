class_name VisualShot
## `godot -- --visualshot [prefixo...]`: passa pelos cômodos, criaturas e exterior e tira prints
## (conferência visual). Com argumentos, só os prints cujo nome começa com um deles.
## `--claro` acrescenta uma luz de conferência; sem ela, sai como o jogador vê.

const F := 3.2
const B := -3.6
## [nome, de onde (pé), para onde olha]
const VIEWS := [
	["v_sala", Vector3(-4.2, 0, -12.9), Vector3(-10.5, 1.1, -16.5)],
	["v_sala_tv", Vector3(-9.5, 0, -14.6), Vector3(-3.3, 0.9, -16.9)],
	["v_hall", Vector3(0.6, 0, -17.6), Vector3(-0.6, 1.4, -12.0)],
	["v_jantar", Vector3(3.8, 0, -12.8), Vector3(10.5, 1.0, -16.5)],
	["v_corredor", Vector3(-11.2, 0, -19.0), Vector3(8.0, 1.4, -19.0)],
	["v_escritorio", Vector3(-7.0, 0, -20.8), Vector3(-10.0, 0.9, -27.5)],
	["v_lavanderia", Vector3(-3.6, 0, -27.0), Vector3(-5.2, 1.0, -21.0)],
	["v_banheiro", Vector3(2.5, 0, -24.6), Vector3(0.9, 0.9, -28.0)],
	["v_cozinha", Vector3(4.6, 0, -20.7), Vector3(10.5, 0.9, -26.0)],
	["v_escada", Vector3(-1.8, 0, -18.6), Vector3(-1.8, 1.9, -24.0)],
	["v_casal", Vector3(-4.0, F, -18.8), Vector3(-10.5, 0.8 + F, -24.5)],
	["v_costura", Vector3(-5.2, F, -16.9), Vector3(-1.4, 1.1 + F, -13.0)],
	["v_criancas", Vector3(5.9, F, -19.7), Vector3(2.8, 0.7 + F, -25.0)],
	["v_banheiro_cima", Vector3(5.4, F, -18.4), Vector3(3.0, 0.8 + F, -12.6)],
	["v_deposito", Vector3(6.8, F, -13.0), Vector3(10.4, 1.0 + F, -18.5)],
	["v_corredor_cima", Vector3(0.5, F, -12.8), Vector3(0.5, 1.4 + F, -26.0)],
	["v_oficina", Vector3(21.2, 0, -23.8), Vector3(16.5, 1.0, -28.0)],
	["v_empregada", Vector3(17.6, 0, -22.3), Vector3(21.0, 0.9, -17.5)],
	["v_biblioteca", Vector3(-14.6, 0, -22.7), Vector3(-20.5, 1.1, -27.0)],
	["v_bebe", Vector3(-14.7, F, -16.8), Vector3(-20.0, 1.0 + F, -21.5)],
	["v_porao", Vector3(15.5, B, -22.6), Vector3(15.5, 0.6 + B, -27.4)],
	["v_caldeira", Vector3(17.7, B, -22.8), Vector3(20.4, 1.0 + B, -27.4)],
	["v_carnes", Vector3(7.3, B, -21.3), Vector3(3.8, 1.2 + B, -17.4)],
	["v_adega", Vector3(7.4, B, -23.4), Vector3(3.6, 0.9 + B, -27.4)],
	["v_galeria", Vector3(-7.9, B, -21.4), Vector3(-11.0, 1.0 + B, -26.5)],
	["v_jaula", Vector3(-6.9, F, -12.8), Vector3(-10.5, 1.0 + F, -16.5)],
	["v_cachorro", Vector3(15.4, B, -25.4), Vector3(15.4, 0.6 + B, -27.4)],
	["v_boneca", Vector3(3.6, F, -20.5), Vector3(3.2, 0.2 + F, -21.5)],
	["v_manequim", Vector3(-1.9, F, -14.9), Vector3(-1.6, 1.2 + F, -13.2)],
	["v_altura", Vector3(4.6, F, -20.9), Vector3(5.2, 1.4 + F, -19.0)],
	["v_sumidos", Vector3(-10.0, 0, -24.9), Vector3(-12.0, 1.5, -24.9)],
	["v_facas", Vector3(5.2, 0, -26.0), Vector3(5.2, 1.4, -28.0)],
	["v_mesa", Vector3(7.4, 0, -13.4), Vector3(7.5, 0.8, -15.3)],
	["v_avo", Vector3(-15.0, F, -27.0), Vector3(-19.5, 0.8 + F, -24.0)],
	["v_hospedes", Vector3(-15.0, 0, -21.2), Vector3(-20.0, 0.8, -17.0)],
	["v_fora_frente", Vector3(4.0, 0, 6.0), Vector3(-2.0, 3.2, -14.0)],
	["v_fora_curral", Vector3(-22.0, 0, 6.0), Vector3(-32.0, 1.2, -2.0)],
	["v_fora_milho", Vector3(-3.0, 0, 30.0), Vector3(-16.0, 1.5, 24.0)],
	["v_fora_ceu", Vector3(8.0, 0, 30.0), Vector3(-2.0, 12.0, 0.0)],
	["v_noite2", Vector3(432.0, 0, 2.0), Vector3(429.0, 1.0, -1.5)],
	["v_noite2b", Vector3(428.2, 0, -1.8), Vector3(431.5, 1.0, 1.5)],
	["v_noite3", Vector3(461.8, 0, 1.8), Vector3(458.5, 1.0, -1.5)],
	["v_noite3b", Vector3(461.0, 0, 1.8), Vector3(460.0, 4.6, -1.0)],
	["v_noite4c", Vector3(490.6, 0, 0.2), Vector3(488.0, 0.6, -2.0)],
	["v_noite2c", Vector3(429.8, 0, 0.6), Vector3(428.0, 0.3, 1.9)],
	["v_noite4", Vector3(491.8, 0, 1.8), Vector3(488.5, 1.0, -1.5)],
	["v_noite4b", Vector3(488.2, 0, -1.8), Vector3(491.5, 1.0, 1.5)],
	["v_fora_capela", Vector3(-20.0, 0, -29.0), Vector3(-29.0, 2.2, -36.0)],
]


static func run(m: Node) -> void:
	var only: Array = []
	for a in OS.get_cmdline_user_args():
		if not a.begins_with("--"):
			only.append(a)
	var want := func(n: String) -> bool:
		return only.is_empty() or only.any(func(o): return n.begins_with(o))
	var tree := m.get_tree()
	DirAccess.make_dir_recursive_absolute("user://shots")
	await tree.process_frame
	if want.call("v_menu"):
		await tree.create_timer(1.0).timeout
		await m._shot("v_menu")
		print("MENU enemy ", m.title_world.enemy.global_position, " cam ", m.title_world.cam.global_transform)
	m.title_screen.visible = false
	Game.new_run()
	Game.captures = 1
	Engine.time_scale = 6.0  # acordar depressa
	m._begin_night()
	await tree.create_timer(16.0).timeout
	Engine.time_scale = 1.0
	m._show_msg("")
	m.msg_label.visible = false
	m.enemy.frozen = true
	m.enemy.global_position = Vector3(0, -50, 0)
	var p: Player = m.player
	p.flashlight.visible = true
	if "--claro" in OS.get_cmdline_user_args():
		var lamp := OmniLight3D.new()
		lamp.light_energy = 0.9
		lamp.omni_range = 12.0
		lamp.position = Vector3(0, 0.3, 0)
		p.cam.add_child(lamp)
	if "--limpo" in OS.get_cmdline_user_args():
		Game.settings.video_mode = "nenhum"
	for v in VIEWS:
		if want.call(v[0]):
			await m._r12_look(v[0], v[1], v[2], 6)
			# Custo do quadro (chamadas de desenho no SubViewport do jogo), para comparar versões.
			var vp: Viewport = p.get_viewport()
			print("CUSTO %s desenhos=%d triangulos=%d" % [v[0], vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME), vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)])
	await _creature(m, want)
	print("VISUALSHOT fim")
	tree.quit()


## Corpo-Seco posado na sala e no corredor, à luz da lanterna.
static func _creature(m: Node, want: Callable) -> void:
	var e: CorpoSeco = m.enemy
	e.set_physics_process(false)
	var poses := [
		["m_parado", Vector3(0.0, 0, -15.0), Vector3(0.0, 0, -17.6), CorpoSeco.S.PATROL, 0.0, 0.0, 1.25],
		["m_perfil", Vector3(0.0, 0, -15.0), Vector3(2.5, 0, -15.6), CorpoSeco.S.PATROL, 1.4, 0.0, 1.2],
		["m_costas", Vector3(0.0, 0, -15.0), Vector3(0.6, 0, -12.6), CorpoSeco.S.PATROL, 1.4, 0.0, 1.2],
		["m_cacando", Vector3(0.0, 0, -14.4), Vector3(0.3, 0, -17.4), CorpoSeco.S.CHASE, 5.0, 0.0, 1.3],
		["m_golpe", Vector3(0.0, 0, -14.9), Vector3(0.2, 0, -16.9), CorpoSeco.S.CHASE, 0.0, 1.42, 1.5],
		["m_rosto", Vector3(0.0, 0, -15.0), Vector3(0.05, 0, -16.2), CorpoSeco.S.PATROL, 0.0, 0.0, 2.05],
		["m_grito", Vector3(0.0, 0, -15.0), Vector3(-0.1, 0, -16.35), CorpoSeco.S.CHASE, 0.0, 0.0, 1.95],
		["m_longe", Vector3(9.0, 0, -19.0), Vector3(-6.0, 0, -19.0), CorpoSeco.S.PATROL, 0.0, 0.0, 1.3],
	]
	for q in poses:
		if not want.call(q[0]):
			continue
		e.global_position = q[1]
		var d: Vector3 = Vector3(0, 0, -17.6) - q[1]
		if q[0] == "m_longe":
			d = q[2] - q[1]
		e.rotation.y = atan2(-d.x, -d.z)
		e.state = q[3]
		for k in 60:
			e._time += 1.0 / 60.0
			e._attack_t = q[5]
			e._animate(1.0 / 60.0, q[4])
		await m._r12_look(q[0], q[2], q[1] + Vector3(0, q[6], 0), 4)
	e._attack_t = 0.0
