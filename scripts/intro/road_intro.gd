class_name RoadIntro
extends LevelKit
## Introdução jogável: Caio dirige à noite até o Sítio São Bento.
##
## Roteiro (por distância percorrida; a estrada vai para -Z):
##   z = 0     → começa dirigindo. W acelera, S freia, A/D muda de faixa, mouse olha.
##   placas    → avisos na beira da estrada; postes piscando; mata dos dois lados.
##   z ≈ -290  → a chácara aparece à direita, com uma janela acesa.
##   z ≈ -320  → o Corpo-Seco está parado no meio da pista. O carro freia sozinho.
##   [E]       → Caio abaixa para pegar a câmera no banco do passageiro (começa a gravar).
##   volta     → a estrada está vazia. O motor morre. Silêncio.
##   ataque    → ele quebra a janela do motorista e puxa Caio. Corte para o cativeiro.

signal attacked   ## o main dispara sangue/flash
signal finished   ## o main troca para o jogo (cativeiro)
signal recording_started

enum Phase { DRIVE, STOPPING, WAIT_CAMERA, LOOK_DOWN, EMPTY, ATTACK, DONE }

const ROAD_LEN := 430.0
const MAX_SPEED := 13.0
const STOP_AT := -318.0       # onde ele aparece
const LOOK_YAW := 1.6         # limites para olhar em volta dentro do carro
const LOOK_PITCH := 0.9

var phase: Phase = Phase.DRIVE
var input_enabled := true
var car: Node3D
var cam: Camera3D
var wheel: Node3D
var wheel_spin: Node3D
var driver_glass: MeshInstance3D
var camcorder: Node3D
var creature: CorpoSeco
var speed := 0.0

var _yaw := 0.0
var _pitch := 0.0
var _engine: AudioStreamPlayer
var _amb: AudioStreamPlayer
var _wait := 0.0
var _said := {}
var _shake := 0.0
var _shards: Array = []


func build() -> void:
	_road()
	_forest()
	_lampposts()
	_signs()
	_chacara()
	_build_car()
	creature = CorpoSeco.new()
	add_child(creature)
	creature.stop()
	# A estrada não tem colisão: sem isso a gravidade dele o faria cair no vazio.
	# Aqui ele é só um "boneco" movido pelo roteiro.
	creature.set_physics_process(false)
	creature.visible = false
	creature.global_position = Vector3(0, 0, -900)  # longe até a hora certa

	_engine = AudioStreamPlayer.new()
	_engine.stream = Sfx.streams["motor_loop"]
	_engine.volume_db = -10.0
	add_child(_engine)
	_engine.play()
	_amb = AudioStreamPlayer.new()
	_amb.stream = Sfx.streams["amb_externo"]
	_amb.volume_db = -20.0  # abafado: vidro fechado
	add_child(_amb)
	_amb.play()


# --- cenário --------------------------------------------------------------------------

func _road() -> void:
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(80, ROAD_LEN + 60)
	pm.subdivide_width = 40
	pm.subdivide_depth = 240
	ground.mesh = pm
	ground.material_override = Tex.mat("grama", Vector2(40, (ROAD_LEN + 60) / 2.0))
	add_child(ground)
	ground.position = Vector3(0, 0, -ROAD_LEN / 2.0)
	# Asfalto: UMA malha bem subdividida (quadrados de ~1 m) e 6 cm acima da grama.
	# Antes eram caixas de 20 m a 1 cm do chão: com o "tremor" de vértices do PS1,
	# polígonos enormes tremem muito mais que a grama em volta, e 1 cm de distância
	# não basta para o depth buffer longe da câmera. Resultado: a borda piscava.
	var road := MeshInstance3D.new()
	var rp := PlaneMesh.new()
	rp.size = Vector2(7.0, ROAD_LEN + 20.0)
	rp.subdivide_width = 6
	rp.subdivide_depth = int(ROAD_LEN + 20.0)
	road.mesh = rp
	road.material_override = Tex.mat("asfalto", Vector2(3.5, (ROAD_LEN + 20.0) / 2.0))
	add_child(road)
	road.position = Vector3(0, 0.06, -ROAD_LEN / 2.0 + 10.0)
	var z := 0.0
	while z > -ROAD_LEN:
		box(Vector3(0, 0.08, z), Vector3(0.15, 0.01, 2.0), "liso", false, 1, Color(0.75, 0.65, 0.3))
		z -= 6.0


func _forest() -> void:
	# Centenas de árvores com MultiMesh (só 2 draw calls): troncos e copas.
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.18
	trunk.bottom_radius = 0.25
	trunk.height = 1.0
	trunk.radial_segments = 5
	var crown := SphereMesh.new()
	crown.radius = 1.0
	crown.height = 1.7
	crown.radial_segments = 6
	crown.rings = 3
	var tx: Array[Transform3D] = []
	var cx: Array[Transform3D] = []
	for i in 420:
		var side := -1.0 if i % 2 == 0 else 1.0
		var x := side * rng.randf_range(6.5, 36.0)
		var zz := rng.randf_range(15.0, -ROAD_LEN - 20.0)
		# Deixa uma clareira onde fica a chácara.
		if x > 6.0 and zz < -280.0 and zz > -345.0:
			continue
		var h := rng.randf_range(4.0, 8.0)
		tx.append(Transform3D(Basis().scaled(Vector3(1, h, 1)), Vector3(x, h / 2.0, zz)))
		var r := rng.randf_range(1.6, 3.0)
		cx.append(Transform3D(Basis().scaled(Vector3(r, r, r)), Vector3(x, h + r * 0.3, zz)))
	_multimesh(trunk, tx, Tex.mat("madeira"))
	_multimesh(crown, cx, Tex.mat("liso", Vector2.ONE, Color(0.05, 0.08, 0.035)))


func _multimesh(mesh: Mesh, xforms: Array[Transform3D], mat: Material) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	add_child(mmi)


func _lampposts() -> void:
	# Postes do lado esquerdo, cada vez mais espaçados; alguns piscam muito.
	var z := -30.0
	var i := 0
	while z > -300.0:
		box(Vector3(-4.6, 3.0, z), Vector3(0.15, 6.0, 0.15), "metal")
		box(Vector3(-4.0, 5.95, z), Vector3(1.3, 0.1, 0.1), "metal", false)
		var l := bulb(Vector3(-3.5, 5.7, z), 1.6, Color(1.0, 0.72, 0.4), 13.0)
		if i % 3 == 2:
			l.set_meta("base", 0.0)  # poste queimado: só um clarão de vez em quando
			l.light_energy = 0.0
		z -= 38.0 + i * 4.0
		i += 1


func _sign(pos: Vector3, text: String, plate: Color, text_color: Color) -> void:
	# Mede o texto com a fonte do Label3D e faz a placa do tamanho dele (+ margem),
	# assim o texto nunca vaza para fora da placa.
	const FONT_SIZE := 48
	const PIXEL := 0.0055
	var font := ThemeDB.fallback_font
	var tsize := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, FONT_SIZE) * PIXEL
	var bsize := Vector3(tsize.x + 0.3, tsize.y + 0.2, 0.05)
	var post_h := pos.y - bsize.y / 2.0 + 0.2  # do chão até um pouco acima da base da placa
	box(Vector3(pos.x, post_h / 2.0, pos.z - 0.06), Vector3(0.1, post_h, 0.1), "madeira")
	var board := box(pos, bsize, "liso", false, 1, plate)
	box(Vector3(0, 0, -0.005), bsize + Vector3(0.06, 0.06, 0.0), "liso", false, 1, plate.darkened(0.5), board)  # borda
	var lbl := Label3D.new()
	lbl.text = text
	lbl.font = font
	lbl.font_size = FONT_SIZE
	lbl.pixel_size = PIXEL
	lbl.modulate = text_color
	lbl.outline_size = 0
	lbl.double_sided = false
	lbl.shaded = true  # só aparece quando o farol ilumina
	lbl.position = Vector3(0, 0, 0.03)
	board.add_child(lbl)


func _signs() -> void:
	var y := Color(0.8, 0.65, 0.1)
	_sign(Vector3(4.4, 2.0, -55), "CUIDADO\nANIMAIS NA PISTA", y, Color(0.05, 0.05, 0.05))
	_sign(Vector3(4.4, 2.0, -135), "S. BENTO  2 km", Color(0.1, 0.35, 0.15), Color(0.9, 0.9, 0.85))
	_sign(Vector3(4.4, 2.0, -205), "NÃO PARE\nÀ NOITE", Color(0.55, 0.53, 0.5), Color(0.45, 0.02, 0.02))
	_sign(Vector3(4.4, 2.0, -270), "SÍTIO\nSÃO BENTO  →", Color(0.3, 0.2, 0.1), Color(0.85, 0.8, 0.7))


func _chacara() -> void:
	# Cerca, porteira e a casa ao longe à direita, com uma janela acesa.
	var z := -282.0
	while z > -345.0:
		if absf(z + 300.0) > 2.5:  # vão da porteira em z = -300
			box(Vector3(7.5, 0.7, z), Vector3(0.12, 1.4, 0.12), "madeira")
		z -= 2.5
	box(Vector3(7.5, 1.0, -313.5), Vector3(0.06, 0.08, 63.0), "madeira", false)
	box(Vector3(7.5, 0.5, -313.5), Vector3(0.06, 0.08, 63.0), "madeira", false)
	var h := Vector3(28, 0, -318)
	box(h + Vector3(0, 1.4, 0), Vector3(12, 2.8, 8), "parede")
	var roof_mi := MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.size = Vector3(13, 2.0, 9)
	roof_mi.mesh = pm
	roof_mi.material_override = Tex.mat("telha", Vector2(6, 4))
	add_child(roof_mi)
	roof_mi.position = h + Vector3(0, 3.8, 0)
	roof_mi.rotation.y = PI / 2.0
	var win := box(h + Vector3(-6.02, 1.5, 1.5), Vector3(0.02, 0.8, 0.9), "liso", false, 1, Color(1, 0.7, 0.35))
	win.material_override = Tex.mat("liso", Vector2.ONE, Color(1.0, 0.65, 0.3), 2.5)
	bulb(h + Vector3(-7.0, 1.5, 1.5), 0.8, Color(1.0, 0.6, 0.3), 9.0)


func _build_car() -> void:
	car = Node3D.new()
	add_child(car)
	car.position = Vector3(1.6, 0, 0)
	# Caminhonete de cabine simples, montada com caixas. Eixos locais: frente = -Z,
	# direita = +X. Cabine de z = -0.75 (painel) a z = +0.78 (parede de trás).
	var red := Color(0.5, 0.17, 0.12)
	var trim := Color(0.16, 0.14, 0.12)   # forro interno
	var seat := Color(0.28, 0.21, 0.17)
	var black := Color(0.06, 0.06, 0.06)
	var B := func(pos: Vector3, size: Vector3, kind: String, col: Color) -> MeshInstance3D:
		return box(pos, size, kind, false, 1, col, car)

	# Piso, painel e console.
	B.call(Vector3(0, 0.3, 0), Vector3(1.7, 0.06, 1.6), "pano", black)
	B.call(Vector3(0, 0.78, -0.72), Vector3(1.66, 0.36, 0.42), "pano", trim)          # painel
	B.call(Vector3(-0.4, 1.0, -0.6), Vector3(0.46, 0.1, 0.18), "liso", black)          # cluster de instrumentos
	B.call(Vector3(0, 0.45, -0.2), Vector3(0.22, 0.25, 0.6), "pano", trim)            # console central
	B.call(Vector3(0, 0.66, -0.2), Vector3(0.03, 0.2, 0.03), "liso", black)            # alavanca de câmbio
	# Capô, para-lamas e grade (vistos pelo para-brisa).
	B.call(Vector3(0, 0.86, -1.8), Vector3(1.76, 0.08, 1.8), "metal", red)
	for sx in [-0.88, 0.88]:
		B.call(Vector3(sx, 0.62, -1.8), Vector3(0.08, 0.5, 1.8), "metal", red)
	# Colunas do para-brisa (A): inclinadas para trás, do painel até o teto.
	for sx in [-0.83, 0.83]:
		var pillar: MeshInstance3D = B.call(Vector3(sx, 1.34, -0.675), Vector3(0.07, 0.9, 0.07), "metal", red)
		pillar.rotation.x = 0.53  # topo inclinado para trás (+Z)
	# Teto com forro e retrovisor interno.
	B.call(Vector3(0, 1.75, 0.15), Vector3(1.74, 0.05, 1.3), "pano", trim)
	B.call(Vector3(0, 1.78, 0.15), Vector3(1.76, 0.03, 1.34), "metal", red)
	# Retrovisor interno pendurado por uma haste presa no teto (borda da frente: z = -0.5).
	B.call(Vector3(0, 1.69, -0.47), Vector3(0.03, 0.1, 0.03), "liso", black)
	B.call(Vector3(0, 1.62, -0.45), Vector3(0.26, 0.07, 0.03), "liso", Color(0.07, 0.08, 0.09))
	# Portas: painel de baixo (lataria + forro interno com apoio de braço), batente de cima
	# e coluna B. A janela fica aberta, exceto o vidro do motorista (quebra no ataque).
	for sx in [-0.86, 0.86]:
		var inner: float = sx - signf(sx) * 0.04
		B.call(Vector3(sx, 0.64, 0.0), Vector3(0.04, 0.68, 1.5), "metal", red)
		B.call(Vector3(inner, 0.64, 0.0), Vector3(0.04, 0.66, 1.46), "pano", trim)
		B.call(Vector3(inner - signf(sx) * 0.04, 0.88, 0.05), Vector3(0.06, 0.05, 0.5), "pano", seat)
		B.call(Vector3(sx, 1.72, 0.15), Vector3(0.06, 0.06, 1.3), "metal", red)
		B.call(Vector3(sx, 1.35, 0.74), Vector3(0.06, 0.8, 0.08), "metal", red)
		# Retrovisor externo: braço saindo da porta + a caixa do espelho encostada nele.
		B.call(Vector3(sx + signf(sx) * 0.07, 1.02, -0.62), Vector3(0.14, 0.04, 0.04), "metal", red)
		B.call(Vector3(sx + signf(sx) * 0.16, 1.08, -0.62), Vector3(0.1, 0.14, 0.05), "liso", black)
	# Parede de trás da cabine com o vidro traseiro (buraco no meio).
	B.call(Vector3(0, 0.675, 0.78), Vector3(1.72, 0.75, 0.06), "metal", red)
	B.call(Vector3(0, 1.62, 0.78), Vector3(1.72, 0.22, 0.06), "metal", red)
	for sx in [-0.67, 0.67]:
		B.call(Vector3(sx, 1.28, 0.78), Vector3(0.38, 0.46, 0.06), "metal", red)
	# Caçamba (aparece pelo vidro de trás).
	B.call(Vector3(0, 0.6, 1.95), Vector3(1.76, 0.06, 2.3), "metal", red.darkened(0.3))
	for sx in [-0.88, 0.88]:
		B.call(Vector3(sx, 0.85, 1.95), Vector3(0.06, 0.5, 2.3), "metal", red)
	B.call(Vector3(0, 0.85, 3.1), Vector3(1.76, 0.5, 0.06), "metal", red)
	# Bancos (motorista e passageiro) com encosto e apoio de cabeça.
	for sx in [-0.4, 0.4]:
		B.call(Vector3(sx, 0.48, 0.3), Vector3(0.58, 0.16, 0.6), "pano", seat)
		B.call(Vector3(sx, 0.92, 0.66), Vector3(0.58, 0.74, 0.12), "pano", seat)
		B.call(Vector3(sx, 1.4, 0.68), Vector3(0.3, 0.2, 0.1), "pano", seat)
	# Vidros: para-brisa e janela do motorista, quase transparentes.
	var glass := StandardMaterial3D.new()
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	# Com iluminação (não "unshaded"): à noite o vidro some e só reflete quando
	# uma luz bate nele. Unshaded deixava tudo cinza e enevoado.
	glass.albedo_color = Color(0.2, 0.25, 0.28, 0.12)
	glass.roughness = 1.0
	glass.metallic_specular = 0.0  # sem brilho (o reflexo virava um ponto no meio do vidro)
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	var ws: MeshInstance3D = B.call(Vector3(0, 1.34, -0.675), Vector3(1.6, 0.9, 0.01), "liso", Color.WHITE)
	ws.rotation.x = 0.53
	ws.material_override = glass
	driver_glass = B.call(Vector3(-0.86, 1.34, 0.0), Vector3(0.01, 0.72, 1.4), "liso", Color.WHITE)
	driver_glass.material_override = glass
	# Luz fraca de cabine para o interior não virar um buraco preto.
	var cabin := OmniLight3D.new()
	cabin.position = Vector3(0, 1.6, 0.1)
	cabin.omni_range = 2.2
	cabin.light_energy = 0.35
	cabin.light_color = Color(1.0, 0.8, 0.6)
	car.add_child(cabin)

	# Volante. Estrutura em dois nós para girar certo:
	#   wheel  → inclina a coluna de direção (só rotação X, fixa)
	#   spin   → gira em torno do próprio eixo do aro (Y local do toro)
	# O TorusMesh fica deitado no plano XZ, com o eixo em Y; por isso o giro é em Y.
	wheel = Node3D.new()
	wheel.position = Vector3(-0.4, 1.05, -0.45)
	wheel.rotation.x = 1.0
	car.add_child(wheel)
	wheel_spin = Node3D.new()
	wheel.add_child(wheel_spin)
	var tm := TorusMesh.new()
	tm.inner_radius = 0.15
	tm.outer_radius = 0.185
	tm.rings = 14
	tm.ring_segments = 5
	var wmi := MeshInstance3D.new()
	wmi.mesh = tm
	wmi.material_override = Tex.mat("liso", Vector2.ONE, Color(0.08, 0.08, 0.08))
	wheel_spin.add_child(wmi)
	box(Vector3.ZERO, Vector3(0.31, 0.03, 0.04), "liso", false, 1, Color(0.08, 0.08, 0.08), wheel_spin)  # raio
	box(Vector3(0, 0, 0.08), Vector3(0.04, 0.03, 0.16), "liso", false, 1, Color(0.08, 0.08, 0.08), wheel_spin)
	box(Vector3.ZERO, Vector3(0.09, 0.05, 0.09), "liso", false, 1, Color(0.12, 0.12, 0.12), wheel_spin)   # buzina
	box(Vector3(0, -0.2, 0), Vector3(0.06, 0.4, 0.06), "liso", false, 1, black, wheel)                 # coluna
	# Câmera VHS no banco do passageiro.
	camcorder = Node3D.new()
	camcorder.position = Vector3(0.4, 0.63, 0.25)
	camcorder.rotation.y = 0.4
	car.add_child(camcorder)
	box(Vector3.ZERO, Vector3(0.14, 0.14, 0.3), "liso", false, 1, Color(0.1, 0.1, 0.1), camcorder)
	box(Vector3(0, 0.0, -0.19), Vector3(0.09, 0.09, 0.08), "liso", false, 1, Color(0.02, 0.02, 0.03), camcorder)
	box(Vector3(0.05, 0.05, 0.1), Vector3(0.02, 0.02, 0.02), "liso", false, 1, Color(0.8, 0.05, 0.05), camcorder) \
		.material_override = Tex.mat("liso", Vector2.ONE, Color(0.9, 0.05, 0.05), 3.0)
	# Faróis.
	for hx in [-0.6, 0.6]:
		var hl := SpotLight3D.new()
		hl.position = Vector3(hx, 0.75, -2.8)
		hl.spot_range = 45.0
		hl.spot_angle = 30.0
		hl.spot_attenuation = 0.5
		hl.light_energy = 11.0
		hl.light_color = Color(1.0, 0.95, 0.8)
		hl.rotation.x = -0.04
		car.add_child(hl)
	var dash := OmniLight3D.new()
	dash.position = Vector3(-0.3, 0.98, -0.7)
	dash.omni_range = 0.8
	dash.light_energy = 0.5
	dash.light_color = Color(0.3, 0.9, 0.5)
	car.add_child(dash)
	cam = Camera3D.new()
	cam.fov = 70.0
	cam.near = 0.05
	cam.far = 140.0
	cam.position = Vector3(-0.4, 1.4, 0.15)
	car.add_child(cam)
	cam.current = true


# --- entrada ------------------------------------------------------------------------------

func handle_input(event: InputEvent) -> void:
	if not input_enabled:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and phase in [Phase.DRIVE, Phase.STOPPING, Phase.WAIT_CAMERA, Phase.EMPTY]:
		var s: float = Game.settings.sensitivity
		_yaw = clampf(_yaw - event.relative.x * s, -LOOK_YAW, LOOK_YAW)
		_pitch = clampf(_pitch - event.relative.y * s, -LOOK_PITCH, LOOK_PITCH)
	elif event.is_action_pressed("interagir") and phase == Phase.WAIT_CAMERA:
		_grab_camera()


# --- roteiro --------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if phase == Phase.DONE:
		return
	var z := car.position.z
	match phase:
		Phase.DRIVE:
			var accel := Input.is_action_pressed("frente") if input_enabled else false
			var brake := Input.is_action_pressed("tras") if input_enabled else false
			if accel:
				speed = move_toward(speed, MAX_SPEED, 3.0 * delta)
			elif brake:
				speed = move_toward(speed, 0.0, 8.0 * delta)
			else:
				speed = move_toward(speed, 0.0, 0.8 * delta)
			_steer(delta)
			_lines(z)
			if z < STOP_AT + 30.0:
				_reveal_creature()
		Phase.STOPPING:
			# Freada forçada: quem dirige é o susto, não o jogador.
			speed = move_toward(speed, 0.0, 10.0 * delta)
			if speed <= 0.01:
				phase = Phase.WAIT_CAMERA
				_wait = 0.0
				Game.say("...que porra é aquela?\n[E] Pegar a câmera")
		Phase.WAIT_CAMERA:
			_wait += delta
			# Ele dá passos lentos em direção ao carro enquanto você hesita.
			creature.global_position.z = move_toward(creature.global_position.z, car.position.z - 7.0, delta * 0.4)
			creature._animate(delta, 0.4)
			if _wait > 15.0:
				_grab_camera()  # não deixa ninguém preso aqui
	car.position.z -= speed * delta
	wheel_spin.rotation.y = lerpf(wheel_spin.rotation.y, -Input.get_axis("esquerda", "direita") * 0.8 if phase == Phase.DRIVE and input_enabled else 0.0, delta * 6.0)
	_engine.pitch_scale = 0.7 + speed / MAX_SPEED * 0.9
	# Olhar: o jogador controla, exceto quando o roteiro assume a câmera (tweens).
	if phase in [Phase.DRIVE, Phase.STOPPING, Phase.WAIT_CAMERA, Phase.EMPTY]:
		cam.rotation = Vector3(_pitch, _yaw, 0)
	_shake = move_toward(_shake, 0.0, delta * 1.5)
	cam.position = Vector3(-0.4, 1.4, 0.15) + Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * _shake * 0.05
	_update_shards(delta)


func _steer(delta: float) -> void:
	var steer := Input.get_axis("esquerda", "direita") if input_enabled else 0.0
	car.position.x = clampf(car.position.x + steer * minf(speed, 7.0) * 0.5 * delta, -2.6, 2.6)
	car.rotation.y = lerpf(car.rotation.y, -steer * 0.08 * minf(speed / 5.0, 1.0), delta * 4.0)


func _lines(z: float) -> void:
	# Falas de Caio em pontos da estrada (uma vez cada).
	var lines := [
		[-0.1, "W acelera · S freia · A/D vira · mouse olha"],
		[-70.0, "A mulher da venda disse que era depois da placa da cidade."],
		[-210.0, "\"Não pare à noite\"... que beleza."],
		[-285.0, "Ali. Sítio São Bento. Vou estacionar e filmar a casa de longe."],
	]
	for l in lines:
		if z < l[0] and not _said.has(l[0]):
			_said[l[0]] = true
			Game.say(l[1])


func _reveal_creature() -> void:
	phase = Phase.STOPPING
	creature.visible = true
	creature.global_position = Vector3(car.position.x - 0.3, 0, car.position.z - 19.0)
	var to_car := car.global_position - creature.global_position
	creature.rotation.y = atan2(-to_car.x, -to_car.z)
	Sfx.play("susto", 0.0, 0.0)
	Sfx.play("passo_forte", 2.0)  # pneu travando (aproximação lo-fi)


func _grab_camera() -> void:
	if phase != Phase.WAIT_CAMERA:
		return
	phase = Phase.LOOK_DOWN
	Game.say("")
	var tw := create_tween()
	# Abaixa e vira para o banco do passageiro.
	tw.tween_property(cam, "rotation", Vector3(-0.85, -0.95, 0.0), 0.9).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(func():
		camcorder.visible = false
		creature.visible = false  # some enquanto você não está olhando
		creature.global_position.z -= 200.0
		Sfx.play("clique", -2.0)
		recording_started.emit())
	tw.tween_interval(0.5)
	tw.tween_property(cam, "rotation", Vector3(0.0, 0.0, 0.0), 1.1).set_trans(Tween.TRANS_SINE)
	await tw.finished
	_yaw = 0.0
	_pitch = 0.0
	phase = Phase.EMPTY
	# O motor morre. Só fica o coração e o mato.
	_engine.stop()
	Sfx.play("baque", -12.0)
	await get_tree().create_timer(1.2).timeout
	Game.say("...cadê?")
	await get_tree().create_timer(3.0).timeout
	_attack()


func _attack() -> void:
	phase = Phase.ATTACK
	input_enabled = false
	# Ele está do lado de fora da janela do motorista (esquerda), virado para dentro.
	creature.visible = true
	creature.global_position = car.to_global(Vector3(-1.25, -0.15, 0.25))
	creature.rotation.y = car.rotation.y - PI / 2.0  # olha para +X local (para dentro do carro)
	creature.arm_l.rotation.x = 1.4
	creature.arm_r.rotation.x = 1.2
	Sfx.play("vidro_quebra", 4.0, 0.0)
	Sfx.play("jumpscare", 4.0, 0.0)
	driver_glass.visible = false
	_spawn_shards()
	_shake = 1.0
	var tw := create_tween()
	tw.tween_property(cam, "rotation", Vector3(0.05, 1.35, 0.0), 0.18)
	tw.tween_interval(0.9)
	tw.tween_callback(func():
		attacked.emit()
		Sfx.play("baque", 4.0))
	tw.tween_property(cam, "rotation", Vector3(0.6, 1.6, 0.5), 0.3)  # puxado pela janela
	tw.tween_interval(1.6)
	await tw.finished
	phase = Phase.DONE
	_amb.stop()
	finished.emit()


func _spawn_shards() -> void:
	for i in 30:
		var s := box(Vector3(-0.8, randf_range(1.0, 1.5), randf_range(-0.6, 0.6)), Vector3(0.04, 0.04, 0.01),
			"liso", false, 1, Color(0.7, 0.8, 0.8), car)
		s.material_override = Tex.mat("liso", Vector2.ONE, Color(0.7, 0.85, 0.85), 0.8)
		_shards.append({"n": s, "v": Vector3(randf_range(0.5, 2.5), randf_range(-0.5, 1.5), randf_range(-1, 1)), "life": 1.5})


func _update_shards(delta: float) -> void:
	for s in _shards.duplicate():
		s.v.y -= 6.0 * delta
		s.n.position += s.v * delta
		s.n.rotation += Vector3(7, 5, 3) * delta
		s.life -= delta
		if s.life <= 0.0:
			s.n.queue_free()
			_shards.erase(s)


## Usado pelo menu de pausa ("Pular introdução") e pelos testes.
func skip() -> void:
	if phase == Phase.DONE:
		return
	phase = Phase.DONE
	recording_started.emit()
	finished.emit()
