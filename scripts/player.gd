class_name Player
extends CharacterBody3D
## Jogador em 1ª pessoa estilo Puppet Combo: mouse livre, sem head bob.
## Correr faz barulho e gasta estamina; agachar é silencioso.

signal prompt_changed(text: String)

const WALK := 2.8
const RUN := 5.0
const CROUCH := 1.4
const STAND_H := 1.7
const CROUCH_H := 1.0
const EYE_OFFSET := 0.1  # olhos ficam 10 cm abaixo do topo da cápsula
const GRAVITY := 18.0

## Quem manda no controle é o main durante captura/acordar/fim (`input_lock`): minijogos,
## escadas e animações que terminam nesse meio tempo não conseguem devolver o controle.
var input_lock := false:
	set(v):
		input_lock = v
		if v:
			input_enabled = false
var input_enabled := true:
	set(v):
		input_enabled = v and not input_lock
var crouching := false
var force_crouch := false  ## cenas roteirizadas (ex.: troca do pneu) põem o jogador agachado
var scripted_head := false  ## cena roteirizada controla a altura da cabeça (ex.: acordar deitado)
var menu_open := false     ## TAB aberto: ele mesmo trata 1-4/Q (senão a tecla valia duas vezes)
var input_hook: Callable     ## minijogos (ex.: trinco da jaula) recebem a entrada no lugar do jogador
var stamina := 1.0
var winded := false  ## fôlego acabou: só corre de novo depois de recuperar 25%
var gun_out := false
var hand_item: Node3D   ## modelo do item que está na mão (Game.held)
var hidden_in: HideSpot = null
## Agachado embaixo da mesa de jantar (Casarao._table_hide): escondido sem botão.
var under_table: Area3D = null
var under_table_seen := false  ## ele te viu entrar: a mesa não esconde mais
var table_exit: Callable       ## embaixo da mesa (entrou pela animação): [E] sai
var in_vent = null  ## duto de ventilação em que está (Dictionary do Casarao) ou null
## Hora (msec) em que o Corpo-Seco viu o jogador pela última vez. Usada para saber
## se ele te viu entrar no esconderijo.
var last_seen_by_enemy := -100000

var head: Node3D
var cam: Camera3D
var flashlight: SpotLight3D
var gun_model: Node3D
var muzzle: OmniLight3D
var shape: CapsuleShape3D
var col: CollisionShape3D
var ray: RayCast3D

var _step_dist := 0.0
var _pitch := 0.0
var _current_prompt := ""
var _breath_cd := 0.0
var _recoil := 0.0
var _crouch_on := false  ## opção "alternar": agachado até apertar de novo
var _run_on := false


func _ready() -> void:
	add_to_group("player")  # o cachorro do porão procura o jogador por aqui
	collision_layer = 2
	collision_mask = 1 | Door.LAYER
	var cs := CollisionShape3D.new()
	col = cs
	shape = CapsuleShape3D.new()
	shape.radius = 0.32
	shape.height = STAND_H
	cs.shape = shape
	cs.position.y = STAND_H / 2.0
	add_child(cs)

	head = Node3D.new()
	head.position.y = STAND_H - EYE_OFFSET
	add_child(head)
	cam = Camera3D.new()
	cam.fov = Game.settings.fov
	Game.settings_changed.connect(_apply_fov)
	cam.near = 0.05
	cam.far = 120.0
	head.add_child(cam)
	cam.current = true

	# Lanterna: ilumina, mas também deixa você visível de mais longe.
	flashlight = SpotLight3D.new()
	flashlight.spot_range = 20.0
	# Miolo forte que vai morrendo até a borda (antes era um disco chapado de borda dura).
	flashlight.spot_angle = 31.0
	flashlight.spot_angle_attenuation = 1.7
	flashlight.spot_attenuation = 0.8
	flashlight.light_energy = 2.9
	flashlight.light_color = Color(1.0, 0.92, 0.75)
	flashlight.shadow_enabled = true
	flashlight.position = Vector3(0.15, -0.1, 0.0)
	flashlight.visible = false
	cam.add_child(flashlight)
	# Sobra de luz em volta do facho: dá para adivinhar o que está do lado, sem iluminar.
	spill = SpotLight3D.new()
	spill.spot_range = 7.0
	spill.spot_angle = 58.0
	spill.spot_angle_attenuation = 1.2
	spill.light_color = Color(0.95, 0.85, 0.7)
	flashlight.add_child(spill)
	_build_dust()

	ray = RayCast3D.new()
	ray.target_position = Vector3(0, 0, -2.2)
	ray.collision_mask = 1 | 8 | Door.LAYER  # paredes/portas bloqueiam, interagíveis respondem
	ray.collide_with_areas = false
	cam.add_child(ray)

	_build_gun()
	# Item na mão (teclas 1-3): o modelo do item aparece embaixo à direita, como a arma.
	hand_item = Node3D.new()
	hand_item.position = Vector3(0.2, -0.17, -0.38)
	hand_item.rotation = Vector3(0.5, -0.4, 0.0)
	cam.add_child(hand_item)
	Game.held_changed.connect(_refresh_hand)
	_refresh_hand()


var spill: SpotLight3D
var dust: CPUParticles3D

## Poeira parada no ar, que só aparece dentro do facho (o material recebe luz).
func _build_dust() -> void:
	dust = CPUParticles3D.new()
	dust.amount = 46
	dust.lifetime = 7.0
	dust.preprocess = 7.0
	dust.local_coords = false
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	dust.emission_box_extents = Vector3(1.4, 0.9, 1.6)
	dust.position = Vector3(0, 0, -2.1)
	dust.gravity = Vector3(0, -0.012, 0)
	dust.initial_velocity_min = 0.01
	dust.initial_velocity_max = 0.05
	dust.spread = 180.0
	dust.scale_amount_min = 0.5
	dust.scale_amount_max = 1.2
	var q := QuadMesh.new()
	q.size = Vector2(0.007, 0.007)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.62, 0.56, 0.46)
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	q.material = m
	dust.mesh = q
	dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flashlight.add_child(dust)


func _process(_delta: float) -> void:
	# A sobra acompanha o facho (se ele piscar ou enfraquecer, ela vai junto).
	spill.light_energy = flashlight.light_energy * 0.13


func _build_gun() -> void:
	# Revólver (o mesmo modelo do item no mapa), preso na câmera.
	gun_model = Node3D.new()
	gun_model.position = Vector3(0.2, -0.16, -0.42)
	cam.add_child(gun_model)
	ItemModels.revolver(gun_model)
	muzzle = OmniLight3D.new()
	muzzle.position = Vector3(0, 0, -0.3)
	muzzle.omni_range = 10.0
	muzzle.light_energy = 0.0
	muzzle.light_color = Color(1, 0.8, 0.4)
	gun_model.add_child(muzzle)
	gun_model.visible = false


func _refresh_hand() -> void:
	if hand_item == null:
		return
	for c in hand_item.get_children():
		c.queue_free()
	# Rodada 14: o revólver é segurado como qualquer item (TAB/tecla 4/Q). Na mão = sacado.
	gun_out = Game.held == "revolver" and hidden_in == null
	gun_model.visible = gun_out
	if Game.held != "" and Game.held != "revolver":
		ItemModels.build(Game.held, hand_item)
		# Item comprido (pé de cabra, alicate) fica menor na mão para não tampar a tela.
		var s := ItemModels.size_of(Game.held)
		hand_item.scale = Vector3.ONE * clampf(0.3 / maxf(maxf(s.x, s.z), 0.01), 0.35, 1.0)
	hand_item.visible = Game.held != "" and Game.held != "revolver" and hidden_in == null


## Rodada 20 (pedido do Nick): animação da ferramenta da mão no uso. Sem mãos (ele achou
## feias): a câmera mira o ponto, a ferramenta entra na tela apontando para ele e faz o
## movimento. `reps` = quantos parafusos (chave de fenda) / trancos (pé de cabra).
## Quem chama faz o barulho grande e o efeito depois do `await`.
const TOOLS := ["alicate", "chave_fenda", "pe_de_cabra"]
var tool_busy := false

## Usando uma ferramenta, num minijogo ou numa cena curta: o inventário fica travado.
func is_busy() -> bool:
	return tool_busy or input_hook.is_valid() or not input_enabled


## Levou golpe ou foi capturado no meio de um minijogo: fecha como se tivesse desistido
## (botão direito). Antes a tela da fechadura/cofre ia junto para o cativeiro, e a tampa da
## privada deixava o mouse preso na noite seguinte.
func abort_minigame() -> void:
	if not input_hook.is_valid():
		return
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_RIGHT
	ev.pressed = true
	input_hook.call(ev)


func tool_anim(target: Vector3, reps := 1) -> void:
	var id := Game.held
	if hand_item == null or id not in TOOLS or tool_busy:
		return
	tool_busy = true
	var was_input := input_enabled
	input_enabled = false
	var own_zoom: bool = cam.fov > Game.settings.fov - 1.0
	if own_zoom:
		zoom_to(target, 45.0, 0.3)
	var rest_p := hand_item.position
	var rest_r := hand_item.rotation
	var model: Node3D = hand_item.get_child(0) if hand_item.get_child_count() > 0 else null
	# Pose de uso: o comprimento da ferramenta (eixo X do modelo) aponta para frente da
	# câmera (-Z); a ponta de trabalho do pé de cabra (a chata) fica no -X do modelo.
	var yaw := -PI / 2.0 if id == "pe_de_cabra" else PI / 2.0
	var aim_p := Vector3(0.035, -0.06, -0.42)
	var aim_r := Vector3(0.12, yaw, 0.0)
	if id == "chave_fenda":
		# Curta: vista de ponta só mostrava o cabo. Vem de lado, na diagonal, até o centro.
		aim_p = Vector3(0.1, -0.075, -0.3)
		aim_r = Vector3(0.3, yaw + 0.6, 0.0)
	var tw := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(hand_item, "position", aim_p, 0.3)
	tw.parallel().tween_property(hand_item, "rotation", aim_r, 0.3)
	await tw.finished
	match id:
		"chave_fenda":
			# Encosta e gira (meia volta para a esquerda, solta, de novo) em cada parafuso.
			for k in reps:
				var t2 := create_tween()
				t2.tween_property(hand_item, "position", aim_p + Vector3(0, 0, -0.04), 0.08)
				for q in 3:
					if model:
						t2.tween_property(model, "rotation:x", model.rotation.x - PI * (q + 1), 0.13)
				t2.tween_property(hand_item, "position", aim_p, 0.08)
				get_tree().create_timer(0.2).timeout.connect(func(): Sfx.play("clique", -14.0, 0.2))
				await t2.finished
				Sfx.play("metal", -16.0, 0.2)  # parafuso caindo
		"alicate":
			# Encaixa a mandíbula, aperta (os cabos fecham) com tranco e solta.
			var t2 := create_tween()
			t2.tween_property(hand_item, "position", aim_p + Vector3(0, 0, -0.07), 0.15)
			if model:
				t2.tween_property(model, "scale:z", model.scale.z * 0.45, 0.35).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
			t2.parallel().tween_property(hand_item, "rotation:z", 0.12, 0.35)
			await t2.finished
			var t3 := create_tween()
			t3.tween_property(hand_item, "position", aim_p + Vector3(0, -0.02, -0.03), 0.06)  # tranco do corte
			if model:
				t3.tween_property(model, "scale:z", model.scale.z / 0.45, 0.25)
			await t3.finished
		"pe_de_cabra":
			# Enfia a ponta e força para baixo aos trancos, tremendo.
			var t2 := create_tween()
			t2.tween_property(hand_item, "position", aim_p + Vector3(0, 0, -0.08), 0.15)
			await t2.finished
			for k in maxi(reps, 2):
				var t3 := create_tween()
				t3.tween_property(hand_item, "rotation:x", aim_r.x + 0.45, 0.22).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
				t3.parallel().tween_property(hand_item, "position:y", aim_p.y - 0.05, 0.22)
				for q in 3:
					t3.tween_property(hand_item, "rotation:z", 0.04 * (1 if q % 2 == 0 else -1), 0.04)
				t3.tween_property(hand_item, "rotation:x", aim_r.x + 0.1, 0.15)
				t3.parallel().tween_property(hand_item, "position:y", aim_p.y, 0.15)
				Sfx.play("ev_rangido", -4.0, 0.15)  # a madeira gemendo com a força
				await t3.finished
	# Volta para o canto da tela.
	var tb := create_tween().set_trans(Tween.TRANS_SINE)
	tb.tween_property(hand_item, "position", rest_p, 0.25)
	tb.parallel().tween_property(hand_item, "rotation", rest_r, 0.25)
	if model:
		tb.parallel().tween_property(model, "rotation:x", 0.0, 0.25)
	await tb.finished
	if own_zoom:
		zoom_reset(0.3)
	input_enabled = was_input
	tool_busy = false


## Teclas 1-3: segura o item daquele espaço (apertar de novo guarda).
func _hold_slot(i: int) -> void:
	var c := Game.carried()
	if i >= c.size():
		Game.hold("")
		return
	var id: String = c[i]
	Game.hold("" if Game.held == id else id)
	Sfx.play("pegar", -18.0, 0.2)


func _box(parent: Node3D, pos: Vector3, size: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)


## Chamado pelo main.gd. O jogador fica dentro de um SubViewport (render em baixa
## resolução), e o Godot não repassa eventos de mouse para dentro dele quando o
## container ignora o mouse. Por isso o main encaminha os eventos direto para cá.
func handle_input(event: InputEvent) -> void:
	if input_hook.is_valid():
		input_hook.call(event)
		return
	if not input_enabled:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var s: float = Game.settings.sensitivity
		# screen_relative: pixels reais do mouse, sem depender do tamanho da janela.
		rotate_y(-event.screen_relative.x * s)
		var sy := -s if Game.settings.invert_y else s
		_pitch = clampf(_pitch - event.screen_relative.y * sy, -1.45, 1.45)
		head.rotation.x = _pitch
	elif event.is_action_pressed("lanterna") and (not Game.gear_lost or Game.has_item("lanterna")):
		flashlight.visible = not flashlight.visible
		Sfx.play("clique", -8.0)
	elif event.is_action_pressed("agachar") and Game.settings.crouch_toggle:
		_crouch_on = not _crouch_on
	elif event.is_action_pressed("correr") and Game.settings.run_toggle:
		_run_on = not _run_on
	elif event.is_action_pressed("interagir"):
		_interact()
	elif event.is_action_pressed("atirar") and not gun_out and _click_target() != null:
		_click_target().use(self)
	elif event.is_action_pressed("atirar") and not gun_out and Game.holding("bandagem") and hidden_in == null:
		_use_bandage()
	elif not menu_open and (event.is_action_pressed("arma") or (event is InputEventKey and event.pressed and not event.echo
			and event.physical_keycode == KEY_4)) and Game.has_item("revolver") and hidden_in == null:
		# Q ou 4: pega/guarda o revólver (o mesmo que escolher ele no TAB).
		Game.hold("" if Game.held == "revolver" else "revolver")
		Sfx.play("clique", -4.0)
	elif event is InputEventKey and event.pressed and not event.echo and hidden_in == null \
			and not menu_open and event.physical_keycode in [KEY_1, KEY_2, KEY_3]:
		_hold_slot(event.physical_keycode - KEY_1)
	elif event.is_action_pressed("atirar") and gun_out and hidden_in == null:
		_shoot()


## Bandagem na mão + clique: faz o curativo (cura 1 golpe). Rodada 13: a vida não volta
## sozinha, só assim (ou na noite seguinte).
func _use_bandage() -> void:
	if Game.hp >= Game.MAX_HP:
		Game.say("Não estou machucado agora.")
		return
	Game.take_item("bandagem")
	Game.hp += 1
	Sfx.play("rasgo", -10.0, 0.15)  # atadura
	Game.say("Enrolei a atadura no machucado.")


func _physics_process(delta: float) -> void:
	_recoil = move_toward(_recoil, 0.0, delta * 4.0)
	gun_model.rotation.x = _recoil
	muzzle.light_energy = move_toward(muzzle.light_energy, 0.0, delta * 40.0)
	if hidden_in != null:
		# Escondido também recupera o fôlego (antes ficava parado no armário).
		stamina = minf(stamina + delta / 7.0, 1.0)
		if stamina > 0.25:
			winded = false
		_update_prompt()
		return

	if not is_on_floor():
		velocity.y -= GRAVITY * delta

	var dir := Vector2.ZERO
	if input_enabled:
		dir = Input.get_vector("esquerda", "direita", "frente", "tras")
	_update_crouch(delta)

	if dir.length() < 0.1 or stamina <= 0.0:
		_run_on = false  # parou ou cansou: volta a andar
	var wants_run: bool = _run_on if Game.settings.run_toggle else Input.is_action_pressed("correr")
	var running := input_enabled and wants_run and not crouching \
		and dir.length() > 0.1 and stamina > 0.0 and not winded
	var speed := CROUCH if crouching else (RUN if running else WALK)
	if running:
		stamina = maxf(stamina - delta / 5.5, 0.0)  # ~5,5 s de corrida
		if stamina <= 0.0:
			winded = true  # antes, com o fôlego zerado, corria um quadro sim, um não
	else:
		if stamina > 0.25:
			winded = false
		stamina = minf(stamina + delta / 7.0, 1.0)
	_breath_cd -= delta
	if stamina < 0.25 and _breath_cd <= 0.0:
		# Sem som de respiração (o chiado parecia onda); o vilão ainda "ouve" o ofegar.
		Game.emit_noise(global_position, 3.0)
		_breath_cd = 1.4

	var wish := (transform.basis * Vector3(dir.x, 0, dir.y)).normalized() * speed
	velocity.x = wish.x
	velocity.z = wish.z
	var before := global_position
	move_and_slide()

	# Passos baseados em distância percorrida (não em tempo), sem balançar a câmera.
	if is_on_floor():
		_step_dist += Vector2(global_position.x - before.x, global_position.z - before.z).length()
		var stride := 0.6 if crouching else (0.95 if running else 0.75)
		if _step_dist >= stride:
			_step_dist = 0.0
			if in_vent != null:
				# No duto: o mesmo passo agachado da casa (o "metal" repetido cansava).
				# Sem barulho para ele (Nick, 22/12): com o ouvido alerta, os 2,5 m viravam ~12 m
				# e ele vinha atrás de quem só engatinhava no duto.
				Sfx.play(Sfx.step_for("passo"), -20.0, 0.05)
			elif crouching:
				Sfx.play(Sfx.step_for("passo"), -20.0, 0.05)
			elif running:
				Sfx.play(Sfx.step_for("passo_forte"), -11.0, 0.07)
				Game.emit_noise(global_position, 13.0)
			else:
				# Andando ele não ouve (Nick, 22/12): só correr, ofegar e coisas caindo chamam.
				Sfx.play(Sfx.step_for("passo"), -15.0, 0.07)
	_update_prompt()


func _update_crouch(delta: float) -> void:
	# Dentro do duto fica sempre agachado (antes, o tranco do golpe deixava em pé lá dentro).
	var want := force_crouch or in_vent != null or (input_enabled and (_crouch_on if Game.settings.crouch_toggle else Input.is_action_pressed("agachar")))
	if not want and crouching:
		# Só levanta se tiver espaço acima da cabeça.
		var q := PhysicsShapeQueryParameters3D.new()
		var probe := SphereShape3D.new()
		probe.radius = 0.3
		q.shape = probe
		q.transform = Transform3D(Basis(), global_position + Vector3(0, STAND_H - 0.3, 0))
		q.collision_mask = 1
		if not get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty():
			want = true
	crouching = want
	var h := CROUCH_H if crouching else STAND_H
	shape.height = move_toward(shape.height, h, delta * 4.0)
	col.position.y = shape.height / 2.0
	if not scripted_head:
		head.position.y = shape.height - EYE_OFFSET


func _update_prompt() -> void:
	var text := ""
	if hidden_in != null:
		text = "[E] Sair"
	elif input_enabled and ray.is_colliding() and ray.get_collider() is Interactable:
		var it := ray.get_collider() as Interactable
		# Clicáveis não mostram tecla: só um sinal discreto de que dá para clicar.
		text = "( · )" if it.click_only else "[E] " + it.get_prompt()
	elif input_enabled and table_exit.is_valid():
		text = "[E] Sair de baixo da mesa"
	if text != _current_prompt:
		_current_prompt = text
		prompt_changed.emit(text)


func _interact() -> void:
	if hidden_in != null:
		hidden_in.exit(self)
		return
	if ray.is_colliding() and ray.get_collider() is Interactable and not (ray.get_collider() as Interactable).click_only:
		(ray.get_collider() as Interactable).use(self)
	elif table_exit.is_valid():
		table_exit.call()


## Interagível só-de-clique na mira (ou null).
func _click_target() -> Interactable:
	if ray.is_colliding() and ray.get_collider() is Interactable and (ray.get_collider() as Interactable).click_only:
		return ray.get_collider() as Interactable
	return null


## Minijogos: aproxima a câmera (FOV menor) e mira num ponto.
func zoom_to(target: Vector3, fov: float, dur := 0.35) -> void:
	var d := target - cam.global_position
	var yaw := atan2(-d.x, -d.z)
	var pitch := atan2(d.y, Vector2(d.x, d.z).length())
	var y0 := rotation.y
	var tw := create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(cam, "fov", fov, dur)
	tw.tween_method(func(k: float) -> void:
		rotation.y = lerp_angle(y0, yaw, k), 0.0, 1.0, dur)
	tw.tween_property(head, "rotation:x", pitch, dur)
	_pitch = pitch


func _apply_fov() -> void:
	if input_enabled:  # nos minijogos e cenas a câmera está com zoom próprio
		cam.fov = Game.settings.fov


func zoom_reset(dur := 0.3) -> void:
	create_tween().tween_property(cam, "fov", Game.settings.fov, dur)


func _shoot() -> void:
	if Game.ammo <= 0:
		Sfx.play("clique")
		Game.say("Sem balas.")
		return
	Game.ammo -= 1
	Game.ammo_spent.emit()
	Game.inventory_changed.emit()
	Sfx.play("tiro", 0.0, 0.03)  # bus Grito (Sfx.LOUD): +8 LU medidos sobre a v0.29, já no teto
	Sfx.duck_world(6.0, 0.8)
	Game.emit_noise(global_position, 60.0)
	muzzle.light_energy = 6.0
	_recoil = 0.35
	# Raycast de tiro: paredes (1), inimigo (camada 5 = bit 16) e portas fechadas (antes a
	# bala atravessava a folha e atordoava quem estava do outro lado).
	var from := cam.global_position
	var to := from - cam.global_basis.z * 40.0
	var q := PhysicsRayQueryParameters3D.create(from, to, 1 | 16 | Door.LAYER)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit and hit.collider.has_method("stun"):
		hit.collider.stun()
	elif hit and hit.collider.has_meta("on_shot"):
		(hit.collider.get_meta("on_shot") as Callable).call()  # ex.: o cachorro


## Chamado pelo HideSpot.
func enter_hide(spot: HideSpot) -> void:
	hidden_in = spot
	gun_out = false
	gun_model.visible = false
	hand_item.visible = false
	flashlight.visible = false
	velocity = Vector3.ZERO
	col.disabled = true
	global_position = spot.inside_pos
	head.position.y = spot.eye_height
	scripted_head = true  # o _update_crouch não mexe na cabeça enquanto escondido
	if not is_nan(spot.look_yaw):
		rotation.y = spot.look_yaw
		_pitch = 0.0
		head.rotation.x = 0.0


func exit_hide(exit_pos: Vector3) -> void:
	hidden_in = null
	col.disabled = false
	global_position = exit_pos
	scripted_head = false
	head.position.y = shape.height - EYE_OFFSET
	_refresh_hand()


## Usado por capturas/cativeiros para mover o jogador de forma segura.
func teleport(pos: Vector3, yaw := 0.0) -> void:
	if hidden_in != null:
		# Sai do esconderijo "de verdade": libera o esconderijo, a cabeça e o aviso
		# "[E] Sair" (antes ficava tudo preso e a tela ficava preta com o aviso).
		hidden_in.occupant = null
		hidden_in.seen_entering = false
		hidden_in = null
		col.disabled = false
		scripted_head = false
		head.position.y = shape.height - EYE_OFFSET
	global_position = pos
	rotation.y = yaw
	velocity = Vector3.ZERO
	_pitch = 0.0
	head.rotation.x = 0.0


func eye_position() -> Vector3:
	return head.global_position
